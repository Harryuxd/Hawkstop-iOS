import Foundation
import Observation
import HawkstopKit

/// Links upcoming events to the bucket-list items attending them would check off, using the Groq-backed worker.
/// Matches are kept on disk per event signature, so only new or reworded events are sent again.
@MainActor @Observable
final class BucketEventMatcher {
    static let shared = BucketEventMatcher()

    private(set) var matches: [String: [Int]] = [:]
    @ObservationIgnored private var signatures: [String: String] = [:]
    @ObservationIgnored private var isMatching = false
    @ObservationIgnored private let itemsByID = Dictionary(uniqueKeysWithValues: BucketListCatalog.allItems.map { ($0.id, $0) })

    /// Food & Drink items are visits to specific restaurants, cafés, and markets, which no campus event accomplishes;
    /// leaving them out stops "Wilf's dip served at trivia" style matches.
    private static let candidates = BucketListCatalog.allItems
        .filter { $0.category != .food }
        .map { BucketMatchCandidate(id: $0.id, title: matchTitle(for: $0)) }
    private static let listSignature = BucketMatchingService.listSignature(candidates)
    // Bump when the worker's prompt or model changes so devices drop matches made by the old one.
    private static let cacheVersion = 4
    private static let passLimit = 4

    private init() { load() }

    /// Grouped items list their options so a lacrosse game matches "Cheer on another Golden Hawks team".
    /// The worker keeps the first 120 characters.
    private static func matchTitle(for item: BucketItem) -> String {
        guard item.isGrouped else { return item.title }
        let names = Array(NSOrderedSet(array: item.options.map { $0.title.lowercased() })) as? [String] ?? []
        return "\(item.title): \(names.joined(separator: ", "))"
    }

    /// The incomplete items on the user's campus list that this event counts toward.
    func items(for event: CampusEvent, in store: BucketListStore) -> [BucketItem] {
        guard Self.isMatchable(event), let ids = matches[event.id] else { return [] }
        let listed = Set(store.campusItems.map(\.id))
        let campus = Self.campus(of: event)
        return ids.compactMap { itemsByID[$0] }
            .filter { listed.contains($0.id) && !store.isCompleted($0) && Self.fits($0, campus: campus) }
    }

    /// Upcoming events that count toward this item, soonest first.
    func events(for item: BucketItem, in events: [CampusEvent]) -> [CampusEvent] {
        events.filter { Self.isMatchable($0) && $0.isUpcoming() && matches[$0.id]?.contains(item.id) == true && Self.fits(item, campus: Self.campus(of: $0)) }
            .sorted { $0.startDate < $1.startDate }
    }

    /// Sends unmatched upcoming events in the background. The worker matches a bounded number per call and the
    /// free Groq tier allows about two batches a minute, so a large backlog is worked through over a few passes.
    func refresh(events: @escaping @MainActor () -> [CampusEvent]) {
        guard !isMatching else { return }
        isMatching = true
        Task {
            defer { isMatching = false }
            for pass in 0..<Self.passLimit {
                let pending = events()
                    .filter { Self.isMatchable($0) && $0.isUpcoming() && $0.description != RubricEventsFeed.placeholderDescription }
                    .filter { signatures[$0.id] != BucketMatchingService.signature(for: $0) }
                    .sorted { $0.startDate < $1.startDate }
                    .prefix(150)
                guard !pending.isEmpty else { return }
                if pass > 0 { try? await Task.sleep(for: .seconds(61)) }
                guard let resolved = try? await BucketMatchingService.match(Array(pending), against: Self.candidates,
                                                                          appKey: PushRegistration.appKey),
                      !resolved.isEmpty else { return }
                for event in pending {
                    guard let ids = resolved[event.id] else { continue }
                    matches[event.id] = ids
                    signatures[event.id] = BucketMatchingService.signature(for: event)
                }
                save()
                if resolved.count >= pending.count { return }
            }
        }
    }

    /// Student-created events are private to the device, and away games are in another city, out of reach for most students.
    private static func isMatchable(_ event: CampusEvent) -> Bool {
        event.authoredDetails == nil && event.athletics?.side != .away
    }

    private static func campus(of event: CampusEvent) -> BucketCampus? {
        let text = event.venue.city + " " + event.organizer.campus
        if text.localizedCaseInsensitiveContains("Brantford") { return .brantford }
        if text.localizedCaseInsensitiveContains("Waterloo") { return .waterloo }
        return nil
    }

    /// A campus-specific item only counts at that campus; events with no known campus are not ruled out.
    private static func fits(_ item: BucketItem, campus: BucketCampus?) -> Bool {
        item.campus == .all || campus == nil || item.campus == campus
    }

    // MARK: Persistence

    private struct Snapshot: Codable {
        var version: Int
        var list: String
        var matches: [String: [Int]]
        var signatures: [String: String]
    }

    private static var url: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Hawkstop/bucket-matches.json")
    }

    private func load() {
        guard let data = try? Data(contentsOf: Self.url), let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data),
              snapshot.version == Self.cacheVersion, snapshot.list == Self.listSignature else { return }
        matches = snapshot.matches
        signatures = snapshot.signatures
    }

    private func save() {
        let snapshot = Snapshot(version: Self.cacheVersion, list: Self.listSignature, matches: matches, signatures: signatures)
        let url = Self.url
        Task.detached {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
        }
    }
}
