import Foundation

public enum EventBrowsing {
    /// Plain-language search: dates, campus, and synonyms are read by `EventSearchQuery`, and every remaining
    /// concept must match.
    public static func search(_ events: [CampusEvent], query: String, category: EventCategory? = nil, now: Date = .now) -> [CampusEvent] {
        search(events, query: EventSearchQuery.parse(query, now: now), category: category)
    }

    public static func search(_ events: [CampusEvent], query: EventSearchQuery, category: EventCategory? = nil) -> [CampusEvent] {
        events.filter { event in
            (category == nil || event.categories.contains(category!)) && query.matches(event)
        }.sorted { $0.startDate < $1.startDate }
    }

    /// The fallback when a search finds nothing: the words the parser could not read are replaced by the worker's
    /// interpretation, and events are ranked by how much of it they share. Dates, campus, and recognized concepts
    /// still apply.
    public static func related(_ events: [CampusEvent], query: EventSearchQuery, interpretation: SearchInterpretation,
                               category: EventCategory? = nil, limit: Int = 40) -> [CampusEvent] {
        guard !interpretation.isEmpty else { return [] }
        let required = query.concepts.filter(\.isRecognized)
        let tags = Set(interpretation.tags)
        var scored: [(event: CampusEvent, score: Int)] = []
        for event in events where (category == nil || event.categories.contains(category!)) && query.passesFilters(event) {
            let text = EventSearchQuery.searchText(for: event)
            guard required.allSatisfy({ $0.matches(event, text: text) }) else { continue }
            let title = event.title.lowercased()
            var score = 0
            for keyword in interpretation.keywords {
                if EventSearchQuery.contains(title, keyword) { score += 3 } else if EventSearchQuery.contains(text, keyword) { score += 2 }
            }
            score += event.displayTags.filter { EventTag(rawValue: $0).map(tags.contains) == true }.count
            if score > 0 { scored.append((event, score)) }
        }
        return scored.sorted { $0.score != $1.score ? $0.score > $1.score : $0.event.startDate < $1.event.startDate }
            .prefix(limit).map(\.event)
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
