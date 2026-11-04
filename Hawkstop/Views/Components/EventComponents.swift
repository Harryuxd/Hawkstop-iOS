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
            if let url = event.remotePosterURL {
                GeometryReader { geometry in
                    RemoteImage(url: url, maxPixelSize: maxPixelSize) { sourcePoster }
                        .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                }
            } else if event.calendarBranch == .athletics && event.source != nil {
                AthleticsMatchupPoster(event: event)
            } else if event.remoteLogoURL != nil {
                OrganizationPosterFallback(event: event)
            } else if event.calendarBranch == .laurier && event.source != nil {
                sourcePoster
            } else if let source = event.source {
                GeometryReader { geometry in
                    Image(source.posterAsset)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                }
            } else {
                HawkPosterFallback()
            }
        }
        .clipped()
        .accessibilityLabel(event.title)
    }

    @ViewBuilder private var sourcePoster: some View {
        if event.calendarBranch == .laurier {
            GeometryReader { geometry in
                Image("laurier-wordmark").resizable().scaledToFit()
                    .padding(min(geometry.size.width, geometry.size.height) * 0.06)
                    .frame(width: geometry.size.width, height: geometry.size.height)
            }.background(.white)
        } else if let source = event.source {
            Image(source.posterAsset).resizable().scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(event.category.tint.opacity(0.18))
        } else { HawkPosterFallback() }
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
        .background(HawkstopColors.background, in: RoundedRectangle(cornerRadius: compact ? 8 : 14))
        .overlay(RoundedRectangle(cornerRadius: compact ? 8 : 14).stroke(HawkstopColors.cardStroke, lineWidth: 1))
    }
}

/// Native list row, including Save/Share reveal actions and a common category chip.
public struct EventRow: View {
    @Environment(EventStore.self) private var store
    @State private var sharing = false
    let event: CampusEvent
    let horizontalInset: CGFloat
    let swipeActionsEnabled: Bool
    let open: () -> Void

    public init(event: CampusEvent, horizontalInset: CGFloat = 20, swipeActionsEnabled: Bool = true, open: @escaping () -> Void) {
        self.event = event; self.horizontalInset = horizontalInset; self.swipeActionsEnabled = swipeActionsEnabled; self.open = open
    }
    private var isSaved: Bool { store.savedIDs.contains(event.id) }
    private var timeText: String {
        if event.isAllDay || event.isTimeTBA {
            return event.startDate.formatted(.dateTime.month(.abbreviated).day()) + (event.isAllDay ? ", All day" : ", Time TBA")
        }
        if Calendar.current.isDateInToday(event.startDate) { return "Today, " + event.startDate.formatted(date: .omitted, time: .shortened).brandSpacing }
        if Calendar.current.isDateInTomorrow(event.startDate) { return "Tomorrow, " + event.startDate.formatted(date: .omitted, time: .shortened).brandSpacing }
        return event.startDate.formatted(.dateTime.month(.abbreviated).day().hour().minute()).brandSpacing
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
            HStack(alignment: .top, spacing: 13) {
                EventRowPoster(event: event).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        if event.source != nil {
                            EventOrganizerLogo(event: event).frame(width: 14, height: 14)
                                .clipShape(RoundedRectangle(cornerRadius: 3))
                        }
                        Text(event.organizer.name).font(.brand(.caption)).foregroundStyle(HawkstopColors.textSecondary).lineLimit(1)
                        Spacer(minLength: 4)
                        if !event.priceLabel.isEmpty {
                            Text(event.priceLabel).font(.brand(.caption2, weight: .medium)).lineLimit(1)
                                .foregroundStyle(HawkstopColors.textSecondary)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(HawkstopColors.cardStroke, lineWidth: 1))
                        }
                    }
                    Text(event.title).font(.brand(.subheadline, weight: .bold)).foregroundStyle(HawkstopColors.textPrimary)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    HStack(spacing: 5) {
                        FAIcon(.clock, size: 12, color: HawkstopColors.textSecondary).frame(width: 13)
                        Text(timeText).font(.brand(.caption)).lineLimit(1)
                    }.foregroundStyle(HawkstopColors.textSecondary)
                    HStack(spacing: 5) {
                        FAOutlinePin(size: 13, color: HawkstopColors.textSecondary)
                        Text(event.buildingName).font(.brand(.caption)).lineLimit(1)
                    }.foregroundStyle(HawkstopColors.textSecondary)
                    EventTagRow(tags: event.displayTags)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(maxWidth: .infinity, minHeight: 95, alignment: .topLeading).contentShape(Rectangle())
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
                    if side > 150 { Text(event.subtitle).font(.brand(.headline)).foregroundStyle(.white).lineLimit(2) }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .environment(\.colorScheme, .dark)
        }
    }
}

