import OSLog
import RiveRuntime
import SwiftUI

/// The bundled Golden Hawk mascot. Each instance owns its playback state.
@MainActor
struct LaurierHawkView: View {
    enum Mood: String, CaseIterable {
        case idle = "Idle"
        case wave = "Wave"
        case celebrate = "Celebrate"
        case spreadWings = "Spread Wings"
    }

    var mood: Mood = .idle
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
                if mood == .spreadWings {
                    staticSpreadArtwork
                } else {
                    staticArtwork
                }
            }
        }
        .aspectRatio(400.0 / 440.0, contentMode: .fit)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        .task(id: reduceMotion || isStatic ? nil : mood) {
            guard !reduceMotion, !isStatic else {
                rive = nil
                return
            }
            do {
                let worker = try await Worker()
                let file = try await RiveRuntime.File(
                    source: .local("laurier_hawk", .main), worker: worker
                )
                let artboardName = mood == .spreadWings ? "LaurierHawkSpread" : "LaurierHawk"
                let artboard = try await file.createArtboard(artboardName)
                let machine = try await artboard.createStateMachine(mood.rawValue)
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

    /// The new pose rests with both wings down when Reduce Motion is enabled.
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
                        Rectangle().frame(height: 248 * sy)
                    }
                    .scaleEffect(x: 0.9, y: 1)
                Image("laurier-hawk-front-body").resizable().scaledToFit()
                    .frame(width: 348 * sx, height: 348 * sy)
                    .position(x: 200 * sx, y: 218 * sy)
                    .mask(alignment: .top) {
                        Rectangle().frame(height: 194 * sy)
                    }
                    .scaleEffect(0.74, anchor: UnitPoint(x: 0.5, y: 200.0 / 440.0))
                Image("laurier-hawk-logo").resizable().scaledToFit()
                    .frame(width: 38.295 * sx, height: 35.335 * sy)
                    .position(x: 200 * sx, y: 253.6675 * sy)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .scaleEffect(0.92, anchor: UnitPoint(x: 0.5, y: 386.0 / 440.0))
        }
    }

    private func restingWing(mirrored: Bool, sx: CGFloat, sy: CGFloat) -> some View {
        let shoulder = UnitPoint(x: 0.075, y: 0.53)
        return Image("laurier-hawk-spread-wing").resizable().scaledToFit()
            .frame(width: 120 * sx, height: 120 * sy)
            .scaleEffect(x: mirrored ? -1 : 1, y: 0.55, anchor: shoulder)
            .rotationEffect(.radians(mirrored ? -.pi / 2 : .pi / 2), anchor: shoulder)
            .position(x: ((mirrored ? 142 : 258) + 51) * sx, y: 225.4 * sy)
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
