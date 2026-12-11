import Foundation

public enum EventCategory: String, CaseIterable, Identifiable, Sendable, Hashable, Codable {
    case academic = "Academic & Career", arts = "Arts & Culture", athletics = "Athletics"
    case social = "Social", workshops = "Workshops", hobbies = "Hobbies"
    case campus = "Campus Life", music = "Music", technology = "Technology", wellness = "Wellness"
    public var id: String { rawValue }
    public var symbol: String {
        switch self {
        case .academic: "graduationcap.fill"
        case .arts: "theatermasks.fill"
        case .athletics: "sportscourt.fill"
        case .social: "person.2.fill"
        case .workshops: "hammer.fill"
        case .hobbies: "gamecontroller.fill"
        case .campus: "building.2.fill"
        case .music: "music.note"
        case .technology: "desktopcomputer"
        case .wellness: "leaf.fill"
        }
    }
}

/// The locked, human-friendly vocabulary of event sub-tags. Browse/filter chips use `EventCategory`;
/// these add the concrete flavour of an event ("Free Food", "Trivia & Games") beneath its categories.
/// Groq classifies events into this fixed set so the app never accumulates hundreds of raw source strings.
public enum EventTag: String, CaseIterable, Identifiable, Sendable, Hashable, Codable {
    case freeFood = "Free Food"
    case freeStuffMerch = "Free Stuff & Merch"
    case networking = "Networking"
    case careerCoop = "Career & Co-op"
    case casePitch = "Case & Pitch Comp"
    case clubMeeting = "Club Meeting"
    case partyNightlife = "Party & Nightlife"
    case triviaGames = "Trivia & Games"
    case artsCrafts = "Arts & Crafts"
    case liveMusic = "Live Music"
    case fitnessRec = "Fitness & Rec"
    case varsityGame = "Varsity Game"
    case codingTech = "Coding & Tech"
    case studyCram = "Study & Cram"
    case mentalHealth = "Mental Health"
    case volunteering = "Volunteering"
    case culturalFaith = "Cultural & Faith"
    case outdoorsTrips = "Outdoors & Trips"

    public var id: String { rawValue }

    public var faIcon: FontAwesomeIcon {
        switch self {
        case .freeFood: .utensils
        case .freeStuffMerch: .wallet
        case .networking: .users
        case .careerCoop: .briefcase
        case .casePitch: .certificate
        case .clubMeeting: .comments
        case .partyNightlife: .champagneGlasses
        case .triviaGames: .gamepad
        case .artsCrafts: .palette
        case .liveMusic: .music
        case .fitnessRec: .personRunning
        case .varsityGame: .trophy
        case .codingTech: .laptopCode
        case .studyCram: .book
        case .mentalHealth: .heartPulse
        case .volunteering: .handHoldingHeart
        case .culturalFaith: .star
        case .outdoorsTrips: .map
        }
    }

