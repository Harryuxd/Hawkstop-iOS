import ImageIO
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import HawkstopKit

extension URL {
    var isAnimatedPoster: Bool { pathExtension.lowercased() == "gif" }
}

extension CampusEvent {
    /// Created events keep the cover they were authored with, so a shader cover stays live outside the composer.
    var liveShaderEffect: MetalShaderEffect? {
        authoredDetails.flatMap { MetalShaderEffect.from(coverID: $0.templateID) }
    }
}

/// Plays a GIF with ImageIO's incremental animator, which decodes one frame at a time instead of holding every
/// frame in memory. Reduce Motion shows the first frame.
struct AnimatedPosterImage: UIViewRepresentable {
    let url: URL
    var contentMode: ContentMode = .fill
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeUIView(context: Context) -> AnimatedPosterUIView { AnimatedPosterUIView() }

    func updateUIView(_ view: AnimatedPosterUIView, context: Context) {
        view.contentMode = contentMode == .fill ? .scaleAspectFill : .scaleAspectFit
        view.play(url, animated: !reduceMotion)
    }

    static func dismantleUIView(_ view: AnimatedPosterUIView, coordinator: ()) { view.stop() }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: AnimatedPosterUIView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 100, height: proposal.height ?? 100)
    }
}

final class AnimatedPosterUIView: UIImageView {
    private var url: URL?
    private var animated = true
    private var generation = 0

    init() {
        super.init(frame: .zero)
        clipsToBounds = true
        contentMode = .scaleAspectFill
        for axis in [NSLayoutConstraint.Axis.horizontal, .vertical] {
            setContentHuggingPriority(.defaultLow, for: axis)
            setContentCompressionResistancePriority(.defaultLow, for: axis)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func play(_ url: URL, animated: Bool) {
        guard url != self.url || animated != self.animated else { return }
        self.url = url
        self.animated = animated
        generation += 1
        let current = generation
        Task { [weak self] in
            guard let data = await Self.data(for: url), let self, self.generation == current else { return }
            guard animated else {
                if let source = CGImageSourceCreateWithData(data as CFData, nil), let frame = CGImageSourceCreateImageAtIndex(source, 0, nil) {
                    self.image = UIImage(cgImage: frame)
                }
                return
            }
            CGAnimateImageDataWithBlock(data as CFData, nil) { [weak self] _, frame, stop in
                MainActor.assumeIsolated {
                    guard let self, self.generation == current else { stop.pointee = true; return }
                    self.image = UIImage(cgImage: frame)
                }
            }
        }
    }

    func stop() {
        generation += 1
        url = nil
    }

    private static func data(for url: URL) async -> Data? {
        if url.isFileURL {
            return await Task.detached(priority: .userInitiated) { try? Data(contentsOf: url) }.value
        }
        return try? await URLSession.shared.data(from: url).0
    }
}

enum AnimatedPosterEncoder {
    static func isGIF(_ data: Data) -> Bool { data.starts(with: Array("GIF8".utf8)) }

    /// Re-encodes a picked GIF at poster size so rows decode small frames. Keeps each frame's timing.
    static func posterGIF(from data: Data, maxPixelSize: Int = 800, maxFrames: Int = 180) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let count = min(CGImageSourceGetCount(source), maxFrames)
        guard count > 1 else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.gif.identifier as CFString, count, nil) else { return nil }
        CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        let thumbnail: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        for index in 0..<count {
            guard let frame = CGImageSourceCreateThumbnailAtIndex(source, index, thumbnail as CFDictionary) else { continue }
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
            CGImageDestinationAddImage(destination, frame, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: max(delay, 0.02)]] as CFDictionary)
        }
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }
}
