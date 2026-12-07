import SwiftUI
import HawkstopKit

/// Home carousel card from the Hawkstop MVP Figma ("Component 2"): poster with date and bookmark, then title,
/// organizer, place, time, the organizer's logo and "View details".
struct HomeEventCard: View {
    @Environment(EventStore.self) private var store
    let event: CampusEvent
    let open: () -> Void

    private var isSaved: Bool { store.savedIDs.contains(event.id) }

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 0) {
                EventPoster(event: event, maxPixelSize: 480)
                    .frame(width: 218, height: 131)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(alignment: .topLeading) { dateBadge.padding(8) }
                    .padding([.top, .horizontal], 9)
                    .allowsHitTesting(false)

                VStack(alignment: .leading, spacing: 0) {
                    Text(event.title)
                        .font(.openSans(size: 16, weight: .bold))
                        .foregroundStyle(HawkstopColors.textPrimary)
                        .lineLimit(1)
                    Text(event.hostSummary)
                        .font(.openSans(size: 13, weight: .bold))
                        .foregroundStyle(HomeEventCard.accent(for: event.organizer.id))
                        .lineLimit(1)
                        .padding(.top, 6)
                    detailRow(icon: "card-map-pin", text: place).padding(.top, 3)
                    detailRow(icon: "card-clock", text: time).padding(.top, 3)
                    Spacer(minLength: 0)
                    HStack(alignment: .bottom) {
                        HostLogos(event: event, size: 28)
                        Spacer(minLength: 8)
                        Text("View details")
                            .font(.openSans(size: 13, weight: .semibold))
                            .foregroundStyle(HawkstopColors.textPrimary)
                            .padding(.bottom, 2)
                    }
                }
                .padding(.top, 15).padding(.leading, 14).padding(.trailing, 13).padding(.bottom, 8)
            }
            .frame(width: 237, height: 289, alignment: .topLeading)
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(HomeEventCard.surface)
                    .shadow(color: .black.opacity(0.04), radius: 2, y: 4)
                    .shadow(color: Color(hex: 0x505588).opacity(0.06), radius: 15, y: 8)
            }
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(HomeEventCardButtonStyle())
        .overlay(alignment: .topTrailing) { bookmark.padding(17) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(event.title), \(event.hostSummary), \(place), \(time)")
        .accessibilityHint("Opens event details")
        .accessibilityAction(named: isSaved ? "Unsave" : "Save") { store.toggleSave(event) }
    }

    private var dateBadge: some View {
        VStack(spacing: -1) {
            Text(event.startDate.formatted(.dateTime.day().locale(Locale(identifier: "en_CA"))))
                .font(.openSans(size: 18, weight: .bold))
            Text(event.startDate.formatted(.dateTime.month(.abbreviated).locale(Locale(identifier: "en_CA"))).uppercased())
                .font(.openSans(size: 12, weight: .medium, relativeTo: .caption))
        }
        .foregroundStyle(HawkstopColors.laurierPurpleLight)
        .frame(width: 45, height: 45)
        .background(.white.opacity(0.94), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityHidden(true)
    }

    private var bookmark: some View {
        Button { store.toggleSave(event) } label: {
            Image(isSaved ? "card-bookmark-saved" : "card-bookmark")
                .frame(width: 30, height: 30)
                .background(.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isSaved ? "Unsave \(event.title)" : "Save \(event.title)")
        .sensoryFeedback(.selection, trigger: isSaved)
    }

    private func detailRow(icon: String, text: String) -> some View {
        HStack(spacing: 5) {
            if icon == "card-map-pin" { HomeCardLocationPin(color: HawkstopColors.textSecondary) }
            else {
                Image(icon).renderingMode(.template)
                    .foregroundStyle(HawkstopColors.textSecondary)
                    .frame(width: 16, height: 16)
            }
            Text(text)
                .font(.openSans(size: 13, weight: .bold))
                .foregroundStyle(HawkstopColors.textSecondary)
                .lineLimit(1)
        }
    }

    /// The first part of a listed address ("Multi-purpose room (MPR), 103 Darling…" → "Multi-purpose room (MPR)").
    private var place: String {
        if !event.venue.hasPhysicalLocation && event.venue.latitude == nil {
            return event.venue.name.localizedCaseInsensitiveContains("online") ? "Online" : event.venue.name
        }
        return event.shortPlace
    }

    private var time: String {
        let calendar = Calendar.current
        let day = calendar.isDateInToday(event.startDate) ? "Today"
            : calendar.isDateInTomorrow(event.startDate) ? "Tomorrow"
            : calendar.isDateInYesterday(event.startDate) ? "Yesterday"
            : event.startDate.formatted(.dateTime.weekday(.wide))
        if event.isTimeTBA { return "\(day) · Time TBA" }
        if event.isAllDay { return "\(day) · All day" }
        let clock = event.startDate.formatted(.dateTime.hour().minute())
            .brandSpacing.replacingOccurrences(of: " ", with: "").lowercased()
        return "\(day) \(clock)"
    }

    /// White in light mode, the app's card surface in dark mode.
    private static let surface = HawkstopColors.dynamic(light: .white, dark: UIColor(Color(hex: 0x2A2A2A)))

    /// Organizer names take one of the design's accent colors, stable per organizer. Each has a lighter dark-mode
    /// partner so the names stay readable on dark cards and rows.
    static func accent(for organizerID: String) -> Color {
        let hash = organizerID.unicodeScalars.reduce(UInt32(5381)) { ($0 &* 33) &+ $1.value }
        return accentPalette[Int(hash % UInt32(accentPalette.count))]
    }

    private static let accentPalette: [Color] = [
        (0xFF8A00, 0xFFA640), (0x0082E0, 0x5CB8FF), (0xA05EB5, 0xD0A2EC), (0x8F993E, 0xC5D06E),
        (0xE0457B, 0xFF85AE), (0x00A39A, 0x3FD9CD), (0x25358D, 0x9AA8FF),
    ].map { HawkstopColors.dynamic(light: UIColor(Color(hex: $0.0)), dark: UIColor(Color(hex: $0.1))) }
}

/// A tap opens the event. The system button highlight was outlining the poster on a long press.
private struct HomeEventCardButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onTapGesture { configuration.trigger() }
    }
}

/// The horizontally scrolling row of cards above the For You / Following / Saved picker.
struct HomeEventCardRow: View {
    let events: [CampusEvent]
    let open: (CampusEvent) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 16) {
                ForEach(events) { event in HomeEventCard(event: event) { open(event) } }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4).padding(.bottom, 28)
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollClipDisabled()
    }
}

/// Saved events as the compact list-row card, scrolling sideways with the next card peeking in.
struct HomeCompactCardRow: View {
    let events: [CampusEvent]
    let open: (CampusEvent) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 12) {
                ForEach(events) { event in
                    HomeEventListRow(event: event) { open(event) }
                        .containerRelativeFrame(.horizontal) { width, _ in
                            events.count == 1 ? width - 32 : width - 64
                        }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4).padding(.bottom, 28)
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollClipDisabled()
    }
}
