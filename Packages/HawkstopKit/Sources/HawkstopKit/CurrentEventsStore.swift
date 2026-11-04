import Foundation

/// A read-only snapshot of current events from the calendar embedded by Laurier SU.
public enum CurrentEventsStore {
    public static func events() throws -> [CampusEvent] {
        guard let url = Bundle.module.url(forResource: "current-events", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([Record].self, from: Data(contentsOf: url)).map { row in
            let organizer = Organizer(id: row.organizerID, name: row.organizer,
                abbreviation: String(row.organizer.prefix(2)).uppercased(), department: "Laurier student club", campus: row.city)
            let venue = CampusVenue(id: "rubric-venue-\(row.latitude)-\(row.longitude)", name: row.venueName,
                streetAddress: row.venueAddress, city: row.city, latitude: row.latitude, longitude: row.longitude)
            var event = CampusEvent(id: row.id, title: row.title, subtitle: row.organizer, description: row.description,
                category: EventCategory(rawValue: row.category) ?? .campus, startDate: row.startDate, endDate: row.endDate,
                venue: venue, buildingName: row.venueName, roomNumber: nil, organizer: organizer,
                attendeeCount: 0, priceLabel: row.price, ticketURL: URL(string: row.sourceURL), tags: row.tags,
                hawkPoints: 0, source: EventSource(url: URL(string: row.sourceURL)!, posterAsset: row.posterAsset,
                    logoAsset: row.logoAsset, registrationStatus: row.registrationStatus,
                    contactEmail: row.contactEmail, importedAt: row.importedAt))
            event.additionalCategories = (row.categories ?? []).compactMap(EventCategory.init(rawValue:)).filter { $0 != event.category }
            event.calendarBranch = row.calendarBranch.flatMap(CampusBranch.init(rawValue:)) ?? .studentsUnion
            return event
        }
    }

    private struct Record: Decodable {
        let id, title, description, category: String
        let startDate, endDate: Date
        let venueName, venueAddress, city: String
        let latitude, longitude: Double
        let organizer, organizerID, price: String
        let posterAsset, logoAsset, sourceURL, registrationStatus, contactEmail, importedAt: String
        let tags: [String]
        let categories: [String]?
        let calendarBranch: String?
    }
}
