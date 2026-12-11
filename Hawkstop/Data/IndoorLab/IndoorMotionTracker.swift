import CoreMotion
import Observation
import simd

/// Follows the phone around a scanned home without the camera: steps and turns from the motion sensors, held to
/// the floor plan's walls, and floor changes from the barometer.
@MainActor @Observable
final class IndoorMotionTracker {
    enum Status: Equatable {
        case off
        case tracking
        case uncertain
        case unavailable
    }

    private(set) var status = Status.off
    private(set) var position: SIMD2<Float>?
    private(set) var floor: Int?
    /// Direction the phone points across the plan, in radians on the plan's x–z axes.
    private(set) var heading: Float?
    /// Typical distance of the filter's guesses from `position`, in metres.
    private(set) var spread: Float = 0
    /// A sample of the filter's guesses, drawn on the plan.
    private(set) var cloud: [SIMD2<Float>] = []

    @ObservationIgnored private var plan: IndoorPlan?
    @ObservationIgnored private var grids: [IndoorGrid] = []
    @ObservationIgnored private var filter = IndoorParticleFilter()
    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private let pedometer = CMPedometer()
    @ObservationIgnored private let altimeter = CMAltimeter()
    @ObservationIgnored private var detector = StepDetector()
    @ObservationIgnored private var yaw: Float?
    @ObservationIgnored private var matrixMapsWorldToDevice = true
    @ObservationIgnored private var pendingPlacement: (point: SIMD2<Float>, floor: Int, facing: Float?)?
    @ObservationIgnored private var stride: Float = 0.68
    @ObservationIgnored private var altitude: Float?
    @ObservationIgnored private var floorAltitude: Float?

    func configure(plan: IndoorPlan, grids: [IndoorGrid]) {
        stop()
        self.plan = plan
        self.grids = grids
    }

    /// Starts, or restarts, from where the walker says they're standing.
    func place(at point: SIMD2<Float>, floor: Int, facing: Float?) {
        guard grids.indices.contains(floor) else { return }
        guard motion.isDeviceMotionAvailable else {
            status = .unavailable
            return
        }
        pendingPlacement = (point, floor, facing)
        floorAltitude = altitude
        if !motion.isDeviceMotionActive { startSensors() }
        if let yaw { applyPlacement(yaw: yaw) }
    }

    func stop() {
        motion.stopDeviceMotionUpdates()
        pedometer.stopUpdates()
        altimeter.stopRelativeAltitudeUpdates()
        pendingPlacement = nil
        yaw = nil
        altitude = nil
        floorAltitude = nil
        filter = IndoorParticleFilter()
        status = .off
        position = nil
        floor = nil
        heading = nil
        spread = 0
        cloud = []
    }

