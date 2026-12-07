import SwiftUI
import HawkstopKit

/// A published stat table: player name (or date/split) first, then the sport's own columns, scrolling sideways.
struct StatTableGrid: View {
    let table: USportsTable
    var labelHeader = ""
    var dividers = false

    /// Columns of names or results ("Opponent", "W, 84-72") rather than numbers.
    private var textColumns: Set<Int> {
        Set(table.columns.indices.filter { column in
            let values = table.rows.compactMap { column < $0.values.count ? $0.values[column] : nil }.filter { !$0.isEmpty && $0 != "-" }
            return !values.isEmpty && values.filter { $0.contains(where: \.isLetter) }.count * 2 > values.count
        })
    }

    var body: some View {
        let textColumns = textColumns
        // Game logs list the whole schedule; rows with nothing but an opponent haven't been played.
        let rows = table.rows.filter { row in
            row.isGroup || row.values.filter { !$0.isEmpty && $0 != "-" }.count > textColumns.count
        }
        ScrollView(.horizontal, showsIndicators: false) {
            Grid(alignment: .trailing, horizontalSpacing: 14, verticalSpacing: 9) {
                GridRow {
                    Text(labelHeader).gridColumnAlignment(.leading)
                    ForEach(table.columns.indices, id: \.self) { column in
                        Text(table.columns[column].uppercased()).gridColumnAlignment(textColumns.contains(column) ? .leading : .trailing)
                    }
                }
                .font(.brand(.caption2, weight: .semibold)).foregroundStyle(.secondary)
                ForEach(rows.indices, id: \.self) { index in
                    let row = rows[index]
                    if dividers && index > 0 { Divider().overlay(Color.primary.opacity(0.06)) }
                    if row.isGroup {
                        Text(row.label.uppercased()).font(.brand(.caption2, weight: .semibold)).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
                            .gridCellColumns(table.columns.count + 1)
                    } else {
                        GridRow {
                            Text(row.label).lineLimit(1).frame(maxWidth: 180, alignment: .leading)
                            ForEach(table.columns.indices, id: \.self) { column in
                                Text(column < row.values.count ? row.values[column] : "")
                            }
                        }
                        .font(.brand(.footnote)).monospacedDigit()
                    }
                }
                if let totals = table.totals {
                    GridRow {
                        Text("Totals")
                        ForEach(table.columns.indices, id: \.self) { column in Text(column < totals.count ? totals[column] : "") }
                    }
                    .font(.brand(.footnote, weight: .bold)).monospacedDigit()
                }
            }
            .padding(.vertical, 2)
        }
    }
}

/// Every player table U SPORTS published for the selected team.
struct PlayerStatsSection: View {
    let data: GameDetailData
    var homeFirst = false
    @State private var team = 0

