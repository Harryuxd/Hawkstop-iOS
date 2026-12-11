import Observation
import RoomPlan
import SwiftUI
import simd

/// The saved home, where the phone is in it, and the walk to the chosen room.
@MainActor @Observable
final class IndoorLabModel {
    private(set) var plan: IndoorPlan?
    private(set) var scannedAt: Date?
    /// The floor drawn on screen. Follows the phone between floors, but can be changed by hand.
    var shownFloor = 0
    /// Waiting for the walker to mark where they're standing on the plan.
    var placing = false
    private(set) var destination: IndoorPlan.Destination?
    private(set) var route: IndoorRoute?
    private(set) var routeProblem: String?
    let tracker = IndoorMotionTracker()

    @ObservationIgnored private var grids: [IndoorGrid] = []
    @ObservationIgnored private var lastRouted: (point: SIMD2<Float>, floor: Int, time: Date)?

    var userFloor: Int? { tracker.floor }
    var userPoint: SIMD2<Float>? { tracker.position }

    var hasArrived: Bool {
        guard let destination, let userPoint, userFloor == destination.floor else { return false }
        return simd_distance(userPoint, destination.point) < 1
    }

    func load() {
        tracker.stop()
        destination = nil
        route = nil
        routeProblem = nil
        lastRouted = nil
        guard let scan = IndoorScanStorage.load() else {
            plan = nil
            scannedAt = nil
            grids = []
            return
        }
        let plan = IndoorPlan(scan: scan)
        self.plan = plan
        scannedAt = scan.scannedAt
        grids = plan.isEmpty ? [] : plan.floors.map { IndoorGrid(floor: $0, minCorner: plan.minCorner, maxCorner: plan.maxCorner) }
        tracker.configure(plan: plan, grids: grids)
        shownFloor = 0
    }

    func delete() {
        tracker.stop()
        IndoorScanStorage.delete()
        load()
    }

    func place(at point: SIMD2<Float>, facing: Float?) {
        placing = false
        tracker.place(at: point, floor: shownFloor, facing: facing)
        refreshRoute(force: true)
    }

    func stopTracking() {
        placing = false
        tracker.stop()
        refreshRoute(force: true)
    }

    func select(_ destination: IndoorPlan.Destination?) {
        self.destination = destination
        if let destination, userFloor == nil { shownFloor = destination.floor }
        refreshRoute(force: true)
    }

    func positionChanged() {
        refreshRoute(force: false)
    }

    func userFloorChanged() {
        if let userFloor { shownFloor = userFloor }
        refreshRoute(force: true)
    }

    private func refreshRoute(force: Bool) {
        guard let plan, let destination, let userPoint, let userFloor else {
            route = nil
            routeProblem = nil
            lastRouted = nil
            return
        }
        if !force, let last = lastRouted {
            let moved = simd_distance(last.point, userPoint) > 0.3 || last.floor != userFloor
            guard moved, Date.now.timeIntervalSince(last.time) > 0.5 else { return }
        }
        lastRouted = (userPoint, userFloor, .now)
        switch IndoorRoute.plan(from: userPoint, floor: userFloor, to: destination, in: plan, grids: grids) {
        case .success(let route):
            self.route = route
            routeProblem = nil
        case .failure(.noStairs):
            route = nil
            routeProblem = "No stairs were found in the scan. Rescan and include the stairs on each floor."
        case .failure(.noPath):
            route = nil
            routeProblem = "No walkable way there was found. Rescanning the doorways may help."
        }
    }
}

struct IndoorLabView: View {
    @State private var model = IndoorLabModel()
    @State private var scanning = false
    @State private var confirmingDelete = false

