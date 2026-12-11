import SwiftUI
import HawkstopKit

struct EventDetailMetadata: View {
    let event: CampusEvent
    private var venue: CampusVenue { event.mapVenue }
    var body: some View {
        if venue.hasPhysicalLocation {
            VenueMapPreview(venue: venue, height: 190, interactive: true)
        } else {
            Text(event.buildingName).font(.appFont(.subheadline)).foregroundStyle(.white.opacity(0.68))
        }
    }
}

/// Compact date and location facts below the host, following the supplied reference.
struct EventDetailFacts: View {
    @Environment(VenueMapStore.self) private var maps
    @Environment(\.openURL) private var openURL
    let event: CampusEvent
    private let eventTimeZone = TimeZone(identifier: "America/Toronto")!

    private var venue: CampusVenue { event.mapVenue }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center, spacing: 14) {
                factIcon("calendar")
                VStack(alignment: .leading, spacing: 5) {
                    Text(format(event.startDate, .dateTime.weekday(.wide).month(.abbreviated).day()))
                        .font(.appFont(.subheadline, weight: .semibold))
                    Text(timeLabel).font(.appFont(.subheadline)).foregroundStyle(.white.opacity(0.68))
                }
            }.accessibilityElement(children: .combine)

            Button {
                if isOnline { if let url = onlineURL { openURL(url) } }
                else { maps.openDirections(to: venue) }
            } label: {
                HStack(alignment: .center, spacing: 14) {
                    factIcon(isOnline ? "video.fill" : "mappin.and.ellipse")
                    VStack(alignment: .leading, spacing: 5) {
                        Text(isOnline ? "Online" : event.shortPlace)
                            .font(.appFont(.subheadline, weight: .semibold))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(isOnline ? onlineSubtitle : locationSubtitle)
                            .font(.appFont(.subheadline)).foregroundStyle(.white.opacity(0.68))
                        if !isOnline, let room = roomLine {
                            Text(room).font(.appFont(.caption)).foregroundStyle(.white.opacity(0.6))
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isOnline ? onlineURL == nil : !venue.hasPhysicalLocation)
            .foregroundStyle(.white)
            .accessibilityLabel(isOnline ? "Online, \(onlineSubtitle)" : roomUnknown ? "\(event.shortPlace), \(locationSubtitle)" : "\(venue.streetAddress), \(venue.city)")
            .accessibilityHint(isOnline ? "Opens the link for this online event" : roomUnknown ? "" : "Opens walking directions in Apple Maps")

            if !isOnline, roomUnknown, let url = askHostURL {
                Button { openURL(url) } label: {
                    Label("Ask the host where", symbol: "envelope.fill")
                        .font(.appFont(.subheadline, weight: .semibold))
                        .padding(.horizontal, 14).frame(minHeight: 40)
                        .detailSurface(cornerRadius: 20)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .padding(.leading, 46)
                .accessibilityHint("Emails the organizer to ask which room this is in")
            }
        }
    }

    /// Campus-only listings (common from the Students' Union) point at the middle of campus, so there is nowhere to send people.
    private var roomUnknown: Bool { event.placeholderCampus != nil && event.describedPlace == nil }

    private var askHostURL: URL? {
        guard let email = event.source?.contactEmail.trimmingCharacters(in: .whitespacesAndNewlines), !email.isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = email
        let day = format(event.startDate, .dateTime.weekday(.wide).month(.abbreviated).day())
        let fields = [
            ("subject", "Where is \(event.title)?"),
            ("body", "Hi! I'm interested in \(event.title) on \(day). The listing only says \(event.placeholderCampus ?? "Laurier") campus. Which building and room is it in?\n\nThanks!"),
        ]
        // Titles like "Food & Friends" would otherwise split the query.
        components.percentEncodedQueryItems = fields.map { name, value in
            URLQueryItem(name: name, value: value.addingPercentEncoding(withAllowedCharacters: .alphanumerics))
        }
        return components.url
    }

    /// Online listings often repeat "Online" in every address field, so the row says how to get in instead.
    private var isOnline: Bool { event.isOnline }

    private var onlineURL: URL? { event.meetingURL ?? event.ticketURL ?? event.source?.url }

    private var onlineSubtitle: String {
        if let url = event.meetingURL {
            let service = event.meetingServiceName ?? "meeting"
            return url.path.localizedCaseInsensitiveContains("regist") ? "Register to get the \(service) link" : "Join on \(service)"
        }
        if event.ticketURL != nil, event.ticketURL != event.source?.url { return "Register to get the link" }
        return "Link on the event page"
    }

    private func factIcon(_ symbol: String) -> some View {
        FASymbol(symbol)
            .font(.appFont(size: 27, weight: .regular))
            .foregroundStyle(.white.opacity(0.42))
            .frame(width: 32)
            .accessibilityHidden(true)
    }

    private func format(_ date: Date, _ style: Date.FormatStyle) -> String {
        var style = style
        style.timeZone = eventTimeZone
        return date.formatted(style).brandSpacing
    }

    /// Shown only when the room isn't already part of the place name ("Room BA309" already says 309).
    private var roomLine: String? {
        guard let room = event.roomNumber ?? LaurierPlaces.room(in: event.venue, hints: [event.buildingName]).map({ "Room \($0)" }) else { return nil }
        let number = room.replacingOccurrences(of: "room", with: "", options: .caseInsensitive).trimmingCharacters(in: .whitespaces)
        return number.isEmpty || event.shortPlace.localizedCaseInsensitiveContains(number) ? nil : room
    }

    private var locationSubtitle: String {
        if event.placeholderCampus != nil {
            return event.describedPlace == nil ? "The host hasn't listed a room" : "Named in the event description"
        }
        let street = venue.streetAddress
        let city = venue.city == "Laurier" ? cityNamed(in: street + " " + venue.name) ?? venue.city : venue.city
        if street.isEmpty || street.caseInsensitiveCompare(venue.name) == .orderedSame {
            if let service = event.meetingServiceName, venue.name.localizedCaseInsensitiveCompare("online") == .orderedSame {
                return service
            }
            return addressRemainder(street.isEmpty ? venue.name : street) ?? city
        }
        if city.isEmpty || street.localizedCaseInsensitiveContains(city) { return street }
        return "\(street), \(city)"
    }

    /// Older imports stored the whole address as both the name and the street, then put the generic campus on the second line.
    private func addressRemainder(_ address: String) -> String? {
        var parts = address.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if parts.last?.caseInsensitiveCompare("Canada") == .orderedSame { parts.removeLast() }
        guard parts.count > 1 else { return nil }
        return parts.dropFirst().joined(separator: ", ")
    }

    private func cityNamed(in text: String) -> String? {
        ["Waterloo", "Brantford", "Milton"].first { text.localizedCaseInsensitiveContains($0) }
    }

    private var timeLabel: String {
        if event.isAllDay { return "All day" }
        if event.isTimeTBA { return "Time TBA" }
        let start = format(event.startDate, .dateTime.hour().minute())
        let zone = eventTimeZone.abbreviation(for: event.startDate) ?? "ET"
        guard event.endDate > event.startDate else { return "\(start) \(zone)" }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = eventTimeZone
        let end = calendar.isDate(event.startDate, inSameDayAs: event.endDate)
            ? format(event.endDate, .dateTime.hour().minute())
            : format(event.endDate, .dateTime.month(.abbreviated).day().hour().minute())
        return "\(start) – \(end) \(zone)"
    }
}

/// Details wrap tags in the About panel's surface; list rows scroll compact chips horizontally.
struct EventTagList: View {
    let tags: [String]
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(tags, id: \.self) { DetailTagChip(tag: $0).fixedSize() }
            }
            .padding(.vertical, 2)
        }
        .edgeToEdgeRow(inset: 24)
        .accessibilityLabel("Event tags")
    }
}

