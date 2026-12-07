import Foundation
import Observation
import HawkstopKit

/// League-wide U SPORTS data (scoreboards, schedules, box scores, live state, broadcasts) layered over Laurier's own feed.
/// Every request is user-driven and cached; robots.txt asks crawlers for a 10 s delay, and live polling only runs
/// while a game's detail screen is open.
@MainActor @Observable
final class USportsStore {
    private(set) var scoreboards: [Date: [USportsGame]] = [:]
    private(set) var loadingDays: Set<Date> = []
    private(set) var failedDays: Set<Date> = []
    private(set) var schedules: [String: [USportsGame]] = [:]
    private(set) var loadingSchedules: Set<String> = []
    private(set) var boxScores: [String: USportsBoxScore] = [:]
    private(set) var liveStates: [String: USportsLiveState] = [:]
    private(set) var broadcasts: [USportsBroadcast] = []
    private(set) var rankings: [String: USportsTeamRankings] = [:]
    private(set) var teamPages: [String: [USportsTable]] = [:]
    private(set) var loadingTeamStats: Set<String> = []

    @ObservationIgnored private let client = USportsClient()
    @ObservationIgnored private var fetchedAt: [String: Date] = [:]
    @ObservationIgnored private let disk = USportsDiskCache()
    @ObservationIgnored private var restored = false

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        return calendar
    }

    static func day(_ date: Date) -> Date { calendar.startOfDay(for: date) }

    func games(on date: Date) -> [USportsGame]? { scoreboards[Self.day(date)] }

    // MARK: Loading

    func loadScoreboard(_ date: Date, force: Bool = false) async {
        await restoreIfNeeded()
        let day = Self.day(date)
        let key = "day-\(day.timeIntervalSince1970)"
        let today = Self.day(.now)
        let ttl: TimeInterval = day == today ? 60 : day < today ? 6 * 3600 : 30 * 60
        guard force || !isFresh(key, ttl: ttl), !loadingDays.contains(day) else { return }
        loadingDays.insert(day)
        defer { loadingDays.remove(day) }
        do {
            let games = try await client.scoreboard(on: day)
            scoreboards[day] = games
            failedDays.remove(day)
            fetchedAt[key] = .now
            await disk.save(scoreboards, as: "scoreboards")
        } catch {
            if scoreboards[day] == nil { failedDays.insert(day) }
        }
    }

    func schedule(for game: USportsGame) -> [USportsGame]? { schedules["\(game.sportPath)/\(game.season)"] }

    func loadSchedule(for game: USportsGame) async { await loadSchedule(path: game.sportPath, season: game.season) }

    func schedule(sport: String, on date: Date) -> [USportsGame]? {
        Self.sportPath(for: sport).flatMap { schedules["\($0)/\(Self.season(for: date))"] }
    }

    func loadSchedule(sport: String, on date: Date) async {
        guard let path = Self.sportPath(for: sport) else { return }
        await loadSchedule(path: path, season: Self.season(for: date))
    }

    /// Conference record from U SPORTS finals, the way U SPORTS reports it (no exhibitions or playoffs).
    func conferenceRecord(team: String, sport: String, on date: Date) -> SportsRecord? {
        guard let games = schedule(sport: sport, on: date) else { return nil }
        let asset = TeamLogoAsset.name(for: team)
        func isTeam(_ line: USportsTeamLine) -> Bool {
            if let asset { return TeamLogoAsset.name(for: line.name) == asset }
            return line.name.localizedCaseInsensitiveContains(team) || team.localizedCaseInsensitiveContains(line.name)
        }
        var record = SportsRecord()
        for game in games where game.phase == .final && game.isConference && !game.isExhibition && !game.isPostseason {
            let mine = isTeam(game.home) ? game.home : isTeam(game.away) ? game.away : nil
            guard let mine, let theirs = mine == game.home ? Optional(game.away) : Optional(game.home),
                  let a = mine.score, let b = theirs.score else { continue }
            if a == b { record.ties += 1 } else if a > b { record.wins += 1 } else { record.losses += 1 }
        }
        return record.isEmpty ? nil : record
    }

    /// Presto path for a Laurier sport name, e.g. "Men's Basketball" is `mbkb`.
    static func sportPath(for sport: String) -> String? {
        [
            "men's basketball": "mbkb", "women's basketball": "wbkb", "men's hockey": "mice", "women's hockey": "wice",
            "men's volleyball": "mvball", "women's volleyball": "wvball", "men's soccer": "msoc", "women's soccer": "wsoc",
            "football": "fball", "women's rugby": "wrugby", "field hockey": "fh",
        ][normalized(sport: sport)]
    }

    /// Presto season, e.g. `2026-27`, which starts in July.
    static func season(for date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month], from: date)
        let start = (parts.month ?? 1) >= 7 ? parts.year! : parts.year! - 1
        return "\(start)-\(String(format: "%02d", (start + 1) % 100))"
    }

    private func loadSchedule(path: String, season: String) async {
        await restoreIfNeeded()
        let key = "\(path)/\(season)"
        guard !isFresh("schedule-\(key)", ttl: 3 * 3600) || schedules[key] == nil, !loadingSchedules.contains(key) else { return }
        loadingSchedules.insert(key)
        defer { loadingSchedules.remove(key) }
        if let games = try? await client.schedule(sportPath: path, season: season), !games.isEmpty {
            schedules[key] = games
            fetchedAt["schedule-\(key)"] = .now
            await disk.save(schedules, as: "schedules")
        }
    }

    func loadBoxScore(for game: USportsGame, force: Bool = false) async {
        guard let path = game.boxScorePath else { return }
        let ttl: TimeInterval = game.phase == .final && boxScores[path]?.isEmpty == false ? 24 * 3600 : 60
        guard force || !isFresh("box-\(path)", ttl: ttl) else { return }
        if var box = try? await client.boxScore(path: path) {
            if box.plays.isEmpty, !box.lines.isEmpty, let plays = try? await client.plays(path: path) { box.plays = plays }
            boxScores[path] = box
            fetchedAt["box-\(path)"] = .now
        }
    }

    func rankings(for game: USportsGame) -> USportsTeamRankings? { rankings["\(game.sportPath)/\(game.season)"] }

    func teamPage(for game: USportsGame, team: USportsTeamLine) -> [USportsTable]? {
        guard let id = team.teamID, let slug = rankings(for: game)?.slugs[id] else { return nil }
        return teamPages["\(game.sportPath)/\(game.season)/\(slug)"]
    }

    func isLoadingTeamStats(for game: USportsGame) -> Bool { loadingTeamStats.contains("\(game.sportPath)/\(game.season)") }

    /// League team rankings for the game's sport, then both teams' game logs and splits.
    func loadTeamStats(for game: USportsGame) async {
        let key = "\(game.sportPath)/\(game.season)"
        guard !loadingTeamStats.contains(key) else { return }
        loadingTeamStats.insert(key)
        defer { loadingTeamStats.remove(key) }
        if !isFresh("rankings-\(key)", ttl: 6 * 3600) || rankings[key] == nil,
           let report = try? await client.teamRankings(sportPath: game.sportPath, season: game.season) {
            rankings[key] = report
            fetchedAt["rankings-\(key)"] = .now
        }
        for team in [game.away, game.home] {
            guard let id = team.teamID, let slug = rankings[key]?.slugs[id] else { continue }
            let pageKey = "\(key)/\(slug)"
            guard !isFresh("team-\(pageKey)", ttl: 6 * 3600) || teamPages[pageKey] == nil else { continue }
            if let tables = try? await client.teamPage(sportPath: game.sportPath, season: game.season, slug: slug) {
                teamPages[pageKey] = tables
                fetchedAt["team-\(pageKey)"] = .now
            }
        }
    }

    func loadBroadcasts() async {
        guard !isFresh("broadcasts", ttl: 12 * 3600) else { return }
        if let rows = try? await client.broadcasts() {
            broadcasts = rows
            fetchedAt["broadcasts"] = .now
        }
    }

    /// Keeps one game current while its detail screen is open: the published box score, then the live JSON every 20 s
    /// from 30 minutes before the start until Presto marks it final. Cancelled with the view's task.
    func track(_ game: USportsGame) async {
        await loadBoxScore(for: game)
        guard let path = game.boxScorePath else { return }
        #if DEBUG
        // `defaults write ca.hawkstop.wlu HawkstopFakeLiveJSON <path>` replays a saved live feed into any game, for layout checks.
        if let file = UserDefaults.standard.string(forKey: "HawkstopFakeLiveJSON"), let data = FileManager.default.contents(atPath: file),
           let state = try? USportsParsing.live(data) {
            liveStates[path] = state
            return
        }
        #endif
        while !Task.isCancelled {
            guard let handle = boxScores[path]?.live, !handle.isFinal else { return }
            let untilWarmup = game.start.addingTimeInterval(-30 * 60).timeIntervalSinceNow
            if untilWarmup > 0 {
                try? await Task.sleep(for: .seconds(min(untilWarmup, 600)))
                continue
            }
            if let state = try? await client.live(handle) {
                let previous = liveStates[path]
                liveStates[path] = state
                if state.isComplete {
                    await loadBoxScore(for: game, force: true)
                    await loadScoreboard(game.start, force: true)
                    return
                }
                if previous?.away?.score != state.away?.score || previous?.home?.score != state.home?.score {
                    await loadScoreboard(game.start, force: true)
                }
            }
            try? await Task.sleep(for: .seconds(20))
        }
    }

    #if DEBUG
    /// `-HawkstopOpenGame YES` opens a game screen once the scoreboard loads (finals first), for screenshots.
    static func debugGame(_ games: [USportsGame]?) -> USportsGame? {
        guard UserDefaults.standard.bool(forKey: "HawkstopOpenGame"), let games else { return nil }
        let match = UserDefaults.standard.string(forKey: "HawkstopOpenGameTeam")
        let pool = match.map { team in games.filter { $0.home.name.contains(team) || $0.away.name.contains(team) } } ?? games
        return pool.first { $0.phase == .final && $0.boxScorePath != nil } ?? pool.first
    }
    #endif

    // MARK: Lookups

    func live(for game: USportsGame) -> USportsLiveState? { game.boxScorePath.flatMap { liveStates[$0] } }
    func boxScore(for game: USportsGame) -> USportsBoxScore? { game.boxScorePath.flatMap { boxScores[$0] } }

    /// The U SPORTS listing for a Laurier fixture: same Toronto day, same sport, Laurier on one side and the
    /// opponent (by logo identity, then by name) on the other.
    func game(for fixture: SportsFixture) -> USportsGame? {
        guard !fixture.fixture.isMeet, let games = games(on: fixture.start) else { return nil }
        let sport = Self.normalized(sport: fixture.sport)
        let opponentAsset = TeamLogoAsset.name(for: fixture.opponent)
        return games.first { game in
            guard Self.normalized(sport: game.sport) == sport else { return false }
            let laurierHome = TeamLogoAsset.name(for: game.home.name) == TeamLogoAsset.laurier
            let laurierAway = TeamLogoAsset.name(for: game.away.name) == TeamLogoAsset.laurier
            guard laurierHome || laurierAway else { return false }
            let other = laurierHome ? game.away.name : game.home.name
            if let opponentAsset, let otherAsset = TeamLogoAsset.name(for: other) { return opponentAsset == otherAsset }
            let a = other.lowercased(), b = fixture.opponent.lowercased()
            return a.contains(b) || b.contains(a)
        }
    }

    func broadcastLinks(for game: USportsGame) -> [USportsBroadcast.Link] {
        broadcasts.first { Self.calendar.isDate($0.day, inSameDayAs: game.start) && $0.matches(sport: game.sport)
            && (!game.hasTime || abs(Self.minutes(of: game.start) - Self.minutes(et: $0.timeET)) <= 45) }?.links ?? []
    }

    static func normalized(sport: String) -> String {
        sport.lowercased().replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "ice ", with: "")
            .replacingOccurrences(of: "track & field", with: "track and field").trimmingCharacters(in: .whitespaces)
    }

    private static func minutes(of date: Date) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    private static func minutes(et: String) -> Int {
        let parts = et.split(separator: ":").compactMap { Int($0) }
        return parts.count == 2 ? parts[0] * 60 + parts[1] : -999
    }

    private func isFresh(_ key: String, ttl: TimeInterval) -> Bool {
        fetchedAt[key].map { Date.now.timeIntervalSince($0) < ttl } ?? false
    }

    private func restoreIfNeeded() async {
        guard !restored else { return }
        restored = true
        if let cached: [Date: [USportsGame]] = await disk.load("scoreboards") {
            scoreboards.merge(cached) { current, _ in current }
        }
        if let cached: [String: [USportsGame]] = await disk.load("schedules") {
            schedules.merge(cached) { current, _ in current }
        }
    }
}

/// JSON snapshots in Caches so the scoreboard and tables render instantly on the next launch.
private actor USportsDiskCache {
    private let directory: URL = {
        let url = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "usports", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    func save<Value: Encodable & Sendable>(_ value: Value, as name: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: directory.appending(path: "\(name).json"), options: .atomic)
    }

    func load<Value: Decodable & Sendable>(_ name: String) -> Value? {
        guard let data = try? Data(contentsOf: directory.appending(path: "\(name).json")) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }
}