    var body: some View {
        Group {
            if !RoomCaptureSession.isSupported {
                AppEmptyState(
                    title: "LiDAR Needed",
                    message: "Indoor Lab scans rooms with the LiDAR scanner found on iPhone Pro models.",
                    icon: .house
                )
            } else if let plan = model.plan, !plan.isEmpty {
                lab(plan)
            } else {
                emptyState
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(HawkstopColors.background)
        .navigationTitle("Indoor Lab")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if model.plan != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if model.tracker.status != .off {
                            Button("Stop Following Me", systemImage: "location.slash") { model.stopTracking() }
                        }
                        Button("Rescan Home", systemImage: "camera.viewfinder") { startScan() }
                        Button("Delete Scan", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel("Scan options")
                }
            }
        }
        .confirmationDialog("Delete this home scan?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete Scan", role: .destructive) { model.delete() }
        } message: {
            Text("The floor plan is removed from this iPhone.")
        }
        .fullScreenCover(isPresented: $scanning) {
            IndoorScanView { model.load() }
        }
        .onAppear { if model.plan == nil { model.load() } }
        .onDisappear { model.tracker.stop() }
        .onChange(of: model.tracker.position) { model.positionChanged() }
        .onChange(of: model.userFloor) { model.userFloorChanged() }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            AppEmptyState(
                title: "Scan Your Home",
                message: "Walk through each room with the camera. Hawkstop draws a floor plan, then shows where you are and the way to any room, stairs included.",
                icon: .house
            )
            Button("Start Scan") { startScan() }
                .hawkstopGlassButton(tint: HawkstopColors.laurierGold, prominent: true)
        }
        .padding()
    }

    private func lab(_ plan: IndoorPlan) -> some View {
        VStack(spacing: 12) {
            if plan.floors.count > 1 {
                Picker("Floor", selection: $model.shownFloor) {
                    ForEach(plan.floors) { floor in Text(floor.name).tag(floor.id) }
                }
                .pickerStyle(.segmented)
            }

            IndoorPlanCanvas(
                plan: plan,
                floor: model.shownFloor,
                route: model.route,
                destination: model.destination,
                user: model.userFloor == model.shownFloor ? model.userPoint : nil,
                heading: model.tracker.heading,
                spread: model.tracker.spread,
                cloud: model.userFloor == model.shownFloor ? model.tracker.cloud : [],
                placing: model.placing,
                onSelect: { model.select($0) },
                onPlace: { model.place(at: $0, facing: $1) }
            )
            .glassCard()
            .overlay(alignment: .top) {
                if model.placing {
                    Text("Press where you’re standing, then drag the way you’re facing")
                        .font(.brand(.footnote).weight(.semibold))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .glassCard(cornerRadius: 14)
                        .padding(10)
                        .allowsHitTesting(false)
                }
            }

            statusCard(plan)
        }
        .padding()
    }

    private func statusCard(_ plan: IndoorPlan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Menu {
                    ForEach(plan.floors) { floor in
                        Section(floor.name) {
                            ForEach(plan.destinations.filter { $0.floor == floor.id }) { destination in
                                Button(destination.name) { model.select(destination) }
                            }
                        }
                    }
                    if model.destination != nil {
                        Button("Clear Destination", role: .destructive) { model.select(nil) }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(model.destination?.name ?? "Choose a Room")
                            .font(.brand(.headline))
                        Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(HawkstopColors.textPrimary)
                }
                Spacer()
                trackingButton
            }

            Text(instruction(plan))
                .font(.brand(.subheadline))
                .foregroundStyle(HawkstopColors.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(.default, value: instruction(plan))
        }
        .padding(16)
        .glassCard()
    }

    @ViewBuilder private var trackingButton: some View {
        if model.placing {
            Button("Cancel") { model.placing = false }
                .hawkstopGlassButton()
        } else {
            Button(model.tracker.status == .off ? "Set My Spot" : "Fix My Spot") { model.placing = true }
                .hawkstopGlassButton(tint: HawkstopColors.laurierGold, prominent: model.tracker.status == .off)
        }
    }

    private func instruction(_ plan: IndoorPlan) -> String {
        if model.placing {
            return "Stand still. If you’re on another floor, switch floors above first."
        }
        switch model.tracker.status {
        case .off:
            return model.destination == nil
                ? "Pick a room, or tap one on the plan. Then tap Set My Spot."
                : "Tap Set My Spot to see the way there."
        case .unavailable:
            return "This iPhone’s motion sensors aren’t available."
        case .uncertain:
            return "Not sure where you are yet. Keep walking, or tap Fix My Spot."
        case .tracking:
            break
        }
        guard let destination = model.destination else {
            return "Hold the phone in front of you, pointing the way you walk. Pick a room for directions."
        }
        if model.hasArrived { return "You’ve arrived at \(destination.name)." }
        if let problem = model.routeProblem { return problem }
        guard let route = model.route, let leg = route.legs.first else { return "Working out the way…" }
        if route.legs.count > 1, let next = route.legs.dropFirst().first {
            let direction = next.floor > leg.floor ? "up" : "down"
            return "Walk \(Self.metres(leg.length)) to the stairs, then go \(direction) to \(plan.floors[destination.floor].name). \(Self.metres(route.length)) in total."
        }
        return "\(Self.metres(route.length)) to \(destination.name)."
    }

    private static func metres(_ value: Float) -> String {
        Measurement(value: Double(value), unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0))))
    }

    private func startScan() {
        model.stopTracking()
        scanning = true
    }
}

