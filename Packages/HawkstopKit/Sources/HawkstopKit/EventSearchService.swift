import Foundation

/// The worker's reading of search words the app could not interpret on its own.
public struct SearchInterpretation: Sendable, Hashable, Codable {
    public let tags: [EventTag]
    public let keywords: [String]
    public init(tags: [EventTag], keywords: [String]) {
        self.tags = tags
        self.keywords = keywords
    }
    public var isEmpty: Bool { tags.isEmpty && keywords.isEmpty }
}

/// Asks the Hawkstop worker to interpret a search phrase with Groq. Results are cached on the worker, so a
/// phrase any student has searched before returns without a model call.
public enum EventSearchService {
    public static let endpoint = URL(string: "https://hawkstop-notify.harryuxd.workers.dev/v1/search/interpret")!

    public static func interpret(_ phrase: String, appKey: String, session: URLSession = .shared) async throws -> SearchInterpretation {
        var request = URLRequest(url: endpoint, timeoutInterval: 8)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(appKey, forHTTPHeaderField: "X-Hawkstop-App")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["query": phrase])
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try decode(data)
    }

    static func decode(_ data: Data) throws -> SearchInterpretation {
        let raw = try JSONDecoder().decode(Raw.self, from: data)
        let keywords = raw.keywords.map { $0.lowercased().trimmingCharacters(in: .whitespaces) }.filter { $0.count >= 3 }
        return SearchInterpretation(tags: raw.tags.compactMap(EventTag.init(rawValue:)), keywords: Array(keywords.prefix(6)))
    }

    private struct Raw: Decodable { let tags: [String]; let keywords: [String] }
}