struct RemoteTeamLogo: View {
    let url: URL?
    let fallback: String
    var body: some View {
        Group {
            if let url {
                RemoteImage(url: url, maxPixelSize: 160, contentMode: .fit) { fallbackImage }
            } else { fallbackImage }
        }.background(.white, in: RoundedRectangle(cornerRadius: 5))
    }
    @ViewBuilder private var fallbackImage: some View {
        if fallback.isEmpty { FAIcon(.shield, size: 20, color: HawkstopColors.textSecondary) }
        else { Image(fallback).resizable().scaledToFit() }
    }
}

struct EventOrganizerLogo: View {
    let event: CampusEvent
    var body: some View {
        if event.calendarBranch == .athletics {
            Image(TeamLogoAsset.laurier).resizable().scaledToFit().padding(2)
                .background(.white, in: RoundedRectangle(cornerRadius: 5))
        } else if event.calendarBranch == .laurier && event.remoteLogoURL == nil {
            LaurierLeafBadge()
        } else {
            RemoteTeamLogo(url: event.remoteLogoURL, fallback: event.source?.logoAsset ?? event.calendarBranch.asset)
        }
    }
}

/// No poster: rows fill the frame with the organizer's image; the detail hero keeps the logo with its name.
struct OrganizationPosterFallback: View {
    let event: CampusEvent
    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            if side <= 150 {
                RemoteImage(url: event.remoteLogoURL, maxPixelSize: 300, contentMode: .fill) { HawkPosterFallback() }
                    .frame(width: geometry.size.width, height: geometry.size.height).clipped()
            } else {
                VStack(spacing: 14) {
                    EventOrganizerLogo(event: event).frame(width: side * 0.55, height: side * 0.55)
                        .clipShape(RoundedRectangle(cornerRadius: side * 0.1))
                    Text(event.organizer.name).font(.brand(.headline)).multilineTextAlignment(.center).foregroundStyle(.white)
                    Text("Event poster unavailable").font(.brand(.caption)).foregroundStyle(.white.opacity(0.6))
                }.padding(8).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(LinearGradient(colors: [event.category.tint.opacity(0.4), HawkstopColors.laurierPurple], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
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

/// A campus calendar's mark on its white tile; Laurier's is the leaf badge.
struct CampusBranchMark: View {
    let branch: CampusBranch
    var size: CGFloat
    var body: some View {
        if branch == .laurier {
            LaurierLeafBadge().frame(width: size, height: size)
        } else {
            Image(branch.asset).resizable().scaledToFill().frame(width: size, height: size)
                .background(.white, in: RoundedRectangle(cornerRadius: size * 0.2)).clipShape(RoundedRectangle(cornerRadius: size * 0.2))
        }
    }
}

/// Nothing to show: the Golden Hawk on Laurier purple, or a purple hawk on gold in dark mode.
struct HawkPosterFallback: View {
    @Environment(\.colorScheme) private var colorScheme
    var body: some View {
        let dark = colorScheme == .dark
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            Image(TeamLogoAsset.laurier).renderingMode(dark ? .template : .original).resizable().scaledToFit()
                .foregroundStyle(HawkstopColors.laurierPurple)
                .frame(width: side * 0.62, height: side * 0.62)
                .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .background(dark ? HawkstopColors.laurierGold : HawkstopColors.laurierPurple)
        .accessibilityHidden(true)
    }
}