    var body: some View {
        let teams = homeFirst ? [data.game.home, data.game.away] : [data.game.away, data.game.home]
        VStack(alignment: .leading, spacing: 14) {
            UnderlineTabs(titles: teams.map(\.name), selection: $team)
            TeamBoxScore(data: data, team: teams[team], showsHeader: false)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One team's box score in the Apple Sports layout: logo and name, then Starters and Bench, each headed by
/// the sport's key columns. "All stats" switches to every column U SPORTS published.
struct TeamBoxScore: View {
    let data: GameDetailData
    let team: USportsTeamLine
    var showsHeader = true
    @State private var showsAll = false

    var body: some View {
        let tables = data.players(team)
        VStack(alignment: .leading, spacing: 12) {
            if showsHeader {
                HStack(spacing: 8) {
                    TeamLogo(asset: TeamLogoAsset.name(for: team.name), url: team.logoURL, size: 22)
                    Text(team.name).font(.brand(.headline))
                }
                .frame(maxWidth: .infinity)
            }
            if tables.isEmpty {
                Text("No player stats were published for \(team.name).")
                    .font(.brand(.subheadline)).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            ForEach(tables) { table in
                VStack(alignment: .leading, spacing: 8) {
                    if tables.count > 1 { Text(table.title).font(.brand(.subheadline, weight: .semibold)) }
                    BoxScoreTable(table: table, sport: data.game.sport, showsAll: showsAll)
                }
            }
            if tables.contains(where: { BoxScoreTable.keyColumns(for: $0, sport: data.game.sport).count < $0.columns.count }) {
                Button(showsAll ? "Key stats" : "All stats") { withAnimation(.snappy) { showsAll.toggle() } }
                    .font(.brand(.subheadline, weight: .semibold)).frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct BoxScoreTable: View {
    let table: USportsTable
    let sport: String
    var showsAll = false

    /// The handful of columns Apple Sports leads with, when this table has them.
    static func keyColumns(for table: USportsTable, sport: String) -> [Int] {
        let value = sport.lowercased()
        let wanted: [String] = if value.contains("basketball") { ["MIN", "PTS", "REB", "AST", "STL", "BLK"] }
            else if value.contains("hockey") { ["G", "A", "PTS", "+/-", "SOG", "PIM"] }
            else if value.contains("soccer") { ["MIN", "G", "A", "SH", "SOG"] }
            else if value.contains("volleyball") { ["K", "A", "SA", "DIG", "BS", "PTS"] }
            else { [] }
        let upper = table.columns.map { $0.uppercased() }
        let picked = wanted.compactMap { upper.firstIndex(of: $0) }
        return picked.count >= 3 ? picked : Array(table.columns.indices)
    }

    private struct Section: Identifiable {
        let id: Int
        let title: String
        let rows: [USportsTable.Row]
    }

    private var sections: [Section] {
        var result: [Section] = []
        var title = "Players"
        var rows: [USportsTable.Row] = []
        func flush() { if !rows.isEmpty { result.append(Section(id: result.count, title: title, rows: rows)) }; rows = [] }
        for row in table.rows {
            if row.isGroup {
                flush()
                let label = row.label.lowercased()
                title = label.contains("reserve") || label.contains("bench") || label.contains("sub") ? "Bench"
                    : label.contains("starter") ? "Starters" : row.label.capitalized
            } else if !Self.isTeamRow(row.label) {
                rows.append(row)
            }
        }
        flush()
        return result
    }

    private static func isTeamRow(_ label: String) -> Bool {
        let value = label.trimmingCharacters(in: .whitespaces).lowercased()
        return value == "team" || value == "tm team" || value.hasSuffix(" team") && value.split(separator: " ").count == 2
    }

    /// "9 Joshua Loblaw" → "J. Loblaw"; "LOBLAW, Joshua" → "J. Loblaw".
    static func shortName(_ label: String) -> String {
        var name = label.trimmingCharacters(in: .whitespaces)
        while let first = name.first, first.isNumber || first == "#" { name.removeFirst() }
        name = name.trimmingCharacters(in: .whitespaces)
        var parts: [String]
        if name.contains(",") {
            let pieces = name.split(separator: ",", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            parts = (pieces.count == 2 ? [pieces[1], pieces[0]] : pieces).flatMap { $0.split(separator: " ").map(String.init) }
        } else {
            parts = name.split(separator: " ").map(String.init)
        }
        parts = parts.map { $0.count > 1 && $0 == $0.uppercased() ? $0.capitalized : $0 }
        guard parts.count > 1, let initial = parts[0].first else { return parts.first ?? name }
        return "\(initial). " + parts.dropFirst().joined(separator: " ")
    }

    var body: some View {
        let columns = showsAll ? Array(table.columns.indices) : Self.keyColumns(for: table, sport: sport)
        if showsAll || columns.count > 7 {
            ScrollView(.horizontal, showsIndicators: false) { grid(columns).padding(.vertical, 2) }
        } else {
            keyStats(columns)
        }
    }

    /// Fixed-width number columns so names always get the remaining width and nothing pushes the card wider.
    private func keyStats(_ columns: [Int]) -> some View {
        VStack(spacing: 9) {
            ForEach(sections) { section in
                if section.id > 0 { Divider().overlay(Color.primary.opacity(0.08)).padding(.vertical, 4) }
                HStack(spacing: 4) {
                    Text(section.title).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(columns, id: \.self) { column in
                        Text(table.columns[column].uppercased()).lineLimit(1).minimumScaleFactor(0.7).frame(width: 34, alignment: .trailing)
                    }
                }
                .font(.brand(.caption)).foregroundStyle(.secondary)
                ForEach(section.rows.indices, id: \.self) { index in
                    let row = section.rows[index]
                    HStack(spacing: 4) {
                        Text(Self.shortName(row.label)).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading)
                        ForEach(columns, id: \.self) { column in
                            Text(column < row.values.count ? row.values[column] : "").lineLimit(1).minimumScaleFactor(0.7)
                                .frame(width: 34, alignment: .trailing)
                        }
                    }
                    .font(.brand(.footnote)).monospacedDigit()
                }
            }
        }
    }

    private func grid(_ columns: [Int]) -> some View {
        Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 9) {
            ForEach(sections) { section in
                if section.id > 0 { Divider().overlay(Color.primary.opacity(0.08)).padding(.vertical, 4) }
                GridRow {
                    Text(section.title).gridColumnAlignment(.leading)
                    ForEach(columns, id: \.self) { column in Text(table.columns[column].uppercased()) }
                }
                .font(.brand(.caption)).foregroundStyle(.secondary)
                ForEach(section.rows.indices, id: \.self) { index in
                    let row = section.rows[index]
                    GridRow {
                        Text(Self.shortName(row.label))
                        ForEach(columns, id: \.self) { column in Text(column < row.values.count ? row.values[column] : "") }
                    }
                    .font(.brand(.footnote)).monospacedDigit()
                }
            }
        }
        .lineLimit(1)
    }
}

/// The published play-by-play, a period at a time, newest period last like the source.
struct PlayByPlaySection: View {
    let data: GameDetailData
    @State private var period = 0
    @State private var scoringOnly = false
    @State private var limit = 30

    private var periods: [String] {
        var seen = Set<String>()
        return data.plays.map(\.period).filter { seen.insert($0).inserted }
    }

    var body: some View {
        let periods = periods
        let selected = periods.indices.contains(period) ? periods[period] : periods.first
        let filtered = data.plays.filter { $0.period == selected && (!scoringOnly || $0.isScoring) }
        // Live, the newest play leads; afterwards the period reads in order.
        let plays = data.score.isLive ? Array(filtered.reversed()) : filtered
        VStack(alignment: .leading, spacing: 12) {
            if periods.count > 1 {
                UnderlineTabs(titles: periods.map(Self.shortPeriod), selection: $period)
            }
            Button {
                withAnimation(.snappy) { scoringOnly.toggle() }
            } label: {
                Text("Scoring plays only").font(.brand(.caption, weight: .semibold))
                    .foregroundStyle(scoringOnly ? Color(.systemBackground) : Color.primary)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(scoringOnly ? Color.primary : Color.primary.opacity(0.1), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(scoringOnly ? .isSelected : [])
            if plays.isEmpty {
                Text(scoringOnly ? "No scoring plays in this period." : "No plays published for this period.")
                    .font(.brand(.subheadline)).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            ForEach(plays.prefix(limit)) { play in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(play.clock).font(.brand(.caption, weight: .semibold)).monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .leading)
                    if let side = play.side {
                        let team = side == .away ? data.game.away : data.game.home
                        TeamLogo(asset: side == .away ? data.game.awayAsset : data.game.homeAsset, url: team.logoURL, size: 18)
                            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 4 }
                    }
                    Text(Self.readable(play.text)).font(.brand(.subheadline, weight: play.isScoring ? .semibold : .regular))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let score = play.score, play.isScoring {
                        Text(score).font(.brand(.caption, weight: .bold)).monospacedDigit()
                    }
                }
            }
            if plays.count > limit {
                Button("Show all \(plays.count) plays") { limit = .max }
                    .font(.brand(.subheadline, weight: .semibold)).foregroundStyle(HawkstopColors.laurierGold)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { if data.score.isLive { period = max(0, periods.count - 1) } }
        .onChange(of: periods.count) { old, new in
            // Follow the game into a new period unless the reader has gone back to an earlier one.
            if data.score.isLive, period == old - 1 { period = new - 1 }
        }
        .onChange(of: period) { limit = 30 }
        .onChange(of: scoringOnly) { limit = 30 }
    }

    static func shortPeriod(_ period: String) -> String {
        period.replacingOccurrences(of: #" (Quarter|Half|Period|Set|Inning)$"#, with: "", options: .regularExpression)
    }

    /// Presto writes basketball players as "MOORE,ISAAK"; show them the way the box score does.
    static func readable(_ text: String) -> String {
        let pattern = #"\b([A-Z][A-Z'\-]+),([A-Z][A-Z'\-]+)\b"#
        let text = text.replacingOccurrences(of: #",?\s*On ice for [A-Z]+:\s*(?=,|\.|$)"#, with: "", options: .regularExpression)
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        var result = text
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let whole = Range(match.range, in: text), let last = Range(match.range(at: 1), in: text),
                  let first = Range(match.range(at: 2), in: text) else { continue }
            result.replaceSubrange(whole, with: "\(text[first].capitalized) \(text[last].capitalized)")
        }
        return result
    }
}

/// Who's on the floor right now, from the live feed, with each player's running line.
struct OnCourtSection: View {
    let data: GameDetailData
    /// Players with this many fouls are one away from fouling out (U SPORTS: 5).
    private let foulTrouble = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(data.onCourt, id: \.team.name) { side in
                let isAway = side.team == data.game.away
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                    GridRow {
                        HStack(spacing: 8) {
                            TeamLogo(asset: isAway ? data.game.awayAsset : data.game.homeAsset, url: side.team.logoURL, size: 20)
                            Text(side.team.name).font(.brand(.subheadline, weight: .semibold)).lineLimit(1)
                        }
                        .gridCellColumns(2)
                        ForEach(["PTS", "REB", "AST", "F"], id: \.self) { Text($0).frame(minWidth: 30, alignment: .trailing).gridColumnAlignment(.trailing) }
                            .font(.brand(.caption2, weight: .semibold)).foregroundStyle(.secondary)
                    }
                    ForEach(side.players) { player in
                        GridRow {
                            Text(player.number).font(.brand(.caption, weight: .semibold)).monospacedDigit().foregroundStyle(.secondary)
                                .frame(minWidth: 22, alignment: .leading)
                            Text(player.name).font(.brand(.subheadline)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                            Text("\(player.points)").font(.brand(.subheadline, weight: .semibold))
                            Text("\(player.rebounds)")
                            Text("\(player.assists)")
                            Text("\(player.fouls)").foregroundStyle(player.fouls >= foulTrouble ? Color.orange : Color.primary)
                        }
                        .font(.brand(.subheadline)).monospacedDigit()
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Number \(player.number), \(player.name): \(player.points) points, \(player.rebounds) rebounds, \(player.assists) assists, \(player.fouls) fouls")
                    }
                }
            }
            if data.onCourt.contains(where: { $0.players.isEmpty }) {
                Text("Lineup not published for one team.").font(.brand(.caption)).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// League ranks from the U SPORTS team stats page, plus the team's own game log and splits.
struct SeasonStatsSection: View {
    let data: GameDetailData
    var homeFirst = false
    @State private var team = 0
    @State private var tableTitle: String?

    var body: some View {
        let teams = homeFirst ? [data.game.home, data.game.away] : [data.game.away, data.game.home]
        let selected = teams[team]
        let ranks = data.rankings(selected)
        let pages = data.teamPage(selected) ?? []
        VStack(alignment: .leading, spacing: 14) {
            UnderlineTabs(titles: teams.map(\.name), selection: $team)
            if ranks.isEmpty && pages.isEmpty {
                if data.isLoadingTeamStats {
                    ForEach(0..<4, id: \.self) { _ in SkeletonLine(height: 14).padding(.vertical, 4) }
                } else {
                    Text("U SPORTS hasn't published season stats for \(selected.name) yet.")
                        .font(.brand(.subheadline)).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 8)
                }
            }
            ForEach(ranks, id: \.table.id) { item in
                if item.table.id != ranks.first?.table.id { Divider().overlay(Color.primary.opacity(0.06)) }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(item.table.title).font(.brand(.subheadline, weight: .semibold))
                        Spacer()
                        if !item.rank.isEmpty {
                            Text("\(Self.ordinal(item.rank)) of \(item.table.rows.count)").font(.brand(.caption, weight: .semibold))
                                .foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                    HStack(spacing: 0) {
                        ForEach(item.table.columns.indices.filter { !["rk", "gp"].contains(item.table.columns[$0].lowercased()) }, id: \.self) { index in
                            VStack(spacing: 2) {
                                Text(index < item.row.values.count ? item.row.values[index] : "-").font(.brand(.subheadline, weight: .semibold))
                                    .lineLimit(1).minimumScaleFactor(0.7)
                                Text(item.table.columns[index].uppercased()).font(.brand(.caption2)).foregroundStyle(.secondary).lineLimit(1)
                            }
                            .monospacedDigit().frame(maxWidth: .infinity)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
            if !pages.isEmpty {
                let current = pages.first { $0.title == tableTitle } ?? pages[0]
                Menu {
                    Picker("Table", selection: Binding(get: { current.title }, set: { tableTitle = $0 })) {
                        ForEach(pages, id: \.title) { Text($0.title).tag($0.title) }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(current.title).font(.brand(.subheadline, weight: .semibold))
                        VStack(spacing: -3) {
                            FASymbol("chevron.up")
                            FASymbol("chevron.down")
                        }
                        .font(.brand(size: 9, weight: .bold))
                    }
                    .foregroundStyle(.primary)
                }
                Divider().overlay(Color.primary.opacity(0.06))
                StatTableGrid(table: current, dividers: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func ordinal(_ text: String) -> String {
        guard let n = Int(text) else { return text }
        let suffix = (11...13).contains(n % 100) ? "th" : [1: "st", 2: "nd", 3: "rd"][n % 10] ?? "th"
        return "\(n)\(suffix)"
    }
}
