import Foundation

/// Reads the public U SPORTS (PrestoSports) site the same way its own pages do:
/// server-rendered scoreboard/schedule/box-score HTML, plus the JSON its live box-score client polls.
/// See `docs/usports-investigation.md` for how each endpoint was found.
public struct USportsClient: Sendable {
    public static let baseURL = URL(string: "https://en.usports.ca")!
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    /// Every U SPORTS game on one day, across all sports and conferences (`/composite?d=`).
    public func scoreboard(on day: Date) async throws -> [USportsGame] {
        let html = try await text("/composite?d=\(USportsParsing.dayFormatter.string(from: day))")
        return USportsParsing.composite(html, day: day)
    }

    /// One sport's full league season (`/sports/<sport>/<season>/schedule`), used for form, head-to-head and tables.
    public func schedule(sportPath: String, season: String) async throws -> [USportsGame] {
        let html = try await text("/sports/\(sportPath)/\(season)/schedule")
        return USportsParsing.schedule(html, sportPath: sportPath, season: season)
    }

    public func boxScore(path: String) async throws -> USportsBoxScore {
        USportsParsing.boxScore(try await text(path))
    }

    public func live(_ handle: USportsLiveHandle) async throws -> USportsLiveState {
        let (data, _) = try await session.data(for: request(Self.liveURL(handle)))
        return try USportsParsing.live(data)
    }

    static func liveURL(_ handle: USportsLiveHandle) -> URL {
        var components = URLComponents(url: Self.baseURL.appending(path: "/action/sports/liveupdate"), resolvingAgainstBaseURL: false)!
        // The hash is base64; Presto decodes a raw "+" as a space and answers "Invalid event Id code".
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "+&=/")
        components.percentEncodedQueryItems = [("e", handle.eventID), ("h", handle.hash)].map {
            URLQueryItem(name: $0.0, value: $0.1.addingPercentEncoding(withAllowedCharacters: allowed))
        }
        return components.url!
    }

    public func broadcasts(now: Date = .now) async throws -> [USportsBroadcast] {
        USportsParsing.broadcasts(try await text("/Broadcasts/Broadcast_Info"), now: now)
    }

    func text(_ path: String) async throws -> String {
        let url = URL(string: path, relativeTo: Self.baseURL)!.absoluteURL
        let (data, response) = try await session.data(for: request(url))
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { throw URLError(.badServerResponse) }
        return String(decoding: data, as: UTF8.self)
    }

    private func request(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 20)
        request.setValue("Hawkstop/1.0 (iOS; Laurier student app)", forHTTPHeaderField: "User-Agent")
        return request
    }
}

public enum USportsParsing {
    static let toronto = TimeZone(identifier: "America/Toronto")!

    static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = toronto
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let zones: [String: String] = [
        "NST": "America/St_Johns", "NDT": "America/St_Johns", "AST": "America/Halifax", "ADT": "America/Halifax",
        "EST": "America/Toronto", "EDT": "America/Toronto", "CST": "America/Winnipeg", "CDT": "America/Winnipeg",
        "MST": "America/Edmonton", "MDT": "America/Edmonton", "PST": "America/Vancouver", "PDT": "America/Vancouver",
    ]
    private static let months = ["january", "february", "march", "april", "may", "june", "july", "august", "september",
                                 "october", "november", "december"]

    // MARK: Scoreboard (`/composite`)

