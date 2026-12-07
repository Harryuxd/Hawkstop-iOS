import Foundation
import HawkstopKit

/// The campus the whole app is filtered to, chosen from the Home header.
enum HomeCampus: String, CaseIterable, Identifiable {
    case all = "All campuses", brantford = "Brantford", waterloo = "Waterloo", milton = "Milton"
    var id: Self { self }

    /// University-wide organizers ("Laurier", or no campus) belong to every campus.
    func includes(_ organizer: Organizer) -> Bool {
        guard self != .all else { return true }
        let named = HomeCampus.allCases.dropFirst().contains { organizer.campus.localizedCaseInsensitiveContains($0.rawValue) }
        return !named || organizer.campus.localizedCaseInsensitiveContains(rawValue)
    }

    /// Whether an event belongs on this campus's feeds.
    /// Varsity games belong to their team's campus (the Sports tab still lists every game). An organizer with no campus of its own
    /// ("Laurier", "External", a faculty) takes the campus its club name, venue or Laurier building points to;
    /// only events with no campus clue at all, such as online sessions, show everywhere.
    func includes(_ event: CampusEvent) -> Bool {
        guard self != .all else { return true }
        if event.athletics != nil { return (HomeCampus(rawValue: event.organizer.campus) ?? .waterloo) == self }
        let campuses = Self.campuses(of: event)
        return campuses.isEmpty || campuses.contains(self)
    }

    private static let named: [HomeCampus] = [.brantford, .waterloo, .milton]

    static func campuses(of event: CampusEvent) -> Set<HomeCampus> {
        let fromOrganizer = mentioned(in: event.organizer.campus)
        if !fromOrganizer.isEmpty { return fromOrganizer }
        let fromName = mentioned(in: event.organizer.name)
        if !fromName.isEmpty { return fromName }
        let venue = event.venue
        let fromVenue = mentioned(in: [venue.city, venue.streetAddress, venue.name].joined(separator: " "))
        if !fromVenue.isEmpty { return fromVenue }
        // Kitchener venues (the music faculty's recital spaces, the downtown campus) are Waterloo's.
        if [venue.city, venue.streetAddress, venue.name].contains(where: { $0.localizedCaseInsensitiveContains("Kitchener") }) { return [.waterloo] }
        if let place = LaurierPlaces.find(in: [venue.name, venue.streetAddress, event.buildingName])?.place,
           let campus = HomeCampus(rawValue: place.campus) { return [campus] }
        return []
    }

    private static func mentioned(in text: String) -> Set<HomeCampus> {
        Set(named.filter { text.localizedCaseInsensitiveContains($0.rawValue) })
    }
}
