import Foundation

/// Canonical categories and sub-tags resolved for one event by the Groq-backed tagging worker.
public struct ResolvedEventTags: Codable, Sendable, Hashable {
    public let categories: [EventCategory]
    public let tags: [EventTag]
    public init(categories: [EventCategory], tags: [EventTag]) {
        self.categories = categories
        self.tags = tags
    }
}

/// Posts event summaries to the Hawkstop worker, which classifies them into the fixed taxonomy with Groq and
/// caches the result so every device shares the work. Athletics and locally created events are tagged on-device
/// and should not be sent here.
public enum EventTaggingService {
    public static let endpoint = URL(string: "https://hawkstop-notify.harryuxd.workers.dev/v1/tags/resolve")!

    public static func resolve(_ events: [CampusEvent], appKey: String, session: URLSession = .shared) async throws -> [String: ResolvedEventTags] {
        guard !events.isEmpty else { return [:] }
        let payload = events.map { event in
            [
                "id": event.id,
                "title": event.title,
                "description": String(event.description.prefix(2000)),
                "organizer": event.organizer.name,
            ]
        }
        var request = URLRequest(url: endpoint, timeoutInterval: 25)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(appKey, forHTTPHeaderField: "X-Hawkstop-App")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["events": payload])
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw URLError(.badServerResponse) }
        let decoded = try JSONDecoder().decode(ResolveResponse.self, from: data)
        return decoded.tags.reduce(into: [:]) { result, pair in
            let categories = pair.value.categories.compactMap(EventCategory.init(rawValue:))
            let tags = pair.value.tags.compactMap(EventTag.init(rawValue:))
            guard !categories.isEmpty || !tags.isEmpty else { return }
            result[pair.key] = ResolvedEventTags(categories: categories, tags: tags)
        }
    }

    private struct ResolveResponse: Decodable { let tags: [String: RawTags] }
    private struct RawTags: Decodable { let categories: [String]; let tags: [String] }
}
