import SwiftUI
import HawkstopKit

/// Variant B, after FotMob: a light match list driven by a day strip, with collapsible sport cards
/// and home-team-first rows. The "Home games" pill takes the place of FotMob's Live filter.
struct MatchListSportsView: View {
    @Environment(EventStore.self) private var store
    @Environment(USportsStore.self) private var usports
    let board: SportsBoard
    let isLoading: Bool
    let open: (CampusEvent) -> Void
    @State private var day = Calendar.current.startOfDay(for: .now)
    @State private var collapsed: Set<String> = []
    @State private var hasChosenDay = false
    @State private var homeOnly = false
    @State private var pickingDate = false
    @State private var route: GameRoute?
    @State private var conference: String? = "OUA"

    var body: some View {
        let games = board.on(day).filter { !homeOnly || $0.fixture.side == .home }
        let groups = SportsBoard.groups(games, followed: store.followedIDs)
        VStack(spacing: 0) {
            header
            SportsWeekCalendar(selection: Binding(get: { day }, set: { day = $0; hasChosenDay = true }), gameDays: board.gameDays)
                .background(Color(.systemBackground))
                .overlay(alignment: .bottom) { Divider() }
            ScrollView {
                LazyVStack(spacing: 14) {
                    if isLoading && games.isEmpty {
                        card { ForEach(0..<3, id: \.self) { _ in FixtureRowSkeleton().padding(.horizontal, 16) } }
                    } else if groups.isEmpty {
                        empty
                    } else {
                        ForEach(Array(groups.enumerated()), id: \.element.id) { offset, group in
                            sportCard(group)
                            if offset == 0 && groups.count > 1 { hideAllButton(groups) }
                        }
                    }
                    around
                }.padding(.horizontal, 12).padding(.top, 14).padding(.bottom, 96)
                .scrollsToTopOnTabReselection()
            }
            .background(Color(.systemGroupedBackground))
            .refreshable { await store.refresh(force: true) }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task(id: board.gameDays.count) {
            if !hasChosenDay { day = board.defaultDay }
        }
        .sheet(isPresented: $pickingDate) {
            NavigationStack {
                DatePicker("Match day", selection: $day, displayedComponents: .date)
                    .datePickerStyle(.graphical).padding()
                    .navigationTitle("Choose a day").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { pickingDate = false; hasChosenDay = true } } }
            }
            .presentationDetents([.medium])
        }
        .navigationDestination(item: $route) { GameDetailView(route: $0, style: .matchList, open: open) }
        .task(id: day) {
            while !Task.isCancelled {
                await usports.loadScoreboard(day)
                #if DEBUG
                if route == nil, let game = USportsStore.debugGame(usports.games(on: day)) { route = GameRoute(game: game) }
                #endif
                guard Calendar.current.isDateInToday(day) else { return }
                try? await Task.sleep(for: .seconds(60))
            }
        }
        .onChange(of: day) { _, value in
            let start = Calendar.current.startOfDay(for: value)
            if start != value { day = start }
        }
    }

    private func select(_ fixture: SportsFixture) {
        Task {
            if usports.game(for: fixture) == nil { await usports.loadScoreboard(fixture.start) }
            if let game = usports.game(for: fixture) { route = GameRoute(game: game, fixture: fixture) } else { open(fixture.event) }
        }
    }

    /// The rest of the day's U SPORTS slate as FotMob-style league cards.
    @ViewBuilder private var around: some View {
        let sections = AroundSection.build(usports.games(on: day) ?? [], conference: conference)
        HStack {
            Text("Around U SPORTS").font(.brand(.title3, weight: .bold)).accessibilityAddTraits(.isHeader)
            Spacer()
            ConferenceFilter(conference: $conference)
        }.padding(.top, 10).padding(.horizontal, 4)
        if usports.games(on: day) == nil && usports.loadingDays.contains(day) {
            card { ForEach(0..<3, id: \.self) { _ in FixtureRowSkeleton().padding(.horizontal, 16) } }
        } else if sections.isEmpty {
            card {
                Text(usports.failedDays.contains(day) ? "Couldn't reach usports.ca. Pull to try again." : "No other games this day")
                    .font(.brand(.subheadline)).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 24)
            }
        }
        ForEach(sections) { section in
            let isCollapsed = collapsed.contains("usports-" + section.id)
            card {
                Button {
                    withAnimation(.snappy) { if isCollapsed { collapsed.remove("usports-" + section.id) } else { collapsed.insert("usports-" + section.id) } }
                } label: {
                    HStack(spacing: 10) {
                        FASymbol(SportSymbol.name(for: section.sport)).foregroundStyle(.secondary).frame(width: 22)
                        Text(section.sport).font(.brand(.headline))
                        Text(conference ?? "U SPORTS").font(.brand(.subheadline)).foregroundStyle(.secondary)
                        Spacer()
                        FASymbol("chevron.up").font(.brand(.caption, weight: .bold)).foregroundStyle(.secondary).rotationEffect(.degrees(isCollapsed ? 180 : 0))
                    }
                    .padding(.horizontal, 16).frame(minHeight: 52).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(isCollapsed ? "Shows games" : "Hides games")
                if !isCollapsed {
                    Divider()
                    ForEach(section.games) { game in
                        Button { route = GameRoute(game: game) } label: { AroundMatchRow(game: game) }.buttonStyle(.plain)
                        if game.id != section.games.last?.id { Divider().padding(.leading, 16) }
                    }
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            HStack(spacing: 10) {
                Image("laurier-shield").resizable().scaledToFit().frame(height: 34).accessibilityHidden(true)
                Text("Sports").font(.brand(size: 30, weight: .bold)).foregroundStyle(.primary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer()
            HStack(spacing: 6) {
                GameDayStaffButton(tint: .primary)
                Button { homeOnly.toggle() } label: {
                    HStack(spacing: 6) {
                        Circle().fill(homeOnly ? Color.green : Color.secondary.opacity(0.5)).frame(width: 8, height: 8)
                        Text("Home").font(.brand(.subheadline, weight: .semibold))
                    }
                    .padding(.horizontal, 12).frame(height: 34)
                    .background(Color(.systemBackground), in: Capsule())
                    .overlay(Capsule().stroke(Color(.separator)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Home games only").accessibilityAddTraits(homeOnly ? .isSelected : [])
                Button { pickingDate = true } label: {
                    Text("\(Calendar.current.component(.day, from: day))").font(.brand(.caption, weight: .bold))
                        .frame(width: 24, height: 22)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(.primary, lineWidth: 1.5))
                        .overlay(alignment: .top) { Rectangle().fill(.primary).frame(height: 4).clipShape(.rect(topLeadingRadius: 4, topTrailingRadius: 4)) }
                        .frame(width: 40, height: 34)
                }
                .buttonStyle(.plain).accessibilityLabel("Choose a day")
            }
            .padding(5)
            .background(Color(.secondarySystemBackground), in: Capsule())
        }
        .padding(.horizontal, 18).padding(.vertical, 8)
        .background(Color(.systemBackground))
        .sensoryFeedback(.selection, trigger: homeOnly)
    }

    private var empty: some View {
        VStack(spacing: 12) {
            FASymbol("calendar.badge.exclamationmark").font(.brand(.largeTitle)).foregroundStyle(.secondary)
            Text(homeOnly ? "No home games this day" : "No Golden Hawks games this day").font(.brand(.headline))
            if let next = board.nextGameDay(after: day) {
                Button("Go to \(SportsBoard.relativeDay(next))") { day = next; hasChosenDay = true }
                    .buttonStyle(.bordered).tint(.primary)
            }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 48)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
    }

    private func hideAllButton(_ groups: [SportGroup]) -> some View {
        let allCollapsed = groups.allSatisfy { collapsed.contains($0.id) }
        return Button {
            withAnimation(.snappy) { collapsed = allCollapsed ? [] : Set(groups.map(\.id)) }
        } label: {
            HStack(spacing: 6) {
                Text(allCollapsed ? "Show all" : "Hide all").font(.brand(.headline))
                FASymbol(allCollapsed ? "chevron.down" : "chevron.up").font(.brand(.caption, weight: .bold))
            }
            .padding(.horizontal, 24).frame(height: 44)
            .background(Color(.tertiarySystemFill), in: Capsule())
        }.buttonStyle(.plain)
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0, content: content)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
    }

    private func sportCard(_ group: SportGroup) -> some View {
        let isCollapsed = collapsed.contains(group.id)
        return card {
            Button {
                withAnimation(.snappy) { if isCollapsed { collapsed.remove(group.id) } else { collapsed.insert(group.id) } }
            } label: {
                HStack(spacing: 10) {
                    FASymbol(SportSymbol.name(for: group.sport)).foregroundStyle(HawkstopColors.laurierPurple)
                        .frame(width: 22)
                    Text(group.title).font(.brand(.headline))
                    if store.followedIDs.contains(group.id) { FASymbol("star.fill").font(.brand(.caption)).foregroundStyle(HawkstopColors.laurierGold) }
                    Spacer()
                    if let record = board.records[group.id], !record.isEmpty {
                        Text(record.text).font(.brand(.subheadline)).foregroundStyle(.secondary).monospacedDigit()
                    }
                    FASymbol("chevron.up").font(.brand(.caption, weight: .bold)).foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isCollapsed ? 180 : 0))
                }
                .padding(.horizontal, 16).frame(minHeight: 52).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(group.title), \(group.fixtures.count) \(group.fixtures.count == 1 ? "game" : "games")")
            .accessibilityHint(isCollapsed ? "Shows games" : "Hides games")
            if !isCollapsed {
                Divider()
                ForEach(group.fixtures) { game in
                    MatchListRow(fixture: game, state: usports.game(for: game).map { ScoreState(game: $0, live: usports.live(for: $0)) }) { select(game) }
                    if game.id != group.fixtures.last?.id { Divider().padding(.leading, 16) }
                }
            }
        }
    }
}

/// Home team first, as in FotMob. Laurier sits right when it is the visitor.
private struct MatchListRow: View {
    let fixture: SportsFixture
    var state: ScoreState?
    let open: () -> Void
    private var laurierFirst: Bool { fixture.fixture.side != .away }

    var body: some View {
        Button(action: open) {
            Group {
                if fixture.fixture.isMeet {
                    HStack(spacing: 12) {
                        TeamLogo(asset: fixture.meetAsset, url: fixture.laurierLogo, size: 30)
                        Text(fixture.opponent).font(.brand(.subheadline, weight: .medium)).lineLimit(2)
                        Spacer()
                        Text(fixture.statusLabel).font(.brand(.subheadline, weight: .semibold)).foregroundStyle(.secondary)
                    }
                } else {
                    HStack(spacing: 10) {
                        Text(laurierFirst ? "Laurier" : fixture.opponent).font(.brand(.subheadline, weight: .medium))
                            .lineLimit(1).frame(maxWidth: .infinity, alignment: .trailing)
                        TeamLogo(asset: laurierFirst ? TeamLogoAsset.laurier : fixture.opponentAsset, url: laurierFirst ? fixture.laurierLogo : fixture.opponentLogo, size: 28)
                        center.frame(width: 64)
                        TeamLogo(asset: laurierFirst ? fixture.opponentAsset : TeamLogoAsset.laurier, url: laurierFirst ? fixture.opponentLogo : fixture.laurierLogo, size: 28)
                        Text(laurierFirst ? fixture.opponent : "Laurier").font(.brand(.subheadline, weight: .medium))
                            .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .overlay(alignment: .bottomTrailing) {
                if fixture.event.ticketURL != nil, fixture.result == nil {
                    FASymbol("ticket").font(.brand(.caption2)).foregroundStyle(.secondary).padding(6).accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    @ViewBuilder private var center: some View {
        if fixture.result == nil, let state, let pair = state.laurierScores {
            VStack(spacing: 1) {
                Text(laurierFirst ? "\(pair.us) - \(pair.them)" : "\(pair.them) - \(pair.us)")
                    .font(.brand(.headline)).monospacedDigit().foregroundStyle(state.isLive ? Color.red : Color.primary)
                Text(state.isLive ? state.shortStatus : "FT").font(.brand(.caption2, weight: .semibold))
                    .foregroundStyle(state.isLive ? Color.red : Color.secondary).lineLimit(1)
            }
        } else if let result = fixture.result {
            VStack(spacing: 1) {
                Text(laurierFirst ? "\(result.teamScore) - \(result.opponentScore)" : "\(result.opponentScore) - \(result.teamScore)")
                    .font(.brand(.headline)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                Text("FT").font(.brand(.caption2, weight: .semibold)).foregroundStyle(.secondary)
            }
        } else {
            Text(fixture.hasStarted && !Calendar.current.isDateInToday(fixture.start) ? fixture.timeLabel : fixture.statusLabel)
                .font(.brand(.subheadline, weight: .semibold)).multilineTextAlignment(.center)
                .lineLimit(2).minimumScaleFactor(0.7)
        }
    }

    private var label: String {
        var text = "\(fixture.sport). " + (laurierFirst ? "Laurier versus \(fixture.opponent)" : "\(fixture.opponent) versus Laurier")
        if let result = fixture.result { text += ", final, Laurier \(result.teamScore), \(fixture.opponent) \(result.opponentScore)" }
        else { text += ", \(fixture.statusLabel)" }
        return text
    }
}
