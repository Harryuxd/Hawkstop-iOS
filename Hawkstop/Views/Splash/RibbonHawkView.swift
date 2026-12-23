import SwiftUI
import QuartzCore

/// Core Animation interpolates the precomputed strokes on the render server.
/// The launch no longer rebuilds SwiftUI paths and layout on every display tick.
struct RibbonHawkView: UIViewRepresentable {
    let start: Date?

    func makeUIView(context: Context) -> RibbonHawkLayerView {
        RibbonHawkLayerView()
    }

    func updateUIView(_ view: RibbonHawkLayerView, context: Context) {
        view.update(start: start)
    }
}

final class RibbonHawkLayerView: UIView {
    private let artwork = CALayer()
    private let ribbon = CALayer()
    private let logo = UIImageView(image: UIImage(named: "laurier-hawk-logo"))
    private var lines: [CAShapeLayer] = []
    private var tips: [CAShapeLayer] = []
    private var pendingStart: Date?
    private var playedStart: Date?
    private let artworkSize = CGSize(width: 207, height: 191)

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        artwork.bounds = CGRect(origin: .zero, size: artworkSize)
        layer.addSublayer(artwork)
        ribbon.frame = artwork.bounds
        artwork.addSublayer(ribbon)
        for path in Self.strokes {
            let line = CAShapeLayer()
            line.frame = ribbon.bounds
            line.path = path.cgPath
            line.fillColor = nil
            line.strokeColor = UIColor(red: 254 / 255, green: 188 / 255, blue: 15 / 255, alpha: 1).cgColor
            line.lineCap = .round
            line.strokeEnd = 0
            ribbon.addSublayer(line)
            lines.append(line)

            let tip = CAShapeLayer()
            tip.frame = ribbon.bounds
            tip.path = path.cgPath
            tip.fillColor = nil
            tip.strokeColor = UIColor.white.withAlphaComponent(0.75).cgColor
            tip.strokeEnd = 0
            ribbon.addSublayer(tip)
            tips.append(tip)
        }
        logo.contentMode = .scaleAspectFit
        logo.alpha = 0
        addSubview(logo)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        artwork.position = CGPoint(x: bounds.midX, y: bounds.midY)
        let scale = min(bounds.width / artworkSize.width, bounds.height / artworkSize.height)
        artwork.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
        logo.frame = bounds
        CATransaction.commit()
    }

    func update(start: Date?) {
        pendingStart = start
        playIfReady()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        playIfReady()
    }

    private func playIfReady() {
        guard let window, let start = pendingStart, playedStart != start else { return }
        playedStart = start
        let maximum = Float(window.screen.maximumFramesPerSecond)
        let frameRate = CAFrameRateRange(minimum: min(60, maximum), maximum: maximum, preferred: maximum)
        play(frameRate: frameRate)
    }

    private func play(frameRate: CAFrameRateRange) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let begin = CACurrentMediaTime()
        ribbon.opacity = 0
        logo.layer.opacity = 1
        animate(ribbon, "opacity", begin: begin, frameRate: frameRate) { 1 - Self.smooth($0, 0.68, 0.95) }
        animate(logo.layer, "opacity", begin: begin, frameRate: frameRate) { Self.smooth($0, 0.64, 0.98) }

        for index in lines.indices {
            let delay = [0.0, 0.28, 0.39, 0.46][index]
            let end = delay + (index == 0 ? 0.52 : 0.39)
            let width = [5.0, 8, 9, 6][index]
            let progress: (Double) -> Double = { Self.smooth($0, delay, end) }

            let line = lines[index]
            let tip = tips[index]
            line.strokeEnd = 1
            line.lineWidth = width
            tip.strokeStart = 0.88
            tip.strokeEnd = 1
            tip.lineWidth = width * 0.5
            animate(line, "strokeEnd", begin: begin, frameRate: frameRate, value: progress)
            animate(line, "lineWidth", begin: begin, frameRate: frameRate) { width * (0.25 + 0.75 * progress($0)) }
            animate(tip, "strokeEnd", begin: begin, frameRate: frameRate, value: progress)
            animate(tip, "strokeStart", begin: begin, frameRate: frameRate) { max(0, progress($0) - 0.12) }
            animate(tip, "lineWidth", begin: begin, frameRate: frameRate) { width * 0.5 * (0.25 + 0.75 * progress($0)) }
        }
        CATransaction.commit()
    }

    private func animate(_ layer: CALayer, _ key: String, begin: CFTimeInterval,
                         frameRate: CAFrameRateRange,
                         value: (Double) -> Double) {
        let animation = CAKeyframeAnimation(keyPath: key)
        // Sample the easing curve once at 120 Hz. Core Animation interpolates
        // continuously and presents the result at the display's available rate.
        animation.values = (0...144).map { value(Double($0) / 144) }
        animation.duration = HawkReveal.duration
        animation.beginTime = layer.convertTime(begin, from: nil)
        animation.fillMode = .backwards
        animation.calculationMode = .linear
        animation.preferredFrameRateRange = frameRate
        layer.add(animation, forKey: key)
    }

    private static func smooth(_ time: Double, _ start: Double, _ end: Double) -> Double {
        let t = min(1, max(0, (time - start) / (end - start)))
        return t * t * (3 - 2 * t)
    }

    // Control points in the original 207 × 191 artwork.
    private static let strokes: [Path] = [
        Path { p in
            p.move(to: CGPoint(x: 34, y: 177))
            p.addCurve(to: CGPoint(x: 187, y: 52), control1: CGPoint(x: 78, y: 119), control2: CGPoint(x: 161, y: 33))
        },
        Path { p in
            p.move(to: CGPoint(x: 187, y: 52))
            p.addQuadCurve(to: CGPoint(x: 167, y: 24), control: CGPoint(x: 188, y: 28))
            p.addCurve(to: CGPoint(x: 20, y: 38), control1: CGPoint(x: 150, y: -12), control2: CGPoint(x: 90, y: 44))
        },
        Path { p in
            p.move(to: CGPoint(x: 125, y: 70))
            p.addCurve(to: CGPoint(x: 18, y: 47), control1: CGPoint(x: 114, y: 24), control2: CGPoint(x: 65, y: 70))
        },
        Path { p in
            p.move(to: CGPoint(x: 91, y: 92))
            p.addCurve(to: CGPoint(x: 23, y: 61), control1: CGPoint(x: 145, y: 51), control2: CGPoint(x: 51, y: 70))
        }
    ]
}
