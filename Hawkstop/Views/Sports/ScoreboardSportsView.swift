import SwiftUI
import HawkstopKit

/// Variant A, after Apple Sports: a dark, team-tinted scoreboard with Results / Today / Upcoming,
/// "My Teams" first, and oversized scores. Tinted Laurier purple the way Apple Sports tints by team colour.
struct ScoreboardSportsView: View {
    @Environment(EventStore.self) private var store
    @Environment(USportsStore.self) private var usports
    let board: SportsBoard
    let isLoading: Bool
    let open: (CampusEvent) -> Void
    @State private var tab = ScoreboardTab.today
    @State private var hasChosenTab = false
    @State private var bannerDismissed = false
    @State private var pager: GamePager?
    @State private var conference: String? = "OUA"
    @State private var filter = TeamFilter.all
    @State private var editingTeams = false

    private enum ScoreboardTab: String, CaseIterable, Identifiable {
        case results = "Results", today = "Today", upcoming = "Upcoming"
        var id: Self { self }
    }

    /// `team` holds one Laurier team's organizer ID.
    private enum TeamFilter: Hashable { case all, mine, team(String) }

    private var fixtures: [SportsFixture] {
        let all: [SportsFixture] = switch tab {
        case .results: board.results()
        case .today: board.on(.now)
        case .upcoming: board.upcoming()
        }
        switch filter {
        case .all: return all
        case .mine: return all.filter { store.followedIDs.contains($0.event.organizer.id) }
        case .team(let id): return all.filter { $0.event.organizer.id == id }
        }
    }

    /// Every Laurier team with a game this season, for the team menu and the My Teams editor.
    private var teams: [SportGroup] {
        SportsBoard.groups(board.fixtures, followed: []).sorted { $0.title < $1.title }
    }

    private var myTeams: [SportGroup] { teams.filter { store.followedIDs.contains($0.id) } }

    private var selectedTeam: SportGroup? {
        guard case .team(let id) = filter else { return nil }
        return teams.first { $0.id == id }
    }

    /// All teams leads with My Teams, then the rest by sport; a filtered list is grouped by sport only.
    private var listed: (followed: [SportsFixture], groups: [SportGroup]) {
        let fixtures = fixtures
        guard filter == .all else { return ([], SportsBoard.groups(fixtures, followed: [])) }
        return (fixtures.filter { store.followedIDs.contains($0.event.organizer.id) },
                SportsBoard.groups(fixtures.filter { !store.followedIDs.contains($0.event.organizer.id) }, followed: []))
    }

    private var aroundSections: [AroundSection] {
        let sections = AroundSection.build(usports.games(on: aroundDay) ?? [], conference: conference)
        let sports: [String] = switch filter {
        case .all: []
        case .mine: myTeams.map(\.sport)
        case .team: selectedTeam.map { [$0.sport] } ?? []
        }
        guard !sports.isEmpty else { return sections }
        let wanted = Set(sports.map { USportsStore.normalized(sport: $0) })
        return sections.filter { wanted.contains(USportsStore.normalized(sport: $0.sport)) }
    }

    /// The league day shown under Laurier's games: yesterday's results, today's slate, or tomorrow's.
    private var aroundDay: Date {
        let today = USportsStore.day(.now)
        switch tab {
        case .results: return Calendar.current.date(byAdding: .day, value: -1, to: today)!
        case .today: return today
        case .upcoming: return Calendar.current.date(byAdding: .day, value: 1, to: today)!
        }
    }

