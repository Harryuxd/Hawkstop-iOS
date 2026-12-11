import Foundation

/// How a student describes themselves in onboarding. Stored only on the device and used to suggest events and groups.
public enum StudentType: String, CaseIterable, Identifiable, Sendable, Hashable {
    case firstYear, upperYear, graduate, mature, international, transfer, residence, commuter, locus
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .firstYear: "First-year undergrad"
        case .upperYear: "Upper-year undergrad"
        case .graduate: "Graduate student"
        case .mature: "Mature student"
        case .international: "International student"
        case .transfer: "Transfer student"
        case .residence: "Living in residence"
        case .commuter: "Commuting or off campus"
        case .locus: "LOCUS or FYLP"
        }
    }

    public var detail: String {
        switch self {
        case .firstYear: "New to Laurier and finding your people"
        case .upperYear: "Second year or beyond"
        case .graduate: "Master’s or PhD, research and grad community"
        case .mature: "Returning to school or balancing life outside class"
        case .international: "New to Canada or studying far from home"
        case .transfer: "Joined Laurier from another school"
        case .residence: "Floor events, councils and res life"
        case .commuter: "Events that fit around your commute"
        case .locus: "First-year communities for off-campus and leadership"
        }
    }

    public var faIcon: FontAwesomeIcon {
        switch self {
        case .firstYear: .seedling
        case .upperYear: .star
        case .graduate: .graduationCap
        case .mature: .book
        case .international: .compass
        case .transfer: .map
        case .residence: .bed
        case .commuter: .house
        case .locus: .users
        }
    }

    /// Whole words or phrases matched against an event's title, description and hosts.
    public var eventKeywords: [String] {
        switch self {
        case .firstYear: ["first year", "first years", "frosh", "orientation", "new students", "fylp"]
        case .upperYear: ["upper year", "upper years", "co op", "internship", "career fair", "grad photos"]
        case .graduate: ["graduate", "graduate students", "grad students", "masters", "master s", "phd", "thesis", "gsa"]
        case .mature: ["mature", "mature students", "adult learners", "student parents"]
        case .international: ["international", "international students", "study abroad", "exchange", "global", "immigration"]
        case .transfer: ["transfer", "transfer students"]
        case .residence: ["residence", "res life", "rez", "residence council"]
        case .commuter: ["commuter", "commuters", "commuting", "off campus", "locus"]
        case .locus: ["locus", "fylp"]
        }
    }

    /// Words matched against organization names to suggest groups to follow.
    public var organizerKeywords: [String] {
        switch self {
        case .firstYear: ["first year", "fylp", "orientation", "house council"]
        case .upperYear: ["upper year", "career"]
        case .graduate: ["graduate"]
        case .mature: ["mature", "parent"]
        case .international: ["international student", "international office"]
        case .transfer: ["transfer"]
        case .residence: ["residence"]
        case .commuter: ["commuter", "off campus", "locus"]
        case .locus: ["locus"]
        }
    }

    public func matches(_ event: CampusEvent) -> Bool {
        matches(normalizedText: StudentProfileText.normalized(event))
    }

    func matches(normalizedText text: String) -> Bool {
        eventKeywords.contains { text.contains(" \($0) ") }
    }

    public func matches(organizerName: String) -> Bool {
        let text = StudentProfileText.normalized([organizerName])
        return organizerKeywords.contains { text.contains(" \($0) ") }
    }

    /// LOCUS isn't asked: it follows from being a first year who lives off campus.
    public static func withImplied(_ types: Set<StudentType>) -> Set<StudentType> {
        var result = types
        result.remove(.locus)
        if types.contains(.firstYear) && types.contains(.commuter) { result.insert(.locus) }
        return result
    }

    /// Stored as a comma-separated list so it fits in `@AppStorage`.
    public static func decode(_ stored: String) -> Set<StudentType> {
        Set(stored.split(separator: ",").compactMap { StudentType(rawValue: String($0)) })
    }

    public static func encode(_ types: Set<StudentType>) -> String {
        allCases.filter(types.contains).map(\.rawValue).joined(separator: ",")
    }
}