    /// Maps a raw source/legacy/author tag onto the canonical vocabulary, or `nil` when the string is a
    /// browse category, a placeholder ("Other"), or too generic to keep. Keeps messy feed strings out of the UI.
    public static func normalize(_ raw: String) -> EventTag? {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }
        // Browse categories and placeholders are not sub-tags.
        if EventCategory(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines)) != nil { return nil }
        if ["other", "others", "uncategorized", "general", "music", "wellness", "hobbies",
            "academics and research", "arts and culture", "support and development",
            "class/workshop", "workshops", "show/performance", "sport/competition"].contains(key) { return nil }
        if let exact = aliases[key] { return exact }
        // Canonical labels pass straight through.
        return EventTag(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private static let aliases: [String: EventTag] = [
        "food": .freeFood, "food & drink": .freeFood, "free food": .freeFood, "snacks": .freeFood,
        "merch": .freeStuffMerch, "free stuff": .freeStuffMerch, "giveaway": .freeStuffMerch,
        "networking": .networking, "conferences": .networking, "mixer": .networking,
        "industry/career": .careerCoop, "information sessions": .careerCoop, "business": .careerCoop,
        "career": .careerCoop, "co-op": .careerCoop,
        "competition": .casePitch, "competitive": .casePitch, "hackathon": .casePitch, "case": .casePitch,
        "party/bbq/social": .partyNightlife, "ball/dinner/gala": .partyNightlife,
        "party / dance": .partyNightlife, "party": .partyNightlife, "social": .partyNightlife,
        "quiz/trivia": .triviaGames, "gaming": .triviaGames, "games": .triviaGames,
        "arts & crafts": .artsCrafts, "pottery": .artsCrafts, "crafts": .artsCrafts,
        "live music": .liveMusic, "concert": .liveMusic, "open mic": .liveMusic,
        "sports": .fitnessRec, "sports and recreation": .fitnessRec, "fitness": .fitnessRec, "yoga": .fitnessRec,
        "trip/camp": .outdoorsTrips, "outdoors": .outdoorsTrips, "trip": .outdoorsTrips,
        "learning": .studyCram, "study": .studyCram, "tutoring": .studyCram,
        "volunteering": .volunteering, "community": .volunteering, "charity": .volunteering,
        "coding": .codingTech, "tech": .codingTech,
        "mental health": .mentalHealth, "de-stress": .mentalHealth, "mindfulness": .mentalHealth,
        "cultural": .culturalFaith, "faith": .culturalFaith, "club meeting": .clubMeeting,
        "varsity": .varsityGame,
    ]
}

public struct Organizer: Identifiable, Hashable, Sendable, Codable {
    public let id: String
    public let name: String
    public let abbreviation: String
    public let department: String
    public let campus: String

    public init(id: String, name: String, abbreviation: String, department: String, campus: String) {
        self.id = id
        self.name = name
        self.abbreviation = abbreviation
        self.department = department
        self.campus = campus
    }
}

public struct CampusEvent: Identifiable, Hashable, Sendable, Codable {
    public let id: String
    public let title: String
    public let subtitle: String
    public var description: String
    public var category: EventCategory
    public let startDate: Date
    public let endDate: Date
    public let venue: CampusVenue
    public let buildingName: String
    public let roomNumber: String?
    public let organizer: Organizer
    public let attendeeCount: Int
    public let priceLabel: String
    public let ticketURL: URL?
    /// A Zoom, Teams, Meet, or Webex link taken from the listing. Separate from the official event page.
    public var meetingURL: URL? = nil
    /// When sign-up ends: a listed "Register by" date, or the moment the registration form was found inactive.
    public var registrationClosesAt: Date? = nil
    /// The listing's own text for its ticket or registration link, e.g. "Reserve Tickets".
    public var ticketLabel: String? = nil
    /// The external ticket page reported every ticket gone.
    public var ticketsSoldOut: Bool? = nil
    public var tags: [String]
    public let hawkPoints: Int
    public var source: EventSource? = nil
    public var isAllDay: Bool = false
    public var isTimeTBA: Bool = false
    public var remotePosterURL: URL? = nil
    public var remoteLogoURL: URL? = nil
    public var remoteOpponentLogoURL: URL? = nil
    public var additionalCategories: [EventCategory] = []
    public var calendarBranch: CampusBranch = .studentsUnion
    public var athletics: AthleticsFixture? = nil
    public var authoredDetails: EventDraft? = nil

    /// Every host of a collaboration, primary host first. Optional so older caches still decode.
    public var collaborators: [EventHost]? = nil

    /// One entry per hosting organizer; a solo event is hosted by its organizer alone.
    public var hosts: [EventHost] {
        if let collaborators, collaborators.count > 1 { return collaborators }
        return [EventHost(organizer: organizer, logoURL: remoteLogoURL)]
    }
    public var isCollaboration: Bool { hosts.count > 1 }
    public func isHosted(by organizerID: String) -> Bool { hosts.contains { $0.id == organizerID } }
    /// "A & B" for two hosts, "A & 2 others" beyond that.
    public var hostSummary: String {
        let names = hosts.map(\.organizer.name)
        switch names.count {
        case 0, 1: return organizer.name
        case 2: return names[0] + " & " + names[1]
        default: return names[0] + " & \(names.count - 1) others"
        }
    }