    var body: some View {
        let fixtures = fixtures
        let (followed, groups) = listed
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                if !bannerDismissed, let next = board.nextUp(), next.event.ticketURL != nil || next.fixture.side == .home { banner(next) }
                VStack(spacing: 0) {
                    tabs
                    if isLoading && fixtures.isEmpty {
                        ForEach(0..<4, id: \.self) { _ in FixtureRowSkeleton().padding(.horizontal, 16) }
                    } else if fixtures.isEmpty {
                        emptyState
                    } else {
                        if !followed.isEmpty {
                            section(title: "My Teams", symbol: "star.fill", organizer: nil, games: followed, showsDivider: !groups.isEmpty)
                        }
                        ForEach(groups) { group in
                            section(title: group.title, symbol: SportSymbol.name(for: group.sport), organizer: group.organizer, games: group.fixtures, showsDivider: group.id != groups.last?.id)
                        }
                    }
                }
                .padding(.bottom, 8)
                .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 26))
                .overlay(RoundedRectangle(cornerRadius: 26).stroke(.white.opacity(0.08)))
                around
            }
            .padding(.horizontal, 12).padding(.bottom, 96)
            .scrollsToTopOnTabReselection()
        }
        .scrollIndicators(.hidden)
        .refreshable { await store.refresh(force: true) }
        .background {
            LinearGradient(colors: [Color(hex: 0x4B1B9C), Color(hex: 0x24074F), Color(hex: 0x0E0322)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
        .environment(\.colorScheme, .dark)
        .toolbar(.hidden, for: .navigationBar)
        .task(id: board.gameDays.count) {
            if !hasChosenTab { tab = board.on(.now).isEmpty && !board.upcoming().isEmpty ? .upcoming : .today }
            #if DEBUG
            if let value = UserDefaults.standard.string(forKey: "HawkstopScoreboardTab"), let debugTab = ScoreboardTab(rawValue: value) { tab = debugTab }
            if let sport = UserDefaults.standard.string(forKey: "HawkstopSportsTeam"), let id = teams.first(where: { $0.sport.localizedCaseInsensitiveContains(sport) })?.id { filter = .team(id) }
            #endif
        }
        .sensoryFeedback(.selection, trigger: tab)
        .fullScreenCover(item: $pager) { GamePagerSheet(pager: $0, open: open) }
        .sheet(isPresented: $editingTeams) { MyTeamsEditor(teams: teams) }
        .sensoryFeedback(.selection, trigger: filter)
        .task(id: "\(tab)-\(filter)-\(board.gameDays.count)") {
            for sport in Set(fixtures.filter { !$0.fixture.isMeet }.map(\.sport)) { await usports.loadSchedule(sport: sport, on: .now) }
        }
        .task(id: aroundDay) {
            while !Task.isCancelled {
                await usports.loadScoreboard(aroundDay)
                if aroundDay != USportsStore.day(.now) { await usports.loadScoreboard(.now) }
                #if DEBUG
                if pager == nil, let back = UserDefaults.standard.string(forKey: "HawkstopOpenGameDaysAgo").flatMap(Int.init) {
                    let day = Calendar.current.date(byAdding: .day, value: -back, to: .now)!
                    await usports.loadScoreboard(day)
                    if let game = USportsStore.debugGame(usports.games(on: day)) { present(.league(GameRoute(game: game))) }
                }
                if pager == nil, let game = USportsStore.debugGame(usports.games(on: aroundDay)) { present(.league(GameRoute(game: game))) }
                if pager == nil, UserDefaults.standard.bool(forKey: "HawkstopOpenFixture"), let first = fixtures.first(where: { !Calendar.current.isDateInToday($0.start) && $0.start > .now.addingTimeInterval(86400 * 10) }) ?? fixtures.first { select(first) }
                #endif
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    private func select(_ fixture: SportsFixture) {
        present(item(for: fixture))
    }

    private func item(for fixture: SportsFixture) -> GameCardItem {
        if let game = usports.game(for: fixture) { return .league(GameRoute(game: game, fixture: fixture)) }
        return .laurier(fixture, board.record(for: fixture))
    }

    /// Opens the sheet on `item`, with every game on screen one swipe away.
    private func present(_ item: GameCardItem) {
        let (followed, groups) = listed
        var items = (followed + groups.flatMap(\.fixtures)).map(item(for:))
        items += aroundSections.flatMap(\.games).map { .league(GameRoute(game: $0)) }
        if !items.contains(where: { $0.id == item.id }) { items.insert(item, at: 0) }
        var seen = Set<String>()
        pager = GamePager(items: items.filter { seen.insert($0.id).inserted }, start: item.id)
    }

    @ViewBuilder private var around: some View {
        let sections = aroundSections
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Around U SPORTS").font(.brand(.title3, weight: .bold)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
                    Text(SportsBoard.relativeDay(aroundDay)).font(.brand(.caption)).foregroundStyle(.white.opacity(0.55))
                }
                Spacer()
                ConferenceFilter(conference: $conference, dark: true)
            }.padding(16)
            if usports.games(on: aroundDay) == nil && usports.loadingDays.contains(aroundDay) {
                ForEach(0..<3, id: \.self) { _ in FixtureRowSkeleton().padding(.horizontal, 16) }
            } else if sections.isEmpty {
                Text(usports.failedDays.contains(aroundDay) ? "Couldn't reach usports.ca. Pull to try again." : "No other games")
                    .font(.brand(.subheadline)).foregroundStyle(.white.opacity(0.6)).frame(maxWidth: .infinity).padding(.vertical, 24)
            }
            ForEach(sections) { section in
                HStack(spacing: 8) {
                    FASymbol(SportSymbol.name(for: section.sport)).frame(width: 22)
                    Text(section.sport).font(.brand(.subheadline, weight: .semibold))
                }
                .foregroundStyle(.white).padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 2)
                .accessibilityAddTraits(.isHeader)
                ForEach(section.games) { game in
                    Button { present(.league(GameRoute(game: game))) } label: { AroundScoreRow(game: game) }.buttonStyle(.plain)
                    if game.id != section.games.last?.id { Divider().overlay(.white.opacity(0.08)).padding(.horizontal, 16) }
                }
                if section.id != sections.last?.id { Divider().overlay(.white.opacity(0.1)).padding(.top, 6) }
            }
        }
        .padding(.bottom, 8)
        .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(.white.opacity(0.08)))
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image("laurier-shield").resizable().scaledToFit().frame(height: 34).accessibilityHidden(true)
            Text("Sports").font(.brand(size: 30, weight: .bold)).foregroundStyle(.white)
                .lineLimit(1).fixedSize().layoutPriority(1)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            GameDayStaffButton()
            teamMenu
        }.padding(.horizontal, 6).padding(.top, 8)
    }

    private var filterTitle: String {
        switch filter {
        case .all: "All teams"
        case .mine: "My Teams"
        case .team: selectedTeam?.title ?? "All teams"
        }
    }

    private var filterSymbol: String {
        switch filter {
        case .all: "square.grid.2x2"
        case .mine: "star.fill"
        case .team: selectedTeam.map { SportSymbol.name(for: $0.sport) } ?? "square.grid.2x2"
        }
    }

    private var teamMenu: some View {
        Menu {
            Picker("Show", selection: $filter) {
                Label("All teams", menuSymbol: "square.grid.2x2").tag(TeamFilter.all)
                Label("My Teams", menuSymbol: "star.fill").tag(TeamFilter.mine)
                Section("Golden Hawks") {
                    ForEach(teams) { group in
                        Label(group.title, menuSymbol: SportSymbol.name(for: group.sport)).tag(TeamFilter.team(group.id))
                    }
                }
            }
            Button { editingTeams = true } label: { Label("Edit My Teams", menuSymbol: "list.bullet") }
        } label: {
            Label { FadingOverflowText(filterTitle, maxWidth: 140) } icon: { FASymbol(filterSymbol) }
                .font(.brand(.subheadline, weight: .semibold))
                .padding(.vertical, 5)
                .fixedSize()
        }
        .menuOrder(.fixed)
        .hawkstopGlassButton(tint: .white)
        .fixedSize()
        .accessibilityLabel("Showing \(filterTitle)")
        .accessibilityHint("Choose all teams, My Teams or one Golden Hawks team")
    }

    private func banner(_ next: SportsFixture) -> some View {
        Button { open(next.event) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    let when = ["Today", "Tomorrow"].contains(next.dayLabel) ? next.dayLabel.lowercased() : "on " + next.dayLabel
                    Text("\(next.sport) \(next.fixture.side == .home ? "is home" : "plays") \(when).")
                        .font(.brand(.headline)).foregroundStyle(.white).multilineTextAlignment(.leading)
                    Text(next.event.ticketURL != nil ? "Tap for game details and tickets" : "Tap for game details")
                        .font(.brand(.subheadline)).foregroundStyle(.white.opacity(0.7))
                }
                Spacer(minLength: 8)
                TeamLogo(asset: next.opponentAsset, url: next.opponentLogo, size: 52)
            }
            .padding(16)
            .background(LinearGradient(colors: [Color(hex: 0x1B2A8C), Color(hex: 0x4B1B9C)], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 22))
            .overlay(alignment: .topTrailing) {
                Button { withAnimation { bannerDismissed = true } } label: {
                    FASymbol("xmark").font(.brand(.caption, weight: .bold)).foregroundStyle(.white.opacity(0.7)).frame(width: 30, height: 30)
                }.accessibilityLabel("Dismiss")
            }
        }.buttonStyle(.plain)
    }

    private var tabs: some View {
        HStack {
            ForEach(ScoreboardTab.allCases) { item in
                Button { tab = item; hasChosenTab = true } label: {
                    Text(item.rawValue).font(.brand(.headline).weight(tab == item ? .bold : .medium))
                        .foregroundStyle(tab == item ? .white : .white.opacity(0.5))
                        .frame(maxWidth: .infinity).frame(minHeight: 44)
                }.buttonStyle(.plain).accessibilityAddTraits(tab == item ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8).padding(.top, 8)
        .overlay(alignment: .bottom) { Divider().overlay(.white.opacity(0.1)) }
    }

    @ViewBuilder private var emptyState: some View {
        if filter == .mine && myTeams.isEmpty {
            VStack(spacing: 8) {
                FASymbol("star").font(.brand(.title)).foregroundStyle(.white.opacity(0.5))
                Text("No teams yet").font(.brand(.headline)).foregroundStyle(.white.opacity(0.8))
                Text("Star the Golden Hawks teams you follow to see their games here.")
                    .font(.brand(.subheadline)).foregroundStyle(.white.opacity(0.55)).multilineTextAlignment(.center)
                editTeamsButton("Choose Teams")
            }.frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.vertical, 40)
        } else {
            VStack(spacing: 8) {
                FASymbol("sportscourt").font(.brand(.title)).foregroundStyle(.white.opacity(0.5))
                Text(emptyMessage).font(.brand(.headline)).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center)
                if tab == .today, filter == .all, let next = board.nextUp() {
                    Text("Next: \(next.sport), \(next.dayLabel)").font(.brand(.subheadline)).foregroundStyle(.white.opacity(0.55))
                }
                if filter == .mine { editTeamsButton("Edit My Teams") }
            }.frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.vertical, 44)
        }
    }

    private var emptyMessage: String {
        guard filter != .mine else {
            return tab == .results ? "None of your teams played in the last two weeks" : tab == .today ? "None of your teams play today" : "None of your teams play in the next three weeks"
        }
        let who = selectedTeam?.title ?? "Golden Hawks"
        return tab == .results ? "No \(who) results in the last two weeks" : tab == .today ? "No \(who) games today" : "No \(who) games in the next three weeks"
    }

    private func editTeamsButton(_ title: String) -> some View {
        Button(title) { editingTeams = true }
            .font(.brand(.subheadline, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 6).padding(.vertical, 4)
            .hawkstopGlassButton(tint: .white)
            .padding(.top, 6)
    }

    @ViewBuilder private func section(title: String, symbol: String, organizer: Organizer?, games: [SportsFixture], showsDivider: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if let organizer {
                    NavigationLink { CategoryClubDetailView(type: .club(organizer), open: open) } label: { sectionLabel(title, symbol: symbol, chevron: true) }
                        .buttonStyle(.plain)
                } else { sectionLabel(title, symbol: symbol, chevron: false) }
            }.padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 4)
            ForEach(games) { game in
                ScoreboardRow(fixture: game, record: board.record(for: game),
                              opponentRecord: usports.conferenceRecord(team: game.opponent, sport: game.sport, on: game.start),
                              showsDay: tab != .today, showsSport: organizer == nil,
                              state: usports.game(for: game).map { ScoreState(game: $0, live: usports.live(for: $0)) }) { select(game) }
                if game.id != games.last?.id { Divider().overlay(.white.opacity(0.08)).padding(.horizontal, 16) }
            }
        }
        .overlay(alignment: .bottom) { if showsDivider { Divider().overlay(.white.opacity(0.1)) } }
    }

    private func sectionLabel(_ title: String, symbol: String, chevron: Bool) -> some View {
        HStack(spacing: 8) {
            FASymbol(symbol).font(.brand(.subheadline)).foregroundStyle(.white).frame(width: 22)
            Text(title).font(.brand(.subheadline, weight: .semibold)).foregroundStyle(.white)
            if chevron { FASymbol("chevron.right").font(.brand(.caption, weight: .semibold)).foregroundStyle(.white.opacity(0.6)) }
        }
        .frame(minHeight: 32).contentShape(Rectangle())
        .accessibilityAddTraits(.isHeader)
    }
}

