import SwiftUI
import HawkstopKit

enum GameDetailStyle { case scoreboard, matchList }

/// One U SPORTS game, presented after Apple Sports (dark, stacked cards) or FotMob (light, tabbed).
/// Keeps itself current while open: box score, then the live JSON during the game.
struct GameDetailView: View {
    @Environment(USportsStore.self) private var usports
    let route: GameRoute
    let style: GameDetailStyle
    let open: (CampusEvent) -> Void

    private var game: USportsGame {
        usports.games(on: route.game.start)?.first { $0.id == route.game.id } ?? route.game
    }

    var body: some View {
        let data = GameDetailData(game: game, box: usports.boxScore(for: game), live: usports.live(for: game), season: usports.schedule(for: game),
                                  rankings: usports.rankings(for: game),
                                  teamPages: (usports.teamPage(for: game, team: game.away), usports.teamPage(for: game, team: game.home)),
                                  isLoadingTeamStats: usports.isLoadingTeamStats(for: game))
        let links = usports.broadcastLinks(for: game)
        Group {
            switch style {
            case .scoreboard: ScoreboardGameDetail(data: data, links: links, fixture: route.fixture, isLoadingSeason: data.season == nil, open: open)
            case .matchList: MatchListGameDetail(data: data, links: links, fixture: route.fixture, isLoadingSeason: data.season == nil, open: open)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task(id: game.id) { await usports.track(game) }
        .task(id: game.id) {
            async let season: Void = usports.loadSchedule(for: game)
            async let broadcasts: Void = usports.loadBroadcasts()
            async let teamStats: Void = usports.loadTeamStats(for: game)
            _ = await (season, broadcasts, teamStats)
        }
    }
}

// MARK: - Apple Sports style

private struct ScoreboardGameDetail: View {
    let data: GameDetailData
    let links: [USportsBroadcast.Link]
    let fixture: SportsFixture?
    let isLoadingSeason: Bool
    let open: (CampusEvent) -> Void
    @State private var formTeam = 0
    @Environment(\.gameCard) private var card
    private var game: USportsGame { data.game }
    private var awayColor: Color { TeamColor.color(for: game.awayAsset) }
    private var homeColor: Color { TeamColor.color(for: game.homeAsset) }
    private var shareURL: URL? { game.boxScoreURL ?? fixture?.event.source?.url }
    private var venue: String? { fixture?.venueLine ?? data.venue }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 14) {
                    topBar.id("top")
                    header
                    if let fixture, !fixture.isPast, !data.score.isFinal {
                        HStack(spacing: 10) {
                            FollowTeamButton(organizer: fixture.event.organizer)
                            if let url = fixture.event.ticketURL { BuyTicketsButton(url: url) }
                        }
                    }
                    if !links.isEmpty { card("Where to Watch") { watch } }
                    if !data.lines.isEmpty { card(data.score.isLive ? "Live" : "Line Score") { lineScore } }
                    if !data.onCourt.isEmpty { card("On Court") { OnCourtSection(data: data) } }
                    // Live, the plays are the story, so they sit near the top; afterwards they follow the box score.
                    if data.score.isLive, !data.plays.isEmpty { card("Play-by-Play") { PlayByPlaySection(data: data) } }
                    if !data.stats.isEmpty { card("Team Stats") { teamStats }.id("stats") }
                    if !data.scoring.isEmpty { card("Scoring Summary") { scoring } }
                    if data.hasPlayers {
                        ForEach([game.away, game.home], id: \.name) { team in bareCard { TeamBoxScore(data: data, team: team) } }
                    }
                    if !data.score.isLive, !data.plays.isEmpty { card("Play-by-Play") { PlayByPlaySection(data: data) } }
                    card("Previous Matches") { previous }
                    if let table = data.standings { card("\(table.conference) Table") { standings(table.rows) } }
                    else if isLoadingSeason { card("Table") { ForEach(0..<4, id: \.self) { _ in SkeletonLine(height: 14).padding(.vertical, 6) } } }
                    card("Season Stats") { SeasonStatsSection(data: data) }
                    info
                }
                .padding(.horizontal, 12).padding(.bottom, 40)
                .gameCardScroll()
            }
            .scrollIndicators(.hidden)
            .overlay(alignment: .top) {
                if card.isExpanded && card.isHeaderRevealed {
                    compactHeader {
                        withAnimation(.spring(duration: 0.4, bounce: 0.08)) { proxy.scrollTo("top", anchor: .top) }
                        card.onCollapse()
                    }
                    .transition(.opacity.animation(.easeInOut(duration: 0.2)))
                }
            }
            #if DEBUG
            .task {
                guard UserDefaults.standard.bool(forKey: "HawkstopCardScroll") else { return }
                try? await Task.sleep(for: .seconds(2))
                withAnimation { proxy.scrollTo("stats", anchor: .top) }
            }
            #endif
        }
        .background { TeamSplitBackground(away: awayColor, home: homeColor) }
        .environment(\.colorScheme, .dark)
    }

    /// Pinned once the big header scrolls away (`TwoCompetitorCollapsedHeaderView` + `StickyHeaderFadeMaskView`).
    private func compactHeader(onTap: @escaping () -> Void) -> some View {
        let score = data.score
        return VStack(spacing: 0) {
            // Equal-width sides keep the status centred and each score the same distance from it.
            // The 48 pt minimum gives the 28 pt scores breathing room so custom-font descenders never touch the row edge.
            // No share button here: it lives on the big header, and the row needs the width for two scores and a clock.
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    TeamLogo(asset: game.awayAsset, url: game.away.logoURL, size: 38)
                    Spacer(minLength: 0)
                    if score.hasScores {
                        Text("\(score.awayScore!)").fixedSize().opacity(score.isFinal && !score.awayLeads ? 0.45 : 1)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 48)
                VStack(spacing: 0) {
                    Text(score.hasScores ? score.shortStatus : game.localTime).font(.brand(.headline))
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Text(game.start.formatted(.dateTime.month(.abbreviated).day())).font(.brand(.caption)).foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                }
                .frame(maxWidth: 110)
                .layoutPriority(1)
                HStack(spacing: 8) {
                    if score.hasScores {
                        Text("\(score.homeScore!)").fixedSize().opacity(score.isFinal && !score.homeLeads ? 0.45 : 1)
                    }
                    Spacer(minLength: 0)
                    TeamLogo(asset: game.homeAsset, url: game.home.logoURL, size: 38)
                }
                .frame(maxWidth: .infinity, minHeight: 48)
            }
            .font(.brand(size: 28, weight: .heavy, design: .rounded)).monospacedDigit().foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.top, card.topInset + 6).padding(.bottom, 10)
            .background {
                ZStack {
                    Rectangle().fill(.ultraThinMaterial)
                    LinearGradient(colors: [awayColor.opacity(0.75), homeColor.opacity(0.75)], startPoint: .leading, endPoint: .trailing)
                }
            }
            .overlay(alignment: .bottom) {
                Rectangle().fill(.white.opacity(0.1)).frame(height: 0.5)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)

            LinearGradient(colors: [.black.opacity(0.28), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 12)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .combine)
    }

    private var topBar: some View {
        HStack {
            Spacer()
            if let shareURL { GameShareButton(url: shareURL) }
        }
        .frame(height: 44).padding(.top, 10 + card.topInset)
    }

    private var header: some View {
        let score = data.score
        return VStack(spacing: 14) {
            VStack(spacing: 6) {
                if let venue { GameVenueLine(venue: venue) }
                Text(game.competitionLine(stage: fixture?.fixture.stage)).font(.brand(.caption, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
            }
            HStack(alignment: .top) {
                team(game.away, asset: game.awayAsset, record: data.record(game.away))
                Spacer()
                VStack(spacing: 6) {
                    if score.hasScores {
                        HStack(spacing: 8) {
                            Text("\(score.awayScore!)").opacity(score.isFinal && !score.awayLeads ? 0.45 : 1)
                            Text("-").opacity(0.45)
                            Text("\(score.homeScore!)").opacity(score.isFinal && !score.homeLeads ? 0.45 : 1)
                        }
                        .font(.brand(size: HeaderScore.size(["\(score.awayScore!)", "\(score.homeScore!)"]), weight: .heavy, design: .rounded))
                        .monospacedDigit().foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5)
                        .contentTransition(.numericText())
                    } else {
                        Text(game.localTime).font(.brand(size: 30, weight: .bold, design: .rounded)).foregroundStyle(.white)
                            .lineLimit(1).minimumScaleFactor(0.6)
                    }
                    if score.isLive { LiveBadge() }
                    Text(score.hasScores ? score.shortStatus : SportsBoard.relativeDay(USportsStore.day(game.start)))
                        .font(.brand(.subheadline, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1).minimumScaleFactor(0.7)
                }.padding(.top, 8)
                Spacer()
                team(game.home, asset: game.homeAsset, record: data.record(game.home))
            }
        }
        .padding(.bottom, 6).padding(.horizontal, 8)
        .animation(.snappy, value: score.awayScore)
        .animation(.snappy, value: score.homeScore)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(GameAccessibility.label(game, score: score))
    }

    private func team(_ team: USportsTeamLine, asset: String?, record: SportsRecord?) -> some View {
        VStack(spacing: 6) {
            TeamLogo(asset: asset, url: team.logoURL, size: 64)
            Text(team.name).font(.brand(.headline)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            if let record { Text(record.text).font(.brand(.caption)).foregroundStyle(.white.opacity(0.6)).monospacedDigit() }
        }.frame(width: 96)
    }

    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        bareCard {
            Text(title).font(.brand(.headline)).foregroundStyle(.white).frame(maxWidth: .infinity)
            content()
        }
    }

    private func bareCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 10) { content() }
        .padding(16)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.08)))
    }

    private var watch: some View {
        VStack(spacing: 10) {
            ForEach(links, id: \.platform) { link in
                Link(destination: link.url) {
                    HStack(spacing: 12) {
                        BroadcastLogo(platform: link.platform, height: 26).frame(width: 76, alignment: .leading)
                        Text(link.platform.title).font(.brand(.subheadline, weight: .medium)).foregroundStyle(.white)
                        Spacer()
                        FASymbol("arrow.up.right").font(.brand(.caption, weight: .bold)).foregroundStyle(.white.opacity(0.6))
                    }
                }
            }
        }
    }

    private var lineScore: some View {
        Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            GridRow {
                Text("").gridColumnAlignment(.leading)
                ForEach(data.periodLabels, id: \.self) { Text($0) }
                Text("T")
            }.font(.brand(.caption, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
            ForEach(Array(data.lines.enumerated()), id: \.offset) { index, line in
                GridRow {
                    HStack(spacing: 8) {
                        TeamLogo(asset: TeamLogoAsset.name(for: line.team), url: index == 0 ? game.away.logoURL : game.home.logoURL, size: 22)
                        Text(line.team).lineLimit(1)
                    }.gridColumnAlignment(.leading)
                    ForEach(Array(data.periodLabels.indices), id: \.self) { i in Text(i < line.periods.count ? line.periods[i] : "-") }
                    Text(line.total).font(.brand(.subheadline, weight: .bold))
                }.font(.brand(.subheadline)).monospacedDigit().foregroundStyle(.white)
            }
        }
    }

    private var teamStats: some View {
        VStack(spacing: 14) {
            ForEach(data.stats) { stat in
                VStack(spacing: 6) {
                    let valueFont = Font.brand(stat.away.contains(":") || stat.home.contains(":") ? .subheadline : .title3, weight: .semibold)
                    HStack {
                        Text(stat.away).font(valueFont).monospacedDigit()
                        Spacer()
                        Text(stat.label).font(.brand(.subheadline)).foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer()
                        Text(stat.home).font(valueFont).monospacedDigit()
                    }.foregroundStyle(.white)
                    if let share = GameDetailData.share(stat) {
                        GeometryReader { proxy in
                            HStack(spacing: 4) {
                                Capsule().fill(game.involvesLaurier && game.awayAsset == TeamLogoAsset.laurier ? HawkstopColors.laurierGold : Color(hex: 0xC8102E))
                                    .frame(width: max(4, (proxy.size.width - 4) * share))
                                Capsule().fill(game.involvesLaurier && game.homeAsset == TeamLogoAsset.laurier ? HawkstopColors.laurierGold : Color(hex: 0xE5E7EB))
                            }
                        }.frame(height: 6)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(stat.label): \(game.away.name) \(stat.away), \(game.home.name) \(stat.home)")
            }
        }
    }

    private var scoring: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(data.scoring) { play in
                HStack(alignment: .top, spacing: 10) {
                    TeamLogo(asset: TeamLogoAsset.name(for: play.team), url: nil, size: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(play.text).font(.brand(.subheadline)).foregroundStyle(.white)
                        Text("\(play.period) · \(play.clock)").font(.brand(.caption)).foregroundStyle(.white.opacity(0.55))
                    }
                    Spacer()
                }
            }
        }
    }

    @ViewBuilder private var previous: some View {
        let teams = [game.away, game.home]
        UnderlineTabs(titles: teams.map(\.name), selection: $formTeam)
        let games = data.form(teams[formTeam])
        if isLoadingSeason {
            ForEach(0..<3, id: \.self) { _ in FixtureRowSkeleton() }
        } else if games.isEmpty {
            Text("No completed games yet this season").font(.brand(.subheadline)).foregroundStyle(.white.opacity(0.6)).padding(.vertical, 8)
        } else {
            ForEach(games) { item in
                VStack(spacing: 2) {
                    Text(item.start.formatted(.dateTime.month(.abbreviated).day()) + (item.isExhibition ? " · Exhibition" : ""))
                        .font(.brand(.caption2)).foregroundStyle(.white.opacity(0.45))
                    AroundScoreRow(game: item, compact: true)
                }
                if item.id != games.last?.id { Divider().overlay(.white.opacity(0.08)) }
            }
        }
    }

    private func standings(_ rows: [GameDetailData.Standing]) -> some View {
        Grid(horizontalSpacing: 12, verticalSpacing: 10) {
            GridRow {
                Text("Team").gridColumnAlignment(.leading)
                Text("GP"); Text("W"); Text("L"); Text("DIFF")
            }.font(.brand(.caption, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                let highlighted = row.team.teamID == game.away.teamID || row.team.teamID == game.home.teamID
                GridRow {
                    HStack(spacing: 8) {
                        Text("\(index + 1)").frame(width: 20, alignment: .leading).foregroundStyle(.white.opacity(0.6))
                        TeamLogo(asset: TeamLogoAsset.name(for: row.team.name), url: row.team.logoURL, size: 20)
                        Text(row.team.name).lineLimit(1).font(.brand(.subheadline, weight: highlighted ? .bold : .regular))
                    }.gridColumnAlignment(.leading)
                    Text("\(row.played)"); Text("\(row.wins)"); Text("\(row.losses)")
                    Text(row.diff > 0 ? "+\(row.diff)" : "\(row.diff)")
                }.font(.brand(.subheadline)).monospacedDigit().foregroundStyle(.white)
            }
            Text("Conference games only, from U SPORTS results.").font(.brand(.caption2)).foregroundStyle(.white.opacity(0.45))
                .gridCellColumns(5).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var info: some View {
        VStack(spacing: 8) {
            Text("Game Information").font(.brand(.headline)).foregroundStyle(.white)
            ForEach(data.info) { row in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(row.label + ":").foregroundStyle(.white.opacity(0.6))
                    Text(row.away).foregroundStyle(.white)
                    Spacer()
                }.font(.brand(.subheadline))
            }
            if let url = game.boxScoreURL {
                Link("Full box score on usports.ca", destination: url).font(.brand(.subheadline, weight: .semibold)).foregroundStyle(HawkstopColors.laurierGold).padding(.top, 6)
            } else if let url = game.liveStatsURL {
                Link("Live stats on usports.ca", destination: url).font(.brand(.subheadline, weight: .semibold)).foregroundStyle(HawkstopColors.laurierGold).padding(.top, 6)
            }
        }.padding(.horizontal, 12).padding(.top, 8)
    }
}

// MARK: - FotMob style

private struct MatchListGameDetail: View {
    let data: GameDetailData
    let links: [USportsBroadcast.Link]
    let fixture: SportsFixture?
    let isLoadingSeason: Bool
    let open: (CampusEvent) -> Void
    @State private var tab: Tab = {
        #if DEBUG
        if let value = UserDefaults.standard.string(forKey: "HawkstopGameTab"), let tab = Tab(rawValue: value) { return tab }
        #endif
        return .preview
    }()
    private var game: USportsGame { data.game }

    private enum Tab: String, CaseIterable, Identifiable {
        case preview = "Preview", stats = "Stats", players = "Players", plays = "Plays", table = "Table", h2h = "H2H"
        var id: Self { self }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            tabs
            ScrollView {
                LazyVStack(spacing: 12) {
                    switch tab {
                    case .preview: preview
                    case .stats: stats
                    case .players: card { PlayerStatsSection(data: data, homeFirst: true) }
                    case .plays: plays
                    case .table: table
                    case .h2h: headToHead
                    }
                }.padding(12).padding(.bottom, 40)
            }
            .background(Color(.systemGroupedBackground))
        }
        .background(Color(.systemBackground))
        .sensoryFeedback(.selection, trigger: tab)
    }

    private var header: some View {
        let score = data.score
        return VStack(spacing: 8) {
            if let venue = fixture?.venueLine ?? data.venue { GameVenueLine(venue: venue, color: .secondary) }
            HStack(alignment: .top) {
                team(game.home, asset: game.homeAsset)
                Spacer()
                VStack(spacing: 4) {
                    if score.hasScores {
                        Text("\(score.homeScore!) - \(score.awayScore!)").font(.brand(size: 40, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(score.isLive ? Color.red : Color.primary).contentTransition(.numericText())
                        Text(score.isLive ? score.shortStatus : "Full time").font(.brand(.subheadline)).foregroundStyle(score.isLive ? Color.red : Color.secondary)
                    } else {
                        Text(game.localTime).font(.brand(size: 36, weight: .regular)).monospacedDigit()
                        Text(countdown).font(.brand(.subheadline)).foregroundStyle(.secondary)
                    }
                }.padding(.top, 6)
                Spacer()
                team(game.away, asset: game.awayAsset)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .animation(.snappy, value: score.homeScore)
        .animation(.snappy, value: score.awayScore)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(GameAccessibility.label(game, score: score))
    }

    private var countdown: String {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: Calendar.current.startOfDay(for: game.start)).day ?? 0
        if days == 0 { return "Today" }
        if days == 1 { return "Tomorrow" }
        return days > 0 ? "\(days) days" : game.start.formatted(.dateTime.month(.abbreviated).day())
    }

    private func team(_ team: USportsTeamLine, asset: String?) -> some View {
        VStack(spacing: 6) {
            TeamLogo(asset: asset, url: team.logoURL, size: 52)
            Text(team.name).font(.brand(.subheadline)).lineLimit(1).minimumScaleFactor(0.7)
        }.frame(width: 100)
    }

    private var tabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 22) {
            ForEach(Tab.allCases) { item in
                Button { withAnimation(.snappy) { tab = item } } label: {
                    Text(item.rawValue).font(.brand(.headline)).foregroundStyle(tab == item ? .primary : .secondary)
                        .padding(.bottom, 10)
                        .overlay(alignment: .bottom) { if tab == item { Capsule().fill(.primary).frame(height: 3) } }
                }
                .buttonStyle(.plain).accessibilityAddTraits(tab == item ? .isSelected : [])
            }
        }
        .padding(.top, 4)
        }
        .contentMargins(.horizontal, 20, for: .scrollContent)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12, content: content)
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
    }

    // Preview

    @ViewBuilder private var preview: some View {
        if let fixture {
            TicketEventDetailsSection(event: fixture.event)
            Button { open(fixture.event) } label: {
                HStack {
                    FASymbol(fixture.event.ticketURL != nil ? "ticket.fill" : "info.circle.fill").foregroundStyle(HawkstopColors.laurierPurple)
                    Text(fixture.event.ticketURL != nil ? "Tickets & event details" : "Event details").font(.brand(.subheadline, weight: .semibold))
                    Spacer()
                    FASymbol("chevron.right").font(.brand(.caption, weight: .bold)).foregroundStyle(.secondary)
                }
                .padding(16).background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
            }.buttonStyle(.plain)
        }
        if !links.isEmpty {
            card {
                ForEach(links, id: \.platform) { link in
                    HStack(spacing: 12) {
                        BroadcastLogo(platform: link.platform, height: 22).frame(width: 66, alignment: .leading)
                        Text("Watch on \(link.platform.title)").font(.brand(.subheadline, weight: .medium))
                        Spacer()
                        Link(destination: link.url) {
                            HStack(spacing: 4) { Text(data.score.isLive ? "Watch live" : "Open"); FASymbol("arrow.up.right") }
                                .font(.brand(.caption, weight: .semibold)).foregroundStyle(Color.green)
                                .padding(.horizontal, 10).padding(.vertical, 6).background(Color.green.opacity(0.12), in: Capsule())
                        }
                    }
                }
            }
        }
        card {
            HStack(spacing: 12) {
                FASymbol(SportSymbol.name(for: game.sport)).frame(width: 28)
                Text(game.competitionLine(stage: fixture?.fixture.stage)).font(.brand(.subheadline, weight: .semibold))
            }
            Label(game.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) + (game.hasTime ? "  " + game.localTime : ""),
                  symbol: "calendar").font(.brand(.subheadline))
            if let venue = game.venue { Label(venue, symbol: "mappin.and.ellipse").font(.brand(.subheadline)) }
        }
        card {
            Text("Team form").font(.brand(.headline))
            if isLoadingSeason {
                ForEach(0..<3, id: \.self) { _ in SkeletonLine(height: 22) }
            } else {
                HStack(alignment: .top, spacing: 16) {
                    formColumn(game.home)
                    formColumn(game.away)
                }
            }
        }
        if let table = data.standings {
            card {
                standingsGrid(conference: table.conference, rows: table.rows.filter { $0.team.teamID == game.home.teamID || $0.team.teamID == game.away.teamID }, all: table.rows)
            }
        }
        card {
            Text("Game information").font(.brand(.headline))
            ForEach(data.info) { row in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(row.label).foregroundStyle(.secondary).frame(width: 96, alignment: .leading)
                    Text(row.away).frame(maxWidth: .infinity, alignment: .leading)
                }.font(.brand(.subheadline))
            }
            if let url = game.boxScoreURL {
                Link("Full box score on usports.ca", destination: url).font(.brand(.subheadline, weight: .semibold)).foregroundStyle(HawkstopColors.laurierPurple)
            } else if let url = game.liveStatsURL {
                Link("Live stats on usports.ca", destination: url).font(.brand(.subheadline, weight: .semibold)).foregroundStyle(HawkstopColors.laurierPurple)
            }
        }
    }

    @ViewBuilder private var plays: some View {
        if data.plays.isEmpty {
            card {
                Text(data.score.hasScores ? "No play-by-play was published for this game." : "Play-by-play appears here once the game starts.")
                    .font(.brand(.subheadline)).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 20)
            }
        } else {
            card { PlayByPlaySection(data: data) }
        }
    }

    private func formColumn(_ team: USportsTeamLine) -> some View {
        VStack(spacing: 8) {
            let games = data.form(team)
            if games.isEmpty { Text("No results yet").font(.brand(.caption)).foregroundStyle(.secondary) }
            ForEach(games) { item in
                let outcome = data.outcome(of: item, for: team)
                HStack(spacing: 6) {
                    TeamLogo(asset: item.homeAsset, url: item.home.logoURL, size: 20)
                    Text("\(item.home.score ?? 0) - \(item.away.score ?? 0)").font(.brand(.caption, weight: .bold)).monospacedDigit().foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 4)
                        .background(outcome == .win ? Color.green : outcome == .loss ? Color.red : Color.gray, in: RoundedRectangle(cornerRadius: 6))
                    TeamLogo(asset: item.awayAsset, url: item.away.logoURL, size: 20)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(item.home.name) \(item.home.score ?? 0), \(item.away.name) \(item.away.score ?? 0), \(outcome == .win ? "win" : outcome == .loss ? "loss" : "tie") for \(team.name)")
            }
        }.frame(maxWidth: .infinity)
    }

    // Stats

    @ViewBuilder private var stats: some View {
        if data.lines.isEmpty && data.stats.isEmpty && data.scoring.isEmpty {
            card {
                Text(data.score.isFinal ? "No box score was published for this game." : "Stats appear here once the game starts.")
                    .font(.brand(.subheadline)).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 20)
            }
        }
        if !data.lines.isEmpty {
            card {
                Grid(horizontalSpacing: 12, verticalSpacing: 10) {
                    GridRow {
                        Text("").gridColumnAlignment(.leading)
                        ForEach(data.periodLabels, id: \.self) { Text($0) }
                        Text("T")
                    }.font(.brand(.caption, weight: .semibold)).foregroundStyle(.secondary)
                    ForEach(Array(data.lines.reversed().enumerated()), id: \.offset) { _, line in
                        GridRow {
                            Text(line.team).lineLimit(1).gridColumnAlignment(.leading)
                            ForEach(Array(data.periodLabels.indices), id: \.self) { i in Text(i < line.periods.count ? line.periods[i] : "-") }
                            Text(line.total).font(.brand(.subheadline, weight: .bold))
                        }.font(.brand(.subheadline)).monospacedDigit()
                    }
                }
            }
        }
        if !data.stats.isEmpty {
            card {
                HStack {
                    TeamLogo(asset: game.homeAsset, url: game.home.logoURL, size: 26)
                    Spacer()
                    Text("Team stats").font(.brand(.headline))
                    Spacer()
                    TeamLogo(asset: game.awayAsset, url: game.away.logoURL, size: 26)
                }
                ForEach(data.stats) { stat in
                    let better = GameDetailData.better(stat)
                    HStack {
                        statValue(stat.home, highlighted: better.home)
                        Spacer()
                        Text(stat.label).font(.brand(.subheadline)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Spacer()
                        statValue(stat.away, highlighted: better.away)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(stat.label): \(game.away.name) \(stat.away), \(game.home.name) \(stat.home)")
                }
            }
        }
        if !data.scoring.isEmpty {
            card {
                Text("Scoring").font(.brand(.headline))
                ForEach(data.scoring) { play in
                    HStack(alignment: .top, spacing: 10) {
                        Text(play.clock).font(.brand(.caption, weight: .semibold)).monospacedDigit().foregroundStyle(.secondary).frame(width: 44, alignment: .leading)
                        TeamLogo(asset: TeamLogoAsset.name(for: play.team), url: nil, size: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(play.text).font(.brand(.subheadline))
                            Text(play.period).font(.brand(.caption)).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func statValue(_ value: String, highlighted: Bool) -> some View {
        Text(value).font(.brand(.subheadline, weight: .semibold)).monospacedDigit()
            .foregroundStyle(highlighted ? Color.white : Color.primary)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(highlighted ? HawkstopColors.laurierPurple : Color.clear, in: Capsule())
    }

    // Table

    @ViewBuilder private var table: some View {
        if let table = data.standings {
            card { standingsGrid(conference: table.conference, rows: table.rows, all: table.rows) }
        } else {
            card {
                if isLoadingSeason { ForEach(0..<6, id: \.self) { _ in SkeletonLine(height: 16) } }
                else { Text("No conference table for this game yet.").font(.brand(.subheadline)).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 20) }
            }
        }
        card {
            Text("Season stats").font(.brand(.headline))
            SeasonStatsSection(data: data, homeFirst: true)
        }
    }

    private func standingsGrid(conference: String, rows: [GameDetailData.Standing], all: [GameDetailData.Standing]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(conference) · \(game.sport)").font(.brand(.headline))
            Grid(horizontalSpacing: 14, verticalSpacing: 0) {
                GridRow {
                    Text("#"); Text("Team").gridColumnAlignment(.leading); Text("GP"); Text("W-L"); Text("DIFF")
                }.font(.brand(.caption, weight: .semibold)).foregroundStyle(.secondary).padding(.vertical, 8)
                ForEach(rows) { row in
                    let position = (all.firstIndex { $0.id == row.id } ?? 0) + 1
                    let highlighted = row.team.teamID == game.away.teamID || row.team.teamID == game.home.teamID
                    GridRow {
                        Text("\(position)").foregroundStyle(highlighted ? HawkstopColors.laurierPurple : .secondary).font(.brand(.subheadline, weight: highlighted ? .bold : .regular))
                            .frame(minWidth: 22, alignment: .leading)
                            .overlay(alignment: .leading) { if highlighted { Capsule().fill(HawkstopColors.laurierPurple).frame(width: 3).padding(.vertical, -6).offset(x: -16) } }
                        HStack(spacing: 8) {
                            TeamLogo(asset: TeamLogoAsset.name(for: row.team.name), url: row.team.logoURL, size: 22)
                            Text(row.team.name).lineLimit(1).font(.brand(.subheadline, weight: highlighted ? .bold : .regular))
                        }.gridColumnAlignment(.leading)
                        Text("\(row.played)")
                        Text(row.ties > 0 ? "\(row.wins)-\(row.losses)-\(row.ties)" : "\(row.wins)-\(row.losses)")
                        Text(row.diff > 0 ? "+\(row.diff)" : "\(row.diff)").font(.brand(.subheadline, weight: .semibold))
                    }
                    .font(.brand(.subheadline)).monospacedDigit().padding(.vertical, 10)
                }
            }
            Text("Conference games only, computed from U SPORTS results.").font(.brand(.caption2)).foregroundStyle(.secondary)
        }
    }

    // H2H

    @ViewBuilder private var headToHead: some View {
        let meetings = data.headToHead
        card {
            HStack {
                summaryPill(count: meetings.filter { data.outcome(of: $0, for: game.home) == .win }.count, label: "\(game.home.name) won", tint: HawkstopColors.laurierPurple)
                summaryPill(count: meetings.filter { data.outcome(of: $0, for: game.home) == .tie }.count, label: "Drawn", tint: .gray)
                summaryPill(count: meetings.filter { data.outcome(of: $0, for: game.away) == .win }.count, label: "\(game.away.name) won", tint: Color(hex: 0x5EB1E8))
            }
            if isLoadingSeason { SkeletonLine(height: 20) }
            else if meetings.isEmpty { Text("They haven't met yet this season.").font(.brand(.subheadline)).foregroundStyle(.secondary) }
            ForEach(meetings) { item in
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().year())).font(.brand(.caption)).foregroundStyle(.secondary)
                    AroundMatchRow(game: item).padding(.horizontal, -14)
                }
            }
        }
        card {
            HStack {
                TeamLogo(asset: game.homeAsset, url: game.home.logoURL, size: 28)
                Spacer(); Text("Season so far").font(.brand(.headline)); Spacer()
                TeamLogo(asset: game.awayAsset, url: game.away.logoURL, size: 28)
            }
            ForEach(seasonRows, id: \.label) { row in
                HStack {
                    Text(row.home).font(.brand(.subheadline, weight: .semibold)).monospacedDigit()
                    Spacer(); Text(row.label).font(.brand(.subheadline)).foregroundStyle(.secondary); Spacer()
                    Text(row.away).font(.brand(.subheadline, weight: .semibold)).monospacedDigit()
                }
            }
        }
    }

    private var seasonRows: [(label: String, home: String, away: String)] {
        func averages(_ team: USportsTeamLine) -> (String, String) {
            guard let id = team.teamID else { return ("-", "-") }
            let games = (data.season ?? []).filter { $0.phase == .final && $0.involves(teamID: id) && !$0.isExhibition }
            guard !games.isEmpty else { return ("-", "-") }
            let scored = games.compactMap { $0.home.teamID == id ? $0.home.score : $0.away.score }.reduce(0, +)
            let allowed = games.compactMap { $0.home.teamID == id ? $0.away.score : $0.home.score }.reduce(0, +)
            return (String(format: "%.1f", Double(scored) / Double(games.count)), String(format: "%.1f", Double(allowed) / Double(games.count)))
        }
        let position: (USportsTeamLine) -> String = { team in
            guard let rows = data.standings?.rows, let index = rows.firstIndex(where: { $0.team.teamID == team.teamID }) else { return "-" }
            let n = index + 1
            return "\(n)\([1: "st", 2: "nd", 3: "rd"][n % 10 > 3 || (11...13).contains(n % 100) ? 0 : n % 10] ?? "th")"
        }
        let h = averages(game.home), a = averages(game.away)
        return [
            ("Table position", position(game.home), position(game.away)),
            ("Record", data.record(game.home)?.text ?? "-", data.record(game.away)?.text ?? "-"),
            ("Scored per game", h.0, a.0),
            ("Allowed per game", h.1, a.1),
        ]
    }

    private func summaryPill(count: Int, label: String, tint: Color) -> some View {
        VStack(spacing: 6) {
            Text("\(count)").font(.brand(.title3, weight: .bold)).foregroundStyle(.white).frame(width: 58, height: 36).background(tint, in: Capsule())
            Text(label).font(.brand(.caption)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity)
    }
}
