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

    func search(_ text: String) async {
        query = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
        generation = UUID()
        let current = generation
        photos = []; page = 0; hasMore = false; error = nil; isLoading = true
        do {
            try await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, current == generation else { return }
            try await fetchPage(1, current: current)
        } catch is CancellationError { }
        catch { if current == generation { self.error = error.localizedDescription } }
        if current == generation { isLoading = false }
    }

    func loadMore() async {
        guard !isLoading, hasMore else { return }
        let current = generation
        isLoading = true
        defer { if current == generation { isLoading = false } }
        do { try await fetchPage(page + 1, current: current) }
        catch is CancellationError { }
        catch { if current == generation { self.error = error.localizedDescription } }
    }

    private func fetchPage(_ next: Int, current: UUID) async throws {
        var url = URLComponents(string: "https://hawkstop-notify.harryuxd.workers.dev/v1/covers/pexels")!
        url.queryItems = [.init(name: "query", value: query), .init(name: "page", value: String(next))]
        var request = URLRequest(url: url.url!, timeoutInterval: 20)
        PushRegistration.authorize(&request)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard !Task.isCancelled, current == generation else { throw CancellationError() }
        guard let response = response as? HTTPURLResponse, response.statusCode == 200 else {
            let status = (response as? HTTPURLResponse)?.statusCode
            throw PhotoError(message: status == 429 ? "Photo search has reached its limit. Please try again later." : "Couldn’t load photos. Check your connection and try again.")
        }
        let result = try JSONDecoder().decode(PexelsPhotoPage.self, from: data)
        let existing = Set(photos.map(\.id))
        photos += result.photos.filter { !existing.contains($0.id) }
        page = result.page; hasMore = result.hasMore; error = nil
    }
}

private struct PhotoError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
