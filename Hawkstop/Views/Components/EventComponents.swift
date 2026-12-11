import SwiftUI
import HawkstopKit

public struct EventPoster: View {
    let event: CampusEvent
    let maxPixelSize: Int

    /// `maxPixelSize` bounds the decoded poster; rows use the default, the detail hero asks for more.
    public init(event: CampusEvent, maxPixelSize: Int = 300) {
        self.event = event
        self.maxPixelSize = maxPixelSize
    }

    public var body: some View {
        ZStack {
            if let effect = event.liveShaderEffect {
                MetalLiveShaderView(effect: effect)
            } else if let url = event.remotePosterURL, url.isAnimatedPoster {
                AnimatedPosterImage(url: url)
            } else if let url = event.remotePosterURL {
                GeometryReader { geometry in
                    RemoteImage(url: url, maxPixelSize: maxPixelSize) { PosterPlaceholder(event: event) }
                        .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                }
            } else if event.calendarBranch == .athletics && event.source != nil {
                AthleticsMatchupPoster(event: event)
            } else if let source = event.source, !source.posterAsset.hasPrefix("branch-") {
                GeometryReader { geometry in
                    Image(source.posterAsset)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                }
            } else {
                PosterPlaceholder(event: event)
            }
        }
        .clipped()
        .accessibilityLabel(event.title)
    }
}

/// No poster: the Students’ Union logo for its events, otherwise the Laurier leaf on purple.
struct PosterPlaceholder: View {
    let event: CampusEvent
    private var isStudentsUnion: Bool { event.calendarBranch == .studentsUnion || event.organizer.isStudentsUnion }
    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            Group {
                if isStudentsUnion {
                    Image("su-poster").resizable().scaledToFit().padding(side * 0.08)
                } else {
                    Image("laurier-leaf").renderingMode(.template).resizable().scaledToFit()
                        .foregroundStyle(HawkstopColors.laurierGold)
                        .padding(side * 0.24)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .background(isStudentsUnion ? HawkstopColors.studentsUnion : HawkstopColors.laurierPurple)
        .accessibilityHidden(true)
    }
}

public struct AvatarStack: View {
    let count: Int

    public init(count: Int) {
        self.count = count
    }

    public var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: -10) {
                ForEach(0..<3) { index in
                    FAIcon(.user, size: 13, color: .white)
                        .frame(width: 28, height: 28)
                        .background([HawkstopColors.violet, HawkstopColors.laurierPurple, HawkstopColors.orange][index], in: Circle())
                        .overlay(Circle().stroke(HawkstopColors.background, lineWidth: 2))
                }
            }.accessibilityHidden(true)
            Text("\(count)+ interested").font(.brand(.caption)).foregroundStyle(HawkstopColors.textSecondary)
        }
    }
}

/// Shared 95-point event poster used by every event list.
struct EventRowPoster: View {
    let event: CampusEvent
    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            EventPoster(event: event)
                .frame(width: 95, height: 95)
                .overlay(alignment: .top) {
                    if !event.isAllDay, !event.isTimeTBA, let minutes = EventCountdown.minutes(until: event.startDate, now: context.date) {
                        HStack(spacing: 4) {
                            FAIcon(.clock, size: 11, color: .white)
                            Text("in \(minutes) \(minutes == 1 ? "min" : "mins")")
                                .font(.brand(size: 11, weight: .semibold, design: .rounded))
                        }
                        .foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 4)
                        .background(HawkstopColors.laurierRed)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 11))
                .overlay(RoundedRectangle(cornerRadius: 11).stroke(HawkstopColors.cardStroke, lineWidth: 0.7))
        }.frame(width: 95, height: 95)
    }
}

struct OutlinedCategoryChip: View {
    let category: EventCategory
    var compact = false
    var body: some View {
        HStack(spacing: compact ? 5 : 7) {
            FAIcon(category.faIcon, size: compact ? 11 : 17, color: category.tint)
                .frame(width: compact ? 14 : 22)
            Text(category.rawValue).font(compact ? .brand(.caption2, weight: .medium) : .brand(.subheadline, weight: .medium))
                .foregroundStyle(HawkstopColors.textPrimary).lineLimit(1)
        }
        .padding(.horizontal, compact ? 8 : 12).padding(.vertical, compact ? 4 : 8)
        .overlay(RoundedRectangle(cornerRadius: compact ? 8 : 14).strokeBorder(HawkstopColors.cardStroke, lineWidth: 1))
    }
}

