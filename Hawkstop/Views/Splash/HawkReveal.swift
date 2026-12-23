import SwiftUI

enum HawkReveal: String, CaseIterable {
    case ribbon = "Ribbon"
    case echo = "Echo"
    case sweep = "Sweep"
    case particles = "Particles"

    static let duration = 1.2
}

struct HawkMark: View {
    let reveal: HawkReveal
    let progress: Double

    var body: some View {
        ZStack {
            if progress < 1 {
                switch reveal {
                case .ribbon: EmptyView() // Ribbon is rendered by RibbonHawkView.
                case .echo: echo
                case .sweep: sweep
                case .particles: particles
                }
            }
            logo.opacity(smooth(progress, reveal == .sweep ? 0.88 : 0.64, 0.98))
        }
        .frame(width: 188, height: 188 * 191 / 207)
    }

    private var logo: some View {
        Image("laurier-hawk-logo").resizable().scaledToFit().frame(width: 188)
    }

    private func smooth(_ time: Double, _ start: Double, _ end: Double) -> Double {
        let t = min(1, max(0, (time - start) / (end - start)))
        return t * t * (3 - 2 * t)
    }

    private var echo: some View {
        ZStack {
            ForEach(0..<4) { i in
                let delay = Double(3 - i) * 0.055
                let t = smooth(progress, delay, 0.76 + delay)
                outline
                    .rotationEffect(.degrees(-205 * pow(1 - t, 1.6)))
                    .scaleEffect(0.35 + 0.65 * t + 0.12 * sin(.pi * t))
                    .opacity((0.22 + Double(i) * 0.26) * smooth(t, 0, 0.18))
            }
        }
        .opacity(1 - smooth(progress, 0.75, 0.99))
    }

    // Punch out the interior so even the moving contours use the asset's exact shape.
    private var outline: some View {
        ZStack {
            logo.offset(x: -1)
            logo.offset(x: 1)
            logo.offset(y: -1)
            logo.offset(y: 1)
            logo.blendMode(.destinationOut)
        }.compositingGroup()
    }

    private var sweep: some View {
        ZStack {
            ForEach(0..<7) { i in
                let start = Double(i) * 0.061
                let t = smooth(progress, start, start + 0.55)
                logo.mask {
                    Path { path in
                        let x = Double(i) * 48
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x + 49, y: 0))
                        path.addLine(to: CGPoint(x: x - 89, y: 174))
                        path.addLine(to: CGPoint(x: x - 138, y: 174))
                        path.closeSubpath()
                    }
                }
                .offset(x: (1 - t) * -92, y: (1 - t) * 116)
                .opacity(smooth(t, 0, 0.3))
            }
        }
    }

    private static let gold = Color(red: 254 / 255, green: 188 / 255, blue: 15 / 255)

    private var particles: some View {
        Canvas { context, size in
            var dust = Path()
            var sparks = Path()
            for mote in Self.motes {
                let t = smooth(progress, mote.delay, 0.68 + mote.delay)
                let distance = pow(1 - t, 2)
                let angle = mote.angle + distance * 0.85
                let x = mote.target.x + cos(angle) * mote.travel * distance
                let y = mote.target.y + sin(angle) * mote.travel * distance
                let radius = mote.radius * smooth(t, 0, 0.14)
                let dot = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                if mote.radius < 0.95 { sparks.addEllipse(in: dot) }
                else { dust.addEllipse(in: dot) }
            }
            context.fill(dust, with: .color(Self.gold))
            context.fill(sparks, with: .color(Color(red: 1, green: 0.91, blue: 0.65)))
        }
        .frame(width: 500, height: 500)
        .frame(width: 188, height: 173)
        .opacity(1 - smooth(progress, 0.76, 0.99))
    }

    private struct Mote {
        let target: CGPoint
        let angle = Double.random(in: 0...2 * .pi)
        let travel = Double.random(in: 55...165)
        let radius = Double.random(in: 0.65...1.65)
        let delay = Double.random(in: 0...0.23)
    }

    // Sample once, keeping the eye and feather gaps clear. Canvas has room for the approach.
    private static let motes: [Mote] = {
        let w = 188, h = 173
        guard let image = UIImage(named: "laurier-hawk-logo"),
              let mask = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                                   bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let pixels = mask.data?.assumingMemoryBound(to: UInt8.self) else { return [] }
        mask.translateBy(x: 0, y: CGFloat(h))
        mask.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(mask)
        image.draw(in: CGRect(x: 0, y: 0, width: w, height: h))
        UIGraphicsPopContext()
        return (0..<w * h).filter { pixels[$0 * 4 + 3] > 128 }.shuffled().prefix(950).map {
            Mote(target: CGPoint(x: 156 + $0 % w, y: 164 + $0 / w))
        }
    }()
}
