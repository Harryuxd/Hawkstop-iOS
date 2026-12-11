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

    @ViewBuilder private var fallback: some View {
        if let event { EventOrganizerLogo(event: event) }
        else {
            Circle()
                .fill(HawkstopColors.laurierPurple.opacity(0.12))
                .overlay(FAIcon(.users, size: size * 0.4, color: HawkstopColors.laurierPurple))
        }
    }
}
