import Foundation

/// A bucket-list item as the matching worker sees it.
public struct BucketMatchCandidate: Sendable, Hashable {
    public let id: Int
    public let title: String
    public init(id: Int, title: String) {
        self.id = id
        self.title = title
    }
}

/// Posts bucket-list items and upcoming events to the Hawkstop worker, which uses Groq to find the items that
/// attending each event would accomplish, and caches the result so every device shares the work.
public enum BucketMatchingService {
    public static let endpoint = URL(string: "https://hawkstop-notify.harryuxd.workers.dev/v1/bucket/match")!

    /// The text the worker matches on. It leads with the location, since items like "Try a Wilf's trivia night" only
    /// count at that place. Athletics listings carry little prose, so their summary is built from the fixture.
    public static func summary(for event: CampusEvent) -> (title: String, description: String, organizer: String) {
        let place = [event.buildingName, event.venue.city].filter { !$0.isEmpty }.joined(separator: ", ")
        let location = place.isEmpty ? "" : "Location: \(place). "
        guard let game = event.athletics else {
            return (event.title, location + event.description.prefix(2000), event.organizer.name)
        }
        let kind = game.isMeet ? "meet" : game.side == .home ? "home game" : game.side == .away ? "away game" : "game"
        var description = location + "Laurier Golden Hawks \(game.sport.lowercased()) \(kind) vs \(game.opponent)."
        if let stage = game.stage, !stage.isEmpty { description += " \(stage)." }
        if !event.description.isEmpty { description += " " + event.description.prefix(400) }
        return (event.title, description, "Laurier Golden Hawks Athletics")
    }

    /// Changes whenever the matched text does, so a reworded event is matched again.
    public static func signature(for event: CampusEvent) -> String {
        let summary = summary(for: event)
        return fnv1a(summary.title + "|" + summary.description.prefix(600))
    }

    /// Changes whenever an item is added, removed, or retitled; order does not matter.
    public static func listSignature(_ candidates: [BucketMatchCandidate]) -> String {
        fnv1a(candidates.map { "\($0.id):\($0.title)" }.sorted().joined(separator: "\n"))
    }

    /// Returns `[eventID: [bucket item ids]]` for every event the worker has matched so far, including events that
    /// matched nothing. Events missing from the result are still pending and should be sent again later.
    public static func match(_ events: [CampusEvent], against candidates: [BucketMatchCandidate], appKey: String,
                             session: URLSession = .shared) async throws -> [String: [Int]] {
        guard !events.isEmpty, !candidates.isEmpty else { return [:] }
        let items = candidates.map { ["id": $0.id, "title": $0.title] as [String: Any] }
        let payload = events.map { event in
            let summary = summary(for: event)
            return ["id": event.id, "title": summary.title, "description": summary.description, "organizer": summary.organizer]
        }
        var request = URLRequest(url: endpoint, timeoutInterval: 50)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(appKey, forHTTPHeaderField: "X-Hawkstop-App")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["items": items, "events": payload])
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try decode(data, allowed: Set(candidates.map(\.id)))
    }

    static func decode(_ data: Data, allowed: Set<Int>) throws -> [String: [Int]] {
        try JSONDecoder().decode(MatchResponse.self, from: data).matches.mapValues { ids in ids.filter(allowed.contains) }
    }

    private struct MatchResponse: Decodable { let matches: [String: [Int]] }

    private static func fnv1a(_ input: String) -> String {
        var hash: UInt64 = 1_469_598_103_934_665_603
        for byte in input.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1_099_511_628_211
        }
        return String(hash, radix: 16)
    }
}
