import Foundation
import Observation
import HawkstopKit

@MainActor @Observable
final class PexelsCoverStore {
    private(set) var photos: [PexelsPhoto] = []
    private(set) var isLoading = false
    private(set) var hasMore = false
    private(set) var error: String?
    private var query = ""
    private var page = 0
    private var generation = UUID()
    private let provider: String
    private let failure: String

    /// Pages already fetched this launch, so reopening the picker or switching tabs shows results instantly.
    private static var pages: [String: PexelsPhotoPage] = [:]

    /// `provider` names a `/v1/covers/` route; both return the same page shape.
    init(provider: String = "pexels", noun: String = "photos") {
        self.provider = provider
        failure = "Couldn’t load \(noun). Check your connection and try again."
    }

    /// `debounce` waits out typing; fixed category terms load immediately.
    func search(_ text: String, debounce: Bool = true) async {
        let next = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
        if next == query, page > 0, error == nil { return }
        query = next
        generation = UUID()
        let current = generation
        error = nil
        if let cached = Self.pages[Self.key(provider, query, 1)] {
            photos = cached.photos; page = cached.page; hasMore = cached.hasMore; isLoading = false
            return
        }
        photos = []; page = 0; hasMore = false; isLoading = true
        do {
            if debounce && !query.isEmpty { try await Task.sleep(for: .milliseconds(400)) }
            guard !Task.isCancelled, current == generation else { return }
            try await fetchPage(1, current: current)
        } catch is CancellationError { }
        catch { if current == generation { self.error = failure } }
        if current == generation { isLoading = false }
    }

    func loadMore() async {
        guard !isLoading, hasMore else { return }
        let current = generation
        isLoading = true
        defer { if current == generation { isLoading = false } }
        do { try await fetchPage(page + 1, current: current) }
        catch is CancellationError { }
        catch { if current == generation { self.error = failure } }
    }

    /// Warms the page cache and the first thumbnails before the picker opens.
    static func prefetch(provider: String, query: String, preferred: [Int], count: Int) async {
        guard let result = try? await page(provider: provider, query: query, number: 1) else { return }
        let picked = result.photos.filter { preferred.contains($0.id) }
        let warm = picked.count >= count ? picked : picked + result.photos.filter { !preferred.contains($0.id) }.prefix(count)
        await withTaskGroup(of: Void.self) { group in
            for photo in warm {
                group.addTask { _ = await RemoteImageLoader.shared.image(for: photo.thumbnailURL, maxPixelSize: 600) }
            }
        }
    }

    /// Every result for a small catalog such as Laurier's, gathered across pages.
    static func allResults(provider: String, query: String, maxPages: Int = 10) async -> [PexelsPhoto] {
        var all: [PexelsPhoto] = []
        for number in 1...maxPages {
            guard let result = try? await page(provider: provider, query: query, number: number) else { break }
            all += result.photos
            if !result.hasMore { break }
        }
        return all
    }

    private func fetchPage(_ next: Int, current: UUID) async throws {
        let result = try await Self.page(provider: provider, query: query, number: next)
        guard !Task.isCancelled, current == generation else { throw CancellationError() }
        let existing = Set(photos.map(\.id))
        photos += result.photos.filter { !existing.contains($0.id) }
        page = result.page; hasMore = result.hasMore; error = nil
    }

    private static func key(_ provider: String, _ query: String, _ page: Int) -> String {
        "\(provider)|\(query.lowercased())|\(page)"
    }

    private static func page(provider: String, query: String, number: Int) async throws -> PexelsPhotoPage {
        if let cached = pages[key(provider, query, number)] { return cached }
        var url = URLComponents(string: "https://api.wluhawkstop.ca/v1/covers/" + provider)!
        url.queryItems = [.init(name: "query", value: query), .init(name: "page", value: String(number))]
        var request = URLRequest(url: url.url!, timeoutInterval: 20)
        PushRegistration.authorize(&request)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse, response.statusCode == 200 else {
            let status = (response as? HTTPURLResponse)?.statusCode
            throw PhotoError(message: status == 429 ? "Search has reached its limit. Please try again later." : "Couldn’t load results.")
        }
        let result = try JSONDecoder().decode(PexelsPhotoPage.self, from: data)
        pages[key(provider, query, number)] = result
        return result
    }
}

private struct PhotoError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
