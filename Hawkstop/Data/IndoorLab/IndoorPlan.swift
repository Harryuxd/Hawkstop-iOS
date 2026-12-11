import Foundation
import RoomPlan
import simd

/// A RoomPlan scan of a home. Every room was captured in one AR session, so they share that session's world
/// coordinates and line up into one plan.
struct IndoorScan: Codable {
    var rooms: [CapturedRoom]
    var scannedAt: Date
}

/// The floor plan drawn and routed on, flattened from RoomPlan's 3D surfaces onto the floor (x, z) in metres.
struct IndoorPlan: Sendable {
    struct Segment: Sendable {
        var a: SIMD2<Float>
        var b: SIMD2<Float>
        var length: Float { simd_distance(a, b) }
    }

    struct Footprint: Sendable {
        var center: SIMD2<Float>
        var corners: [SIMD2<Float>]
    }

    struct Destination: Identifiable, Hashable, Sendable {
        let id: String
        let name: String
        let floor: Int
        let point: SIMD2<Float>
    }

    struct Floor: Identifiable, Sendable {
        let id: Int
        /// Height of the floor surface in world metres, used to tell which floor the phone is on.
        let elevation: Float
        var walls: [Segment] = []
        var doors: [Segment] = []
        var openings: [Segment] = []
        var windows: [Segment] = []
        var stairs: [Footprint] = []
        var furniture: [Footprint] = []
        var name: String { "Floor \(id + 1)" }
    }

    let floors: [Floor]
    let destinations: [Destination]
    /// Bounds of the whole home, so switching floors keeps the same scale and position on screen.
    let minCorner: SIMD2<Float>
    let maxCorner: SIMD2<Float>

    /// Rooms whose floors are within this height of each other are the same storey.
    private static let storeyGap: Float = 1.5

    init(scan: IndoorScan) {
        let elevations = scan.rooms.map(Self.elevation)
        var levels: [Float] = []
        for value in elevations.sorted() where levels.last.map({ value - $0 > Self.storeyGap }) ?? true {
            levels.append(value)
        }
        func floorIndex(_ elevation: Float) -> Int {
            levels.indices.min { abs(levels[$0] - elevation) < abs(levels[$1] - elevation) } ?? 0
        }

        var floors = levels.enumerated().map { Floor(id: $0.offset, elevation: $0.element) }
        var named: [(label: String, floor: Int, point: SIMD2<Float>)] = []
        for (room, elevation) in zip(scan.rooms, elevations) {
            let index = floorIndex(elevation)
            floors[index].walls += room.walls.map(Self.segment)
            floors[index].doors += room.doors.map(Self.segment)
            floors[index].openings += room.openings.map(Self.segment)
            floors[index].windows += room.windows.map(Self.segment)
            for object in room.objects {
                if object.category == .stairs { floors[index].stairs.append(Self.footprint(object)) }
                else { floors[index].furniture.append(Self.footprint(object)) }
            }
            if room.sections.isEmpty {
                let centers = room.walls.map { Self.flat($0.transform.columns.3) }
                if !centers.isEmpty {
                    named.append(("Room", index, centers.reduce(.zero, +) / Float(centers.count)))
                }
            } else {
                named += room.sections.map { (Self.name(for: $0.label), index, SIMD2($0.center.x, $0.center.z)) }
            }
        }

        var totals: [String: Int] = [:]
        for entry in named { totals[entry.label, default: 0] += 1 }
        var counts: [String: Int] = [:]
        destinations = named.enumerated().map { offset, entry in
            counts[entry.label, default: 0] += 1
            let name = totals[entry.label, default: 0] > 1 ? "\(entry.label) \(counts[entry.label]!)" : entry.label
            return Destination(id: "\(offset)-\(name)", name: name, floor: entry.floor, point: entry.point)
        }
        self.floors = floors

        let points = floors.flatMap { floor in
            floor.walls.flatMap { [$0.a, $0.b] } + floor.furniture.flatMap(\.corners) + floor.stairs.flatMap(\.corners)
        } + destinations.map(\.point)
        minCorner = points.reduce(SIMD2(repeating: .greatestFiniteMagnitude)) { simd_min($0, $1) }
        maxCorner = points.reduce(SIMD2(repeating: -.greatestFiniteMagnitude)) { simd_max($0, $1) }
    }

    var isEmpty: Bool { floors.isEmpty || destinations.isEmpty }

    /// The floor whose surface sits just below the phone. A phone in hand is roughly 1–1.5 m above its floor.
    func floor(atHeight y: Float) -> Int {
        floors.last { y - $0.elevation > 0.4 }?.id ?? floors.first?.id ?? 0
    }

    private static func elevation(of room: CapturedRoom) -> Float {
        if let floor = room.floors.first { return floor.transform.columns.3.y }
        return room.walls.map { $0.transform.columns.3.y - $0.dimensions.y / 2 }.min() ?? 0
    }

    private static func flat(_ column: SIMD4<Float>) -> SIMD2<Float> { SIMD2(column.x, column.z) }

    private static func segment(_ surface: CapturedRoom.Surface) -> Segment {
        let center = flat(surface.transform.columns.3)
        let axis = simd_normalize(flat(surface.transform.columns.0))
        let half = axis * surface.dimensions.x / 2
        return Segment(a: center - half, b: center + half)
    }

    private static func footprint(_ object: CapturedRoom.Object) -> Footprint {
        let center = flat(object.transform.columns.3)
        let x = simd_normalize(flat(object.transform.columns.0)) * object.dimensions.x / 2
        let z = simd_normalize(flat(object.transform.columns.2)) * object.dimensions.z / 2
        return Footprint(center: center, corners: [center - x - z, center + x - z, center + x + z, center - x + z])
    }

    private static func name(for label: CapturedRoom.Section.Label) -> String {
        switch label {
        case .livingRoom: "Living Room"
        case .bedroom: "Bedroom"
        case .bathroom: "Bathroom"
        case .kitchen: "Kitchen"
        case .diningRoom: "Dining Room"
        case .unidentified: "Room"
        @unknown default: "Room"
        }
    }
}

/// The scan lives in Application Support, beside the app's other on-device files.
enum IndoorScanStorage {
    private static var directory: URL { CreatedEventsStorage.directory.appendingPathComponent("indoor-lab") }
    private static var scanURL: URL { directory.appendingPathComponent("scan.json") }

    static func load() -> IndoorScan? {
        guard let data = try? Data(contentsOf: scanURL) else { return nil }
        return try? JSONDecoder().decode(IndoorScan.self, from: data)
    }

    static func save(_ scan: IndoorScan) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(scan).write(to: scanURL, options: .atomic)
        try? FileManager.default.removeItem(at: directory.appendingPathComponent("world.armap"))
    }

    static func delete() {
        try? FileManager.default.removeItem(at: directory)
    }
}
