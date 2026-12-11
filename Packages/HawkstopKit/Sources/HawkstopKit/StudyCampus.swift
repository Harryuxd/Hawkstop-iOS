import Foundation

/// Where a student takes classes, from the campuses on `wlu.ca/programs`. Filters the program picker and organizer
/// suggestions; Home's feed only has Waterloo, Brantford and Milton, so the others map onto the closest feed.
public enum StudyCampus: String, CaseIterable, Identifiable, Sendable, Hashable {
    case waterloo, brantford, milton, kitchener, toronto, online, multiple
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .waterloo: "Waterloo"
        case .brantford: "Brantford"
        case .milton: "Milton"
        case .kitchener: "Kitchener"
        case .toronto: "Toronto"
        case .online: "Online"
        case .multiple: "More than one"
        }
    }

    public var detail: String {
        switch self {
        case .waterloo: "The main campus in uptown Waterloo"
        case .brantford: "Downtown Brantford, right on the Grand"
        case .milton: "Laurier’s newest campus"
        case .kitchener: "Faculty of Social Work, downtown Kitchener"
        case .toronto: "Programs taught in downtown Toronto"
        case .online: "Taking your classes remotely"
        case .multiple: "See programs and events from every campus"
        }
    }

    public var faIcon: FontAwesomeIcon {
        switch self {
        case .waterloo: .buildingColumns
        case .brantford: .building
        case .milton: .seedling
        case .kitchener: .handHoldingHeart
        case .toronto: .city
        case .online: .laptop
        case .multiple: .map
        }
    }

    /// The campus name `StudentProgram.filter` matches, or nil for every campus.
    public var programCampus: String? { self == .multiple ? nil : title }

    /// The Home feed this campus reads from: Kitchener is next to Waterloo; Toronto and online students see every campus.
    public var feedCampus: String {
        switch self {
        case .waterloo, .kitchener: "Waterloo"
        case .brantford: "Brantford"
        case .milton: "Milton"
        case .toronto, .online, .multiple: "All campuses"
        }
    }

    /// The study campus to preselect for students who picked a Home feed before this question existed.
    public init?(feedCampus: String?) {
        switch feedCampus {
        case "Waterloo": self = .waterloo
        case "Brantford": self = .brantford
        case "Milton": self = .milton
        case "All campuses": self = .multiple
        default: return nil
        }
    }

    /// The phrase after the student on the summary screen, e.g. "on the Waterloo campus".
    public var place: String {
        switch self {
        case .waterloo, .brantford, .milton, .kitchener, .toronto: "on the \(title) campus"
        case .online: "studying online"
        case .multiple: "across every Laurier campus"
        }
    }
}

/// The organizer step's sections: the student's program first, then their other answers, then what's busiest nearby.
public enum OrganizerSuggestions {
    public struct Section: Identifiable, Sendable, Equatable {
        public let id: String
        public let title: String
        public let organizers: [OrganizerProfile]
    }

    /// `directory` should already be limited to the student's campus. `audience` lists organizers picked for the student
    /// outright (their councils), `excluded` ones that are for someone else, and `popularity` ranks the last section.
    public static func sections(program: StudentProgram?, types: Set<StudentType>, directory: [OrganizerProfile],
                                audience: [OrganizerProfile] = [], excluded: Set<String> = [],
                                popularity: [String: Int], campusTitle: String?) -> [Section] {
        var shown = excluded
        var sections: [Section] = []
        func add(_ id: String, _ title: String, _ candidates: [OrganizerProfile], limit: Int) {
            var picked: [OrganizerProfile] = []
            for profile in candidates where picked.count < limit && !isForSomeoneElse(profile.organizer.name, types: types)
                && shown.insert(profile.id).inserted { picked.append(profile) }
            if !picked.isEmpty { sections.append(Section(id: id, title: title, organizers: picked)) }
        }
        if let program {
            add("program", "For \(program.title)", program.suggestedOrganizers(in: directory, limit: 16), limit: 16)
        }
        let matches = types.isEmpty ? [] : directory.filter { profile in types.contains { $0.matches(organizerName: profile.organizer.name) } }
            .sorted { (popularity[$0.id] ?? 0) > (popularity[$1.id] ?? 0) }
        add("you", "For you", audience + matches, limit: 14)
        let busy = directory.filter { (popularity[$0.id] ?? 0) > 0 }
            .sorted { lhs, rhs in
                let l = popularity[lhs.id] ?? 0, r = popularity[rhs.id] ?? 0
                return l != r ? l > r : lhs.organizer.name.localizedStandardCompare(rhs.organizer.name) == .orderedAscending
            }
        add("popular", campusTitle.map { "Popular at \($0)" } ?? "Popular right now", busy, limit: 20)
        return sections
    }