/// Native list row matching `OrganizerEventRow` (71pt rounded poster, title, time · place meta, host),
/// while keeping the paid-only price badge, event tags, and Save/Share swipe actions.
public struct EventRow: View {
    @Environment(EventStore.self) private var store
    @State private var sharing = false
    let event: CampusEvent
    let horizontalInset: CGFloat
    let swipeActionsEnabled: Bool
    let scrollsTags: Bool
    let open: () -> Void

    public init(event: CampusEvent, horizontalInset: CGFloat = 20, swipeActionsEnabled: Bool = true, scrollsTags: Bool = true, open: @escaping () -> Void) {
        self.event = event
        self.horizontalInset = horizontalInset
        self.swipeActionsEnabled = swipeActionsEnabled
        self.scrollsTags = scrollsTags
        self.open = open
    }
    private var isSaved: Bool { store.savedIDs.contains(event.id) }
    private var timeText: String {
        if let started = event.startedLabel() { return started }
        if Calendar.current.isDateInToday(event.startDate) {
            if event.isAllDay { return "Today, All day" }
            if event.isTimeTBA { return "Today, Time TBA" }
            return "Today, " + event.startDate.formatted(date: .omitted, time: .shortened).brandSpacing
        }
        if Calendar.current.isDateInTomorrow(event.startDate) {
            if event.isAllDay { return "Tomorrow, All day" }
            if event.isTimeTBA { return "Tomorrow, Time TBA" }
            return "Tomorrow, " + event.startDate.formatted(date: .omitted, time: .shortened).brandSpacing
        }
        let day = event.startDate.formatted(.dateTime.month(.abbreviated).day())
        if event.isAllDay { return day + ", All day" }
        if event.isTimeTBA { return day + ", Time TBA" }
        return day + ", " + event.startDate.formatted(date: .omitted, time: .shortened).brandSpacing
    }
    public var body: some View {
        if swipeActionsEnabled {
            row
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button { store.toggleSave(event) } label: { Label(isSaved ? "Unsave" : "Save", menuSymbol: isSaved ? "bookmark.slash" : "bookmark") }.tint(HawkstopColors.laurierGold)
                    Button { sharing = true } label: { Label("Share", menuSymbol: "square.and.arrow.up") }.tint(HawkstopColors.skyBlue)
                }
                .accessibilityAction(named: isSaved ? "Unsave" : "Save") { store.toggleSave(event) }
                .accessibilityAction(named: "Share") { sharing = true }
                .sheet(isPresented: $sharing) { EventShareSheet(event: event) }
                .sensoryFeedback(.selection, trigger: isSaved)
        } else { row }
    }
    private var row: some View {
        Button(action: open) {
            HStack(alignment: .top, spacing: 12) {
                EventPoster(event: event)
                    .frame(width: 71, height: 71)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(event.title)
                            .font(.appFont(size: 15.5, weight: .semibold, relativeTo: .subheadline))
                            .foregroundStyle(HawkstopColors.textPrimary)
                            .lineLimit(scrollsTags ? 2 : 1)
                            .multilineTextAlignment(.leading)
                        if let price = event.paidPriceLabel {
                            Spacer(minLength: 4)
                            Text(price)
                                .font(.appFont(size: 12, weight: .bold, relativeTo: .caption))
                                .lineLimit(1)
                                .foregroundStyle(HawkstopColors.textSecondary)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(HawkstopColors.cardStroke, lineWidth: 1))
                        }
                    }
                    HStack(spacing: 3.5) {
                        FAIcon(.calendar, size: 11, color: HawkstopColors.textSecondary).frame(width: 12, height: 12)
                        Text(timeText).layoutPriority(1)
                        TrendingSavesMeta(eventID: event.id)
                        if !event.shortPlace.isEmpty {
                            Text("·")
                            EventPlaceIcon(event: event, color: HawkstopColors.textSecondary)
                            Text(event.shortPlace)
                        }
                    }
                    .font(.appFont(size: 12.85, weight: .medium, relativeTo: .caption))
                    .foregroundStyle(HawkstopColors.textSecondary)
                    .lineLimit(1)
                    HStack(spacing: 4) {
                        HostLogos(event: event, size: 16)
                        Text(event.hostSummary)
                            .font(.appFont(size: 13, weight: .medium, relativeTo: .footnote))
                            .lineLimit(1)
                    }
                    .foregroundStyle(HawkstopColors.textSecondary)
                    if !event.displayTags.isEmpty {
                        if scrollsTags {
                            EventTagRow(tags: event.displayTags)
                                .padding(.top, 2)
                        } else {
                            FittingTagRowLayout(spacing: 5) {
                                ForEach(event.displayTags.prefix(4), id: \.self) {
                                    EventTagChip(tag: $0).clipped()
                                }
                            }
                            // Chips that don't fit are parked at the trailing edge, where they'd otherwise draw at their minimum size.
                            .clipped()
                            .padding(.top, 2)
                            .accessibilityElement().accessibilityLabel("Tags: " + event.displayTags.joined(separator: ", "))
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .contentShape(Rectangle())
            .compositingGroup()
            .opacity(event.isUpcoming() ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .listRowSeparator(.visible, edges: .bottom)
        .listRowSeparatorTint(HawkstopColors.divider)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 10, leading: horizontalInset, bottom: 10, trailing: horizontalInset))
    }
}

