import Foundation

public enum EventCategory: String, CaseIterable, Identifiable, Sendable, Hashable, Codable {
    case academic = "Academic & Career", arts = "Arts & Culture", athletics = "Athletics"
    case social = "Social & Greek Life", workshops = "Workshops", hobbies = "Hobbies"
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

public struct Organizer: Identifiable, Hashable, Sendable, Codable {
    public let id: String
    public let name: String
    public let abbreviation: String
    public let department: String
    public let campus: String
}

public struct CampusEvent: Identifiable, Hashable, Sendable, Codable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let description: String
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

    /// Useful labels only; source placeholders never become visible event tags.
    public var displayTags: [String] {
        var seen = Set<String>()
        let labels = categories.map(\.rawValue) + tags
        return labels.compactMap { value in
            let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = text.lowercased()
            guard !text.isEmpty, !["other", "others", "uncategorized"].contains(key), seen.insert(key).inserted else { return nil }
            return text
        }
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
