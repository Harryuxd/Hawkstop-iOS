import Foundation

/// A search typed in plain language, split into filters: a date range ("tonight", "before exams"), a campus, and
/// concepts that must all match. A concept is one thing the student asked for, satisfied by any of its tags,
/// categories, or words, so "destress" also finds events tagged Mental Health.
public struct EventSearchQuery: Sendable, Equatable {
    public struct Concept: Sendable, Hashable {
        public var words: [String]
        public var tags: Set<EventTag> = []
        public var categories: Set<EventCategory> = []
        /// "free" also counts an event whose price is listed as free.
        public var freePrice = false

        /// False for words the parser passed through as typed; those are what the related-search fallback interprets.
        public var isRecognized: Bool { !tags.isEmpty || !categories.isEmpty || freePrice }

        /// The chip shown for a recognized concept.
        public var label: String? {
            if freePrice { return "Free" }
            return tags.sorted { $0.rawValue < $1.rawValue }.first?.rawValue ?? categories.first?.rawValue
        }

        func matches(_ event: CampusEvent, text: String) -> Bool {
            if !tags.isEmpty, event.displayTags.contains(where: { EventTag(rawValue: $0).map(tags.contains) == true }) { return true }
            if !categories.isEmpty, event.categories.contains(where: categories.contains) { return true }
            if freePrice, event.priceLabel.lowercased().hasPrefix("free") { return true }
            return words.contains { EventSearchQuery.contains(text, $0) }
        }
    }

    public var dateRange: DateInterval?
    public var dateLabel: String?
    public var campus: String?
    public var concepts: [Concept] = []

    /// The words left as typed, in order.
    public var unrecognized: String {
        concepts.filter { !$0.isRecognized }.flatMap(\.words).joined(separator: " ")
    }

    /// What the related-search fallback interprets: everything typed except the date and campus, which are already
    /// filters. Filler stays in, since "something to do with my hands" means more than "hands".
    public private(set) var phrase = ""

    /// True when the search narrowed anything beyond plain words, so the UI can show how it was read.
    public var hasFilters: Bool { dateRange != nil || campus != nil || concepts.contains(where: \.isRecognized) }

    // MARK: Matching

    public func matches(_ event: CampusEvent) -> Bool {
        guard passesFilters(event) else { return false }
        guard !concepts.isEmpty else { return true }
        let text = Self.searchText(for: event)
        return concepts.allSatisfy { $0.matches(event, text: text) }
    }

    /// Date and campus only.
    public func passesFilters(_ event: CampusEvent) -> Bool {
        if let range = dateRange {
            let end = max(event.endDate, event.startDate.addingTimeInterval(60))
            guard event.startDate < range.end && end > range.start else { return false }
        }
        if let campus {
            let place = [event.venue.city, event.venue.name, event.buildingName, event.organizer.campus].joined(separator: " ")
            guard place.localizedCaseInsensitiveContains(campus) else { return false }
        }
        return true
    }

    static func searchText(for event: CampusEvent) -> String {
        ([event.title, event.description, event.buildingName, event.venue.city] + event.hosts.map(\.organizer.name) + event.displayTags)
            .joined(separator: " ").lowercased()
    }

    /// Words match from the start of a word, so "chess" never matches inside "orchestral"; short words must stand
    /// alone ("ai" should not match "said"), and a trailing plural "s" is optional ("parties" is not, "chess" is not).
    static func contains(_ text: String, _ word: String) -> Bool {
        if found(word, in: text, whole: word.count <= 3) { return true }
        guard word.count > 4, word.hasSuffix("s"), !word.hasSuffix("ss") else { return false }
        return found(String(word.dropLast()), in: text, whole: false)
    }

    private static func found(_ word: String, in text: String, whole: Bool) -> Bool {
        guard text.contains(word) else { return false }
        let pattern = "\\b" + NSRegularExpression.escapedPattern(for: word) + (whole ? "\\b" : "")
        return text.range(of: pattern, options: .regularExpression) != nil
    }

    // MARK: Parsing

