import SwiftUI
import HawkstopKit

/// Variant C: Apple Sports' bold hero and scoreboard rows, FotMob's day strip (with game-day dots)
/// and collapsible sport cards, styled with Hawkstop's own surfaces and Laurier colours.
struct HybridSportsView: View {
    @Environment(EventStore.self) private var store
    let board: SportsBoard
    let isLoading: Bool
    let open: (CampusEvent) -> Void
    @State private var day = Calendar.current.startOfDay(for: .now)
    @State private var collapsed: Set<String> = []
    @State private var hasChosenDay = false

    var body: some View {
        let groups = SportsBoard.groups(board.on(day), followed: store.followedIDs)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if isLoading && board.isEmpty {
                    SkeletonBlock(cornerRadius: 26).frame(height: 210)
                } else if let next = board.nextUp() {
                    NextUpCard(fixture: next, record: board.record(for: next)) { open(next.event) }
                }
                SportsDayStrip(selection: Binding(get: { day }, set: { day = $0; hasChosenDay = true }), gameDays: board.gameDays, showsDots: true, tint: HawkstopColors.textPrimary)
                    .padding(.horizontal, -20)
                if isLoading && groups.isEmpty {
                    VStack(spacing: 0) { ForEach(0..<3, id: \.self) { _ in FixtureRowSkeleton() } }
                        .padding(.horizontal, 16).overlay(RoundedRectangle(cornerRadius: 22).stroke(HawkstopColors.cardStroke, lineWidth: 1))
                } else if groups.isEmpty {
                    empty
                } else {
                    ForEach(groups) { group in sportCard(group) }
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 96)
        }
        .scrollIndicators(.hidden)
        .background { CampusBackground() }
        .toolbar(.hidden, for: .navigationBar)
        .task(id: board.gameDays.count) {
            if !hasChosenDay { day = board.defaultDay }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Golden Hawks").font(.brand(.largeTitle, weight: .bold)).accessibilityAddTraits(.isHeader)
                Text("Laurier Athletics · Scores & schedule").font(.brand(.subheadline)).foregroundStyle(HawkstopColors.textSecondary)
            }
            Spacer()
            ProfileAvatar(size: 36)
        }.padding(.top, 8)
    }

    private var empty: some View {
        VStack(spacing: 12) {
            Text(Calendar.current.isDateInToday(day) ? "No games today" : "No games this day").font(.brand(.headline))
            if let next = board.nextGameDay(after: day) {
                Button("Next game day: \(SportsBoard.relativeDay(next))") {
                    withAnimation { day = next; hasChosenDay = true }
                }.hawkstopGlassButton(tint: HawkstopColors.laurierGold, prominent: true)
            }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 36).overlay(RoundedRectangle(cornerRadius: 22).stroke(HawkstopColors.cardStroke, lineWidth: 1))
    }

    private func sportCard(_ group: SportGroup) -> some View {
        let isCollapsed = collapsed.contains(group.id)
        let followed = store.followedIDs.contains(group.id)
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    withAnimation(.snappy) { if isCollapsed { collapsed.remove(group.id) } else { collapsed.insert(group.id) } }
                } label: {
                    HStack(spacing: 10) {
                        FASymbol(SportSymbol.name(for: group.sport)).foregroundStyle(HawkstopColors.laurierGold).frame(width: 22)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(group.sport).font(.brand(.headline)).foregroundStyle(HawkstopColors.textPrimary)
                            if let record = board.records[group.id], !record.isEmpty {
                                Text("Season \(record.text)").font(.brand(.caption)).foregroundStyle(HawkstopColors.textSecondary).monospacedDigit()
                            }
                        }
                        Spacer()
                        FASymbol("chevron.up").font(.brand(.caption, weight: .bold)).foregroundStyle(HawkstopColors.textSecondary)
                            .rotationEffect(.degrees(isCollapsed ? 180 : 0))
                    }.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(isCollapsed ? "Shows games" : "Hides games")
                Button { store.toggleFollow(group.organizer) } label: {
                    FASymbol(followed ? "star.fill" : "star").foregroundStyle(followed ? HawkstopColors.laurierGold : HawkstopColors.textSecondary)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(followed ? "Unfollow \(group.sport)" : "Follow \(group.sport)")
            }
            .padding(.leading, 16).padding(.trailing, 8).frame(minHeight: 58)
            if !isCollapsed {
                Divider().overlay(HawkstopColors.divider)
                ForEach(group.fixtures) { game in
                    HybridRow(fixture: game) { open(game.event) }
                    if game.id != group.fixtures.last?.id { Divider().overlay(HawkstopColors.divider).padding(.horizontal, 16) }
                }
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(HawkstopColors.cardStroke, lineWidth: 1))
        .sensoryFeedback(.selection, trigger: followed)
    }
}