    /// Date-only and duration-free schedule entries stay discoverable for their event day.
    public func isUpcoming(at now: Date = .now) -> Bool {
        if isAllDay || isTimeTBA || endDate == startDate {
            return Self.torontoCalendar.startOfDay(for: startDate) >= Self.torontoCalendar.startOfDay(for: now)
        }
        return endDate >= now
    }

    private static let torontoCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        return calendar
    }()

    public var categories: [EventCategory] {
        var seen = Set<EventCategory>()
        return ([category] + additionalCategories).filter { seen.insert($0).inserted }
    }

    /// Online listings open the meeting link. An in-person event keeps its event page even when a stream link is attached.
    /// For an event that began on an earlier day and is still on ("Started yesterday", "Started Tue", "Started Dec 3"),
    /// so a multi-day listing doesn't read as over. Nil once it has ended or when it starts today or later.
    public func startedLabel(now: Date = .now, calendar: Calendar = .current, locale: Locale = .current) -> String? {
        let today = calendar.startOfDay(for: now)
        let startDay = calendar.startOfDay(for: startDate)
        guard startDay < today, isUpcoming(at: now) else { return nil }
        let days = calendar.dateComponents([.day], from: startDay, to: today).day ?? 0
        if days == 1 { return "Started yesterday" }
        var style = days < 7 ? Date.FormatStyle().weekday(.abbreviated) : Date.FormatStyle().month(.abbreviated).day()
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        style.locale = locale
        return "Started " + startDate.formatted(style)
    }

    /// The campus, when a listing gives only the campus itself as its location (common on Students' Union events),
    /// so no room is known. The coordinates on these listings are the middle of campus, not the event.
    public var placeholderCampus: String? {
        let names = [venue.name, buildingName].filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !names.isEmpty, names.allSatisfy(Self.namesOnlyTheCampus) else { return nil }
        let text = (names + [venue.streetAddress, venue.city]).joined(separator: " ")
        return ["Waterloo", "Brantford", "Milton"].first { text.localizedCaseInsensitiveContains($0) } ?? "Laurier"
    }

    private static func namesOnlyTheCampus(_ text: String) -> Bool {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.localizedCaseInsensitiveContains("laurier") || value.localizedCaseInsensitiveContains("campus") else { return false }
        return value.range(of: #"^(wilfrid\s+)?(laurier\s+)?(university\s+)?((waterloo|brantford|milton)\s+)?(campus)?$"#,
                           options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// For a placeholder listing, a Laurier building (and room) named in its title or description.
    public var describedPlace: LaurierPlaceMatch? {
        guard let campus = placeholderCampus else { return nil }
        let text = description.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        return LaurierPlaces.find(in: [title, text], campus: campus == "Laurier" ? nil : campus)
    }

    /// Where Directions, the map and check-in should point. A placeholder campus has no real destination, so it
    /// comes back without a street address (and `hasPhysicalLocation` is false) unless the description names a building.
    public var mapVenue: CampusVenue {
        if let found = describedPlace { return found.place.venue }
        if placeholderCampus != nil { return CampusVenue(id: venue.id, name: venue.name, streetAddress: "", city: venue.city) }
        return LaurierPlaces.resolve(venue, hints: [buildingName, roomNumber ?? ""])
    }

    /// No street address, and either listed as online or virtual or joined through a meeting link.
    public var isOnline: Bool {
        guard !venue.hasPhysicalLocation else { return false }
        if prefersMeetingLink { return true }
        let place = [venue.name, venue.streetAddress, venue.city, buildingName].joined(separator: " ")
        return place.localizedCaseInsensitiveContains("online") || place.localizedCaseInsensitiveContains("virtual")
    }

    public var prefersMeetingLink: Bool {
        guard meetingURL != nil else { return false }
        let place = [venue.name, venue.streetAddress, venue.city].joined(separator: " ")
        return place.localizedCaseInsensitiveContains("online") || place.localizedCaseInsensitiveContains("virtual")
    }

    public var usesEventbrite: Bool {
        guard let host = ticketURL?.host?.lowercased() else { return false }
        return host.contains("eventbrite.")
    }

    /// A short call to action for a ticket or sign-up link that leads somewhere other than the event's own listing.
    public var ticketButtonTitle: String? {
        guard let ticketURL, ticketURL != source?.url, let raw = ticketLabel else { return nil }
        var label = raw.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        for suffix in [" Here", " here", " now", " Now", " Today", " today", " Online", " online"] where label.hasSuffix(suffix) {
            label = String(label.dropLast(suffix.count))
        }
        let lower = label.lowercased()
        if lower.contains("ticket") {
            if lower == "tickets" || label.count > 20 { return "Get Tickets" }
            return label
        }
        if lower.contains("regist") || lower.contains("reserve") || lower.contains("rsvp") || lower.contains("sign up") {
            if label.count <= 22, !lower.contains("(") { return label }
            return lower.hasPrefix("reserve") ? "Reserve" : "Register"
        }
        return nil
    }

    public var meetingButtonTitle: String? {
        guard let url = meetingURL, let host = url.host?.lowercased() else { return nil }
        if host == "zoom.us" || host.hasSuffix(".zoom.us") {
            return url.path.lowercased().contains("register") ? "Register on Zoom" : "Join on Zoom"
        }
        if host == "teams.microsoft.com" || host.hasSuffix(".teams.microsoft.com") || host == "teams.live.com" || host.hasSuffix(".teams.live.com") {
            return "Join on Teams"
        }
        if host == "meet.google.com" || host.hasSuffix(".meet.google.com") { return "Join on Google Meet" }
        if host == "webex.com" || host.hasSuffix(".webex.com") { return "Join on Webex" }
        return nil
    }

    public var meetingServiceName: String? {
        guard let title = meetingButtonTitle else { return nil }
        if title.contains("Zoom") { return "Zoom" }
        if title.contains("Teams") { return "Microsoft Teams" }
        if title.contains("Google") { return "Google Meet" }
        if title.contains("Webex") { return "Webex" }
        return nil
    }

    /// A room number listed on its own picks up the building code named in the rest of the address.
    public var shortPlace: String {
        if let campus = placeholderCampus {
            if let found = describedPlace {
                return found.room.flatMap { room in found.place.code.map { "\($0) \(room)" } } ?? found.place.name
            }
            return "\(campus) campus · Room TBA"
        }
        let name = buildingName.isEmpty ? venue.name : buildingName
        let head = name.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? name
        let context = [venue.streetAddress, venue.name, buildingName].joined(separator: ", ")
        let campus = ["Waterloo", "Brantford", "Milton"].first { venue.city.localizedCaseInsensitiveContains($0) }
        return LaurierPlaces.roomLabel(for: head, context: context, campus: campus) ?? head
    }

    /// Rubric's event page keys the buy button off `ticketStatus`, stored here as `registrationStatus`.
    /// `Offline` is the "Online sales are currently closed" state. Search rows that have not loaded details stay `.unknown`.
    public var ticketAvailability: TicketAvailability {
        if ticketsSoldOut == true { return .soldOut }
        if let closes = registrationClosesAt, closes <= .now { return .closed }
        return TicketAvailability(rubricStatus: source?.registrationStatus ?? "")
    }

    /// Canonical labels only: browse categories first, then curated sub-tags. Raw source strings
    /// ("Party/BBQ/Social", "Information Sessions") are normalized or dropped so no stray tags leak into the UI.
    public var displayTags: [String] {
        var seen = Set<String>()
        var output: [String] = []
        func append(_ label: String) {
            let key = label.lowercased()
            if seen.insert(key).inserted { output.append(label) }
        }
        for category in categories { append(category.rawValue) }
        for tag in tags {
            let text = tag.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            if let category = EventCategory(rawValue: text) { append(category.rawValue) }
            else if let canonical = EventTag.normalize(text) { append(canonical.rawValue) }
        }
        return output
    }
}

/// One organizer of an event, with the logo its listing supplied.
public struct EventHost: Identifiable, Hashable, Sendable, Codable {
    public let organizer: Organizer
    public let logoURL: URL?
    public var id: String { organizer.id }
    public init(organizer: Organizer, logoURL: URL?) {
        self.organizer = organizer; self.logoURL = logoURL
    }
}

/// A building destination; room names remain separate from the street address.
public struct CampusVenue: Identifiable, Hashable, Sendable, Codable {
    public let id: String
    public let name: String
    public let streetAddress: String
    public let city: String
    public var latitude: Double? = nil
    public var longitude: Double? = nil
    /// Placeholders such as "Various locations" name no single place, so Apple Maps can't route to them.
    public var hasPhysicalLocation: Bool {
        let value = streetAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let placeholders = ["tba", "tbd", "online", "zoom", "http", "virtual", "various", "multiple locations",
                            "location on event page", "see event", "to be announced", "to be determined"]
        return !value.isEmpty && !placeholders.contains { value.contains($0) }
    }
    public var searchQuery: String { "\(streetAddress), \(city), Ontario, Canada" }
}

public enum LaurierVenues {
    public static let grandRiverHall = CampusVenue(id: "grand-river-hall", name: "Grand River Hall", streetAddress: "171 Colborne Street", city: "Brantford")
    public static let oneMarket = CampusVenue(id: "one-market", name: "One Market", streetAddress: "1 Market Street", city: "Brantford")
    public static let hudsonPublic = CampusVenue(id: "hudson-public", name: "Hudson Public", streetAddress: "93 Dalhousie Street", city: "Brantford")
}

/// Scoreboard fields from the official athletics calendar. `result` exists only for published finals.
public struct AthleticsFixture: Hashable, Sendable, Codable {
    public enum Side: String, Hashable, Sendable, Codable { case home, away, neutral }
    public enum Outcome: String, Hashable, Sendable, Codable { case win = "W", loss = "L", tie = "T" }
    public struct Result: Hashable, Sendable, Codable {
        public let outcome: Outcome
        public let teamScore: String
        public let opponentScore: String
        public init(outcome: Outcome, teamScore: String, opponentScore: String) {
            self.outcome = outcome; self.teamScore = teamScore; self.opponentScore = opponentScore
        }
    }
    public let gameID: Int
    public let sport: String
    public let sportCode: String
    public let opponent: String
    public let side: Side
    public let isConference: Bool
    /// Meets and invitationals list an event name instead of a single opponent.
    public let isMeet: Bool
    public let result: Result?
    /// Season phase or round from the athletics calendar ("OUA Semifinal", "Playoffs", "Exhibition"); nil for ordinary regular-season games.
    public var stage: String?
    /// One game of a staff-posted game day, with its score once staff add it.
    public struct GameSlot: Hashable, Sendable, Codable {
        public let startsAt: Date
        public let opponent: String
        public let location: String?
        public let result: Result?
        public init(startsAt: Date, opponent: String, location: String?, result: Result?) {
            self.startsAt = startsAt; self.opponent = opponent; self.location = location; self.result = result
        }
    }
    /// The day's games when Laurier Athletics staff posted a schedule; optional so older caches still decode.
    public var schedule: [GameSlot]?
    /// Staff notes for fans: parking, admission, what to bring.
    public var fanNotes: String?
    /// The staff post this fixture came from, so it can be edited.
    public var staffPostID: String?

    public init(gameID: Int, sport: String, sportCode: String, opponent: String, side: Side, isConference: Bool, isMeet: Bool, result: Result?) {
        self.gameID = gameID; self.sport = sport; self.sportCode = sportCode; self.opponent = opponent
        self.side = side; self.isConference = isConference; self.isMeet = isMeet; self.result = result
    }
}

/// Whether the organizer is currently selling tickets. Unknown means the source has not said.
public enum TicketAvailability: Equatable, Sendable {
    case open, closed, soldOut, reserved, unknown

    public init(rubricStatus: String) {
        switch rubricStatus.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "available": self = .open
        case "offline": self = .closed
        case "sold": self = .soldOut
        case "reserved": self = .reserved
        default: self = .unknown
        }
    }

    public var canRegister: Bool { self == .open || self == .unknown }
}

public struct EventSource: Hashable, Sendable, Codable {
    public let url: URL
    public let posterAsset: String
    public let logoAsset: String
    public let registrationStatus: String
    public let contactEmail: String
    public let importedAt: String
}