    public static func composite(_ html: String, day: Date) -> [USportsGame] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = toronto
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return cards(in: html).compactMap { card -> USportsGame? in
            guard let sportLink = first(#"href="/sports/([a-z0-9]+)/([a-z0-9-]+)/schedule"[^>]*>([^<]+)</a>"#, in: card.body),
                  sportLink.count == 3 else { return nil }
            let teams = ranges(of: #"class="list-events-participants team"#, in: card.body).map { chunk -> (USportsTeamLine, String) in
                let name = first(#"<span class="team-name" title="([^"]+)""#, in: chunk)?.first.map(decode) ?? ""
                let logo = first(#"<img src="([^"]+)""#, in: chunk)?.first
                let score = first(#"team-result">(.*?)</div>"#, in: chunk)?.first.flatMap { Int(strip($0)) }
                let marker = first(#"<span class="va text-muted fw-normal">(at|vs)</span>"#, in: chunk)?.first ?? ""
                let winner = chunk.prefix(160).contains(" winner")
                return (USportsTeamLine(name: name, teamID: logo.flatMap(teamID(fromLogo:)), logoURL: logo.flatMap(URL.init(string:)),
                                        score: score, isWinner: winner), marker)
            }
            guard teams.count == 2, !teams[0].0.name.isEmpty, !teams[1].0.name.isEmpty else { return nil }
            let status = first(#"cal-status[^>]*>(.*?)</div>"#, in: card.body)?.first.map(strip) ?? ""
            let box = first(#"href="(/sports/[^"]+/boxscores/[^"]+\.xml)""#, in: card.body)?.first
            // Championship cards (rugby nationals) link "Live stats" to a `/live` page instead of a box score.
            let livePage = box == nil ? first(#"href="(/sports/[^"]+/live[^"]*)""#, in: card.body)?.first : nil
            var start = calendar.date(from: parts) ?? day
            var hasTime = false
            if let time = clockTime(status), let date = date(year: parts.year!, month: parts.month!, day: parts.day!, time: time) {
                start = date
                hasTime = true
            } else if let label = first(#"event: [A-Z][a-z]+ \d+ (\d\d?:\d\d [AP]M):"#, in: card.body)?.first,
                      let date = date(year: parts.year!, month: parts.month!, day: parts.day!, time: (label, toronto)) {
                start = date
                hasTime = true
            }
            let neutral = card.classes.contains("neutral") || teams[1].1 == "vs"
            return USportsGame(
                id: box ?? "\(sportLink[0])|\(dayFormatter.string(from: day))|\(teams[0].0.name)|\(teams[1].0.name)",
                sport: decode(sportLink[2]).trimmingCharacters(in: .whitespacesAndNewlines), sportPath: sportLink[0], season: sportLink[1],
                start: start, hasTime: hasTime, status: status, away: teams[0].0, home: teams[1].0,
                isNeutral: neutral, isConference: card.classes.contains("conf"), isExhibition: card.classes.contains("exhibition"),
                isPostseason: card.classes.contains("postseason"), boxScorePath: box, liveStatsPath: livePage
            )
        }
    }

    // MARK: League schedule (`/sports/<sport>/<season>/schedule`)

    public static func schedule(_ html: String, sportPath: String, season: String) -> [USportsGame] {
        let sport = first(#"<title>\s*\d{4}-\d{2}\s+U SPORTS\s+(.*?)\s+Schedule"#, in: html)?.first.map(decode) ?? sportPath
        let startYear = Int(season.prefix(4)) ?? Calendar.current.component(.year, from: .now)
        let monthMarks = matches(#"id="([a-z]+)-collapse""#, in: html).compactMap { match -> (Int, Int)? in
            guard let index = months.firstIndex(of: match.groups[0]) else { return nil }
            return (match.location, index + 1)
        }
        return cards(in: html).compactMap { card -> USportsGame? in
            guard let month = monthMarks.last(where: { $0.0 < card.location })?.1,
                  let dayText = first(#"<div class="date[^"]*">.*?<span>\s*[A-Za-z]+\.?\s*(\d{1,2})\s*</span>"#, in: card.body)?.first,
                  let dayOfMonth = Int(dayText) else { return nil }
            let year = month >= 7 ? startYear : startYear + 1
            let sides = ["away", "home"].compactMap { side -> USportsTeamLine? in
                guard let start = card.body.range(of: "event-team-name \(side)-team") else { return nil }
                let before = card.body[..<start.lowerBound]
                let logo = before.range(of: "<img src=\"", options: .backwards).flatMap { range in
                    card.body[range.upperBound...].split(separator: "\"", maxSplits: 1).first.map(String.init)
                }
                let rest = String(card.body[start.lowerBound...])
                let name = first(#"<span class="team-name">(.*?)</span>"#, in: rest)?.first.map(strip) ?? ""
                let id = first(#"teamId=([a-z0-9]+)"#, in: rest)?.first
                let scoreBlock = first(#"<div class="flex-shrink-1">(.*?)</div>"#, in: rest)?.first ?? ""
                return USportsTeamLine(name: name, teamID: id ?? logo.flatMap(teamID(fromLogo:)), logoURL: logo.flatMap(URL.init(string:)),
                                       score: Int(strip(scoreBlock)), isWinner: scoreBlock.contains("fa-caret-right"))
            }
            guard sides.count == 2, !sides[0].name.isEmpty, !sides[1].name.isEmpty else { return nil }
            let status = first(#"<div class="status[^"]*">.*?<span>(.*?)</span>"#, in: card.body)?.first.map(strip) ?? ""
            let venue = first(#"<div class="venue[^"]*">.*?<span>(.*?)</span>"#, in: card.body)?.first.map(strip)
            let box = first(#"data-boxscore="([^"]+)""#, in: card.body)?.first
                ?? first(#"href="(/sports/[^"]+/boxscores/[^"]+\.xml)""#, in: card.body)?.first
            let eventID = first(#"data-event-id="([a-z0-9]+)""#, in: card.body)?.first
            var start = date(year: year, month: month, day: dayOfMonth, time: nil) ?? .now
            var hasTime = false
            let timeTBA = ["tba", "tbd"].contains(status.lowercased())
            if let time = clockTime(status) ?? (timeTBA ? nil : first(#"event: [A-Z][a-z]+ \d+ (\d\d?:\d\d [AP]M):"#, in: card.body)?.first.map({ ($0, toronto) })),
               let timed = date(year: year, month: month, day: dayOfMonth, time: time) {
                start = timed
                hasTime = true
            }
            return USportsGame(
                id: box ?? eventID ?? "\(sportPath)|\(year)-\(month)-\(dayOfMonth)|\(sides[0].name)|\(sides[1].name)",
                sport: sport, sportPath: sportPath, season: season, start: start, hasTime: hasTime, status: status,
                away: sides[0], home: sides[1], isNeutral: card.classes.contains("neutral"),
                isConference: card.classes.contains("conf"), isExhibition: card.classes.contains("exhibition"),
                isPostseason: card.classes.contains("postseason"), boxScorePath: box, venue: venue.flatMap { $0.isEmpty ? nil : $0 }
            )
        }
    }

    // MARK: Box score

    public static func boxScore(_ html: String) -> USportsBoxScore {
        var box = USportsBoxScore()
        box.live = liveHandle(html)
        let tables = matches(#"<table.*?</table>"#, in: html).map { rows(in: $0.whole) }
        for table in tables {
            guard let header = table.first else { continue }
            if box.lines.isEmpty, header.count >= 3, ["final", "scoring", "score"].contains(header[0].lowercased()) || ["t", "total", "final", "f"].contains(header.last!.lowercased()),
               table.count >= 3, table[1].count == header.count, table[2].count == header.count, Int(table[1].last!) != nil {
                box.periodLabels = Array(header.dropFirst().dropLast())
                box.lines = table[1...2].map { USportsLine(team: $0[0], periods: Array($0.dropFirst().dropLast()), total: $0.last!) }
            } else if header.count == 3, header[0] == "Stat" {
                box.teamStats += table.dropFirst().filter { $0.count == 3 && !$0[1].isEmpty }.map { USportsStat(label: $0[0], away: $0[1], home: $0[2]) }
            } else if header.first == "Shots", table.count >= 3, let away = table[1].last, let home = table[2].last {
                box.teamStats.append(USportsStat(label: "Shots", away: away, home: home))
            } else if header.first == "Power Plays", table.count >= 2, table[1].count == 2 {
                let values = table[1].map { first(#"(\d+ for \d+)"#, in: $0)?.first?.replacingOccurrences(of: " for ", with: "/") ?? "-" }
                box.teamStats.append(USportsStat(label: "Power plays", away: values[0], home: values[1]))
            } else if header.first == "Scoring Summary" {
                var period = ""
                for row in table.dropFirst() {
                    if row.count == 1, let label = first(#"--\s*(.*?)\s*--"#, in: row[0])?.first { period = label; continue }
                    if row.count >= 3 { box.scoring.append(USportsPlay(period: period, team: row[0], clock: row[1], text: row[2])) }
                }
            } else if header.first == "Other Information", table.count >= 2 {
                box.info += otherInformation(table[1].joined(separator: " "))
            } else if header.count == 2, ["Date/Time", "Site", "Location", "Attendance", "Officials"].contains(header[0]) {
                box.info += table.filter { $0.count == 2 && !$0[1].isEmpty }.map { USportsStat(label: $0[0], away: $0[1], home: "") }
            }
        }
        var seen = Set<String>()
        box.info = box.info.filter { seen.insert($0.label).inserted }
        box.players = players(html, teams: box.lines.map(\.team))
        box.plays = plays(html)
        return box
    }

    static func liveHandle(_ html: String) -> USportsLiveHandle? {
        guard let event = first(#"conf\.eventId = '([^']+)'"#, in: html)?.first,
              let hash = first(#"conf\.eventIdHashCode = '([^']+)'"#, in: html)?.first else { return nil }
        return USportsLiveHandle(eventID: event, hash: hash,
                                 isPregame: first(#"conf\.pregame = (true|false)"#, in: html)?.first == "true",
                                 isFinal: first(#"conf\.statusFinal = (true|false)"#, in: html)?.first == "true")
    }

    // MARK: Live JSON (`/action/sports/liveupdate`)

    public static func live(_ data: Data) throws -> USportsLiveState {
        var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        if let inner = object["data"] as? String, let nested = inner.data(using: .utf8),
           let decoded = try JSONSerialization.jsonObject(with: nested) as? [String: Any] {
            object = decoded
        }
        if let error = object["error"] as? String { throw NSError(domain: "USportsLive", code: 1, userInfo: [NSLocalizedDescriptionKey: error]) }
        let network = object["network"] as? [String: Any] ?? [:]
        let status = object["status"] as? [String: Any] ?? [:]
        let teams = (object["team"] as? [[String: Any]]) ?? ((object["team"] as? [String: Any]).map { [$0] } ?? [])
        func side(_ vh: String) -> (USportsLiveState.Side, [String: Any])? {
            guard let team = teams.first(where: { string($0["vh"]) == vh }) else { return nil }
            let linescore = team["linescore"] as? [String: Any] ?? [:]
            let periods = (linescore["lineprd"] as? [[String: Any]] ?? (linescore["lineprd"] as? [String: Any]).map { [$0] } ?? [])
                .compactMap { string($0["score"]) }
            let totals = (team["totals"] as? [String: Any])?["stats"] as? [String: Any] ?? [:]
            return (USportsLiveState.Side(name: string(team["name"]) ?? vh, record: string(team["record"]),
                                          score: string(linescore["score"]).flatMap(Int.init), periods: periods,
                                          onCourt: livePlayers(team).filter(\.onCourt).map(\.player)), totals)
        }
        let away = side("V"), home = side("H")
        var stats: [USportsStat] = []
        if let a = away?.1, let h = home?.1, !a.isEmpty {
            func pair(_ made: String, _ attempted: String) -> (String, String)? {
                guard let am = string(a[made]), let aa = string(a[attempted]), let hm = string(h[made]), let ha = string(h[attempted]) else { return nil }
                return ("\(am)-\(aa)", "\(hm)-\(ha)")
            }
            for (label, made, attempted) in [("Field Goal", "fgm", "fga"), ("3 Point", "fgm3", "fga3"), ("Free Throw", "ftm", "fta")] {
                if let values = pair(made, attempted) { stats.append(USportsStat(label: label, away: values.0, home: values.1)) }
            }
            for (label, key) in [("Rebounds", "treb"), ("Assists", "ast"), ("Turnovers", "to"), ("Steals", "stl"), ("Blocks", "blk"),
                                 ("Fouls", "pf"), ("Shots", "sog"), ("Shots", "sh"), ("Saves", "saves")] {
                if let av = string(a[key]), let hv = string(h[key]), !stats.contains(where: { $0.label == label }) {
                    stats.append(USportsStat(label: label, away: av, home: hv))
                }
            }
        }
        let complete = ["y", "yes", "true", "1"].contains((string(status["complete"]) ?? "").lowercased())
        let names = Dictionary(teams.flatMap { team in
            livePlayers(team).map { ("\(string(team["vh"]) ?? "")#\($0.player.number)", $0.player.name) }
        }, uniquingKeysWith: { first, _ in first })
        return USportsLiveState(statusCode: string(network["statusCode"]), period: string(status["period"]).flatMap(Int.init),
                                clock: string(status["clock"]), isComplete: complete, lastUpdated: string(network["lastUpdated"]),
                                away: away?.0, home: home?.0, stats: stats,
                                plays: livePlays(object, names: names))
    }

    private static func list(_ value: Any?) -> [[String: Any]] {
        (value as? [[String: Any]]) ?? ((value as? [String: Any]).map { [$0] } ?? [])
    }

    private static func livePlayers(_ team: [String: Any]) -> [(player: USportsLivePlayer, onCourt: Bool)] {
        list(team["player"]).compactMap { player in
            guard let name = string(player["name"]) ?? string(player["checkname"]).map(readableName) else { return nil }
            let stats = player["stats"] as? [String: Any] ?? [:]
            func value(_ key: String) -> Int { string(stats[key]).flatMap(Int.init) ?? 0 }
            let number = (string(player["uni"]) ?? string(player["code"]) ?? "").replacingOccurrences(of: #"^0(?=\d)"#, with: "", options: .regularExpression)
            let live = USportsLivePlayer(number: number, name: name, points: value("tp"), rebounds: value("treb"), assists: value("ast"), fouls: value("pf"))
            return (live, (string(player["oncourt"]) ?? "").uppercased() == "Y")
        }
    }

    /// "THOMSON,AUSTIN" → "Austin Thomson"; "TEAM" stays as the team.
    static func readableName(_ checkname: String) -> String {
        let parts = checkname.split(separator: ",", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces).capitalized }
        return parts.count == 2 ? "\(parts[1]) \(parts[0])" : parts.first ?? checkname
    }

    /// Presto's token plays ("GOOD" / "3PTR") as readable lines, labelled like the published box score's periods.
    private static func livePlays(_ object: [String: Any], names: [String: String]) -> [USportsPlayEvent] {
        let venue = object["venue"] as? [String: Any] ?? [:]
        let rules = venue["rules"] as? [String: Any] ?? [:]
        let regulation = string(rules["prds"]).flatMap(Int.init) ?? 4
        let unit = (string(rules["qh"]) ?? "Q").uppercased() == "H" ? "Half" : "Quarter"
        let teams = list(object["team"])
        func teamName(_ vh: String) -> String { teams.first { string($0["vh"]) == vh }.flatMap { string($0["name"]) } ?? "Team" }
        var events: [USportsPlayEvent] = []
        for period in list((object["plays"] as? [String: Any])?["period"]) {
            guard let number = string(period["number"]).flatMap(Int.init) else { continue }
            let label = number <= regulation ? "\(ordinal(number)) \(unit)" : number == regulation + 1 ? "OT" : "\(number - regulation)OT"
            for play in list(period["play"]) {
                guard let action = string(play["action"])?.uppercased() else { continue }
                let vh = string(play["vh"]) ?? ""
                let type = string(play["type"])?.uppercased() ?? ""
                let uni = (string(play["uni"]) ?? "").replacingOccurrences(of: #"^0(?=\d)"#, with: "", options: .regularExpression)
                let checkname = string(play["checkname"]) ?? ""
                let who = checkname.uppercased() == "TEAM" || uni == "TM" ? teamName(vh)
                    : names["\(vh)#\(uni)"] ?? (checkname.isEmpty ? teamName(vh) : readableName(checkname))
                guard let what = describe(action: action, type: type) else { continue }
                let scoring = action == "GOOD"
                let score = scoring ? pair(string(play["vscore"]), string(play["hscore"])).map { "\($0) - \($1)" } : nil
                events.append(USportsPlayEvent(index: events.count, period: label, clock: string(play["time"]) ?? "",
                                               side: vh == "V" ? .away : vh == "H" ? .home : nil,
                                               text: vh.isEmpty && action == "TIMEOUT" ? what.prefix(1).uppercased() + what.dropFirst() : "\(who) \(what)",
                                               score: score, isScoring: scoring))
            }
        }
        return events
    }

    private static func pair(_ a: String?, _ b: String?) -> (String, String)? {
        guard let a, let b else { return nil }
        return (a, b)
    }

    private static func ordinal(_ number: Int) -> String {
        switch number { case 1: "1st"; case 2: "2nd"; case 3: "3rd"; default: "\(number)th" }
    }

    private static func describe(action: String, type: String) -> String? {
        let shot: String = switch type {
        case "3PTR": "3-pointer"
        case "FT": "free throw"
        case "LAYUP": "layup"
        case "DUNK": "dunk"
        case "TIPIN": "tip-in"
        case "JUMPER", "": "jumper"
        default: type.lowercased()
        }
        return switch action {
        case "GOOD": "made \(shot)"
        case "MISS": "missed \(shot)"
        case "REBOUND": type == "OFF" ? "offensive rebound" : type == "DEF" ? "defensive rebound" : "rebound"
        case "ASSIST": "assist"
        case "STEAL": "steal"
        case "BLOCK": "block"
        case "TURNOVER": "turnover"
        case "FOUL": type == "TECH" ? "technical foul" : "foul"
        case "SUB": type == "IN" ? "checks in" : type == "OUT" ? "checks out" : nil
        case "TIMEOUT": type == "MEDIA" ? "media timeout" : "timeout"
        default: nil
        }
    }

    // MARK: Broadcasts

    public static func broadcasts(_ html: String, now: Date = .now) -> [USportsBroadcast] {
        let year = Calendar.current.component(.year, from: now)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = toronto
        formatter.dateFormat = "EEE MMM d yyyy"
        var result: [USportsBroadcast] = []
        for table in matches(#"<table.*?</table>"#, in: html) {
            for row in matches(#"<tr.*?</tr>"#, in: table.whole) {
                let cells = matches(#"<t[hd][^>]*>(.*?)</t[hd]>"#, in: row.whole).map { $0.groups[0] }
                guard cells.count >= 5, let day = formatter.date(from: strip(cells[0]) + " \(year)") else { continue }
                let linkCells = cells.dropFirst(4)
                var links: [USportsBroadcast.Link] = []
                for cell in linkCells {
                    let label = strip(cell).lowercased()
                    guard !label.isEmpty, !label.contains("no broadcast") else { continue }
                    let href = first(#"href="([^"]+)""#, in: cell)?.first.flatMap(URL.init(string:))
                    let platform: USportsBroadcast.Platform? =
                        label.contains("gem") ? .cbcGem : label.contains("tou") || label.contains("radio-canada") ? .iciTouTV
                        : label.contains("youtube") || label == "cbc sports" ? .cbcYouTube : label.contains("cbcsports") ? .cbcSports
                        : label.contains("tva") ? .tva : label.contains("cbc") ? .cbcTV : nil
                    if let platform, !links.contains(where: { $0.platform == platform }) {
                        links.append(.init(platform: platform, url: href ?? platform.defaultURL))
                    }
                }
                guard !links.isEmpty else { continue }
                result.append(USportsBroadcast(day: day, sportCode: strip(cells[1]), game: strip(cells[2]), timeET: strip(cells[3]), links: links))
            }
        }
        return result
    }

    // MARK: Helpers

    /// "8:00 PM EST" → the time and the venue's time zone.
    static func clockTime(_ status: String) -> (String, TimeZone)? {
        guard let match = first(#"^(\d{1,2}:\d{2} [AP]M)\s*([A-Z]{3})?$"#, in: status.trimmingCharacters(in: .whitespaces)) else { return nil }
        let zone = match.count > 1 ? zones[match[1]].flatMap(TimeZone.init(identifier:)) : nil
        return (match[0], zone ?? toronto)
    }

    private static func date(year: Int, month: Int, day: Int, time: (String, TimeZone)?) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = time?.1 ?? toronto
        var components = DateComponents(year: year, month: month, day: day)
        if let time, let parsed = first(#"(\d{1,2}):(\d{2}) ([AP]M)"#, in: time.0), let hour = Int(parsed[0]), let minute = Int(parsed[1]) {
            components.hour = hour % 12 + (parsed[2] == "PM" ? 12 : 0)
            components.minute = minute
        }
        return calendar.date(from: components)
    }

    static func teamID(fromLogo url: String) -> String? {
        first(#"/logos/id/([a-z0-9]+)\.png"#, in: url)?.first
    }

    private struct Card { let location: Int; let classes: String; let body: String }

    private static func cards(in html: String) -> [Card] {
        let found = matches(#"<div class="card w-100 event-row([^"]*)""#, in: html)
        let ns = html as NSString
        return found.enumerated().map { index, match in
            let end = index + 1 < found.count ? found[index + 1].location : min(ns.length, match.location + 20_000)
            return Card(location: match.location, classes: match.groups[0], body: ns.substring(with: NSRange(location: match.location, length: end - match.location)))
        }
    }

    private static func ranges(of marker: String, in text: String) -> [String] {
        let pieces = text.components(separatedBy: marker)
        return pieces.dropFirst().map { $0 }
    }

    static func rows(in table: String) -> [[String]] {
        matches(#"<tr.*?</tr>"#, in: table).map { row in
            matches(#"<t[hd][^>]*>(.*?)</t[hd]>"#, in: row.whole).map { strip($0.groups[0]) }
        }
    }

    struct Match { let location: Int; let whole: String; let groups: [String] }

    nonisolated(unsafe) private static var cache: [String: NSRegularExpression] = [:]
    private static let lock = NSLock()

    static func regex(_ pattern: String) -> NSRegularExpression {
        lock.lock()
        defer { lock.unlock() }
        if let cached = cache[pattern] { return cached }
        let compiled = try! NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators])
        cache[pattern] = compiled
        return compiled
    }

    static func matches(_ pattern: String, in text: String) -> [Match] {
        let ns = text as NSString
        return regex(pattern).matches(in: text, range: NSRange(location: 0, length: ns.length)).map { result in
            Match(location: result.range.location, whole: ns.substring(with: result.range),
                  groups: (1..<max(result.numberOfRanges, 1)).map { index in
                      let range = result.range(at: index)
                      return range.location == NSNotFound ? "" : ns.substring(with: range)
                  })
        }
    }

    static func first(_ pattern: String, in text: String) -> [String]? {
        let ns = text as NSString
        guard let result = regex(pattern).firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (1..<max(result.numberOfRanges, 1)).map { index in
            let range = result.range(at: index)
            return range.location == NSNotFound ? "" : ns.substring(with: range)
        }
    }

    static func strip(_ html: String) -> String {
        let noTags = regex("<[^>]+>").stringByReplacingMatches(in: html, range: NSRange(location: 0, length: (html as NSString).length), withTemplate: " ")
        return decode(noTags).components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }

    static func decode(_ text: String) -> String {
        var value = text
        for (entity, character) in [("&amp;", "&"), ("&#39;", "'"), ("&#039;", "'"), ("&apos;", "'"), ("&quot;", "\""), ("&nbsp;", " "), ("&#160;", " "),
                                    ("&lt;", "<"), ("&gt;", ">"), ("&rsquo;", "’"), ("&eacute;", "é"), ("&Eacute;", "É"), ("&egrave;", "è"),
                                    ("&agrave;", "à"), ("&ccedil;", "ç"), ("&#9638;", "")] {
            value = value.replacingOccurrences(of: entity, with: character)
        }
        return value
    }

    private static func string(_ value: Any?) -> String? {
        switch value {
        case let text as String: text.isEmpty ? nil : text
        case let number as NSNumber: number.stringValue
        case let object as [String: Any]: string(object["value"] ?? object["#text"])
        case let list as [Any]: string(list.first)
        default: nil
        }
    }
}