/// After Apple Sports' Follow Your Favourites: starred teams on top, the rest of the Golden Hawks below.
/// Starring is the same follow as an organizer page, so Home's followed rows pick the team up too.
private struct MyTeamsEditor: View {
    @Environment(EventStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let teams: [SportGroup]

    var body: some View {
        let mine = teams.filter { store.followedIDs.contains($0.id) }
        let others = teams.filter { !store.followedIDs.contains($0.id) }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        FASymbol("checkmark").font(.brand(.headline, weight: .bold)).foregroundStyle(.white).frame(width: 34, height: 34)
                    }
                    .hawkstopGlassButton(tint: .white, shape: .circle)
                    .accessibilityLabel("Done")
                }
                .padding(.top, 16)

                Text("Follow Golden Hawks teams to keep their games and scores in My Teams.")
                    .font(.brand(.subheadline)).foregroundStyle(.white.opacity(0.6))
                    .padding(.top, 12).padding(.bottom, 20)

                if teams.isEmpty {
                    Text("Teams appear here once this season's schedule loads.")
                        .font(.brand(.subheadline)).foregroundStyle(.white.opacity(0.6))
                }
                if !mine.isEmpty { section("My Teams", mine, following: true) }
                if !others.isEmpty { section(mine.isEmpty ? "Follow Your Teams" : "More to Follow", others, following: false) }
            }
            .padding(.horizontal, 20).padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background {
            LinearGradient(colors: [Color(hex: 0x4B1B9C), Color(hex: 0x24074F), Color(hex: 0x0E0322)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
        .environment(\.colorScheme, .dark)
        .presentationDragIndicator(.visible)
    }

    private func section(_ title: String, _ teams: [SportGroup], following: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.brand(.headline, weight: .bold)).foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader).padding(.bottom, 6)
            ForEach(teams) { team in row(team, following: following) }
        }
        .padding(.bottom, 22)
    }

    private func row(_ team: SportGroup, following: Bool) -> some View {
        Button { withAnimation(.snappy) { store.toggleFollow(team.organizer) } } label: {
            HStack(spacing: 14) {
                FASymbol(following ? "star.fill" : "star").font(.brand(size: 13, weight: .semibold))
                    .foregroundStyle(following ? .black : .white)
                    .frame(width: 30, height: 30)
                    .background(following ? .white : .white.opacity(0.14), in: Circle())
                FASymbol(SportSymbol.name(for: team.sport)).font(.brand(.title3)).foregroundStyle(.white).frame(width: 30)
                Text(team.title).font(.brand(.body, weight: .medium)).foregroundStyle(.white)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 54).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(team.title)
        .accessibilityValue(following ? "In My Teams" : "Not followed")
        .accessibilityHint(following ? "Removes from My Teams" : "Adds to My Teams")
        .sensoryFeedback(.selection, trigger: following)
    }
}