    private func startSensors() {
        motion.deviceMotionUpdateInterval = 1.0 / 50
        motion.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: .main) { @Sendable [weak self] data, _ in
            guard let data else { return }
            let sample = MotionSample(data)
            MainActor.assumeIsolated { self?.handle(sample) }
        }
        if CMPedometer.isStepCountingAvailable(), CMPedometer.isDistanceAvailable() {
            pedometer.startUpdates(from: .now) { @Sendable [weak self] data, _ in
                guard let data, let distance = data.distance?.floatValue else { return }
                let steps = data.numberOfSteps.floatValue
                Task { @MainActor in self?.calibrateStride(distance: distance, steps: steps) }
            }
        }
        if CMAltimeter.isRelativeAltitudeAvailable() {
            altimeter.startRelativeAltitudeUpdates(to: .main) { @Sendable [weak self] data, _ in
                guard let value = data?.relativeAltitude.floatValue else { return }
                MainActor.assumeIsolated { self?.handleAltitude(value) }
            }
        }
    }

    private func handle(_ sample: MotionSample) {
        if let measured = forwardYaw(sample) { yaw = measured }
        guard let yaw else { return }
        if pendingPlacement != nil { applyPlacement(yaw: yaw) }

        if detector.process(-simd_dot(sample.acceleration, sample.gravity), at: sample.time),
           let floor, !filter.isEmpty {
            filter.step(length: stride, yaw: yaw, grid: grids[floor])
            publish(yaw: yaw)
        } else if !filter.isEmpty {
            let next = filter.heading(yaw: yaw)
            if heading.map({ abs(remainder($0 - next, 2 * .pi)) > 0.05 }) ?? true { heading = next }
        }
    }

    private func applyPlacement(yaw: Float) {
        guard let placement = pendingPlacement else { return }
        pendingPlacement = nil
        floor = placement.floor
        filter.place(at: placement.point, facing: placement.facing, yaw: yaw, grid: grids[placement.floor])
        publish(yaw: yaw)
    }

    private func publish(yaw: Float) {
        position = filter.estimate
        spread = filter.spread
        heading = filter.heading(yaw: yaw)
        cloud = Swift.stride(from: 0, to: filter.particles.count, by: 4).map { filter.particles[$0].point }
        let next: Status = filter.ignoredWalls || spread > 1.5 ? .uncertain : .tracking
        if next != status { status = next }
    }

    private func calibrateStride(distance: Float, steps: Float) {
        guard steps >= 8 else { return }
        stride = min(max(distance / steps, 0.45), 0.9)
    }

    private func handleAltitude(_ value: Float) {
        altitude = value
        guard let plan, let floor, let base = floorAltitude else {
            if floorAltitude == nil { floorAltitude = value }
            return
        }
        let rise = value - base
        let next = rise > 0 ? floor + 1 : floor - 1
        guard plan.floors.indices.contains(next) else { return }
        let storey = abs(plan.floors[next].elevation - plan.floors[floor].elevation)
        guard abs(rise) > max(storey, 2) * 0.6 else { return }
        changeFloor(to: next, in: plan)
        floorAltitude = value
    }

    /// Puts the walker at the top or bottom of the stairs nearest to where they were.
    private func changeFloor(to next: Int, in plan: IndoorPlan) {
        guard let floor, let yaw else { return }
        let here = filter.estimate
        let stairs = (plan.floors[next].stairs + plan.floors[floor].stairs).map(\.center)
        let landing = stairs.min { simd_distance($0, here) < simd_distance($1, here) } ?? here
        self.floor = next
        filter.move(to: landing, spread: 0.6, grid: grids[next])
        publish(yaw: yaw)
    }

    /// Yaw of the way the phone points: the top edge when it's held flat, the back camera when it's upright,
    /// and a mix of both in between.
    private func forwardYaw(_ sample: MotionSample) -> Float? {
        let rows = sample.rows
        let columns = (SIMD3(rows.0.x, rows.1.x, rows.2.x), SIMD3(rows.0.y, rows.1.y, rows.2.y),
                       SIMD3(rows.0.z, rows.1.z, rows.2.z))
        // Core Motion's matrix is documented loosely; whichever reading puts the world's down axis where the
        // gravity sensor says it is decides how the phone's axes map into the world. Flat on a table both agree.
        let gravity = simd_normalize(sample.gravity)
        let worldToDevice = simd_distance(-columns.2, gravity), deviceToWorld = simd_distance(-rows.2, gravity)
        if abs(worldToDevice - deviceToWorld) > 0.2 { matrixMapsWorldToDevice = worldToDevice < deviceToWorld }
        let top = matrixMapsWorldToDevice ? rows.1 : columns.1
        let back = matrixMapsWorldToDevice ? -rows.2 : -columns.2
        let forward = SIMD2(top.x + back.x, top.y + back.y)
        guard simd_length(forward) > 0.3 else { return nil }
        return atan2(forward.y, forward.x)
    }
}

/// The parts of a Core Motion sample the tracker uses, copied out so they can leave the sensor callback.
private struct MotionSample: Sendable {
    let time: TimeInterval
    /// The attitude's rotation matrix, row by row.
    let rows: (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)
    let gravity: SIMD3<Float>
    let acceleration: SIMD3<Float>

    nonisolated init(_ data: CMDeviceMotion) {
        time = data.timestamp
        let m = data.attitude.rotationMatrix
        rows = (SIMD3(Float(m.m11), Float(m.m12), Float(m.m13)),
                SIMD3(Float(m.m21), Float(m.m22), Float(m.m23)),
                SIMD3(Float(m.m31), Float(m.m32), Float(m.m33)))
        gravity = SIMD3(Float(data.gravity.x), Float(data.gravity.y), Float(data.gravity.z))
        acceleration = SIMD3(Float(data.userAcceleration.x), Float(data.userAcceleration.y), Float(data.userAcceleration.z))
    }
}

/// Finds steps as an upward push in the phone's acceleration followed by the drop, at most about three a second.
private struct StepDetector {
    private var smoothed: Float = 0
    private var armed = false
    private var lastStep: TimeInterval = 0

    mutating func process(_ vertical: Float, at time: TimeInterval) -> Bool {
        smoothed += 0.35 * (vertical - smoothed)
        if smoothed > 0.07 { armed = true }
        guard armed, smoothed < -0.02 else { return false }
        armed = false
        guard time - lastStep > 0.3 else { return false }
        lastStep = time
        return true
    }
}