struct DetailTagChip: View {
    let tag: String
    /// Sized for list rows inside the event sheet.
    var compact = false
    var body: some View {
        let icon = EventCategory(rawValue: tag)?.faIcon ?? EventTag(rawValue: tag)?.faIcon ?? .icons
        HStack(spacing: compact ? 5 : 7) {
            FAIcon(icon, size: compact ? 10 : 13, color: .white).frame(width: compact ? 12 : 16)
            Text(tag).font(.appFont(compact ? .caption2 : .subheadline, weight: .medium)).foregroundStyle(.white.opacity(0.88)).lineLimit(1)
        }
        .padding(.horizontal, compact ? 8 : 12).padding(.vertical, compact ? 4 : 9)
        .detailSurface(cornerRadius: compact ? 9 : 14)
    }
}

struct EventTagRow: View {
    let tags: [String]
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                ForEach(tags, id: \.self) { EventTagChip(tag: $0).fixedSize() }
            }
            .padding(.vertical, 2)
            .padding(.horizontal, 1)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityLabel("Event tags")
    }
}

struct EventTagChip: View {
    let tag: String
    var body: some View {
        if let category = EventCategory(rawValue: tag) {
            OutlinedCategoryChip(category: category, compact: true)
        } else {
            HStack(spacing: 5) {
                FAIcon(EventTag(rawValue: tag)?.faIcon ?? .icons, size: 11, color: HawkstopColors.violet)
                Text(tag).font(.appFont(.caption2, weight: .medium)).foregroundStyle(HawkstopColors.textPrimary).lineLimit(1)
            }.padding(.horizontal, 8).padding(.vertical, 4)
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(HawkstopColors.cardStroke, lineWidth: 1))
        }
    }
}

/// Places one row of tag chips at their full natural height without slicing a chip mid-border at the trailing edge.
struct FittingTagRowLayout: Layout {
    var spacing: CGFloat = 5
    var minPartialWidth: CGFloat = 76

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let height = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
        let naturalWidth = subviews.enumerated().reduce(CGFloat(0)) { partial, item in
            partial + (item.offset > 0 ? spacing : 0) + item.element.sizeThatFits(.unspecified).width
        }
        return CGSize(width: proposal.width ?? naturalWidth, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (index, subview) in subviews.enumerated() {
            let ideal = subview.sizeThatFits(.unspecified)
            let remaining = bounds.maxX - x
            if index == 0 || ideal.width <= remaining {
                let width = min(ideal.width, max(0, remaining))
                subview.place(
                    at: CGPoint(x: x, y: bounds.minY),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: width, height: ideal.height)
                )
                x += width + spacing
            } else if remaining >= minPartialWidth {
                subview.place(
                    at: CGPoint(x: x, y: bounds.minY),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: remaining, height: ideal.height)
                )
                x = bounds.maxX + spacing
            } else {
                subview.place(
                    at: CGPoint(x: bounds.maxX, y: bounds.minY),
                    anchor: .topLeading,
                    proposal: .zero
                )
            }
        }
    }
}

struct TagFlowLayout: Layout {
    var spacing: CGFloat = 5
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrangement(width: proposal.width ?? 330, subviews: subviews).size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrangement(width: bounds.width, subviews: subviews)
        for (index, point) in result.points.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: ProposedViewSize(subviews[index].sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))))
        }
    }
    private func arrangement(width: CGFloat, subviews: Subviews) -> (size: CGSize, points: [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        var points: [CGPoint] = []
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0 && x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing; rowHeight = max(rowHeight, size.height)
        }
        return (CGSize(width: width, height: y + rowHeight), points)
    }
}
