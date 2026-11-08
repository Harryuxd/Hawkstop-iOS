import SwiftUI

/// A realistic multi-layered procedural animated burning flame with flickering tongues, glowing core, and rising embers.
public struct RealisticAnimatedFlameView: View {
    var size: CGFloat = 100
    var intensity: Double = 1.0

    public init(size: CGFloat = 100, intensity: Double = 1.0) {
        self.size = size
        self.intensity = intensity
    }

    public var body: some View {
        TimelineView(.animation) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate * 2.8 * intensity
            ZStack {
                // 1. Ambient warm flame glow
                RadialGradient(
                    colors: [
                        Color(hex: 0xFF5722).opacity(0.35 + 0.1 * sin(time * 3.5)),
                        Color(hex: 0xF2A900).opacity(0.15),
                        Color.clear
                    ],
                    center: .center,
                    startRadius: 4,
                    endRadius: size * 0.75
                )
                .frame(width: size * 1.5, height: size * 1.5)
                .blur(radius: 12)

                // 2. Outer flame body (Deep red-orange to fiery amber)
                FlameShape(time: time, harmonic: 1.0, widthScale: 1.0, heightScale: 1.0)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(hex: 0xFF1E00), // Deep red base
                                Color(hex: 0xFF5722), // Fiery orange
                                Color(hex: 0xFFA000)  // Gold tip
                            ],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                    .frame(width: size * 0.9, height: size * 1.15)
                    .blur(radius: 1.5)

                // 3. Middle flame (Vibrant gold and bright orange licking tongues)
                FlameShape(time: time + 1.2, harmonic: 1.4, widthScale: 0.72, heightScale: 0.88)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(hex: 0xFF6D00),
                                Color(hex: 0xFFB300),
                                Color(hex: 0xFFD54F)
                            ],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                    .frame(width: size * 0.72, height: size * 0.95)
                    .offset(y: size * 0.08)

                // 4. Inner white-hot core (Yellow to white heat)
                FlameShape(time: time + 2.5, harmonic: 1.9, widthScale: 0.44, heightScale: 0.58)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(hex: 0xFFEE58),
                                Color(hex: 0xFFFDE7),
                                Color.white
                            ],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                    .frame(width: size * 0.44, height: size * 0.6)
                    .offset(y: size * 0.22)
                    .blur(radius: 0.8)

                // 5. Rising dynamic flame embers / sparks
                EmbersOverlay(time: time, size: size)
            }
            .frame(width: size, height: size * 1.2)
        }
    }
}

// MARK: - Procedural Flame Shape

private struct FlameShape: Shape {
    var time: Double
    var harmonic: Double
    var widthScale: Double
    var heightScale: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height

        // Dynamic harmonic wave offsets
        let tipWiggleX = sin(time * harmonic) * (w * 0.12)
        let tipWiggleY = cos(time * harmonic * 0.8) * (h * 0.05)

        let leftBulge = sin(time * 1.5 + 0.8) * (w * 0.08)
        let rightBulge = cos(time * 1.7 + 1.4) * (w * 0.08)

        let tip = CGPoint(x: w * 0.5 + tipWiggleX, y: h * 0.05 + tipWiggleY)
        let baseLeft = CGPoint(x: w * 0.2, y: h * 0.92)
        let baseBottom = CGPoint(x: w * 0.5, y: h * 0.98)
        let baseRight = CGPoint(x: w * 0.8, y: h * 0.92)

        path.move(to: baseBottom)

        // Bottom to bottom-left curve
        path.addQuadCurve(to: baseLeft, control: CGPoint(x: w * 0.32, y: h * 0.97))

        // Left flame flank curve up to tip
        let leftCtrl1 = CGPoint(x: w * 0.05 + leftBulge, y: h * 0.65)
        let leftCtrl2 = CGPoint(x: w * 0.25 - leftBulge, y: h * 0.32)
        path.addCurve(to: tip, control1: leftCtrl1, control2: leftCtrl2)

        // Tip down along right flank
        let rightCtrl1 = CGPoint(x: w * 0.75 + rightBulge, y: h * 0.32)
        let rightCtrl2 = CGPoint(x: w * 0.95 - rightBulge, y: h * 0.65)
        path.addCurve(to: baseRight, control1: rightCtrl1, control2: rightCtrl2)

        // Bottom-right to bottom curve
        path.addQuadCurve(to: baseBottom, control: CGPoint(x: w * 0.68, y: h * 0.97))

        path.closeSubpath()
        return path
    }
}

// MARK: - Embers Overlay

private struct EmbersOverlay: View {
    let time: Double
    let size: CGFloat

    var body: some View {
        Canvas { context, canvasSize in
            let count = 7
            for i in 0..<count {
                let seed = Double(i) * 1.7
                let cycle = (time * 0.65 + seed).truncatingRemainder(dividingBy: 1.0)
                let y = canvasSize.height * (0.85 - cycle * 0.8)
                let horizontalDrift = sin(time * 2.0 + seed * 3.0) * (size * 0.16)
                let x = canvasSize.width * 0.5 + horizontalDrift

                let sparkSize = max(size * 0.035 * (1.0 - cycle * 0.6), 1.5)
                let alpha = sin(cycle * .pi) * 0.85

                let rect = CGRect(x: x - sparkSize / 2, y: y - sparkSize / 2, width: sparkSize, height: sparkSize)
                context.fill(
                    Circle().path(in: rect),
                    with: .color(Color(hex: 0xFFE082).opacity(alpha))
                )
            }
        }
        .frame(width: size, height: size * 1.2)
        .allowsHitTesting(false)
    }
}
