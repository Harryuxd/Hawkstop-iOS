import Foundation

/// How many students saved each event, kept by the Hawkstop notifier under a random per-install ID.
/// Saves stay local first; counts are best-effort and a failed request never blocks saving.
@MainActor @Observable
final class EventSaveCounts {
    /// An event shows the trending badge once this many students have saved it.
    static let trendingThreshold = 3

    private static let base = URL(string: "https://api.wluhawkstop.ca/v1/saves")!
    private static let deviceKey = "saveCountDeviceID"
    private static let backfillKey = "saveCountBackfilledV2"
    private static let batchSize = 200
    private static let refreshInterval: TimeInterval = 900

    private(set) var counts: [String: Int] = [:]
    private var loadedIDs: Set<String> = []
    private var loadedAt: Date?
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func count(for eventID: String) -> Int { counts[eventID] ?? 0 }
    func isTrending(_ eventID: String) -> Bool { count(for: eventID) >= Self.trendingThreshold }

    private var deviceID: String { Self.deviceID(defaults) }

    /// The random ID this install records saves under; push registration sends it so saved-event changes reach this phone.
    static func deviceID(_ defaults: UserDefaults = .standard) -> String {
        if let stored = defaults.string(forKey: deviceKey) { return stored }
        let made = UUID().uuidString.lowercased()
        defaults.set(made, forKey: deviceKey)
        return made
    }

    /// Counts refresh at most every 15 minutes so day changes and tab switches stay off the network;
    /// events that haven't been fetched yet still load right away.
    func load(ids: [String], force: Bool = false) async {
        let stale = force || loadedAt.map { Date.now.timeIntervalSince($0) > Self.refreshInterval } != false
        let unique = Array(stale ? Set(ids) : Set(ids).subtracting(loadedIDs))
        guard !unique.isEmpty else { return }
        var complete = true
        for start in stride(from: 0, to: unique.count, by: Self.batchSize) {
            let batch = Array(unique[start..<min(start + Self.batchSize, unique.count)])
            guard let response: CountsResponse = await post(Self.base.appending(path: "counts"), ["ids": batch]) else {
                complete = false
                continue
            }
            for id in batch { counts[id] = response.counts[id] ?? 0 }
            loadedIDs.formUnion(batch)
        }
        if stale && complete { loadedAt = .now }
    }

    /// Saves made before counts existed are sent once so they still count.
    func backfill(saved ids: Set<String>) async {
        guard !defaults.bool(forKey: Self.backfillKey) else { return }
        for id in ids {
            let sent: RecordResponse? = await post(Self.base, ["eventID": id, "deviceID": deviceID, "saved": true])
            // Retried on a later refresh; the notifier ignores saves it already has.
            guard sent != nil else { return }
        }
        defaults.set(true, forKey: Self.backfillKey)
    }

    /// Updates the count immediately, then settles on the notifier's total.
    func record(_ eventID: String, saved: Bool) {
        counts[eventID] = max(0, count(for: eventID) + (saved ? 1 : -1))
        let body: [String: Any] = ["eventID": eventID, "deviceID": deviceID, "saved": saved]
        Task {
            if let response: RecordResponse = await post(Self.base, body) { counts[eventID] = response.count }
        }
    }

    private func post<Response: Decodable>(_ url: URL, _ body: [String: Any]) async -> Response? {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        PushRegistration.authorize(&request)
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(Response.self, from: data)
    }

    private struct CountsResponse: Decodable { let counts: [String: Int] }
    private struct RecordResponse: Decodable { let count: Int }
}