/// The floor drawn top-down: world x runs right and world z runs down the screen, so the plan isn't mirrored.
private struct IndoorPlanCanvas: View {
    let plan: IndoorPlan
    let floor: Int
    let route: IndoorRoute?
    let destination: IndoorPlan.Destination?
    let user: SIMD2<Float>?
    let heading: Float?
    let spread: Float
    let cloud: [SIMD2<Float>]
    let placing: Bool
    let onSelect: (IndoorPlan.Destination) -> Void
    /// Where the walker pressed, and the plan direction they dragged toward, if they dragged far enough.
    let onPlace: (SIMD2<Float>, Float?) -> Void

    @State private var drag: (start: CGPoint, current: CGPoint)?

    private struct Projection {
        let origin: SIMD2<Float>
        let scale: CGFloat
        let offset: CGPoint

        init(plan: IndoorPlan, size: CGSize) {
            let span = plan.maxCorner - plan.minCorner
            let inset: CGFloat = 28
            let width = max(CGFloat(span.x), 0.5), height = max(CGFloat(span.y), 0.5)
            scale = min((size.width - inset * 2) / width, (size.height - inset * 2) / height)
            origin = plan.minCorner
            offset = CGPoint(x: (size.width - width * scale) / 2, y: (size.height - height * scale) / 2)
        }

        func point(_ p: SIMD2<Float>) -> CGPoint {
            CGPoint(x: offset.x + CGFloat(p.x - origin.x) * scale, y: offset.y + CGFloat(p.y - origin.y) * scale)
        }

