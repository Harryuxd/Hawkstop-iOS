import SwiftUI

/// A one-shot confetti shower for a Hawkle win. Pieces drop in from the top edge, sway and tumble as they fall,
/// then fade; drawing stops once the last one is gone. Purely decorative, so it never takes touches.
struct HawkleConfetti: View {
    private struct Piece {
        let x: Double          // start position, as a fraction of the width
        let vx: Double         // points per second
        let vy: Double         // starting fall speed, points per second
        let sway: Double       // side-to-side drift, points
        let spin: Double       // radians per second
        let flutter: Double    // how fast it turns edge-on, radians per second
        let size: CGSize
        let color: Color
        let delay: Double
        let isCircle: Bool
    }

    private static let colors: [Color] = [
        HawklePalette.correct, HawklePalette.present, HawkstopColors.laurierPurpleLight,
        HawkstopColors.laurierGold, HawkstopColors.violet, HawkstopColors.skyBlue,
    ]
    private static let gravity = 170.0
    private static let lifetime = 4.2

    /// Set as initial state rather than in `onAppear`: the Canvas renderer captures what it sees when it's made,
    /// so pieces created later were never drawn. State keeps the same pieces across redraws of the sheet.
    @State private var pieces = Self.makePieces()
    @State private var start = Date.now
    @State private var finished = false

    var body: some View {
        TimelineView(.animation(paused: finished)) { context in
            Canvas { canvas, size in
                let elapsed = context.date.timeIntervalSince(start)
                for piece in pieces {
                    let t = elapsed - piece.delay
                    guard t > 0, t < Self.lifetime else { continue }
                    let x = size.width * piece.x + piece.vx * t + piece.sway * sin(piece.flutter * 0.6 * t)
                    let y = -16 + piece.vy * t + 0.5 * Self.gravity * t * t
                    guard y < size.height + 20 else { continue }
                    let fade = min(1, max(0, (Self.lifetime - t) / 0.8))
                    var layer = canvas
                    layer.opacity = fade
                    layer.translateBy(x: x, y: y)
                    layer.rotate(by: .radians(piece.spin * t))
                    // Squash one axis to fake the piece turning over in the air.
                    layer.scaleBy(x: max(0.15, abs(cos(piece.flutter * t))), y: 1)
                    let rect = CGRect(x: -piece.size.width / 2, y: -piece.size.height / 2,
                                      width: piece.size.width, height: piece.size.height)
                    let path = piece.isCircle ? Path(ellipseIn: rect) : Path(roundedRect: rect, cornerRadius: 1.5)
                    layer.fill(path, with: .color(piece.color))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            try? await Task.sleep(for: .seconds(Self.lifetime + 0.5))
            finished = true
        }
    }

    private static func makePieces() -> [Piece] {
        (0..<140).map { _ in
                let width = Double.random(in: 6...10)
                let isCircle = Double.random(in: 0...1) < 0.2
                return Piece(
                    x: .random(in: 0.05...0.95),
                    vx: .random(in: -25...25),
                    vy: .random(in: 40...170),
                    sway: .random(in: 8...22),
                    spin: .random(in: -6...6),
                    flutter: .random(in: 3...9),
                    size: isCircle ? CGSize(width: width, height: width) : CGSize(width: width, height: width * 1.6),
                    color: Self.colors.randomElement()!,
                    delay: .random(in: 0...0.9),
                    isCircle: isCircle
                )
        }
    }
}
