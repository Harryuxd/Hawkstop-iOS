import Foundation
import simd

/// Follows a walker from steps and turns by moving hundreds of guesses of where they are, each with its own
/// heading error and stride, and keeping only the guesses that don't walk through walls. The walls are what stop
/// step counting from drifting.
struct IndoorParticleFilter: Sendable {
    struct Particle: Sendable {
        var point: SIMD2<Float>
        /// Plan heading is `bias - yaw`: the bias turns the gyroscope's arbitrary yaw into the plan's direction.
        var bias: Float
        var stride: Float
    }

    private(set) var particles: [Particle] = []
    /// True when the walls ruled out every guess on the last step, usually because the scan missed a doorway,
    /// so that step was taken without them.
    private(set) var ignoredWalls = false
    private var random: SplitMix64
    private let count: Int

    init(count: Int = 600, seed: UInt64 = .random(in: .min ... .max)) {
        self.count = count
        random = SplitMix64(state: seed)
    }

    var isEmpty: Bool { particles.isEmpty }

    var estimate: SIMD2<Float> {
        particles.reduce(.zero) { $0 + $1.point } / Float(max(particles.count, 1))
    }

    /// Typical distance of the guesses from the estimate, in metres.
    var spread: Float {
        let center = estimate
        let total = particles.reduce(Float(0)) { $0 + simd_distance_squared($1.point, center) }
        return (total / Float(max(particles.count, 1))).squareRoot()
    }

    func heading(yaw: Float) -> Float {
        let sum = particles.reduce(SIMD2<Float>.zero) { $0 + SIMD2(cos($1.bias), sin($1.bias)) }
        return atan2(sum.y, sum.x) - yaw
    }

    /// Starts at a point the walker chose. Without a facing direction every heading is possible until walls rule
    /// most of them out.
    mutating func place(at point: SIMD2<Float>, facing: Float?, yaw: Float, grid: IndoorGrid) {
        let start = grid.isWalkable(point) ? point : grid.nearestWalkable(to: point) ?? point
        particles = []
        for _ in 0..<count * 3 where particles.count < count {
            let heading = facing.map { $0 + gaussian(0.25) } ?? Float.random(in: -.pi ... .pi, using: &random)
            let particle = Particle(point: start + SIMD2(gaussian(0.3), gaussian(0.3)), bias: heading + yaw,
                                    stride: 1 + gaussian(0.12))
            if grid.isWalkable(particle.point) { particles.append(particle) }
        }
        if particles.isEmpty {
            particles = [Particle(point: start, bias: (facing ?? 0) + yaw, stride: 1)]
        }
        ignoredWalls = false
    }

    /// Moves every guess to a new point, such as the stairs after a floor change, keeping headings and strides.
    mutating func move(to point: SIMD2<Float>, spread: Float, grid: IndoorGrid) {
        let start = grid.isWalkable(point) ? point : grid.nearestWalkable(to: point) ?? point
        for index in particles.indices {
            particles[index].point = start + SIMD2(gaussian(spread), gaussian(spread))
        }
        let walkable = particles.filter { grid.isWalkable($0.point) }
        if !walkable.isEmpty { particles = resampled(walkable) }
    }

    mutating func step(length: Float, yaw: Float, grid: IndoorGrid) {
        guard !particles.isEmpty else { return }
        var unconstrained = particles
        var survivors: [Particle] = []
        survivors.reserveCapacity(particles.count)
        for index in particles.indices {
            var particle = particles[index]
            particle.bias += gaussian(0.02)
            let angle = particle.bias - yaw + gaussian(0.12)
            let distance = length * particle.stride * (1 + gaussian(0.08))
            let next = particle.point + SIMD2(cos(angle), sin(angle)) * distance
            unconstrained[index].bias = particle.bias
            unconstrained[index].point = next
            if grid.isClear(from: particle.point, to: next) {
                particle.point = next
                survivors.append(particle)
            }
        }
        ignoredWalls = survivors.count < max(10, particles.count / 20)
        particles = resampled(ignoredWalls ? unconstrained : survivors)
    }

    private mutating func resampled(_ source: [Particle]) -> [Particle] {
        (0..<count).map { _ in
            var particle = source[Int.random(in: source.indices, using: &random)]
            particle.point += SIMD2(gaussian(0.03), gaussian(0.03))
            particle.bias += gaussian(0.01)
            particle.stride = min(max(particle.stride + gaussian(0.01), 0.7), 1.3)
            return particle
        }
    }

    private mutating func gaussian(_ deviation: Float) -> Float {
        let u1 = Float.random(in: .ulpOfOne ..< 1, using: &random)
        let u2 = Float.random(in: 0 ..< 1, using: &random)
        return (-2 * log(u1)).squareRoot() * cos(2 * .pi * u2) * deviation
    }
}

private struct SplitMix64: RandomNumberGenerator, Sendable {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