        func world(_ p: CGPoint) -> SIMD2<Float> {
            origin + SIMD2(Float((p.x - offset.x) / scale), Float((p.y - offset.y) / scale))
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let projection = Projection(plan: plan, size: geometry.size)
            Canvas { context, _ in draw(in: &context, projection) }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if placing { drag = (value.startLocation, value.location) }
                        }
                        .onEnded { value in
                            drag = nil
                            let start = projection.world(value.startLocation)
                            let dx = value.location.x - value.startLocation.x, dy = value.location.y - value.startLocation.y
                            let dragged = (dx * dx + dy * dy).squareRoot() > 24
                            if placing {
                                onPlace(start, dragged ? Float(atan2(dy, dx)) : nil)
                            } else if !dragged {
                                select(near: start)
                            }
                        }
                )
        }
        .accessibilityElement()
        .accessibilityLabel("Floor plan of \(plan.floors[floor].name)")
        .accessibilityHint("Choose a room with the room menu below.")
    }

    private func select(near point: SIMD2<Float>) {
        let nearest = plan.destinations
            .filter { $0.floor == floor }
            .min { simd_distance($0.point, point) < simd_distance($1.point, point) }
        if let nearest, simd_distance(nearest.point, point) < 2.5 { onSelect(nearest) }
    }

    private func draw(in context: inout GraphicsContext, _ projection: Projection) {
        let current = plan.floors[floor]

        for item in current.furniture {
            context.fill(polygon(item.corners, projection), with: .color(HawkstopColors.textSecondary.opacity(0.18)))
        }
        for stairs in current.stairs {
            let shape = polygon(stairs.corners, projection)
            context.fill(shape, with: .color(HawkstopColors.laurierPurple.opacity(0.35)))
            context.stroke(shape, with: .color(HawkstopColors.laurierPurple), lineWidth: 1)
            context.draw(
                Text("Stairs").font(.brand(size: 10, weight: .semibold)).foregroundStyle(HawkstopColors.textPrimary),
                at: projection.point(stairs.center)
            )
        }

        context.drawLayer { layer in
            stroke(current.walls, in: &layer, projection, color: HawkstopColors.textPrimary, width: 3)
            layer.blendMode = .destinationOut
            stroke(current.openings + current.doors, in: &layer, projection, color: .black, width: 5)
        }
        stroke(current.doors, in: &context, projection, color: HawkstopColors.laurierGold.opacity(0.7), width: 1.5)
        stroke(current.windows, in: &context, projection, color: Color.cyan.opacity(0.8), width: 2)

        for room in plan.destinations where room.floor == floor {
            let selected = room.id == destination?.id
            context.draw(
                Text(room.name)
                    .font(.brand(size: 12, weight: selected ? .bold : .medium))
                    .foregroundStyle(selected ? HawkstopColors.laurierGold : HawkstopColors.textSecondary),
                at: projection.point(room.point) + CGPoint(x: 0, y: selected ? 16 : 0)
            )
        }

        if let leg = route?.legs.first(where: { $0.floor == floor }), leg.points.count > 1 {
            var path = Path()
            path.addLines(leg.points.map(projection.point))
            context.stroke(path, with: .color(HawkstopColors.laurierGold),
                           style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
        }

        if let destination, destination.floor == floor {
            let center = projection.point(destination.point)
            context.fill(Path(ellipseIn: CGRect(x: center.x - 7, y: center.y - 7, width: 14, height: 14)),
                         with: .color(HawkstopColors.laurierGold))
            context.stroke(Path(ellipseIn: CGRect(x: center.x - 7, y: center.y - 7, width: 14, height: 14)),
                           with: .color(.white), lineWidth: 2)
        }

        for point in cloud {
            let p = projection.point(point)
            context.fill(Path(ellipseIn: CGRect(x: p.x - 1.5, y: p.y - 1.5, width: 3, height: 3)), with: .color(.blue.opacity(0.35)))
        }

        if let user {
            let center = projection.point(user)
            let radius = max(CGFloat(spread) * projection.scale, 12)
            context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                         with: .color(.blue.opacity(0.12)))
            if let heading {
                var cone = Path()
                cone.move(to: center)
                cone.addArc(center: center, radius: 34, startAngle: .radians(Double(heading) - 0.45),
                            endAngle: .radians(Double(heading) + 0.45), clockwise: false)
                cone.closeSubpath()
                context.fill(cone, with: .linearGradient(
                    Gradient(colors: [.blue.opacity(0.45), .blue.opacity(0)]),
                    startPoint: center,
                    endPoint: center + CGPoint(x: cos(CGFloat(heading)) * 34, y: sin(CGFloat(heading)) * 34)
                ))
            }
            let dot = CGRect(x: center.x - 8, y: center.y - 8, width: 16, height: 16)
            context.fill(Path(ellipseIn: dot.insetBy(dx: -3, dy: -3)), with: .color(.white))
            context.fill(Path(ellipseIn: dot), with: .color(.blue))
        }

        if let drag {
            var arrow = Path()
            arrow.move(to: drag.start)
            arrow.addLine(to: drag.current)
            context.stroke(arrow, with: .color(.blue), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            context.fill(Path(ellipseIn: CGRect(x: drag.start.x - 8, y: drag.start.y - 8, width: 16, height: 16)),
                         with: .color(.blue))
        }
    }

    private func stroke(_ segments: [IndoorPlan.Segment], in context: inout GraphicsContext, _ projection: Projection,
                        color: Color, width: CGFloat) {
        var path = Path()
        for segment in segments {
            path.move(to: projection.point(segment.a))
            path.addLine(to: projection.point(segment.b))
        }
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    private func polygon(_ corners: [SIMD2<Float>], _ projection: Projection) -> Path {
        var path = Path()
        path.addLines(corners.map(projection.point))
        path.closeSubpath()
        return path
    }
}

private extension CGPoint {
    static func + (lhs: CGPoint, rhs: CGPoint) -> CGPoint { CGPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y) }
}