/// Apple Sports–weight matchup hero for the next Laurier game.
private struct NextUpCard: View {
    let fixture: SportsFixture
    let record: SportsRecord?
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            VStack(spacing: 14) {
                HStack {
                    Label("Next up", symbol: "bolt.fill").font(.brand(.caption, weight: .bold)).textCase(.uppercase).tracking(1)
                        .foregroundStyle(HawkstopColors.laurierGold)
                    Spacer()
                    Text(fixture.sport).font(.brand(.caption, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                }
                if fixture.fixture.isMeet {
                    HStack(spacing: 14) {
                        TeamLogo(asset: fixture.meetAsset, url: fixture.laurierLogo, size: 60)
                        Text(fixture.opponent).font(.brand(.title3, weight: .bold)).foregroundStyle(.white).multilineTextAlignment(.leading)
                        Spacer()
                    }
                } else {
                    HStack {
                        team("Laurier", asset: TeamLogoAsset.laurier, url: fixture.laurierLogo, detail: record?.text)
                        Spacer()
                        VStack(spacing: 4) {
                            Text(fixture.dayLabel).font(.brand(.subheadline, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
                            Text(fixture.timeLabel).font(.brand(size: 30, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                                .lineLimit(1).minimumScaleFactor(0.6)
                        }
                        Spacer()
                        team(fixture.opponent, asset: fixture.opponentAsset, url: fixture.opponentLogo, detail: nil)
                    }
                }
                HStack(spacing: 6) {
                    FASymbol("mappin.and.ellipse")
                    Text(fixture.event.buildingName).lineLimit(1)
                    Spacer()
                    FixtureContext(fixture: fixture)
                    if fixture.event.ticketURL != nil {
                        Text("Tickets").font(.brand(.caption, weight: .bold)).foregroundStyle(.black)
                            .padding(.horizontal, 10).padding(.vertical, 5).background(HawkstopColors.laurierGold, in: Capsule())
                    }
                }.font(.brand(.caption)).foregroundStyle(.white.opacity(0.75))
            }
            .padding(18)
            .background(LinearGradient(colors: [Color(hex: 0x4B1B9C), HawkstopColors.laurierPurple, Color(hex: 0x14002E)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 26))
            .overlay(RoundedRectangle(cornerRadius: 26).stroke(.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Next up: \(fixture.sport), Laurier versus \(fixture.opponent), \(fixture.dayLabel) \(fixture.timeLabel), \(fixture.event.buildingName)")
        .accessibilityHint("Opens game details")
    }

    private func team(_ name: String, asset: String?, url: URL?, detail: String?) -> some View {
        VStack(spacing: 6) {
            TeamLogo(asset: asset, url: url, size: 60)
            Text(name).font(.brand(.subheadline, weight: .semibold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            if let detail { Text(detail).font(.brand(.caption)).foregroundStyle(.white.opacity(0.65)).monospacedDigit() }
        }.frame(width: 96)
    }
}

/// Compact scoreboard row: Laurier left, bold score or time centre, winner emphasised.
private struct HybridRow: View {
    let fixture: SportsFixture
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                if fixture.fixture.isMeet {
                    TeamLogo(asset: fixture.meetAsset, url: fixture.laurierLogo, size: 34)
                    Text(fixture.opponent).font(.brand(.subheadline, weight: .semibold)).foregroundStyle(HawkstopColors.textPrimary).lineLimit(2)
                    Spacer()
                    Text(fixture.statusLabel).font(.brand(.subheadline, weight: .semibold)).foregroundStyle(HawkstopColors.textSecondary)
                } else {
                    HStack(spacing: 8) {
                        TeamLogo(asset: fixture.meetAsset, url: fixture.laurierLogo, size: 34)
                        Text("Laurier").font(.brand(.subheadline, weight: .semibold)).foregroundStyle(HawkstopColors.textPrimary).lineLimit(1)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    VStack(spacing: 2) {
                        if let result = fixture.result {
                            HStack(spacing: 6) {
                                Text(result.teamScore).opacity(result.outcome == .loss ? 0.5 : 1)
                                Text("–").foregroundStyle(HawkstopColors.textSecondary)
                                Text(result.opponentScore).opacity(result.outcome == .win ? 0.5 : 1)
                            }
                            .font(.brand(size: 22, weight: .heavy, design: .rounded)).monospacedDigit()
                            .foregroundStyle(HawkstopColors.textPrimary)
                            Text(result.outcome == .win ? "Win" : result.outcome == .loss ? "Loss" : "Tie")
                                .font(.brand(.caption2, weight: .bold)).textCase(.uppercase)
                                .foregroundStyle(result.outcome == .win ? Color.green : HawkstopColors.textSecondary)
                        } else {
                            Text(fixture.statusLabel).font(.brand(.headline)).foregroundStyle(HawkstopColors.textPrimary).lineLimit(1).minimumScaleFactor(0.7)
                            FixtureContext(fixture: fixture, font: .brand(.caption2)).foregroundStyle(HawkstopColors.textSecondary)
                        }
                    }.frame(width: 96)
                    HStack(spacing: 8) {
                        Text(fixture.opponent).font(.brand(.subheadline, weight: .semibold)).foregroundStyle(HawkstopColors.textPrimary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                        TeamLogo(asset: fixture.opponentAsset, url: fixture.opponentLogo, size: 34)
                    }.frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(fixture.result.map { "\(fixture.sport). Laurier \($0.teamScore), \(fixture.opponent) \($0.opponentScore), final" }
                            ?? "\(fixture.sport). Laurier versus \(fixture.opponent), \(fixture.statusLabel), \(fixture.context)")
    }
}
