import Foundation
import simd

/// A walkable grid for one floor. Walls are widened by a person's clearance except where a door or opening
/// crosses them; furniture is solid but dropped if it leaves no way through.
struct IndoorGrid: Sendable {
    static let cell: Float = 0.1
    private static let clearance: Float = 0.15

    let origin: SIMD2<Float>
    let columns: Int
    let rows: Int
    private let walls: [Bool]
    private let blocked: [Bool]

    init(floor: IndoorPlan.Floor, minCorner: SIMD2<Float>, maxCorner: SIMD2<Float>) {
        origin = minCorner - 1
        columns = max(1, Int(((maxCorner.x - minCorner.x + 2) / Self.cell).rounded(.up)))
        rows = max(1, Int(((maxCorner.y - minCorner.y + 2) / Self.cell).rounded(.up)))
        var walls = [Bool](repeating: false, count: columns * rows)
        let gaps = floor.doors + floor.openings
        let reach = Int((Self.clearance / Self.cell).rounded(.up))

        for wall in floor.walls {
            let steps = max(1, Int(wall.length / (Self.cell / 2)))
            for step in 0...steps {
                let point = wall.a + (wall.b - wall.a) * Float(step) / Float(steps)
                if Self.crossesGap(point, gaps) { continue }
                let column = Int((point.x - origin.x) / Self.cell), row = Int((point.y - origin.y) / Self.cell)
                for dy in -reach...reach {
                    for dx in -reach...reach where dx * dx + dy * dy <= reach * reach {
                        let x = column + dx, y = row + dy
                        if x >= 0, y >= 0, x < columns, y < rows { walls[y * columns + x] = true }
                    }
                }
            }
        }

        var blocked = walls
        for item in floor.furniture {
            let low = item.corners.reduce(item.center) { simd_min($0, $1) }
            let high = item.corners.reduce(item.center) { simd_max($0, $1) }
            let x0 = max(0, Int((low.x - origin.x) / Self.cell)), x1 = min(columns - 1, Int((high.x - origin.x) / Self.cell))
            let y0 = max(0, Int((low.y - origin.y) / Self.cell)), y1 = min(rows - 1, Int((high.y - origin.y) / Self.cell))
            guard x0 <= x1, y0 <= y1 else { continue }
            for y in y0...y1 {
                for x in x0...x1 {
                    let point = origin + SIMD2(Float(x) + 0.5, Float(y) + 0.5) * Self.cell
                    if Self.contains(item.corners, point) { blocked[y * columns + x] = true }
                }
            }
        }
        self.walls = walls
        self.blocked = blocked
    }

    /// The walking path between two points on this floor, straightened where nothing is in the way.
    func path(from start: SIMD2<Float>, to end: SIMD2<Float>) -> [SIMD2<Float>]? {
        for mask in [blocked, walls] {
            guard let from = nearestOpen(to: start, in: mask), let to = nearestOpen(to: end, in: mask),
                  let cells = search(from: from, to: to, in: mask) else { continue }
            return straighten(cells.map(center), in: mask)
        }
        return nil
    }

    /// Whether a person could stand here: inside the scanned area and clear of walls. Furniture doesn't count.
    func isWalkable(_ point: SIMD2<Float>) -> Bool {
        index(point).map { !walls[$0] } ?? false
    }

    func isClear(from start: SIMD2<Float>, to end: SIMD2<Float>) -> Bool {
        clear(start, end, walls)
    }

    func nearestWalkable(to point: SIMD2<Float>) -> SIMD2<Float>? {
        nearestOpen(to: point, in: walls).map(center)
    }

    private func center(_ index: Int) -> SIMD2<Float> {
        origin + SIMD2(Float(index % columns) + 0.5, Float(index / columns) + 0.5) * Self.cell
    }

    private func index(_ point: SIMD2<Float>) -> Int? {
        let x = Int((point.x - origin.x) / Self.cell), y = Int((point.y - origin.y) / Self.cell)
        guard x >= 0, y >= 0, x < columns, y < rows else { return nil }
        return y * columns + x
    }

    /// Snaps a point that landed on a wall or a sofa to the closest cell a person could stand in.
    private func nearestOpen(to point: SIMD2<Float>, in mask: [Bool]) -> Int? {
        let x = min(max(0, Int((point.x - origin.x) / Self.cell)), columns - 1)
        let y = min(max(0, Int((point.y - origin.y) / Self.cell)), rows - 1)
        for radius in 0...20 {
            var best: (index: Int, distance: Int)?
            for dy in -radius...radius {
                for dx in -radius...radius where max(abs(dx), abs(dy)) == radius {
                    let cx = x + dx, cy = y + dy
                    guard cx >= 0, cy >= 0, cx < columns, cy < rows, !mask[cy * columns + cx] else { continue }
                    let distance = dx * dx + dy * dy
                    if best.map({ distance < $0.distance }) ?? true { best = (cy * columns + cx, distance) }
                }
            }
            if let best { return best.index }
        }
        return nil
    }

