import Foundation
import Testing
@testable import HawkstopKit

private func fixture(_ name: String) throws -> String {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/usports/\(name)")
    return try String(contentsOf: url, encoding: .utf8)
}

private func day(_ text: String) -> Date { USportsParsing.dayFormatter.date(from: text)! }

@Test func compositeReadsEverySportWithScoresLogosAndFlags() throws {
    let games = USportsParsing.composite(try fixture("composite-2026-11-01.html"), day: day("2026-11-01"))
    #expect(games.count >= 15)
    let game = try #require(games.first { $0.boxScorePath == "/sports/mbkb/2026-27/boxscores/20261101_bfvv.xml" })
    #expect(game.sport == "Men's Basketball")
    #expect(game.sportPath == "mbkb" && game.season == "2026-27")
    #expect(game.away.name == "UBCO" && game.home.name == "Thompson Rivers")
    #expect(game.away.score == 89 && game.home.score == 101)
    #expect(game.home.isWinner && !game.away.isWinner)
    #expect(game.home.teamID == "pwmvzluz79vb17yk")
    #expect(game.phase == .final)
    #expect(Set(games.map(\.sportPath)).isSuperset(of: ["mbkb", "mice", "wvball"]))
    #expect(games.contains { $0.status == "Final - OT" })
}

@Test func compositeUpcomingDayKeepsVenueLocalTimes() throws {
    let games = USportsParsing.composite(try fixture("composite-2026-11-06.html"), day: day("2026-11-06"))
    #expect(games.count > 60)
    #expect(games.allSatisfy { $0.phase == .scheduled })
    let laurier = try #require(games.first { $0.home.name == "Laurier" && $0.sportPath == "mbkb" })
    #expect(laurier.away.name == "McMaster")
    #expect(laurier.hasTime)
    #expect(laurier.start == ISO8601DateFormatter().date(from: "2026-11-07T01:00:00Z"))
    #expect(laurier.boxScorePath == "/sports/mbkb/2026-27/boxscores/20261106_lpkf.xml")
    #expect(laurier.isConference)
}

@Test func compositeReadsChampionshipLiveGamesWithLiveStatsLinks() throws {
    let html = """
    <div class="card w-100 event-row postseason has-links event-box"><a href="/sports/wrugby/2026-27c/schedule" class="sport">Women's Rugby</a><div class="cal-status"><span class="fa fa-circle"></span><div class="inProgress">53rd minute</div></div>
    <div class="list-events-participants team"><span class="team-name" title="#5 Ottawa">#5 Ottawa</span><img src="https://cdn.prestosports.com/action/cdn/logos/id/za1o2gav2vvvw686.png"/><div class="event-result team-result"> 14 </div></div>
    <div class="list-events-participants team"><span class="team-name" title="#4 Guelph"><span class="va text-muted fw-normal">at</span> #4 Guelph</span><img src="https://cdn.prestosports.com/action/cdn/logos/id/vu2gvo31r17ts9sq.png"/><div class="event-result team-result">22</div></div>
    <a aria-label="Quarterfinal: Live stats" href="/sports/wrugby/2026-27c/live"><span class="text">Live stats</span></a></div>
    <div class="card w-100 event-row neutral postseason result has-links event-box"><a href="/sports/wrugby/2026-27c/schedule" class="sport">Women's Rugby</a><div class="cal-status">Final</div>
    <div class="list-events-participants team"><span class="team-name" title="#7 Brock">#7 Brock</span><img src="https://cdn.prestosports.com/action/cdn/logos/id/brock123.png"/><div class="event-result team-result">7</div></div>
    <div class="list-events-participants team"><span class="team-name" title="#2 Victoria"><span class="va text-muted fw-normal">vs</span> #2 Victoria</span><img src="https://cdn.prestosports.com/action/cdn/logos/id/vic456.png"/><div class="event-result team-result">52</div></div>
    <a aria-label="Quarterfinal: Live stats" href="/sports/wrugby/2026-27c/live"><span class="text">Live stats</span></a></div>
    <div class="card w-100 event-row neutral postseason has-links event-box"><a href="/sports/wrugby/2026-27c/schedule" class="sport">Women's Rugby</a><div class="cal-status">4:00 PM EST</div>
    <div class="list-events-participants team"><span class="team-name" title="#8 UBC">#8 UBC</span><img src="https://cdn.prestosports.com/action/cdn/logos/id/ubc789.png"/><div class="event-result team-result"></div></div>
    <div class="list-events-participants team"><span class="team-name" title="#1 Queen's"><span class="va text-muted fw-normal">vs</span> #1 Queen's</span><img src="https://cdn.prestosports.com/action/cdn/logos/id/queens012.png"/><div class="event-result team-result"></div></div>
    <a aria-label="Quarterfinal: Live stats" href="/sports/wrugby/2026-27c/live"><span class="text">Live stats</span></a></div>
    """
    let games = USportsParsing.composite(html, day: day("2026-11-04"))
    #expect(games.count == 3)
    let live = try #require(games.first { $0.away.name == "#5 Ottawa" })
    #expect(live.phase == .live)
    #expect(live.season == "2026-27c" && live.isPostseason && live.status == "53rd minute")
    #expect(live.away.score == 14 && live.home.score == 22)
    #expect(live.boxScorePath == nil)
    #expect(live.liveStatsPath == "/sports/wrugby/2026-27c/live")
    #expect(live.liveStatsURL?.absoluteString == "https://en.usports.ca/sports/wrugby/2026-27c/live")
    #expect(games.first { $0.status == "Final" }?.phase == .final)
    let upcoming = try #require(games.first { $0.away.name == "#8 UBC" })
    #expect(upcoming.phase == .scheduled && upcoming.hasTime)
}

