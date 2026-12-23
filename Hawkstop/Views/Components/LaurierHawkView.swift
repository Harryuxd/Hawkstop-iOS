import HawkstopKit
import OSLog
import RiveRuntime
import SwiftUI

/// The bundled Golden Hawk mascot. Each instance owns its playback state.
@MainActor
struct LaurierHawkView: View {
    enum Mood: String, CaseIterable {
        case egg = "Egg"
        case crack = "Crack"
        case hatch = "Hatch"
        case baby = "Baby"
        case flight = "Flight"
        case jersey = "Jersey"
        case youngAdult = "YoungAdult"
        case idle = "Idle"
        case wave = "Wave"
        case celebrate = "Celebrate"
        case spreadWings = "Spread Wings"
    }

    static func weekly(_ week: Int, isStatic: Bool = false) -> some View {
        let stage = MidasStage(week: week)
        let mood: Mood = switch stage {
        case .egg: .egg
        case .crack: .crack
        case .hatch: .hatch
        case .baby: .baby
        case .flight: .flight
        case .jersey: .jersey
        case .youngAdult: .youngAdult
        case .adult: .spreadWings
        }
        // The shoulder rig has more headroom than the nest artboards. Compare
        // visible silhouettes, and keep the talons above the streak number.
        let base: CGFloat = switch stage {
        case .egg, .crack: 0.73
        case .hatch: 0.78
        case .baby: 0.81
        case .flight: 0.86
        case .jersey: 1.23
        case .youngAdult: 1.25
        case .adult: 1.32
        }
        let scale = base + (stage.next == nil ? 0 : 0.065 * stage.growth(week: week))
        return LaurierHawkView(mood: mood, accelerated: stage.isAccelerated(week: week), isStatic: isStatic)
            .scaleEffect(scale, anchor: base > 1 ? UnitPoint(x: 0.5, y: 0.9) : .center)
            .id(week)
    }

    private var isChickStage: Bool {
        [.egg, .crack, .hatch, .baby, .flight].contains(mood)
    }

    private var machineName: String {
        if accelerated && mood == .spreadWings { return "FullFlight" }
        return (isChickStage ? "Grow" : mood.rawValue) + (accelerated ? "Fast" : "")
    }

    var mood: Mood = .idle
    var accelerated = false
    /// Draws the still artwork and never loads the animation, e.g. for rendering into a shareable image.
    var isStatic = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var rive: Rive?
    private static let logger = Logger(subsystem: "Hawkstop", category: "Mascot")

    var body: some View {
        Group {
            if !reduceMotion, !isStatic, let rive {
                RiveUIViewRepresentable(rive: rive)
                    .paused(reduceMotion || scenePhase != .active)
            } else {
                if isChickStage {
                    nestArtwork
                } else if [.spreadWings, .jersey, .youngAdult].contains(mood) {
                    staticSpreadArtwork
                } else {
                    staticArtwork
                }
            }
        }
        .aspectRatio(400.0 / 440.0, contentMode: .fit)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        .task(id: reduceMotion || isStatic ? nil : machineName) {
            guard !reduceMotion, !isStatic else {
                rive = nil
                return
            }
            do {
                let worker = try await Worker()
                let file = try await RiveRuntime.File(
                    source: .local("laurier_hawk", .main), worker: worker
                )
                let artboardName = switch mood {
                case .spreadWings, .jersey, .youngAdult: "LaurierHawkSpread"
                case .idle, .wave, .celebrate: "LaurierHawk"
                default: mood.rawValue
                }
                let artboard = try await file.createArtboard(artboardName)
                let machine = try await artboard.createStateMachine(machineName)
                let loaded = try await Rive(
                    file: file, artboard: artboard, stateMachine: machine,
                    fit: .contain(alignment: .center)
                )
                try Task.checkCancellation()
                rive = loaded
            } catch is CancellationError {
                // A changed mood or dismissed screen cancels its pending load.
            } catch {
                Self.logger.error("Unable to load hawk animation: \(error.localizedDescription)")
            }
        }
    }