/// The onboarding "about you" screens, one per question. Every `StudentType` appears once except LOCUS, which is implied.
public enum StudentTypeQuestion: String, CaseIterable, Identifiable, Sendable, Hashable {
    case studies, living, background
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .studies: "Undergrad or grad?"
        case .living: "Where do you live?"
        case .background: "Anything else about you?"
        }
    }

    public var subtitle: String {
        switch self {
        case .studies: "So the next step only lists programs at your level."
        case .living: "Pick one."
        case .background: "Pick any that fit, or skip."
        }
    }

    public var types: [StudentType] {
        switch self {
        case .studies: [.firstYear, .upperYear, .graduate]
        case .living: [.residence, .commuter]
        case .background: [.mature, .international, .transfer]
        }
    }

    public var allowsMultiple: Bool { self == .background }

    /// Tapping a type on a pick-one screen replaces the earlier answer; tapping a selected type clears it.
    public func toggle(_ type: StudentType, in selection: Set<StudentType>) -> Set<StudentType> {
        var result = selection
        if result.remove(type) != nil { return result }
        if !allowsMultiple { result.subtract(types) }
        result.insert(type)
        return result
    }

    /// Keeps only the first answer, in screen order, for each pick-one question, so answers saved before the split fit the screens.
    public static func normalize(_ selection: Set<StudentType>) -> Set<StudentType> {
        var result = selection
        for question in allCases where !question.allowsMultiple {
            for extra in question.types.filter(selection.contains).dropFirst() { result.remove(extra) }
        }
        return result
    }
}

/// The last onboarding screen's description of the student, e.g. "You’re a first-year international student living in
/// residence on the Waterloo campus, into social events, music and tech." Highlighted pieces are the student's answers.
public enum StudentProfileSentence {
    public struct Piece: Equatable, Sendable {
        public let text: String
        public let isHighlighted: Bool
    }

    /// `place` is the campus phrase that follows the student ("on the Waterloo campus"), or nil to leave it out.
    public static func pieces(types: Set<StudentType>, program: StudentProgram? = nil, place: String?, interests: Set<EventCategory>) -> [Piece] {
        var pieces: [Piece] = []
        func plain(_ text: String) { pieces.append(Piece(text: text, isHighlighted: false)) }
        func bold(_ text: String) { pieces.append(Piece(text: text, isHighlighted: true)) }

        let student = studentNoun(types)
        plain("You’re \(article(for: student)) ")
        bold(student)
        if let program { plain(" studying "); bold(program.title) }
        if types.contains(.locus) { plain(" in "); bold("LOCUS or FYLP") }
        if types.contains(.residence) { plain(" "); bold("living in residence") }
        if types.contains(.commuter) { plain(" "); bold("commuting to campus") }
        if let place { plain(" \(place)") }
        let liked = InterestGroup.all.flatMap(\.categories).filter(interests.contains).map(interestPhrase)
        if !liked.isEmpty {
            plain(", into ")
            let shown = liked.count > 4 ? Array(liked.prefix(3)) + ["\(liked.count - 3) more"] : liked
            for (index, phrase) in shown.enumerated() {
                if index > 0 { plain(index == shown.count - 1 ? " and " : ", ") }
                bold(phrase)
            }
        }
        plain(".")
        return pieces
    }

    public static func text(types: Set<StudentType>, program: StudentProgram? = nil, place: String?, interests: Set<EventCategory>) -> String {
        pieces(types: types, program: program, place: place, interests: interests).map(\.text).joined()
    }

    static func studentNoun(_ types: Set<StudentType>) -> String {
        let traits = [StudentType.mature, .international, .transfer].filter(types.contains).map { $0.title.components(separatedBy: " ")[0].lowercased() }
        if types.contains(.graduate) { return (traits + ["graduate student"]).joined(separator: " ") }
        let year = types.contains(.firstYear) ? ["first-year"] : types.contains(.upperYear) ? ["upper-year"] : []
        let words = year + traits
        return words.isEmpty ? "Laurier student" : (words + ["student"]).joined(separator: " ")
    }