@Test func leagueScheduleRecoversDatesTeamsAndResults() throws {
    let games = USportsParsing.schedule(try fixture("schedule-mbkb.html"), sportPath: "mbkb", season: "2026-27")
    #expect(games.count >= 55)
    #expect(games.allSatisfy { $0.sport == "Men's Basketball" })
    let finals = games.filter { $0.phase == .final }
    #expect(!finals.isEmpty)
    #expect(finals.allSatisfy { $0.away.score != nil && $0.home.score != nil && ($0.away.isWinner || $0.home.isWinner) })
    #expect(games.allSatisfy { $0.away.teamID != nil && $0.home.teamID != nil })
    #expect(games.first.map { Calendar.current.component(.year, from: $0.start) } == 2026)
}

@Test func basketballBoxScoreHasLineScoreAndTeamStats() throws {
    let box = USportsParsing.boxScore(try fixture("boxscore-mbkb-final.html"))
    #expect(box.periodLabels == ["1", "2", "3", "4"])
    #expect(box.lines.map(\.team) == ["UBCO", "Thompson Rivers"])
    #expect(box.lines.map(\.total) == ["89", "101"])
    #expect(box.lines[0].periods == ["16", "20", "26", "27"])
    #expect(box.teamStats.contains(USportsStat(label: "Rebounds", away: "36", home: "37")))
    #expect(box.teamStats.contains { $0.label == "Field Goal %" })
    #expect(box.live == nil)
}

@Test func hockeyBoxScoreHasScoringShotsAndPowerPlays() throws {
    let box = USportsParsing.boxScore(try fixture("boxscore-mice-final.html"))
    #expect(box.periodLabels == ["1", "2", "3"])
    #expect(box.lines.map(\.total) == ["5", "2"])
    #expect(box.teamStats.contains(USportsStat(label: "Shots", away: "29", home: "28")))
    #expect(box.teamStats.contains(USportsStat(label: "Power plays", away: "2/7", home: "2/12")))
    #expect(box.scoring.first?.period == "1st")
    #expect(box.scoring.first?.team == "Queen's")
    #expect(box.info.contains { $0.label == "Attendance" && $0.away == "167" })
}

@Test func pregameBoxScoreExposesTheLiveHandleAndLiveJSONDecodes() throws {
    let box = USportsParsing.boxScore(try fixture("boxscore-mbkb-pregame.html"))
    let handle = try #require(box.live)
    #expect(handle.eventID == "lpkfkecwoql3dube")
    #expect(handle.hash == "IVokzwwqKIGH6ECGkhDCKsnD8QKvJYUz")
    #expect(handle.isPregame && !handle.isFinal)
    let live = try USportsParsing.live(Data(try fixture("liveupdate-pregame.json").utf8))
    #expect(live.statusCode == "-2")
    #expect(live.away?.name == "McMaster" && live.home?.name == "Laurier")
    #expect(!live.hasStarted)
}

@Test func liveURLEncodesPlusInHash() {
    let handle = USportsLiveHandle(eventID: "l5g1proc6x2saqwk", hash: "8krVfIHgbNhuFQXk9Rf+zsnD8QKvJYUz", isPregame: false, isFinal: false)
    let url = USportsClient.liveURL(handle).absoluteString
    #expect(url.hasSuffix("liveupdate?e=l5g1proc6x2saqwk&h=8krVfIHgbNhuFQXk9Rf%2BzsnD8QKvJYUz"))
}