    public static func parse(_ text: String, now: Date = .now, exams: [LaurierExamCalendar.Period] = LaurierExamCalendar.periods) -> EventSearchQuery {
        var query = EventSearchQuery()
        let words = tokens(text)
        var kept: [String] = []
        var index = 0
        while index < words.count {
            if let (length, range, label) = datePhrase(words, at: index, now: now, exams: exams), query.dateRange == nil {
                query.dateRange = range
                query.dateLabel = label
                index += length
                continue
            }
            if let campus = campuses[words[index]], query.campus == nil {
                query.campus = campus
                index += 1
                continue
            }
            if let (length, concept) = conceptPhrase(words, at: index) {
                query.concepts.append(concept)
                kept += words[index..<(index + length)]
                index += length
                continue
            }
            if !fillers.contains(words[index]) { query.concepts.append(Concept(words: [words[index]])) }
            kept.append(words[index])
            index += 1
        }
        query.phrase = kept.joined(separator: " ")
        return query
    }

    static func tokens(_ text: String) -> [String] {
        let cleaned = text.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .map { $0.isLetter || $0.isNumber || "&'-".contains($0) ? $0 : " " }
        return String(cleaned).split(separator: " ").map(String.init).filter { !["the", "a", "an"].contains($0) }
    }

    private static func conceptPhrase(_ words: [String], at index: Int) -> (Int, Concept)? {
        for length in stride(from: min(3, words.count - index), through: 1, by: -1) {
            let phrase = words[index..<(index + length)].joined(separator: " ")
            if let concept = synonyms[phrase] { return (length, concept) }
        }
        return nil
    }

    private static let campuses: [String: String] = [
        "waterloo": "Waterloo", "brantford": "Brantford", "milton": "Milton", "online": "Online", "virtual": "Online",
    ]

    private static let fillers: Set<String> = [
        "event", "events", "thing", "things", "anything", "something", "stuff", "happening", "going", "on", "what",
        "what's", "whats", "is", "are", "there", "any", "some", "to", "do", "for", "in", "at", "near", "around", "me",
        "i", "i'm", "my", "want", "wanna", "looking", "find", "show", "with", "and", "or", "of", "that", "where", "can",
        "get", "go", "campus", "laurier", "wlu", "upcoming", "please", "all", "fun", "cool", "good", "best",
        "somewhere", "someplace", "place", "places", "spot", "spots", "idea", "ideas", "like", "would", "you", "we", "us",
        "activity", "activities", "options", "opportunity", "opportunities", "ways",
        // Left over when an exam phrase is past the end of the calendar; "exams" is then searched as a word.
        "before", "during", "after",
    ]

    // MARK: Synonyms