    /// Upper-year groups aren't for first years, and first-year groups aren't for anyone further along.
    static func isForSomeoneElse(_ name: String, types: Set<StudentType>) -> Bool {
        let text = StudentProfileText.normalized([name])
        if types.contains(.firstYear) { return text.contains(" upper year ") }
        if types.contains(.upperYear) || types.contains(.graduate) {
            return [" first year ", " fylp ", " locus "].contains { text.contains($0) }
        }
        return false
    }

    /// Preselected follows: the program's top matches, the student's own councils, and busy organizers whose events
    /// mostly fall in the interests they just picked.
    public static func autoSelection(_ sections: [Section], interestMatches: Set<String>) -> Set<String> {
        var ids = Set<String>()
        for section in sections {
            switch section.id {
            case "program": ids.formUnion(section.organizers.prefix(3).map(\.id))
            case "you": ids.formUnion(section.organizers.prefix(4).map(\.id))
            default: ids.formUnion(section.organizers.filter { interestMatches.contains($0.id) }.prefix(3).map(\.id))
            }
        }
        return ids
    }

    /// September 1 to the end of April for the school year a date belongs to; spring and summer count toward the year just ended.
    public static func schoolYear(containing date: Date, calendar: Calendar) -> Range<Date> {
        let year = calendar.component(.year, from: date) - (calendar.component(.month, from: date) >= 9 ? 0 : 1)
        let start = calendar.date(from: DateComponents(year: year, month: 9, day: 1))!
        let end = calendar.date(from: DateComponents(year: year + 1, month: 5, day: 1))!
        return start..<end
    }

    /// Events each organizer has hosted or will host this school year, past or upcoming. Co-hosts count too.
    public static func schoolYearEventCounts(_ events: [CampusEvent], now: Date = .now, calendar: Calendar) -> [String: Int] {
        let year = schoolYear(containing: now, calendar: calendar)
        var counts: [String: Int] = [:]
        for event in events where year.contains(event.startDate) {
            for host in event.hosts { counts[host.id, default: 0] += 1 }
        }
        return counts
    }

    /// Organizers whose most common event category this school year is one of `interests`.
    public static func interestMatches(_ events: [CampusEvent], interests: Set<EventCategory>, now: Date = .now, calendar: Calendar) -> Set<String> {
        guard !interests.isEmpty else { return [] }
        let year = schoolYear(containing: now, calendar: calendar)
        var tallies: [String: [EventCategory: Int]] = [:]
        for event in events where year.contains(event.startDate) {
            for host in event.hosts { tallies[host.id, default: [:]][event.category, default: 0] += 1 }
        }
        return Set(tallies.compactMap { id, counts in
            let top = counts.max { $0.value != $1.value ? $0.value < $1.value : $0.key.rawValue > $1.key.rawValue }
            return top.map { interests.contains($0.key) ? id : nil } ?? nil
        })
    }

    /// Splits chips across up to `maxRows` rows, dealing them out in order so the best matches line up at the start.
    public static func rows<T>(_ items: [T], maxRows: Int = 4, perRow: Int = 3) -> [[T]] {
        guard !items.isEmpty else { return [] }
        let count = min(maxRows, max(1, (items.count + perRow - 1) / perRow))
        var rows = Array(repeating: [T](), count: count)
        for (index, item) in items.enumerated() { rows[index % count].append(item) }
        return rows
    }
}
