import Foundation

extension USportsClient {
    /// Sports whose box-score page leaves play-by-play to `?view=plays`.
    public func plays(path: String) async throws -> [USportsPlayEvent] {
        USportsParsing.plays(try await text("\(path)?view=plays"))
    }

    public func teamRankings(sportPath: String, season: String) async throws -> USportsTeamRankings {
        USportsParsing.teamRankings(try await text("/sports/\(sportPath)/\(season)/teams"))
    }

    /// A team's game log, splits and attendance (`/sports/<sport>/<season>/teams/<slug>`; every view is on one page).
    public func teamPage(sportPath: String, season: String, slug: String) async throws -> [USportsTable] {
        USportsParsing.labelledTables(try await text("/sports/\(sportPath)/\(season)/teams/\(slug)"))
            .filter { !$0.title.hasPrefix("Team Profile") && !$0.title.hasPrefix("Lineup") }
    }
}

extension USportsParsing {
    struct Cell { let text: String; let isHeader: Bool; let classes: String; let html: String }
    struct Row { let classes: String; let cells: [Cell] }

    static func detailedRows(_ table: String) -> [Row] {
        matches(#"<tr([^>]*)>(.*?)</tr>"#, in: table).map { row in
            Row(classes: row.groups[0], cells: matches(#"<(t[hd])([^>]*)>(.*?)</t[hd]>"#, in: row.groups[1]).map { cell in
                let visible = regex(#"<span style="display:\s*none">.*?</span>"#).stringByReplacingMatches(
                    in: cell.groups[2], range: NSRange(location: 0, length: (cell.groups[2] as NSString).length), withTemplate: "")
                return Cell(text: strip(visible), isHeader: cell.groups[0] == "th", classes: cell.groups[1], html: cell.groups[2])
            })
        }
    }

    private static func key(_ name: String) -> String { name.lowercased().filter(\.isLetter) }

    private static func team(in text: String, among teams: [String]) -> String? {
        let value = key(text)
        guard !value.isEmpty else { return nil }
        return teams.first { let team = key($0); return !team.isEmpty && (value == team || value.hasPrefix(team)) }
    }

    private static let periodPattern = #"^(\d+(st|nd|rd|th)( (quarter|half|period|set|inning))?|\d*ot\d*|overtime|shootout|extra time|so)$"#

    static func isPeriod(_ text: String) -> Bool { first(periodPattern, in: text.lowercased()) != nil }

    // MARK: Player box scores