/// Category filter capsule matching Luma "Browse by Category" pattern
public struct CategoryPillView: View {
    let title: String
    let icon: FontAwesomeIcon
    let tint: Color
    let isSelected: Bool
    let action: () -> Void

    public init(title: String, icon: FontAwesomeIcon, tint: Color, isSelected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.tint = tint
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                FAIcon(icon, size: 14, color: isSelected ? (tint == HawkstopColors.laurierGold ? .black : .white) : tint)
                Text(title)
                    .font(.brand(size: 14, weight: .semibold))
                    .foregroundStyle(isSelected ? (tint == HawkstopColors.laurierGold ? .black : .white) : HawkstopColors.textPrimary)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 3)
        }
        .hawkstopGlassButton(tint: isSelected ? tint : .primary, prominent: isSelected, shape: .capsule)
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}

/// Campus / City Card matching Luma "Cities >" pattern
public struct CampusVenueCard: View {
    let name: String
    let subtitle: String
    let icon: FontAwesomeIcon
    let gradientColors: [Color]
    let action: () -> Void

    public init(name: String, subtitle: String, icon: FontAwesomeIcon, gradientColors: [Color], action: @escaping () -> Void) {
        self.name = name
        self.subtitle = subtitle
        self.icon = icon
        self.gradientColors = gradientColors
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                LinearGradient(colors: gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing)
                    .frame(width: 175, height: 130)

                // Top landmark badge
                VStack {
                    HStack {
                        FAIcon(icon, size: 14, color: .white)
                            .frame(width: 32, height: 32)
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().stroke(.white.opacity(0.2), lineWidth: 1))
                        Spacer()
                    }
                    Spacer()
                }
                .padding(12)