@Test func liveJSONReadsRealInProgressFeed() throws {
    let live = try USportsParsing.live(Data(try fixture("liveupdate-live.json").utf8))
    #expect(live.hasStarted && !live.isComplete)
    #expect(live.period == 1 && live.clock == "03:42")
    #expect(live.away?.name == "Saint Mary's" && live.away?.score == 13 && live.away?.periods == ["13"])
    #expect(live.home?.name == "Dalhousie" && live.home?.score == 12)
    #expect(live.stats.first { $0.label == "Field Goal" }.map { [$0.away, $0.home] } == ["5-9", "4-9"])
}

@Test func liveJSONReadsPlaysAndPlayersOnCourt() throws {
    let live = try USportsParsing.live(Data(try fixture("liveupdate-live.json").utf8))
    #expect(live.plays.count == 73)
    #expect(live.plays.filter(\.isScoring).count == 13)
    let first = try #require(live.plays.first)
    #expect(first.period == "1st Quarter" && first.clock == "09:45" && first.side == .home)
    #expect(first.text == "Austin Thomson made dunk" && first.score == "0 - 2" && first.isScoring)
    #expect(live.plays[1].text == "Dalhousie assist")
    #expect(live.plays.last?.text == "Isaiah Graham-Roache defensive rebound" && live.plays.last?.score == nil)
    #expect(live.plays.contains { $0.text.hasSuffix("checks in") })
    #expect(live.plays.contains { $0.text == "Dalhousie timeout" || $0.text == "Saint Mary's timeout" })
    #expect(live.away?.onCourt.map(\.number) == ["1", "2", "4", "7", "14"])
    #expect(live.away?.onCourt.first == USportsLivePlayer(number: "1", name: "Ben Dale", points: 4, rebounds: live.away?.onCourt.first?.rebounds ?? 0,
                                                          assists: live.away?.onCourt.first?.assists ?? 0, fouls: 0))
    #expect(live.home?.onCourt.map(\.name).last == "Riley Stewart" && live.home?.onCourt.last?.points == 8)
}

@Test func liveReadableNameFlipsPrestoCheckname() {
    #expect(USportsParsing.readableName("GRAHAM-ROACHE,ISAIAH") == "Isaiah Graham-Roache")
    #expect(USportsParsing.readableName("TEAM") == "Team")
}

