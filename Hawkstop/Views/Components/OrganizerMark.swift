import SwiftUI
import HawkstopKit

/// Organizer identity is independent of whether the organizer has an upcoming event.
struct OrganizerMark: View {
    let profile: OrganizerProfile?
    let event: CampusEvent?
    var size: CGFloat = 64

    var body: some View {
        Group {
            if let url = profile?.logoURL {
                RemoteImage(url: url, maxPixelSize: 200, contentMode: .fit) { fallback }
            } else { fallback }
        }
        .frame(width: size, height: size)
        .background(.white, in: RoundedRectangle(cornerRadius: size * 0.25))
        .clipShape(RoundedRectangle(cornerRadius: size * 0.25))
        .accessibilityHidden(true)
    }

    @ViewBuilder private var fallback: some View {
        if let event { EventOrganizerLogo(event: event) }
        else {
            RoundedRectangle(cornerRadius: size * 0.25)
                .fill(HawkstopColors.laurierPurple.opacity(0.12))
                .overlay(FAIcon(.users, size: size * 0.4, color: HawkstopColors.laurierPurple))
        }
    }
}