    /// Every player table on a box-score page, assigned to a team. Tables that repeat (basketball publishes one set
    /// per half) keep their first, full-game copy.
    static func players(_ html: String, teams rawTeams: [String]) -> [USportsTable] {
        let teams = rawTeams.map { $0.replacingOccurrences(of: #"\s*\(.*\)$"#, with: "", options: .regularExpression) }
        let skipFirst: Set<String> = ["final", "scoring", "stat", "shots", "saves", "corner kicks", "fouls", "power plays", "scoring summary",
                                      "penalty summary", "other information", "date/time", "prd", "period", "rk", "date", ""]
        let totalsLast: Set<String> = ["t", "total", "final", "f"]
        var result: [USportsTable] = []

        for table in matches(#"<table.*?</table>"#, in: html) {
            let caption = first(#"<caption[^>]*>(.*?)</caption>"#, in: table.whole)?.first.map(strip) ?? ""
            let rows = detailedRows(table.whole)
            if isPeriod(caption) || rows.contains(where: { $0.classes.contains("visitor") || $0.classes.contains("row home") }) { continue }

            var team = Self.team(in: caption, among: teams)
            var tableTitle: String?
            var current: USportsTable?
            var nameColumns = 1

            func flush() {
                guard var table = current, table.rows.contains(where: { !$0.isGroup }) else { current = nil; return }
                let empty = table.columns.indices.filter { index in table.rows.allSatisfy { $0.isGroup || index >= $0.values.count || $0.values[index].isEmpty } }
                for index in empty.reversed() {
                    table.columns.remove(at: index)
                    for row in table.rows.indices where index < table.rows[row].values.count { table.rows[row].values.remove(at: index) }
                    if let totals = table.totals, index < totals.count { table.totals!.remove(at: index) }
                }
                result.append(table)
                current = nil
            }

            for row in rows {
                let texts = row.cells.map(\.text)
                if row.cells.count >= 3, row.cells.dropFirst().allSatisfy(\.isHeader) {
                    flush()
                    let head = texts[0].lowercased()
                    guard !skipFirst.contains(head), !totalsLast.contains(texts.last!.lowercased()), !texts.contains("Statistics") else { continue }
                    nameColumns = texts[0] == "#" ? 2 : 1
                    var title = texts[nameColumns - 1]
                    if let named = Self.team(in: title, among: teams) {
                        team = named
                        title = tableTitle ?? "Players"
                    } else if ["player", "players"].contains(title.lowercased()) {
                        title = "Players"
                    }
                    current = USportsTable(title: title.capitalized(with: Locale(identifier: "en_CA")), team: team,
                                           columns: Array(texts.dropFirst(nameColumns)), rows: [])
                    continue
                }
                if current == nil {
                    if texts.count == 1, !texts[0].isEmpty {
                        if let named = Self.team(in: texts[0], among: teams) { team = named } else { tableTitle = texts[0] }
                    }
                    continue
                }
                let columns = current!.columns.count
                func aligned(_ values: [String]) -> [String] {
                    values.count >= columns ? Array(values.suffix(columns)) : Array(repeating: "", count: columns - values.count) + values
                }
                if let index = texts.firstIndex(where: { ["totals", "total"].contains($0.lowercased()) }) {
                    current!.totals = aligned(Array(texts.dropFirst(index + 1)))
                    continue
                }
                if texts.count <= 2, !texts[0].isEmpty, texts.dropFirst().allSatisfy(\.isEmpty) {
                    current!.rows.append(.init(label: texts[0].capitalized, values: [], isGroup: true))
                    continue
                }
                guard texts.count > nameColumns, !texts[nameColumns - 1].isEmpty, !texts[0].hasPrefix("TM ") else { continue }
                let label = texts.prefix(nameColumns).filter { !$0.isEmpty }.joined(separator: " ")
                current!.rows.append(.init(label: label, values: aligned(Array(texts.dropFirst(nameColumns)))))
            }
            flush()
        }

        var seen = Set<String>(), occurrences: [String: Int] = [:]
        return result.compactMap { table in
            var table = table
            if table.team == nil, teams.count == 2 {
                let count = occurrences[table.title, default: 0]
                occurrences[table.title] = count + 1
                table.team = teams[count % 2]
            }
            return seen.insert(table.id).inserted ? table : nil
        }
    }

    // MARK: Play-by-play

    static func plays(_ html: String) -> [USportsPlayEvent] {
        var events: [USportsPlayEvent] = []
        var period = ""
        let scoring = #"(?i)(goal by|touchdown|\bmade\b|\bscores?\b|field goal good|kick is good)"#
        for table in matches(#"<table.*?</table>"#, in: html) {
            let caption = first(#"<caption[^>]*>(.*?)</caption>"#, in: table.whole)?.first.map(strip) ?? ""
            let rows = detailedRows(table.whole)
            let marker = rows.first?.cells.first?.text ?? ""
            let sided = rows.contains { $0.classes.contains("visitor") || $0.classes.contains("row home") }
            guard isPeriod(caption) || sided || first(#"^(Periods|Quarters|Halves|Sets|Innings):"#, in: marker) != nil else { continue }
            if isPeriod(caption) { period = caption }

            for row in rows {
                let texts = row.cells.map(\.text)
                var clock = "", text = "", score: String?, side: USportsPlayEvent.Side?
                if row.classes.contains("visitor") || row.classes.contains("home") {
                    side = row.classes.contains("visitor") ? .away : .home
                    clock = row.cells.first { $0.classes.contains("time") }?.text ?? ""
                    text = row.cells.first { $0.classes.contains("play") && !$0.text.isEmpty }?.text ?? ""
                    score = row.cells.first { $0.classes.contains("score") }?.text
                } else if texts.count == 1 {
                    let value = texts[0]
                    if let label = first(#"^--\s*(.*?)\s*--$"#, in: value)?.first { period = label; continue }
                    if isPeriod(value) { period = value; continue }
                    if value.lowercased() == "back to top" || first(#"^(Periods|Quarters|Halves|Sets|Innings):"#, in: value) != nil { continue }
                    if let parts = first(#"^\[(\d+:\d+)\]\s*(.*)$"#, in: value) { clock = parts[0]; text = parts[1] } else { text = value }
                } else if texts.count == 2 {
                    clock = texts[0]
                    text = texts[1]
                } else {
                    continue
                }
                guard !text.isEmpty else { continue }
                let isScoring = row.classes.contains("bold") || first(scoring, in: text) != nil
                events.append(USportsPlayEvent(index: events.count, period: period, clock: clock, side: side, text: text,
                                               score: score.flatMap { $0.isEmpty ? nil : $0 }, isScoring: isScoring))
            }
        }
        return events
    }

    // MARK: Tabbed stat pages

    /// Tables on a tabbed Presto page, each titled by its tab ("Game Log · Shooting", "Offense Rebounding").
    static func labelledTables(_ html: String) -> [USportsTable] {
        var labels: [String: String] = [:]
        for match in matches(##"data-bs-target="#([^"]+)"[^>]*>(.*?)</(?:a|button)>"##, in: html) {
            labels[match.groups[0]] = strip(match.groups[1])
        }
        let panes = matches(#"<div[^>]*class="[^"]*tab-pane[^"]*"[^>]*id="([^"]+)""#, in: html).map { ($0.location, $0.groups[0]) }
        return matches(#"<table.*?</table>"#, in: html).compactMap { table -> USportsTable? in
            guard let pane = panes.last(where: { $0.0 < table.location })?.1 else { return nil }
            var title = labels[pane] ?? pane
            if let parent = pane.components(separatedBy: "--").first, parent != pane, let parentLabel = labels[parent] {
                title = "\(parentLabel) · \(title)"
            }
            let rows = detailedRows(table.whole)
            guard let header = rows.first(where: { $0.cells.count >= 2 && $0.cells.allSatisfy(\.isHeader) })?.cells.map(\.text) else { return nil }
            let labelIndex = header.firstIndex { $0.lowercased() == "team" } ?? 0
            let body = rows.filter { !$0.cells.allSatisfy(\.isHeader) && $0.cells.count == header.count }.map { row -> USportsTable.Row in
                let cell = row.cells[labelIndex]
                var values = row.cells.map { $0.text.replacingOccurrences(of: #"\s*#$"#, with: "", options: .regularExpression) }
                let label = values.remove(at: labelIndex)
                return .init(label: label, values: values,
                             teamID: first(#"/logos/id/([a-z0-9]+)\.png"#, in: cell.html)?.first,
                             slug: first(#"/teams/([a-z0-9-]+)""#, in: cell.html)?.first)
            }
            guard !body.isEmpty else { return nil }
            var columns = header
            columns.remove(at: labelIndex)
            return USportsTable(title: title, team: nil, columns: columns, rows: body)
        }
    }

    static func teamRankings(_ html: String) -> USportsTeamRankings {
        let tables = labelledTables(html)
        var slugs: [String: String] = [:]
        for row in tables.flatMap(\.rows) {
            if let id = row.teamID, let slug = row.slug { slugs[id] = slug }
        }
        return USportsTeamRankings(tables: tables, slugs: slugs)
    }

    // MARK: Game information

    private static let infoLabels = ["Location", "Stadium", "Site", "Attendance", "Weather", "Temperature", "Wind", "Game length",
                                     "Start", "End", "Delay", "Technical fouls", "Officials", "Referees", "Referee", "Umpire",
                                     "Head Linesman", "Linesmen", "Linesman", "Line Judge", "Back Judge", "Field Judge",
                                     "Side Judge", "Assistant Referees", "Assistant Referee", "Fourth Official", "Line Judges"]
    private static let officialLabels: Set<String> = ["Officials", "Referees", "Referee", "Umpire", "Head Linesman", "Linesmen", "Linesman",
                                                      "Line Judge", "Back Judge", "Field Judge", "Side Judge", "Assistant Referees",
                                                      "Assistant Referee", "Fourth Official", "Line Judges"]

    /// "Location: Edmonton, AB Stadium: Foote Field Referee: Kyle Miller Umpire: …" as labelled rows, with every
    /// official folded into one "Officials" row.
    static func otherInformation(_ text: String) -> [USportsStat] {
        let pattern = "(" + infoLabels.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|") + #")\s*:"#
        let found = matches(pattern, in: text)
        let ns = text as NSString
        var rows: [USportsStat] = []
        var officials: [String] = []
        for (index, match) in found.enumerated() {
            let start = match.location + (match.whole as NSString).length
            let end = index + 1 < found.count ? found[index + 1].location : ns.length
            let value = ns.substring(with: NSRange(location: start, length: end - start)).trimmingCharacters(in: CharacterSet(charactersIn: " .;,"))
            guard !value.isEmpty else { continue }
            let label = match.groups[0]
            if officialLabels.contains(label) {
                officials.append(["Officials", "Referees"].contains(label) ? value : "\(value) (\(label))")
            } else {
                rows.append(USportsStat(label: label, away: value, home: ""))
            }
        }
        if !officials.isEmpty { rows.append(USportsStat(label: "Officials", away: officials.joined(separator: ", "), home: "")) }
        return rows
    }
}
