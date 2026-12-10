import Foundation

public enum AttendanceMode: String, Codable, CaseIterable, Sendable { case inPerson = "In person", virtual = "Virtual" }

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

    public init(now: Date = .now) {
        start = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 900).rounded(.up) * 900)
        end = start.addingTimeInterval(3600)
    }

    public var validationErrors: [String] {
        var errors: [String] = []
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { errors.append("Add an event name.") }
        if description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { errors.append("Add a description.") }
        if end <= start { errors.append("End must be after start.") }
        if ![CampusBranch.residence, .locus].contains(branch) { errors.append("Choose Residence or LOCUS / FYLP.") }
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

    public func event(posterURL: URL?) -> CampusEvent {
        let organizer = Organizer(id: "campus-branch-" + branch.rawValue, name: branch.title, abbreviation: branch == .residence ? "RE" : "LF", department: branch.title, campus: campuses.joined(separator: ", "))
        let physical = attendance.contains(.inPerson)
        let venue = CampusVenue(id: "created-venue-" + id, name: physical ? venueName : "Online", streetAddress: physical ? address : "Online", city: campuses.first ?? "",
                                latitude: physical ? latitude : nil, longitude: physical ? longitude : nil)
        var event = CampusEvent(id: "created-" + id, title: title.trimmingCharacters(in: .whitespacesAndNewlines), subtitle: branch.title,
            description: description, category: categories.first ?? .campus, startDate: start, endDate: end,
            venue: venue, buildingName: venue.name, roomNumber: room.isEmpty ? nil : room, organizer: organizer,
            attendeeCount: 0, priceLabel: "", ticketURL: Self.webURL(registrationLink), tags: tags, hawkPoints: 0)
        event.calendarBranch = branch
        event.additionalCategories = Array(categories.dropFirst())
        event.remotePosterURL = posterURL
        event.authoredDetails = self
        return event
    }
}
