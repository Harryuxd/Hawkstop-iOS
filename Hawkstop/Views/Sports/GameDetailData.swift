import Foundation
import HawkstopKit

/// Everything a game screen shows, derived only from what U SPORTS published (box score, live JSON, league schedule).
struct GameDetailData {
    let game: USportsGame
    let box: USportsBoxScore?
    let live: USportsLiveState?
    let season: [USportsGame]?
    var rankings: USportsTeamRankings?
    var teamPages: (away: [USportsTable]?, home: [USportsTable]?) = (nil, nil)
    var isLoadingTeamStats = false

    var score: ScoreState { ScoreState(game: game, live: live) }

    /// The live feed's plays while the game is on (the published page lags it); the box score's once it's final.
    var plays: [USportsPlayEvent] {
        let published = box?.plays ?? [], streamed = live?.plays ?? []
        if score.isLive, !streamed.isEmpty { return streamed }
        return published.isEmpty ? streamed : published
    }

    /// Away then home, only while the game is live and the feed says who's on the floor.
    var onCourt: [(team: USportsTeamLine, players: [USportsLivePlayer])] {
        guard score.isLive, let live else { return [] }
        let sides = [(game.away, live.away?.onCourt ?? []), (game.home, live.home?.onCourt ?? [])]
        return sides.contains { !$0.1.isEmpty } ? sides.map { ($0.0, $0.1) } : []
    }
    var hasPlayers: Bool { !(box?.players.isEmpty ?? true) }

    /// Player tables for one side. Tables name their team; anything unnamed follows the box score's team order.
    func players(_ team: USportsTeamLine) -> [USportsTable] {
        guard let box else { return [] }
        let wantsAway = team == game.away
        return box.players.filter { table in
            guard let name = table.team else { return false }
            if let side = side(named: name) { return side == wantsAway }
            guard let index = box.lines.firstIndex(where: { $0.team.hasPrefix(name) }) else { return false }
            return (index == 0) != boxIsFlipped ? wantsAway : !wantsAway
        }
    }

    /// `true` for away, `false` for home, `nil` when the name matches neither.
    private func side(named name: String) -> Bool? {
        func key(_ text: String) -> String { text.lowercased().filter(\.isLetter) }
        let value = key(name), away = key(game.away.name), home = key(game.home.name)
        func matches(_ team: String) -> Bool { !team.isEmpty && (value == team || value.hasPrefix(team) || team.hasPrefix(value)) }
        if matches(away) && !matches(home) { return true }
        if matches(home) && !matches(away) { return false }
        return nil
    }

    func teamPage(_ team: USportsTeamLine) -> [USportsTable]? { team == game.away ? teamPages.away : teamPages.home }

    /// The team's row in each league ranking table, with its place.
    func rankings(_ team: USportsTeamLine) -> [(table: USportsTable, row: USportsTable.Row, rank: String)] {
        guard let id = team.teamID, let tables = rankings?.tables else { return [] }
        return tables.compactMap { table in
            guard let row = table.rows.first(where: { $0.teamID == id }) else { return nil }
            let rank = table.columns.firstIndex { $0.lowercased() == "rk" }.flatMap { $0 < row.values.count ? row.values[$0] : nil } ?? ""
            return (table, row, rank)
        }
    }

    var periodLabels: [String] {
        if let box, !box.periodLabels.isEmpty { return box.periodLabels }
        let count = max(live?.away?.periods.count ?? 0, live?.home?.periods.count ?? 0)
        return (0..<count).map { "\($0 + 1)" }
    }

    /// Away row then home row.
    var lines: [USportsLine] {
        if let live, score.isLive, let away = live.away, let home = live.home, !away.periods.isEmpty {
            return [USportsLine(team: away.name, periods: away.periods, total: away.score.map(String.init) ?? "-"),
                    USportsLine(team: home.name, periods: home.periods, total: home.score.map(String.init) ?? "-")]
        }
        guard let lines = box?.lines else { return [] }
        return boxIsFlipped ? lines.reversed() : lines
    }

    /// Box scores sometimes list the home team first; detect it by name so rows and stat columns stay away/home.
    private var boxIsFlipped: Bool {
        guard let lines = box?.lines, lines.count == 2 else { return false }
        func key(_ name: String) -> String { name.lowercased().filter(\.isLetter) }
        let first = key(lines[0].team), away = key(game.away.name), home = key(game.home.name)
        func matches(_ team: String) -> Bool { !team.isEmpty && (first.contains(team) || team.contains(first)) }
        return matches(home) && !matches(away)
    }

    var stats: [USportsStat] {
        if let live, score.isLive, !live.stats.isEmpty { return live.stats }
        let rows = (box?.teamStats ?? []).filter { !$0.label.lowercased().contains("trends") }
        return boxIsFlipped ? rows.map { USportsStat(label: $0.label, away: $0.home, home: $0.away) } : rows
    }

    var scoring: [USportsPlay] { box?.scoring ?? [] }

    /// Box score site details first ("Foote Field, Edmonton, AB"), then the schedule's venue, then the home school's city.
    var venue: String? {
        let info = box?.info ?? []
        let site = ["Stadium", "Site", "Venue", "Location"].compactMap { label in info.first { $0.label == label }?.away }
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var parts: [String] = []
        for part in site where !parts.contains(where: { $0.localizedCaseInsensitiveContains(part) || part.localizedCaseInsensitiveContains($0) }) {
            parts.append(part)
        }
        if !parts.isEmpty { return parts.joined(separator: ", ") }
        if let venue = game.venue { return venue }
        return game.isNeutral ? nil : TeamLogoAsset.homeCity(for: game.home.name)
    }

