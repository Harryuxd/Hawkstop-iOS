import Foundation

/// A change to an event the student saved, found by comparing the stored copy with the latest feed. The Students' Union
/// and Laurier calendars are external, so a cancellation shows up either as "Cancelled" in the title or as the event
/// quietly leaving the feed.
public struct SavedEventChange: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case cancelled(postponed: Bool)
        case removed
        case rescheduled(from: Date)
        case moved(from: String)
    }

    /// The latest copy, or the stored one when the event left the feed.
    public let event: CampusEvent
    public let kind: Kind

    /// Identifies this exact change, so a student hears about it once.
    public var key: String {
        switch kind {
        case .cancelled: "\(event.id)|cancelled"
        case .removed: "\(event.id)|removed"
        case .rescheduled: "\(event.id)|time|\(Int(event.startDate.timeIntervalSince1970))"
        case .moved: "\(event.id)|place|\(event.shortPlace)"
        }
    }

    /// Whether the Hawkstop notifier sends this alert itself to push-enabled phones. It reads the Students' Union and
    /// Laurier calendars by stable ID, but Rubric's search has no venues and recurring Laurier occurrences have no fixed ID.
    public var isSentByServer: Bool {
        let id = event.id
        let rubric = id.range(of: #"^rubric-\d+$"#, options: .regularExpression) != nil
        let laurier = id.range(of: #"^wlu-[0-9a-f]+$"#, options: .regularExpression) != nil
        if case .moved = kind, rubric { return false }
        return rubric || laurier
    }

    public var title: String {
        switch kind {
        case .cancelled(let postponed): postponed ? "Event postponed" : "Event cancelled"
        case .removed: "Event no longer listed"
        case .rescheduled: "Time changed"
        case .moved: "Location changed"
        }
    }

    public var body: String {
        let name = "“\(event.title)”"
        switch kind {
        case .cancelled(let postponed):
            return "\(name) on \(Self.day(event.startDate)) is marked \(postponed ? "postponed" : "cancelled"). Open it for details."
        case .removed:
            let calendar = event.calendarBranch == .laurier ? "Laurier’s calendar" : "the Students’ Union calendar"
            return "\(name) (\(Self.day(event.startDate))) was taken off \(calendar). It may be cancelled, so check with \(event.hostSummary)."
        case .rescheduled(let from):
            return "\(name) moved from \(Self.moment(from)) to \(Self.moment(event.startDate))."
        case .moved(let from):
            return "\(name) is now at \(event.shortPlace), not \(from)."
        }
    }

    /// `previous` holds the stored copies of saved events. Only branches that refreshed this time can report a removal,
    /// and only for events inside the dates that refresh covered, so a feed that lists a few weeks at a time can't
    /// make later events look cancelled.
    public static func detect(previous: [String: CampusEvent], live: [CampusEvent], refreshed: Set<CampusBranch>,
                              now: Date = .now) -> [SavedEventChange] {
        let byID = Dictionary(live.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var horizon: [CampusBranch: Date] = [:]
        for event in live where refreshed.contains(event.calendarBranch) {
            horizon[event.calendarBranch] = max(horizon[event.calendarBranch] ?? .distantPast, event.startDate)
        }
        var changes: [SavedEventChange] = []
        for old in previous.values.sorted(by: { $0.startDate < $1.startDate }) where old.startDate > now {
            guard let new = byID[old.id] else {
                if refreshed.contains(old.calendarBranch), old.startDate > now.addingTimeInterval(2 * 3600),
                   let last = horizon[old.calendarBranch], old.startDate <= last, !isCancelled(old) {
                    changes.append(SavedEventChange(event: old, kind: .removed))
                }
                continue
            }
            if let postponed = cancellation(new), cancellation(old) == nil {
                changes.append(SavedEventChange(event: new, kind: .cancelled(postponed: postponed)))
                continue
            }
            if abs(new.startDate.timeIntervalSince(old.startDate)) >= 5 * 60 {
                changes.append(SavedEventChange(event: new, kind: .rescheduled(from: old.startDate)))
            }
            let oldPlace = old.shortPlace, newPlace = new.shortPlace
            if !oldPlace.isEmpty, !newPlace.isEmpty, normalized(oldPlace) != normalized(newPlace) {
                changes.append(SavedEventChange(event: new, kind: .moved(from: oldPlace)))
            }
        }
        return changes
    }

    static func isCancelled(_ event: CampusEvent) -> Bool { cancellation(event) != nil }

    /// Hosts mark a called-off listing in its title; the description often only mentions what happens if it's cancelled.
    static func cancellation(_ event: CampusEvent) -> Bool? {
        let title = event.title.lowercased()
        if title.range(of: #"\bpostponed\b"#, options: .regularExpression) != nil { return true }
        if title.range(of: #"\bcancell?ed\b"#, options: .regularExpression) != nil { return false }
        return nil
    }

    private static func normalized(_ text: String) -> String {
        text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }

    private static let toronto = TimeZone(identifier: "America/Toronto")!

    private static func day(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(timeZone: toronto).weekday(.abbreviated).month(.abbreviated).day())
    }

    private static func moment(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(timeZone: toronto).weekday(.abbreviated).month(.abbreviated).day().hour().minute())
    }
}
