import SwiftUI
import HawkstopKit

/// Organizer identity is independent of whether the organizer has an upcoming event.
struct OrganizerMark: View {
    let profile: OrganizerProfile?
    let event: CampusEvent?
    var size: CGFloat = 64

    var body: some View {
        if let program = ResidenceProgramsDirectory.program(id: profile?.organizer.id ?? event?.organizer.id ?? "") {
            ResidenceProgramBadge(program: program, size: size)
        } else {
            Group {
                if let url = profile?.logoURL, event?.usesAthleticsShield != true {
                    RemoteImage(url: url, maxPixelSize: 200, contentMode: .fill) { fallback }
                } else { fallback }
            }
            .frame(width: size, height: size)
            .organizerLogoCrop(for: event, background: .white)
            .accessibilityHidden(true)
        }
    }

    /// A co-host's event carries the lead organizer's logo, so it's only used when this organizer leads it.
    @ViewBuilder private var fallback: some View {
        if let event, profile == nil || event.organizer.id == profile?.id { EventOrganizerLogo(event: event) }
        else if let organizer = profile?.organizer ?? event?.organizer { OrganizerFallbackLogo(organizer: organizer) }
    }
}

/// An organizer with no logo of its own: the gold leaf for Laurier offices and faculties, the Students' Union mark for clubs.
struct OrganizerFallbackLogo: View {
    let organizer: Organizer

    var body: some View {
        if organizer.usesLaurierLeaf { LaurierLeafBadge() }
        else { RemoteTeamLogo(url: nil, fallback: CampusBranch.studentsUnion.asset) }
    }
}