@Test func liveJSONReadsScoresPeriodsAndClock() throws {
    let json = #"""
    {"data":"{\"team\":[{\"vh\":\"V\",\"name\":\"McMaster\",\"record\":\"3-1\",\"linescore\":{\"score\":\"41\",\"lineprd\":[{\"prd\":\"1\",\"score\":\"20\"},{\"prd\":\"2\",\"score\":\"21\"}]},\"totals\":{\"stats\":{\"fgm\":\"15\",\"fga\":\"30\",\"treb\":\"19\"}}},{\"vh\":\"H\",\"name\":\"Laurier\",\"linescore\":{\"score\":\"44\",\"lineprd\":[{\"prd\":\"1\",\"score\":\"24\"},{\"prd\":\"2\",\"score\":\"20\"}]},\"totals\":{\"stats\":{\"fgm\":\"17\",\"fga\":\"33\",\"treb\":\"22\"}}}],\"status\":{\"period\":\"3\",\"clock\":\"07:12\"},\"network\":{\"statusCode\":\"1\"}}"}
    """#
    let live = try USportsParsing.live(Data(json.utf8))
    #expect(live.hasStarted)
    #expect(live.period == 3 && live.clock == "07:12")
    #expect(live.away?.score == 41 && live.home?.score == 44)
    #expect(live.home?.periods == ["24", "20"])
    #expect(live.stats.contains(USportsStat(label: "Field Goal", away: "15-30", home: "17-33")))
    #expect(live.stats.contains(USportsStat(label: "Rebounds", away: "19", home: "22")))
}

@Test func broadcastTableListsPlatformsPerChampionshipGame() throws {
    let rows = USportsParsing.broadcasts(try fixture("broadcasts.html"), now: day("2026-11-03"))
    let first = try #require(rows.first { $0.sportCode == "Rugby-F" && $0.game == "QF # 1" })
    #expect(first.timeET == "11:00")
    #expect(first.links.map(\.platform) == [.cbcGem, .cbcSports, .cbcYouTube, .iciTouTV])
    #expect(first.matches(sport: "Women's Rugby"))
    #expect(!first.matches(sport: "Men's Rugby"))
    let consolation = try #require(rows.first { $0.game.hasPrefix("Consol. SF") && $0.sportCode == "Rugby-F" })
    #expect(consolation.links.map(\.platform) == [.cbcYouTube, .iciTouTV])
}

// MARK: Players, play-by-play, team pages

@Test func basketballBoxScoreHasPlayersAndSidedPlayByPlay() throws {
    let box = USportsParsing.boxScore(try fixture("boxscore-mbkb-final.html"))
    #expect(box.players.map(\.team) == ["UBCO", "Thompson Rivers"])
    let ubco = try #require(box.players.first)
    #expect(ubco.columns.first == "MIN" && ubco.columns.last == "PTS")
    #expect(ubco.rows.first?.isGroup == true && ubco.rows.first?.label == "Starters")
    let moore = try #require(ubco.rows.first { $0.label == "3 Isaak Moore" })
    #expect(moore.values.last == "18" && moore.values.count == ubco.columns.count)
    #expect(ubco.totals?.last == "89")
    #expect(box.plays.count > 400)
    let first = try #require(box.plays.first)
    #expect(first.period == "1st Quarter" && first.clock == "09:50" && first.side == .away)
    #expect(box.plays.contains { $0.score == "2 - 0" && $0.isScoring })
}

@Test func hockeyBoxScoreSplitsSkatersAndGoalies() throws {
    let box = USportsParsing.boxScore(try fixture("boxscore-mice-otfinal.html"))
    #expect(box.players.map(\.title) == ["Skaters", "Goalies", "Skaters", "Goalies"])
    #expect(box.players.map(\.team) == ["Concordia", "Concordia", "Carleton", "Carleton"])
    let skaters = box.players[0]
    #expect(!skaters.columns.contains("POS"))
    #expect(skaters.rows.contains { $0.label == "44 Alexandre Nadeau" })
    let goalies = box.players[1]
    #expect(goalies.columns == ["GA", "Min", "SV", "S", "PIM"])
    #expect(goalies.rows.first?.values == ["5", "62:46", "19", "24", "0"])
    #expect(box.info.contains { $0.label == "Game length" && $0.away == "2:16" })
    #expect(box.info.contains { $0.label == "Attendance" && $0.away == "95" })

    let plays = USportsParsing.plays(try fixture("plays-mice.html"))
    #expect(plays.first?.period == "1st" && plays.first?.clock == "06:33")
    #expect(plays.filter(\.isScoring).count == 9)
    #expect(plays.contains { $0.period == "OT" })
}

@Test func soccerAndFootballBoxScoresAlternateTeams() throws {
    let soccer = USportsParsing.boxScore(try fixture("boxscore-wsoc-final.html"))
    #expect(soccer.players.map(\.title) == ["Players", "Players", "Goalies", "Goalies"])
    #expect(soccer.players.map(\.team) == ["Victoria", "UFV", "Victoria", "UFV"])
    #expect(soccer.players[2].columns == ["SOG", "GA", "SV", "Min"])
    #expect(soccer.plays.contains { $0.period == "2nd" })

    let football = USportsParsing.boxScore(try fixture("boxscore-fball-final.html"))
    let passing = football.players.filter { $0.title == "Passing" }
    #expect(passing.map(\.team) == ["Calgary", "Alberta"])
    #expect(passing[0].rows.first?.label == "David Jordan")
    #expect(football.players.contains { $0.title == "Defensive Statistics" && $0.team == "Alberta" })
    #expect(football.info.contains { $0.label == "Stadium" && $0.away == "Foote Field" })
    #expect(football.info.contains { $0.label == "Officials" && $0.away.hasPrefix("Kyle Miller (Referee)") })
    #expect(USportsParsing.plays(try fixture("plays-fball.html")).count > 200)
}

@Test func teamRankingsAndTeamPageReadEveryTab() throws {
    let rankings = USportsParsing.teamRankings(try fixture("teams-mbkb.html"))
    #expect(rankings.tables.first?.title == "Offense Shooting")
    #expect(rankings.tables.count == 8)
    #expect(rankings.slugs["zpk0r38uf94wa1r6"] == "laurier")
    let laurier = try #require(rankings.tables[0].rows.first { $0.slug == "laurier" })
    #expect(laurier.label == "Laurier" && laurier.values.first == "38")

    let page = USportsParsing.labelledTables(try fixture("team-mbkb-laurier.html"))
    let log = try #require(page.first { $0.title == "Game Log · Shooting" })
    #expect(log.columns.first == "Opponent")
    #expect(log.rows.contains { $0.label == "Sep 25" && $0.values.first == "Queen's" })
    let splits = try #require(page.first { $0.title == "Split Stats · Offense Shooting" })
    #expect(splits.rows.first?.label == "Total")
}