    private static let synonyms: [String: Concept] = {
        func entry(_ phrases: [String], tags: [EventTag] = [], categories: [EventCategory] = [], words: [String], free: Bool = false) -> [(String, Concept)] {
            phrases.map { ($0, Concept(words: words, tags: Set(tags), categories: Set(categories), freePrice: free)) }
        }
        let entries: [[(String, Concept)]] = [
            entry(["free food", "food", "snacks", "snack", "hungry", "eat", "free lunch", "free breakfast", "free dinner", "free pizza"],
                  tags: [.freeFood], words: ["free food", "snack", "pizza"]),
            entry(["free"], tags: [.freeFood, .freeStuffMerch], words: ["free"], free: true),
            entry(["free stuff", "swag", "merch", "giveaway", "giveaways", "freebies", "prizes"],
                  tags: [.freeStuffMerch], words: ["swag", "merch", "giveaway"]),
            entry(["party", "parties", "nightlife", "dance", "dancing", "rave"], tags: [.partyNightlife], words: ["party", "dance"]),
            entry(["game", "games"], tags: [.triviaGames, .varsityGame], words: ["game"]),
            entry(["trivia", "kahoot", "board games", "game night", "games night", "gaming", "video games"],
                  tags: [.triviaGames], words: ["trivia", "kahoot", "board game", "gaming"]),
            entry(["sports", "sport", "varsity", "golden hawks", "hawks game"], tags: [.varsityGame, .fitnessRec],
                  categories: [.athletics], words: ["sport"]),
            entry(["gym", "workout", "workouts", "fitness", "exercise", "active"], tags: [.fitnessRec], words: ["fitness", "workout", "exercise"]),
            entry(["study", "studying", "cram", "cramming", "study session", "study group", "exam prep", "review session"],
                  tags: [.studyCram], words: ["study", "cram", "review"]),
            entry(["destress", "de-stress", "de stress", "stress", "stressed", "relax", "relaxing", "mental health", "self care", "self-care"],
                  tags: [.mentalHealth], words: ["stress", "relax", "mental health", "self-care"]),
            entry(["wellness", "wellbeing", "well-being"], tags: [.mentalHealth], categories: [.wellness], words: ["wellness", "wellbeing"]),
            entry(["networking", "network", "connections"], tags: [.networking], words: ["network"]),
            entry(["career", "careers", "job", "jobs", "co-op", "coop", "internship", "internships", "resume", "resumes", "hiring"],
                  tags: [.careerCoop], words: ["career", "job", "co-op", "internship", "resume"]),
            entry(["case comp", "case competition", "pitch", "pitch competition"], tags: [.casePitch], words: ["case comp", "case competition", "pitch"]),
            entry(["meeting", "meetings", "club meeting", "general meeting"], tags: [.clubMeeting], words: ["meeting"]),
            entry(["club", "clubs", "get involved"], tags: [.clubMeeting], words: ["club", "society", "association"]),
            entry(["music", "concert", "concerts", "live music", "band", "bands", "recital", "recitals", "open mic"],
                  tags: [.liveMusic], categories: [.music], words: ["music", "concert", "recital", "band", "open mic"]),
            entry(["art", "arts", "craft", "crafts", "crafting", "diy", "creative"], tags: [.artsCrafts], words: ["art", "craft"]),
            entry(["tech", "technology", "coding", "code", "programming", "software"],
                  tags: [.codingTech], categories: [.technology], words: ["tech", "coding", "hackathon", "programming"]),
            entry(["volunteer", "volunteering", "volunteers", "charity", "fundraiser", "fundraising", "give back", "community service"],
                  tags: [.volunteering], words: ["volunteer", "charity", "fundrais"]),
            entry(["cultural", "culture", "faith", "religious", "religion", "heritage"], tags: [.culturalFaith], words: ["cultur", "faith", "heritage"]),
            entry(["outdoors", "outdoor", "outside", "hike", "hiking", "trip", "trips", "nature"],
                  tags: [.outdoorsTrips], words: ["outdoor", "hike", "trip"]),
            entry(["workshop", "workshops", "seminar", "seminars"], categories: [.workshops], words: ["workshop", "seminar"]),
            entry(["social", "socials", "mixer", "meet people", "meet new people", "make friends", "hang out", "hangout"],
                  categories: [.social], words: ["social", "mixer"]),
        ]
        return Dictionary(entries.flatMap { $0 }, uniquingKeysWith: { first, _ in first })
    }()

    // MARK: Dates

    private static let weekdays: [String: Int] = [
        "sunday": 1, "sun": 1, "monday": 2, "mon": 2, "tuesday": 3, "tues": 3, "tue": 3, "wednesday": 4, "wed": 4,
        "thursday": 5, "thurs": 5, "thu": 5, "friday": 6, "fri": 6, "saturday": 7, "sat": 7,
    ]