    static func article(for noun: String) -> String {
        "aeiou".contains(noun.first?.lowercased() ?? "") ? "an" : "a"
    }

    static func interestPhrase(_ category: EventCategory) -> String {
        switch category {
        case .academic: "careers"
        case .arts: "arts and culture"
        case .athletics: "sports"
        case .social: "social events"
        case .workshops: "workshops"
        case .hobbies: "hobbies"
        case .campus: "campus life"
        case .music: "music"
        case .technology: "tech"
        case .wellness: "wellness"
        }
    }
}

/// The onboarding interest groups, built from every `EventCategory` exactly once.
public struct InterestGroup: Identifiable, Sendable {
    public let title: String
    public let categories: [EventCategory]
    public var id: String { title }

    public static let all: [InterestGroup] = [
        InterestGroup(title: "Have fun", categories: [.social, .music, .hobbies, .arts]),
        InterestGroup(title: "Get ahead", categories: [.academic, .workshops, .technology]),
        InterestGroup(title: "Stay well", categories: [.wellness, .athletics]),
        InterestGroup(title: "Around campus", categories: [.campus]),
    ]
}

/// Home's "Picked for you": upcoming events ranked by followed hosts, interests, program and student-type keywords.
public enum PickedForYou {
    public static let minimumShown = 3

    public static func score(_ event: CampusEvent, interests: Set<EventCategory>, types: Set<StudentType>, program: StudentProgram? = nil, followed: Bool) -> Int {
        var score = followed ? 3 : 0
        score += 2 * event.categories.filter(interests.contains).count
        if !types.isEmpty || program != nil {
            let text = StudentProfileText.normalized(event)
            score += 3 * types.filter { $0.matches(normalizedText: text) }.count
            if let program, program.matches(normalizedText: text) { score += 4 }
        }
        return score
    }

    /// Highest score first, then soonest. Empty when fewer than `minimumShown` events match anything.
    public static func rank(_ events: [CampusEvent], interests: Set<EventCategory>, types: Set<StudentType>,
                            program: StudentProgram? = nil, isFollowed: (CampusEvent) -> Bool, limit: Int = 12) -> [CampusEvent] {
        guard !interests.isEmpty || !types.isEmpty || program != nil else { return [] }
        let scored = events.compactMap { event -> (CampusEvent, Int)? in
            let value = score(event, interests: interests, types: types, program: program, followed: isFollowed(event))
            return value > 0 ? (event, value) : nil
        }
        guard scored.count >= minimumShown else { return [] }
        return scored.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.startDate < $1.0.startDate }.prefix(limit).map(\.0)
    }

    /// Up to `limit` events for the onboarding swipe deck, taking the soonest of each category in turn.
    public static func swipeDeck(_ events: [CampusEvent], limit: Int = 12) -> [CampusEvent] {
        var buckets: [EventCategory: [CampusEvent]] = [:]
        for event in events.sorted(by: { $0.startDate < $1.startDate }) where event.athletics == nil || buckets[.athletics, default: []].count < 2 {
            buckets[event.category, default: []].append(event)
        }
        var deck: [CampusEvent] = [], seenTitles = Set<String>()
        var round = 0
        while deck.count < limit, buckets.values.contains(where: { $0.count > round }) {
            for category in EventCategory.allCases {
                guard deck.count < limit, let list = buckets[category], list.count > round else { continue }
                let event = list[round]
                if seenTitles.insert(event.title.lowercased()).inserted { deck.append(event) }
            }
            round += 1
        }
        return deck
    }
}

enum StudentProfileText {
    static func normalized(_ event: CampusEvent) -> String {
        normalized([event.title, event.subtitle, event.description] + event.hosts.map(\.organizer.name))
    }

    /// Lowercased words separated by single spaces, padded so phrases match on word boundaries.
    static func normalized(_ parts: [String]) -> String {
        let joined = parts.joined(separator: " ").folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
        let words = joined.split { !$0.isLetter && !$0.isNumber }
        return " " + words.joined(separator: " ") + " "
    }
}
