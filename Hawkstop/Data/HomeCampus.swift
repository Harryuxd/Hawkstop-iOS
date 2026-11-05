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
}