    private static func datePhrase(_ words: [String], at index: Int, now: Date,
                                   exams: [LaurierExamCalendar.Period]) -> (Int, DateInterval, String)? {
        let calendar = LaurierExamCalendar.toronto
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today)! }
        func at(_ date: Date, hour: Int) -> Date { calendar.date(byAdding: .hour, value: hour, to: date)! }
        let first = words[index]
        let second = index + 1 < words.count ? words[index + 1] : ""
        let pair = first + " " + second
        let weekday = calendar.component(.weekday, from: today)
        let nextMonday = day((9 - weekday) % 7 == 0 ? 7 : (9 - weekday) % 7)

        switch pair {
        case "tomorrow night": return (2, DateInterval(start: at(day(1), hour: 17), end: at(day(2), hour: 4)), "Tomorrow night")
        case "this week": return (2, DateInterval(start: today, end: nextMonday), "This week")
        case "next week": return (2, DateInterval(start: nextMonday, end: calendar.date(byAdding: .day, value: 7, to: nextMonday)!), "Next week")
        case "this month", "next month":
            let thisMonth = calendar.dateInterval(of: .month, for: now)!
            if first == "this" { return (2, DateInterval(start: today, end: thisMonth.end), "This month") }
            return (2, calendar.dateInterval(of: .month, for: thisMonth.end)!, "Next month")
        case "this evening": return (2, DateInterval(start: at(today, hour: 17), end: at(day(1), hour: 4)), "Tonight")
        default: break
        }
        if let (length, range, label) = examPhrase(first, second, now: now, today: today, exams: exams) { return (length, range, label) }
        let weekendWords = first == "this" && second == "weekend" ? 2 : first == "weekend" ? 1 : 0
        if weekendWords > 0 {
            // Friday evening through Sunday; already the weekend means from today.
            let start = weekday == 7 || weekday == 1 ? today : at(day(6 - weekday), hour: 17)
            return (weekendWords, DateInterval(start: start, end: nextMonday), "This weekend")
        }
        switch first {
        case "today": return (1, DateInterval(start: today, end: day(1)), "Today")
        case "tonight": return (1, DateInterval(start: at(today, hour: 17), end: at(day(1), hour: 4)), "Tonight")
        case "tomorrow", "tmrw", "tmr": return (1, DateInterval(start: day(1), end: day(2)), "Tomorrow")
        default: break
        }
        let named = first == "this" || first == "next" ? second : first
        if let target = weekdays[named] {
            let start = day((target - weekday + 7) % 7)
            let name = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"][target - 1]
            return (named == first ? 1 : 2, DateInterval(start: start, end: calendar.date(byAdding: .day, value: 1, to: start)!), name)
        }
        return nil
    }

    private static let examWords: Set<String> = ["exams", "exam", "finals", "final"]

    private static func examPhrase(_ first: String, _ second: String, now: Date, today: Date,
                                   exams: [LaurierExamCalendar.Period]) -> (Int, DateInterval, String)? {
        let calendar = LaurierExamCalendar.toronto
        let lastDay = { (period: LaurierExamCalendar.Period) in calendar.date(byAdding: .day, value: -1, to: period.end)! }
        switch (first, second) {
        case ("before", let next) where examWords.contains(next):
            guard let period = LaurierExamCalendar.next(after: now, in: exams) else { return nil }
            let last = calendar.date(byAdding: .day, value: -1, to: period.start)!
            return (2, DateInterval(start: today, end: period.start), "Before exams · until \(short(last))")
        case ("during", _) where examWords.contains(second), ("exam", "season"), ("exam", "period"), ("exams", "week"),
             ("finals", "week"), ("finals", "season"), ("exam", "week"):
            guard let period = LaurierExamCalendar.current(at: now, in: exams) else { return nil }
            return (2, DateInterval(start: max(period.start, today), end: period.end), "During exams · \(span(period.start, lastDay(period)))")
        case ("after", let next) where examWords.contains(next):
            guard let period = LaurierExamCalendar.current(at: now, in: exams) else { return nil }
            let end = calendar.date(byAdding: .day, value: 14, to: period.end)!
            return (2, DateInterval(start: period.end, end: end), "After exams · \(span(period.end, calendar.date(byAdding: .day, value: -1, to: end)!))")
        default:
            return nil
        }
    }

    /// "Dec 12–23", or "Dec 24–Jan 6" across months.
    private static func span(_ first: Date, _ last: Date) -> String {
        let calendar = LaurierExamCalendar.toronto
        guard calendar.isDate(first, equalTo: last, toGranularity: .month) else { return "\(short(first))–\(short(last))" }
        return "\(short(first))–\(calendar.component(.day, from: last))"
    }

    private static func short(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = LaurierExamCalendar.toronto
        formatter.timeZone = LaurierExamCalendar.toronto.timeZone
        formatter.locale = Locale(identifier: "en_CA")
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        return formatter.string(from: date)
    }
}