                // Bottom title & subtitle
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.brand(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.brand(.caption2))
                        .foregroundStyle(.white.opacity(0.8))
                }
                .padding(12)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(HawkstopColors.cardStroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// Source team marks replace a missing game poster without inventing event artwork.
struct AthleticsMatchupPoster: View {
    let event: CampusEvent
    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            ZStack {
                LinearGradient(colors: [HawkstopColors.laurierPurple, .black], startPoint: .topLeading, endPoint: .bottomTrailing)
                VStack(spacing: side * 0.05) {
                    HStack(spacing: side * 0.08) {
                        TeamLogo(asset: TeamLogoAsset.laurier, url: event.remoteLogoURL, size: side * 0.32)
                        Text("vs").font(.brand(size: side * 0.12, weight: .bold)).foregroundStyle(.white.opacity(0.7))
                        TeamLogo(asset: event.athletics.flatMap { TeamLogoAsset.name(for: $0.opponent) },
                                 url: event.remoteOpponentLogoURL, size: side * 0.32)
                    }
                    if side > 150 {
                        let sport = event.athletics?.sport ?? event.subtitle
                        HStack(spacing: 8) {
                            Image(systemName: SportSymbol.name(for: sport))
                                .font(.system(size: max(16, side * 0.045), weight: .semibold))
                                .accessibilityHidden(true)
                            Text(sport).font(.brand(.headline)).lineLimit(2)
                        }
                        .foregroundStyle(.white)
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .environment(\.colorScheme, .dark)
        }
    }
}

/// Organizer logos are always circles; a square club logo fills the circle.
struct RemoteTeamLogo: View {
    let url: URL?
    let fallback: String
    var body: some View {
        Group {
            if let url {
                RemoteImage(url: url, maxPixelSize: 160, contentMode: .fill) { fallbackImage }
            } else { fallbackImage }
        }
        .background(.white, in: Circle())
        .clipShape(Circle())
    }
    @ViewBuilder private var fallbackImage: some View {
        if fallback.isEmpty { FAIcon(.shield, size: 20, color: HawkstopColors.textSecondary) }
        else if fallback == CampusBranch.athletics.asset { Image(fallback).resizable().scaledToFit().padding(3) }
        else if fallback == CampusBranch.studentsUnion.asset { StudentsUnionLogo() }
        else { Image(fallback).resizable().scaledToFill() }
    }
}

/// The Students' Union lettering runs to the edges of its blue square, so a circle would clip it: it sits a little
/// smaller on a matching blue.
struct StudentsUnionLogo: View {
    var body: some View {
        Image(CampusBranch.studentsUnion.asset).resizable().scaledToFill()
            .scaleEffect(0.8)
            .background(Color(red: 37 / 255, green: 53 / 255, blue: 141 / 255))
    }
}

/// A collaboration's hosts as overlapping circles; a solo event shows its organizer's logo.
struct HostLogos: View {
    let event: CampusEvent
    var size: CGFloat
    var body: some View {
        if event.isCollaboration {
            HStack(spacing: -size * 0.35) {
                ForEach(event.hosts.prefix(3)) { host in
                    RemoteTeamLogo(url: host.logoURL, fallback: event.calendarBranch.asset)
                        .frame(width: size, height: size)
                        .overlay(Circle().strokeBorder(HawkstopColors.background, lineWidth: max(1, size * 0.08)))
                }
            }
            .accessibilityHidden(true)
        } else {
            EventOrganizerLogo(event: event).frame(width: size, height: size).organizerLogoCrop(for: event)
        }
    }
}

extension CampusEvent {
    var usesAthleticsShield: Bool { calendarBranch == .athletics }

    /// Non-nil only when the event has a paid price, since most campus events are free.
    var paidPriceLabel: String? {
        let trimmed = priceLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        if lower.isEmpty || lower.contains("free") || lower == "$0" || lower == "$0.00" {
            return nil
        }
        return trimmed
    }
}

extension View {
    /// The athletics shield keeps its own outline; every other organizer logo crops to a circle on `background`.
    @ViewBuilder func organizerLogoCrop(for event: CampusEvent?, background: Color = .clear) -> some View {
        if event?.usesAthleticsShield == true {
            self
        } else {
            self.background(background, in: Circle()).clipShape(Circle())
        }
    }
}

struct EventOrganizerLogo: View {
    let event: CampusEvent
    var body: some View {
        if event.usesAthleticsShield {
            Image("laurier-shield").resizable().scaledToFit()
        } else if let program = ResidenceProgramsDirectory.program(id: event.organizer.id) {
            GeometryReader { proxy in
                ResidenceProgramBadge(program: program, size: min(proxy.size.width, proxy.size.height))
            }
        } else if event.calendarBranch == .laurier && event.remoteLogoURL == nil {
            LaurierLeafBadge()
        } else {
            RemoteTeamLogo(url: event.remoteLogoURL, fallback: event.source?.logoAsset ?? event.calendarBranch.asset)
        }
    }
}

/// The Laurier calendar's mark: a gold leaf on purple in dark mode, a purple leaf on gold in light mode.
struct LaurierLeafBadge: View {
    @Environment(\.colorScheme) private var colorScheme
    var body: some View {
        let dark = colorScheme == .dark
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            Image("laurier-leaf").renderingMode(.template).resizable().scaledToFit()
                .foregroundStyle(dark ? HawkstopColors.laurierGold : HawkstopColors.laurierPurple)
                .padding(side * 0.2)
                .frame(width: side, height: side)
                .background(dark ? HawkstopColors.laurierPurple : HawkstopColors.laurierGold, in: Circle())
                .overlay(Circle().strokeBorder(.white, lineWidth: 1))
                .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .accessibilityHidden(true)
    }
}

/// A campus calendar's mark in a white circle, or a rounded square tile in Discover; Laurier's is the leaf badge.
struct CampusBranchMark: View {
    let branch: CampusBranch
    var size: CGFloat
    var square = false
    var body: some View {
        if branch == .laurier {
            LaurierLeafBadge().frame(width: size, height: size)
        } else if square {
            logo.frame(width: size, height: size)
                .background(.white, in: RoundedRectangle(cornerRadius: size * 0.2))
                .clipShape(RoundedRectangle(cornerRadius: size * 0.2))
        } else {
            logo.frame(width: size, height: size)
                .background(.white, in: Circle()).clipShape(Circle())
        }
    }
    /// The Golden Hawks wordmark is wide and transparent, so it sits inset on the white tile instead of being cropped.
    @ViewBuilder private var logo: some View {
        if branch == .athletics {
            Image(branch.asset).resizable().scaledToFit().padding(size * 0.14)
        } else if branch == .studentsUnion {
            StudentsUnionLogo()
        } else {
            Image(branch.asset).resizable().scaledToFill()
        }
    }
}
