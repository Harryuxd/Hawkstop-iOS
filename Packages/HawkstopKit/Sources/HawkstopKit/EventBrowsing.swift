import Foundation

public enum EventBrowsing {
    public static func search(_ events: [CampusEvent], query: String, category: EventCategory? = nil) -> [CampusEvent] {
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines).split(whereSeparator: \.isWhitespace).map(String.init)
        return events.filter { event in
            guard category == nil || event.categories.contains(category!) else { return false }
            let haystack = ([event.title, event.description, event.buildingName, event.venue.city] + event.hosts.map(\.organizer.name) + event.displayTags).joined(separator: " ")
            return words.allSatisfy { haystack.localizedStandardContains($0) }
        }.sorted { $0.startDate < $1.startDate }
    }

    /// Clubs are often searched by the acronym they use, such as UXDSA, which neither the name's
    /// initials nor the directory listing spell out. `related` carries the club's own event titles.
    public static func organizerMatches(_ profile: OrganizerProfile, query: String, related: [String] = []) -> Bool {
        let terms = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !terms.isEmpty else { return false }
        let handles = profile.links.compactMap { link -> String? in
            link.id == "email" ? link.url.absoluteString.replacingOccurrences(of: "mailto:", with: "") : link.url.path
        }
        let fields = [profile.organizer.name, profile.organizer.abbreviation, profile.organizer.campus, profile.overview ?? ""]
            + handles + related + profile.members.map(\.name)
        if fields.contains(where: { $0.localizedStandardContains(terms) }) { return true }
        let compact = terms.lowercased().filter(\.isLetter)
        return compact.count >= 2 && acronyms(for: profile.organizer.name).contains(compact)
    }

    private static let minorWords: Set<String> = ["of", "and", "the", "for", "at", "in", "&"]

    /// Initials with and without minor words, letting `Experience` and `Extended` stand for X.
    static func acronyms(for name: String) -> Set<String> {
        let words = name.lowercased()
            .replacingOccurrences(of: "\\(.*?\\)", with: "", options: .regularExpression)
            .split { !$0.isLetter && $0 != "&" }.map(String.init)
        var results: Set<String> = [""]
        for word in words {
            let optional = minorWords.contains(word)
            var letters = [String(word.prefix(1))]
            if word.hasPrefix("ex") { letters.append("x") }
            results = Set(results.flatMap { prefix in letters.map { prefix + $0 } + (optional ? [prefix] : []) })
        }
        return results.filter { $0.count >= 2 }
    }
}

public struct EventCalendarMonth: Sendable {
    public let start: Date
    public let cells: [Date?]
    public init(containing date: Date, calendar: Calendar = .current) {
        var calendar = calendar
        calendar.firstWeekday = 2
        let monthStart = calendar.dateInterval(of: .month, for: date)!.start
        start = monthStart
        let count = calendar.range(of: .day, in: .month, for: date)!.count
        let offset = (calendar.component(.weekday, from: monthStart) - calendar.firstWeekday + 7) % 7
        var days: [Date?] = Array(repeating: nil, count: offset)
        days += (0..<count).map { calendar.date(byAdding: .day, value: $0, to: monthStart) }
        days += Array(repeating: nil, count: (7 - days.count % 7) % 7)
        cells = days
    }
}

public struct EventCalendarWeek: Sendable {
    public let start: Date
    public let dates: [Date]
    public init(containing date: Date, calendar: Calendar = .current) {
        let offset = (calendar.component(.weekday, from: date) + 5) % 7
        let monday = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: date))!
        start = monday
        dates = (0..<7).map { calendar.date(byAdding: .day, value: $0, to: monday)! }
    }
}