    private func search(from start: Int, to goal: Int, in mask: [Bool]) -> [Int]? {
        let goalX = goal % columns, goalY = goal / columns
        func estimate(_ index: Int) -> Float {
            let dx = Float(abs(index % columns - goalX)), dy = Float(abs(index / columns - goalY))
            return max(dx, dy) + (Float(2).squareRoot() - 1) * min(dx, dy)
        }
        var cost = [Float](repeating: .infinity, count: mask.count)
        var previous = [Int32](repeating: -1, count: mask.count)
        var done = [Bool](repeating: false, count: mask.count)
        var open = MinHeap()
        cost[start] = 0
        open.push(estimate(start), start)
        let steps: [(Int, Int, Float)] = [(1, 0, 1), (-1, 0, 1), (0, 1, 1), (0, -1, 1),
                                         (1, 1, 1.4142), (1, -1, 1.4142), (-1, 1, 1.4142), (-1, -1, 1.4142)]
        while let current = open.pop() {
            if current == goal {
                var cells = [goal]
                while let last = cells.last, previous[last] >= 0 { cells.append(Int(previous[last])) }
                return cells.reversed()
            }
            guard !done[current] else { continue }
            done[current] = true
            let x = current % columns, y = current / columns
            for (dx, dy, length) in steps {
                let nx = x + dx, ny = y + dy
                guard nx >= 0, ny >= 0, nx < columns, ny < rows else { continue }
                let next = ny * columns + nx
                guard !mask[next], !done[next] else { continue }
                if dx != 0, dy != 0, mask[y * columns + nx] || mask[ny * columns + x] { continue }
                let candidate = cost[current] + length
                if candidate < cost[next] {
                    cost[next] = candidate
                    previous[next] = Int32(current)
                    open.push(candidate + estimate(next), next)
                }
            }
        }
        return nil
    }

    private func straighten(_ points: [SIMD2<Float>], in mask: [Bool]) -> [SIMD2<Float>] {
        guard points.count > 2 else { return points }
        var result = [points[0]]
        var anchor = 0
        while anchor < points.count - 1 {
            var reach = anchor + 1
            for candidate in stride(from: points.count - 1, to: anchor + 1, by: -1) where clear(points[anchor], points[candidate], mask) {
                reach = candidate
                break
            }
            result.append(points[reach])
            anchor = reach
        }
        return result
    }

    private func clear(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ mask: [Bool]) -> Bool {
        let steps = max(1, Int(simd_distance(a, b) / (Self.cell / 2)))
        for step in 0...steps {
            guard let index = index(a + (b - a) * Float(step) / Float(steps)), !mask[index] else { return false }
        }
        return true
    }

    private static func crossesGap(_ point: SIMD2<Float>, _ gaps: [IndoorPlan.Segment]) -> Bool {
        gaps.contains { gap in
            let length = gap.length
            guard length > 0.05 else { return false }
            let direction = (gap.b - gap.a) / length
            let offset = point - gap.a
            let along = simd_dot(offset, direction)
            let across = abs(offset.x * direction.y - offset.y * direction.x)
            return along > 0.05 && along < length - 0.05 && across < 0.3
        }
    }

    private static func contains(_ corners: [SIMD2<Float>], _ point: SIMD2<Float>) -> Bool {
        var inside = false
        var j = corners.count - 1
        for i in corners.indices {
            let a = corners[i], b = corners[j]
            if (a.y > point.y) != (b.y > point.y), point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x {
                inside.toggle()
            }
            j = i
        }
        return inside
    }
}

private struct MinHeap {
    private var items: [(priority: Float, value: Int)] = []

    mutating func push(_ priority: Float, _ value: Int) {
        items.append((priority, value))
        var child = items.count - 1
        while child > 0 {
            let parent = (child - 1) / 2
            guard items[child].priority < items[parent].priority else { break }
            items.swapAt(child, parent)
            child = parent
        }
    }

    mutating func pop() -> Int? {
        guard let first = items.first else { return nil }
        let last = items.removeLast()
        if !items.isEmpty {
            items[0] = last
            var parent = 0
            while true {
                let left = parent * 2 + 1, right = left + 1
                var smallest = parent
                if left < items.count, items[left].priority < items[smallest].priority { smallest = left }
                if right < items.count, items[right].priority < items[smallest].priority { smallest = right }
                guard smallest != parent else { break }
                items.swapAt(parent, smallest)
                parent = smallest
            }
        }
        return first.value
    }
}

/// A walk to a destination, one leg per floor. Each leg except the last ends at the stairs.
struct IndoorRoute: Sendable {
    struct Leg: Sendable {
        let floor: Int
        let points: [SIMD2<Float>]
        var length: Float { zip(points, points.dropFirst()).reduce(0) { $0 + simd_distance($1.0, $1.1) } }
    }

    let legs: [Leg]
    var length: Float { legs.reduce(0) { $0 + $1.length } }

    enum Failure: Error { case noStairs, noPath }

    static func plan(from start: SIMD2<Float>, floor startFloor: Int, to destination: IndoorPlan.Destination,
                     in plan: IndoorPlan, grids: [IndoorGrid]) -> Result<IndoorRoute, Failure> {
        var legs: [Leg] = []
        var point = start
        var floor = startFloor
        while floor != destination.floor {
            let next = floor + (destination.floor > floor ? 1 : -1)
            let stairs = (plan.floors[floor].stairs + plan.floors[next].stairs).map(\.center)
            guard let landing = stairs.min(by: { simd_distance($0, point) < simd_distance($1, point) }) else {
                return .failure(.noStairs)
            }
            guard let points = grids[floor].path(from: point, to: landing) else { return .failure(.noPath) }
            legs.append(Leg(floor: floor, points: points))
            point = landing
            floor = next
        }
        guard let points = grids[floor].path(from: point, to: destination.point) else { return .failure(.noPath) }
        legs.append(Leg(floor: floor, points: points))
        return .success(IndoorRoute(legs: legs))
    }
}
