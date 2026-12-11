import Foundation

public enum AttendanceMode: String, Codable, CaseIterable, Sendable { case inPerson = "In person", virtual = "Virtual" }

/// Another organization listed as hosting an event alongside its lead host.
public struct EventDraftHost: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public init(id: String, name: String) { self.id = id; self.name = name }
}

/// The campus-specific form, also retained alongside locally created events for editing.
public struct EventDraft: Codable, Hashable, Sendable, Identifiable {
    public var id = UUID().uuidString
    public var title = ""
    public var description = ""
    public var branch: CampusBranch = .residence
    public var campuses: [String] = ["Brantford"]
    public var attendance: [AttendanceMode] = [.inPerson]
    public var requiresRSVP = false
    public var start: Date
    public var end: Date
    public var venueName = ""
    public var address = ""
    public var room = ""
    /// The chosen place's map pin. Optional so drafts saved before pins were kept still decode.
    public var latitude: Double?
    public var longitude: Double?
    public var virtualLink = ""
    public var tags: [String] = []
    public var categories: [EventCategory] = [.campus]
    public var registrationLink = ""
    public var audience = "All students"
    public var whatToBring = ""
    /// Preset items such as OneCard or Laptop. Optional so drafts saved before presets existed still decode.
    public var bringItems: [String]?
    public var instagramLink = ""
    public var templateID = "checker"
    /// Relative to Application Support/Hawkstop/created-posters, never a container-specific absolute path.
    public var posterFilename: String?
    public var pexelsPhoto: PexelsPhoto?
    /// Optional council or affinity group hosting the event.
    public var organizerID: String?
    public var organizerName: String?
    /// Co-hosts after the lead host. Optional so drafts saved before collaborations still decode.
    public var coHosts: [EventDraftHost]?

    public init(now: Date = .now) {
        start = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 900).rounded(.up) * 900)
        end = start.addingTimeInterval(3600)
    }

    public var validationErrors: [String] {
        var errors: [String] = []
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { errors.append("Add an event name.") }
        if description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { errors.append("Add a description.") }
        if end <= start { errors.append("End must be after start.") }
        if !branch.supportsManualCreation { errors.append("Choose Residence Experience or LOCUS.") }
        if organizerID?.isEmpty != false || organizerName?.isEmpty != false { errors.append("Choose who’s hosting.") }
        if campuses.isEmpty { errors.append("Select at least one campus.") }
        if attendance.isEmpty { errors.append("Select an attendance type.") }
        if attendance.contains(.inPerson) && venueName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { errors.append("Choose a location.") }
        if attendance.contains(.virtual) && Self.webURL(virtualLink) == nil { errors.append("Add a valid virtual link.") }
        if requiresRSVP && Self.webURL(registrationLink) == nil { errors.append("Add a registration link for RSVP.") }
        for (name, value) in [("registration", registrationLink), ("Instagram", instagramLink)] where !value.isEmpty && Self.webURL(value) == nil {
            errors.append("Enter a valid \(name) URL beginning with https:// or http://.")
        }
        if tags.isEmpty { errors.append("Select at least one event tag.") }
        if categories.isEmpty { errors.append("Select an event category.") }
        if audiences.isEmpty { errors.append("Select a target audience.") }
        return errors
    }

    public static let allStudents = "All students"
    public static let audienceGroups = ["Residence students", "First-year students", "Upper-year students", "Graduate students", "LOCUS / FYLP participants"]
    public static let allCampuses = ["Brantford", "Waterloo", "Milton"]
    public static let bringPresets = ["OneCard", "Laptop", "Notebook & pen", "Water bottle", "Cash", "Athletic wear"]

    /// Audience groups the event targets. `All students` stands for every group, and is stored as that one phrase.
    public var audiences: [String] {
        get {
            let trimmed = audience.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed == Self.allStudents { return Self.audienceGroups }
            return trimmed.components(separatedBy: ", ").filter { !$0.isEmpty }
        }
        set {
            let chosen = Self.audienceGroups.filter(newValue.contains)
            audience = chosen.count == Self.audienceGroups.count ? Self.allStudents : chosen.joined(separator: ", ")
        }
    }

    public static func webURL(_ text: String) -> URL? {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              ["https", "http"].contains(url.scheme?.lowercased() ?? ""), let host = url.host, !host.isEmpty else { return nil }
        return url
    }

    static func initials(_ name: String) -> String {
        let initials = name.split(whereSeparator: { !$0.isLetter }).compactMap(\.first).map(String.init).joined().uppercased()
        return String(initials.prefix(3))
    }

    public func event(posterURL: URL?) -> CampusEvent {
        let hostName = organizerName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasCustomHost = hostName?.isEmpty == false && organizerID?.isEmpty == false
        let abbr: String = {
            if let hostName, hasCustomHost {
                let initials = hostName.split(whereSeparator: { !$0.isLetter }).compactMap(\.first).map(String.init).joined().uppercased()
                if initials.count >= 2 { return String(initials.prefix(3)) }
            }
            switch branch {
            case .residence: return "RE"
            case .locus: return "LO"
            default: return "WL"
            }
        }()
        let organizer = Organizer(
            id: hasCustomHost ? organizerID! : "campus-branch-" + branch.rawValue,
            name: hasCustomHost ? hostName! : branch.title,
            abbreviation: abbr,
            department: branch.title,
            campus: campuses.joined(separator: ", ")
        )
        let physical = attendance.contains(.inPerson)
        let venue = CampusVenue(id: "created-venue-" + id, name: physical ? venueName : "Online", streetAddress: physical ? address : "Online", city: campuses.first ?? "",
                                latitude: physical ? latitude : nil, longitude: physical ? longitude : nil)
        var event = CampusEvent(id: "created-" + id, title: title.trimmingCharacters(in: .whitespacesAndNewlines), subtitle: organizer.name,
            description: description, category: categories.first ?? .campus, startDate: start, endDate: end,
            venue: venue, buildingName: venue.name, roomNumber: room.isEmpty ? nil : room, organizer: organizer,
            attendeeCount: 0, priceLabel: "", ticketURL: Self.webURL(registrationLink), tags: tags, hawkPoints: 0)
        event.calendarBranch = branch
        event.additionalCategories = Array(categories.dropFirst())
        event.remotePosterURL = posterURL
        event.authoredDetails = self
        if let coHosts, !coHosts.isEmpty {
            event.collaborators = [EventHost(organizer: organizer, logoURL: nil)] + coHosts.map { host in
                EventHost(organizer: Organizer(id: host.id, name: host.name, abbreviation: Self.initials(host.name), department: "", campus: ""), logoURL: nil)
            }
        }
        return event
    }
}