    var info: [USportsStat] {
        var rows: [USportsStat] = [USportsStat(label: "Date", away: game.start.formatted(.dateTime.weekday(.wide).month(.wide).day().year()), home: "")]
        if game.hasTime { rows.append(USportsStat(label: "Time", away: game.start.formatted(date: .omitted, time: .shortened).brandSpacing, home: "")) }
        if let venue = game.venue { rows.append(USportsStat(label: "Venue", away: venue, home: "")) }
        for item in box?.info ?? [] where !["Date/Time", "Date"].contains(item.label) && !rows.contains(where: { $0.label == item.label }) {
            if item.label == "Technical fouls" {
                let fouls = item.away.components(separatedBy: ";").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .")) }
                guard !fouls.allSatisfy({ $0.hasSuffix("-None") }) else { continue }
                rows.append(USportsStat(label: item.label, away: fouls.joined(separator: ", "), home: ""))
                continue
            }
            rows.append(item)
        }
        return rows
    }

    private var finals: [USportsGame] {
        (season ?? []).filter { $0.phase == .final && $0.away.score != nil && $0.home.score != nil }
    }

    func record(_ team: USportsTeamLine) -> SportsRecord? {
        guard let id = team.teamID, season != nil else { return nil }
        var record = SportsRecord()
        for item in finals where !item.isExhibition && item.involves(teamID: id) {
            let mine = item.home.teamID == id ? item.home : item.away
            let theirs = item.home.teamID == id ? item.away : item.home
            if mine.score == theirs.score { record.ties += 1 } else if mine.isWinner || (mine.score ?? 0) > (theirs.score ?? 0) { record.wins += 1 } else { record.losses += 1 }
        }
        return record.isEmpty ? nil : record
    }

    /// Most recent first, before this game.
    func form(_ team: USportsTeamLine, limit: Int = 5) -> [USportsGame] {
        guard let id = team.teamID else { return [] }
        return Array(finals.filter { $0.involves(teamID: id) && $0.start < game.start }.sorted { $0.start > $1.start }.prefix(limit))
    }

    var headToHead: [USportsGame] {
        guard let a = game.away.teamID, let h = game.home.teamID else { return [] }
        return finals.filter { $0.id != game.id && $0.involves(teamID: a) && $0.involves(teamID: h) }.sorted { $0.start > $1.start }
    }

    func outcome(of game: USportsGame, for team: USportsTeamLine) -> AthleticsFixture.Outcome? {
        guard let id = team.teamID, let a = game.away.score, let h = game.home.score else { return nil }
        let mine = game.home.teamID == id ? h : a, theirs = game.home.teamID == id ? a : h
        return mine == theirs ? .tie : mine > theirs ? .win : .loss
    }

    struct Standing: Identifiable {
        let team: USportsTeamLine
        var wins = 0, losses = 0, ties = 0, pointsFor = 0, pointsAgainst = 0
        var id: String { team.teamID ?? team.name }
        var played: Int { wins + losses + ties }
        var pct: Double { played == 0 ? 0 : (Double(wins) + Double(ties) / 2) / Double(played) }
        var diff: Int { pointsFor - pointsAgainst }
    }

    /// Conference table from published conference finals; U SPORTS' own standings page is empty early in the season.
    var standings: (conference: String, rows: [Standing])? {
        guard let conference = game.conference, season != nil else { return nil }
        var table: [String: Standing] = [:]
        for item in finals where item.isConference && !item.isExhibition && !item.isPostseason
            && TeamLogoAsset.conference(for: item.home.name) == conference && TeamLogoAsset.conference(for: item.away.name) == conference {
            for (team, other) in [(item.home, item.away), (item.away, item.home)] {
                guard let id = team.teamID, let mine = team.score, let theirs = other.score else { continue }
                var row = table[id] ?? Standing(team: team)
                if mine == theirs { row.ties += 1 } else if mine > theirs { row.wins += 1 } else { row.losses += 1 }
                row.pointsFor += mine
                row.pointsAgainst += theirs
                table[id] = row
            }
        }
        for team in [game.home, game.away] where TeamLogoAsset.conference(for: team.name) == conference {
            if let id = team.teamID, table[id] == nil { table[id] = Standing(team: team) }
        }
        guard table.count > 2 else { return nil }
        let rows = table.values.sorted { ($0.pct, $0.wins, $0.diff) > ($1.pct, $1.wins, $1.diff) }
        return (conference, rows)
    }

    /// Which side of a stat row reads better, for FotMob-style highlighting. Lower is better for turnovers and fouls.
    static func better(_ stat: USportsStat) -> (away: Bool, home: Bool) {
        func value(_ text: String) -> Double? {
            if text.contains("/") || (text.contains("-") && !text.hasPrefix("-")) {
                let parts = text.split(whereSeparator: { $0 == "/" || $0 == "-" }).compactMap { Double($0) }
                return parts.count == 2 && parts[1] > 0 ? parts[0] / parts[1] : nil
            }
            return Double(text.replacingOccurrences(of: "%", with: ""))
        }
        guard let a = value(stat.away), let h = value(stat.home), a != h else { return (false, false) }
        let lowerIsBetter = ["turnover", "foul", "penalt", "pim"].contains { stat.label.lowercased().contains($0) }
        return lowerIsBetter ? (a < h, h < a) : (a > h, h > a)
    }

    /// Share of the bar for the away side, for Apple Sports–style stat bars.
    static func share(_ stat: USportsStat) -> Double? {
        func lead(_ text: String) -> Double? { Double(text.split(whereSeparator: { "-/% ".contains($0) }).first ?? "") }
        guard let a = lead(stat.away), let h = lead(stat.home), a + h > 0 else { return nil }
        return a / (a + h)
    }
}