    /// Static share cards and Reduce Motion use the same pieces as the Rive rigs.
    private var nestArtwork: some View {
        GeometryReader { geo in
            let unit = geo.size.width / 400
            let flying = mood == .flight
            ZStack(alignment: .topLeading) {
                Ellipse().fill(.black.opacity(0.12)).frame(width: 145 * unit, height: 15 * unit)
                    .position(x: 200 * unit, y: 375 * unit)
                switch mood {
                case .egg:
                    piece("egg", 200, 230, 338, unit)
                case .crack:
                    piece("shell", 200, 267, 307, unit)
                    piece("cap", 200, 133, 317, unit)
                case .hatch:
                    piece("chick", 196, 155, 241, unit)
                    piece("shell", 200, 275, 317, unit)
                    piece("cap", 192, 83, 200, unit, angle: -12, height: 154)
                default:
                    ForEach([-1, 1], id: \.self) { sign in
                        let side = CGFloat(sign)
                        piece("flight", 200 + side * (flying ? 109 : 94), flying ? 177 : 249,
                              flying ? 190 : 135, unit, angle: Double(sign) * (flying ? -17 : 19), mirror: sign < 0)
                    }
                    // Split at the hip just as the Rive mesh does. Only the chest stretches.
                    let hip = (flying ? 282.0 : 317.0) * unit
                    let chest = (flying ? 175.0 : 154.0) * unit
                    let legs = (flying ? 127.0 : 101.0) * unit
                    let width = (flying ? 216.0 : 210.0) * unit
                    Image("midas-fluff").resizable()
                        .frame(width: width, height: chest / 0.54)
                        .frame(height: chest, alignment: .top).clipped()
                        .position(x: 200 * unit, y: hip - chest / 2)
                    Image("midas-fluff").resizable()
                        .frame(width: width, height: legs / 0.46)
                        .frame(height: legs + 1, alignment: .bottom).clipped()
                        .position(x: 200 * unit, y: hip + (legs - 1) / 2)
                    piece("chick", 196, flying ? 120 : 160, flying ? 207 : 228, unit)
                }
            }.frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private func piece(_ name: String, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ unit: CGFloat,
                       angle: Double = 0, mirror: Bool = false, height: CGFloat? = nil) -> some View {
        Image("midas-\(name)").resizable()
            .frame(width: width * unit, height: (height ?? width) * unit)
            .scaleEffect(x: mirror ? -1 : 1, y: 1)
            .rotationEffect(.degrees(angle))
            .position(x: x * unit, y: y * unit)
    }

    private var wingAngle: Double {
        switch mood {
        case .spreadWings: -0.56
        case .jersey: 0.82
        default: .pi / 2
        }
    }

    private var staticSpreadArtwork: some View {
        GeometryReader { geometry in
            let sx = geometry.size.width / 400
            let sy = geometry.size.height / 440
            ZStack(alignment: .topLeading) {
                restingWing(mirrored: false, sx: sx, sy: sy)
                restingWing(mirrored: true, sx: sx, sy: sy)
                Image("laurier-hawk-front-body").resizable().scaledToFit()
                    .frame(width: 348 * sx, height: 348 * sy)
                    .position(x: 200 * sx, y: 218 * sy)
                    .mask(alignment: .bottom) {
                        Rectangle().frame(height: 174 * sy)
                    }
                    .scaleEffect(x: 0.9, y: 1)
                // Stretch the jersey from its waist, keeping the hips and talons fixed.
                Image("laurier-hawk-front-body").resizable().scaledToFit()
                    .frame(width: 348 * sx, height: 348 * sy)
                    .position(x: 200 * sx, y: 218 * sy)
                    .mask(alignment: .top) {
                        Rectangle().frame(height: 75 * sy).offset(y: 192 * sy)
                    }
                    .scaleEffect(x: 0.9, y: 1.34, anchor: UnitPoint(x: 0.5, y: 267.0 / 440.0))
                Image("laurier-hawk-front-body").resizable().scaledToFit()
                    .frame(width: 348 * sx, height: 348 * sy)
                    .position(x: 200 * sx, y: 218 * sy)
                    .mask(alignment: .top) {
                        Rectangle().frame(height: 194 * sy)
                    }
                    .scaleEffect(0.66, anchor: UnitPoint(x: 0.5, y: 200.0 / 440.0))
                    .offset(y: -20 * sy)
                Image("laurier-hawk-logo").resizable().scaledToFit()
                    .frame(width: 38.295 * sx, height: 35.335 * sy)
                    .position(x: 200 * sx, y: 240.6675 * sy)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .scaleEffect(0.92, anchor: UnitPoint(x: 0.5, y: 386.0 / 440.0))
        }
    }

    private func restingWing(mirrored: Bool, sx: CGFloat, sy: CGFloat) -> some View {
        let shoulder = UnitPoint(x: 0.075, y: 0.53)
        // Match the 160 × 138 wing in Rive, pivoting at the sleeve cuff.
        let width = 160 * sx
        let height = 138 * sy
        return Image("laurier-hawk-spread-wing").resizable()
            .frame(width: width, height: height)
            .scaleEffect(x: mirrored ? -1 : 1, y: mood == .spreadWings ? 0.90 : 0.55, anchor: shoulder)
            .rotationEffect(.radians(mirrored ? -wingAngle : wingAngle), anchor: shoulder)
            .position(x: (mirrored ? 142 : 258) * sx + (0.5 - shoulder.x) * width,
                      y: 209 * sy + (0.5 - shoulder.y) * height)
    }

    /// Match the image mesh and supplied vector logo in the 400 × 440 Rive artboard.
    private var staticArtwork: some View {
        GeometryReader { geometry in
            let sx = geometry.size.width / 400
            let sy = geometry.size.height / 440
            ZStack(alignment: .topLeading) {
                Image("laurier-hawk").resizable().scaledToFit()
                    .frame(width: 348 * sx, height: 348 * sy)
                    .position(x: 200 * sx, y: 218 * sy)
                Image("laurier-hawk-logo").resizable().scaledToFit()
                    .frame(width: 38.295 * sx, height: 35.335 * sy)
                    .position(x: 189.1475 * sx, y: 238.6675 * sy)
            }
        }
    }
}

#Preview("Golden Hawk animation modes") {
    VStack {
        ForEach(LaurierHawkView.Mood.allCases, id: \.self) { mood in
            HStack {
                LaurierHawkView(mood: mood).frame(height: 180)
                Text(mood.rawValue)
            }
        }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color(red: 0.13, green: 0.08, blue: 0.23))
    .foregroundStyle(.white)
}