/// Laurier on the left; scores replace records once a final is published, and the loser's score dims.
private struct ScoreboardRow: View {
    let fixture: SportsFixture
    let record: SportsRecord?
    var opponentRecord: SportsRecord?
    let showsDay: Bool
    let showsSport: Bool
    var state: ScoreState?
    let open: () -> Void
    private var live: Bool { state?.isLive == true && state?.hasScores == true }
    /// Laurier's own feed result wins; otherwise U SPORTS' live or final score.
    private var scores: (us: String, them: String, outcome: AthleticsFixture.Outcome?)? {
        if let result = fixture.result { return (result.teamScore, result.opponentScore, result.outcome) }
        guard let pair = state?.laurierScores else { return nil }
        let outcome: AthleticsFixture.Outcome? = state?.isFinal == true ? (pair.us == pair.them ? .tie : pair.us > pair.them ? .win : .loss) : nil
        return ("\(pair.us)", "\(pair.them)", outcome)
    }

    var body: some View {
        Button(action: open) {
            VStack(spacing: 6) {
                Text([subtitle.isEmpty ? nil : subtitle, fixture.competitionLabel, fixture.fixture.isMeet ? fixture.sideLabel : nil]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.brand(.caption)).foregroundStyle(.white.opacity(0.45)).lineLimit(1)
                if fixture.fixture.isMeet { meet } else { matchup }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("Opens game details")
    }

    private var subtitle: String {
        [showsSport ? fixture.sport : nil, showsDay ? fixture.dayLabel : nil].compactMap { $0 }.joined(separator: " · ")
    }

    /// Scores or records sit on the same line as the centred time; Home/Away sits under it.
    private var matchup: some View {
        HStack(alignment: .center, spacing: 10) {
            team(name: "Laurier", asset: TeamLogoAsset.laurier, url: fixture.laurierLogo)
            VStack(spacing: 3) {
                if live { LiveBadge() }
                ZStack {
                    HStack(spacing: 0) {
                        if let scores { score(scores.us, bright: scores.outcome != .loss) } else { recordText(record) }
                        Spacer(minLength: 0)
                        if let scores { score(scores.them, bright: scores.outcome != .win) } else { recordText(opponentRecord) }
                    }
                    Text(live ? state!.shortStatus : scores != nil ? "Final" : fixture.statusLabel)
                        .font(scores != nil ? .brand(.subheadline, weight: .semibold) : .brand(.title3, weight: .bold))
                        .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: 130)
                }
                if scores == nil, !live {
                    Text(fixture.sideLabel).font(.brand(.caption, weight: .medium))
                        .foregroundStyle(fixture.fixture.side == .home ? HawkstopColors.laurierGold : .white.opacity(0.55))
                }
            }
            team(name: fixture.opponent, asset: fixture.opponentAsset, url: fixture.opponentLogo)
        }
    }

    @ViewBuilder private func recordText(_ record: SportsRecord?) -> some View {
        if let record {
            Text(record.text).font(.brand(.caption, weight: .medium)).foregroundStyle(.white.opacity(0.7)).monospacedDigit()
        }
    }

    private var meet: some View {
        VStack(spacing: 6) {
            TeamLogo(asset: fixture.meetAsset, url: fixture.laurierLogo, size: 44)
            Text(fixture.opponent).font(.brand(.headline)).foregroundStyle(.white)
                .multilineTextAlignment(.center).lineLimit(2)
            Text(fixture.sport).font(.brand(.caption)).foregroundStyle(.white.opacity(0.6))
            if let meetStatus {
                Text(meetStatus).font(.brand(.subheadline, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// All-day tournament days have no time, so "Started" or "TBA" would say nothing.
    private var meetStatus: String? {
        guard fixture.fixture.isMeet, fixture.event.isTimeTBA || fixture.event.isAllDay, fixture.result == nil else { return fixture.statusLabel }
        return fixture.hasStarted && !Calendar.current.isDateInToday(fixture.start) ? fixture.statusLabel : nil
    }

    private func team(name: String, asset: String?, url: URL?) -> some View {
        VStack(spacing: 6) {
            TeamLogo(asset: asset, url: url, size: 44)
            Text(name).font(.brand(.footnote, weight: .semibold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
        }.frame(width: 78)
    }

    private func score(_ value: String, bright: Bool) -> some View {
        Text(value).font(.brand(size: 34, weight: .heavy, design: .rounded)).monospacedDigit()
            .foregroundStyle(.white.opacity(bright ? 1 : 0.5)).lineLimit(1).minimumScaleFactor(0.6)
    }

    private var accessibilityText: String {
        if fixture.fixture.isMeet { return ["\(fixture.sport), \(fixture.opponent), \(fixture.dayLabel)", meetStatus].compactMap { $0 }.joined(separator: ", ") }
        if let result = fixture.result {
            let outcome = result.outcome == .win ? "won" : result.outcome == .loss ? "lost" : "tied"
            return "\(fixture.sport). Laurier \(outcome) \(result.teamScore) to \(result.opponentScore) against \(fixture.opponent), \(fixture.dayLabel)"
        }
        return "\(fixture.sport). Laurier versus \(fixture.opponent), \(fixture.dayLabel) \(fixture.timeLabel), \(fixture.sideLabel)"
    }
}
