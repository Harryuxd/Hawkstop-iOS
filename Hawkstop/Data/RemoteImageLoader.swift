import ImageIO
import SwiftUI
import UIKit

/// Shared poster/logo pipeline: disk-backed URL cache, downsampled off the main thread, and an in-memory
/// cache so scrolling back to a row never re-decodes. `AsyncImage` keeps neither.
actor RemoteImageLoader {
    static let shared = RemoteImageLoader()

    nonisolated(unsafe) private let memory: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 96 << 20
        return cache
    }()
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = URLCache(memoryCapacity: 8 << 20, diskCapacity: 300 << 20, diskPath: "hawkstop-images")
        configuration.requestCachePolicy = .returnCacheDataElseLoad
        configuration.timeoutIntervalForRequest = 20
        return URLSession(configuration: configuration)
    }()
    private var inFlight: [NSString: Task<UIImage?, Never>] = [:]

    private nonisolated static func key(_ url: URL, _ maxPixelSize: Int) -> NSString { "\(maxPixelSize)|\(url.absoluteString)" as NSString }

    nonisolated func cachedImage(for url: URL, maxPixelSize: Int) -> UIImage? {
        memory.object(forKey: Self.key(url, maxPixelSize))
    }

    func image(for url: URL, maxPixelSize: Int) async -> UIImage? {
        let key = Self.key(url, maxPixelSize)
        if let image = memory.object(forKey: key) { return image }
        if let task = inFlight[key] { return await task.value }
        let session = session
        let task = Task<UIImage?, Never>.detached(priority: .userInitiated) {
            if url.isFileURL {
                guard let data = try? Data(contentsOf: url) else { return nil }
                return Self.downsample(data, maxPixelSize: maxPixelSize)
            }
            guard let (data, response) = try? await session.data(from: url),
                  (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true else { return nil }
            return Self.downsample(data, maxPixelSize: maxPixelSize)
        }
        inFlight[key] = task
        let image = await task.value
        inFlight[key] = nil
        if let image, let cgImage = image.cgImage {
            memory.setObject(image, forKey: key, cost: cgImage.bytesPerRow * cgImage.height)
        }
        return image
    }

    private nonisolated static func downsample(_ data: Data, maxPixelSize: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

/// Cached remote image with a shimmering placeholder while loading and a caller-supplied fallback on failure.
struct RemoteImage<Fallback: View>: View {
    let url: URL?
    var maxPixelSize = 600
    var contentMode: ContentMode = .fill
    @ViewBuilder var fallback: () -> Fallback
    @State private var image: UIImage?
    @State private var failed = false

    init(url: URL?, maxPixelSize: Int = 600, contentMode: ContentMode = .fill, @ViewBuilder fallback: @escaping () -> Fallback) {
        self.url = url
        self.maxPixelSize = maxPixelSize
        self.contentMode = contentMode
        self.fallback = fallback
        _image = State(initialValue: url.flatMap { RemoteImageLoader.shared.cachedImage(for: $0, maxPixelSize: maxPixelSize) })
    }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().aspectRatio(contentMode: contentMode)
            } else if failed || url == nil {
                fallback()
            } else {
                SkeletonBlock(cornerRadius: 0)
            }
        }
        .task(id: url) {
            guard let url else { image = nil; return }
            var loaded = RemoteImageLoader.shared.cachedImage(for: url, maxPixelSize: maxPixelSize)
            if loaded == nil {
                image = nil; failed = false
                loaded = await RemoteImageLoader.shared.image(for: url, maxPixelSize: maxPixelSize)
            }
            image = loaded
            failed = loaded == nil
        }
    }
}
