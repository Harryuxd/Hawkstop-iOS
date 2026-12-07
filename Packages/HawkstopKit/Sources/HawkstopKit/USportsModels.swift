import Foundation

/// One side of a U SPORTS game as published on en.usports.ca (PrestoSports).
public struct USportsTeamLine: Codable, Hashable, Sendable {
    public var name: String
    /// PrestoSports team id; also the file name of the team's logo on the Presto CDN.
    public var teamID: String?
    public var logoURL: URL?
    public var score: Int?
    public var isWinner: Bool

    public init(name: String, teamID: String? = nil, logoURL: URL? = nil, score: Int? = nil, isWinner: Bool = false) {
        self.name = name
        self.teamID = teamID
        self.logoURL = logoURL
        self.score = score
        self.isWinner = isWinner
    }
}

public struct USportsGame: Codable, Hashable, Identifiable, Sendable {
    public enum Phase: String, Codable, Sendable { case scheduled, live, final, postponed, canceled }

    public var id: String
    public var sport: String
    /// Presto sport path, e.g. `mbkb`, `wice`, `msoc`.
    public var sportPath: String
    /// Presto season path, e.g. `2026-27` (or `2026-27c` for national championships).
    public var season: String
    public var start: Date
    public var hasTime: Bool
    /// Status exactly as published: "Final", "Final - OT", "7:00 PM EST", or an in-progress period/clock.
    public var status: String
    public var away: USportsTeamLine
    public var home: USportsTeamLine
    public var isNeutral: Bool
    public var isConference: Bool
    public var isExhibition: Bool
    public var isPostseason: Bool
    public var boxScorePath: String?
    /// Championship "Live stats" page (e.g. `/sports/wrugby/2026-27c/live`), for games with no Presto box score.
    public var liveStatsPath: String?
    public var venue: String?

    public var phase: Phase {
        let value = status.lowercased()
        if value.hasPrefix("final") { return .final }
        if value.contains("postpon") { return .postponed }
        if value.contains("cancel") { return .canceled }
        if value.isEmpty || ["tba", "tbd"].contains(value) || value.contains("preview") || USportsParsing.clockTime(status) != nil
            || start > .now.addingTimeInterval(6 * 3600) { return .scheduled }
        return .live
    }

    public var boxScoreURL: URL? { boxScorePath.flatMap { URL(string: $0, relativeTo: USportsClient.baseURL)?.absoluteURL } }

    public var liveStatsURL: URL? { liveStatsPath.flatMap { URL(string: $0, relativeTo: USportsClient.baseURL)?.absoluteURL } }

    public func involves(teamID: String) -> Bool { away.teamID == teamID || home.teamID == teamID }

    public init(id: String, sport: String, sportPath: String, season: String, start: Date, hasTime: Bool, status: String,
                away: USportsTeamLine, home: USportsTeamLine, isNeutral: Bool = false, isConference: Bool = false,
                isExhibition: Bool = false, isPostseason: Bool = false, boxScorePath: String? = nil, liveStatsPath: String? = nil,
                venue: String? = nil) {
        self.id = id
        self.sport = sport
        self.sportPath = sportPath
        self.season = season
        self.start = start
        self.hasTime = hasTime
        self.status = status
        self.away = away
        self.home = home
        self.isNeutral = isNeutral
        self.isConference = isConference
        self.isExhibition = isExhibition
        self.isPostseason = isPostseason
        self.boxScorePath = boxScorePath
        self.liveStatsPath = liveStatsPath
        self.venue = venue
    }
}

/// The two values a Presto box-score page embeds so its live client can poll `/action/sports/liveupdate`.
public struct USportsLiveHandle: Codable, Hashable, Sendable {
    public var eventID: String
    public var hash: String
    public var isPregame: Bool
    public var isFinal: Bool
}

public struct USportsStat: Codable, Hashable, Sendable, Identifiable {
    public var label: String
    public var away: String
    public var home: String
    public var id: String { label }

    public init(label: String, away: String, home: String) {
        self.label = label
        self.away = away
        self.home = home
    }
}

public struct USportsLine: Codable, Hashable, Sendable {
    public var team: String
    public var periods: [String]
    public var total: String

    public init(team: String, periods: [String], total: String) {
        self.team = team
        self.periods = periods
        self.total = total
    }
}

public struct USportsPlay: Codable, Hashable, Sendable, Identifiable {
    public var period: String
    public var team: String
    public var clock: String
    public var text: String
    public var id: String { "\(period)|\(clock)|\(text)" }
}

/// A stat table as Presto publishes it: a player box score ("Skaters", "Passing"), a team game log, a split, or a
/// league ranking. Columns and rows are kept as published because every sport's template differs.
public struct USportsTable: Codable, Hashable, Sendable, Identifiable {
    public struct Row: Codable, Hashable, Sendable {
        public var label: String
        public var values: [String]
        /// A section marker such as "Starters" or "Reserves"; it has no values.
        public var isGroup = false
        public var teamID: String?
        /// Presto team slug from the row's link, e.g. `laurier`.
        public var slug: String?
    }

    public var title: String
    /// The team the table belongs to, as named on the page.
    public var team: String?
    public var columns: [String]
    public var rows: [Row]
    public var totals: [String]?
    public var id: String { "\(team ?? "")|\(title)" }
}

/// One line of a play-by-play feed.
public struct USportsPlayEvent: Codable, Hashable, Sendable, Identifiable {
    public enum Side: String, Codable, Sendable { case away, home }

    public var index: Int
    public var period: String
    public var clock: String
    public var side: Side?
    public var text: String
    /// Running score "away - home", when the sport's feed publishes it.
    public var score: String?
    public var isScoring: Bool
    public var id: Int { index }
}

/// League-wide team stat rankings (`/sports/<sport>/<season>/teams`).
public struct USportsTeamRankings: Codable, Hashable, Sendable {
    public var tables: [USportsTable]
    /// Presto team id to the slug its team page lives under.
    public var slugs: [String: String]
}

/// What a published box-score page contains. Sections are empty when the sport's template doesn't publish them.
public struct USportsBoxScore: Codable, Hashable, Sendable {
    public var periodLabels: [String] = []
    public var lines: [USportsLine] = []
    public var teamStats: [USportsStat] = []
    public var scoring: [USportsPlay] = []
    public var info: [USportsStat] = []
    public var players: [USportsTable] = []
    public var plays: [USportsPlayEvent] = []
    public var live: USportsLiveHandle?

    public var isEmpty: Bool { lines.isEmpty && teamStats.isEmpty && scoring.isEmpty }
}

/// The JSON the Presto live client polls while a game is in progress.
public struct USportsLiveState: Hashable, Sendable {
    public struct Side: Hashable, Sendable {
        public var name: String
        public var record: String?
        public var score: Int?
        public var periods: [String]
        /// The players Presto flags as on the floor (basketball), in roster order.
        public var onCourt: [USportsLivePlayer] = []
    }

    public var statusCode: String?
    public var period: Int?
    public var clock: String?
    public var isComplete: Bool
    public var lastUpdated: String?
    public var away: Side?
    public var home: Side?
    public var stats: [USportsStat]
    /// Every play so far, oldest first, in the same shape as a published box score's play-by-play.
    public var plays: [USportsPlayEvent] = []

    /// `-2` is what Presto publishes before tip-off; anything with a clock or period after that is in progress.
    public var hasStarted: Bool { statusCode != "-2" && (period != nil || away?.score != nil) }
}

/// A player on the floor in the live feed, with the running line a scoreboard shows beside them.
public struct USportsLivePlayer: Hashable, Sendable, Identifiable {
    public var number: String
    public var name: String
    public var points: Int
    public var rebounds: Int
    public var assists: Int
    public var fouls: Int
    public var id: String { number + name }
}

/// A row of U SPORTS' championship broadcast table (Broadcasts/Broadcast_Info).
public struct USportsBroadcast: Codable, Hashable, Sendable, Identifiable {
    public enum Platform: String, Codable, Sendable, CaseIterable {
        case cbcGem, cbcSports, cbcYouTube, iciTouTV, cbcTV, tva

        public var title: String {
            switch self {
            case .cbcGem: "CBC Gem"
            case .cbcSports: "CBCSports.ca"
            case .cbcYouTube: "CBC Sports YouTube"
            case .iciTouTV: "ICI TOU.TV"
            case .cbcTV: "CBC TV"
            case .tva: "TVA Sports"
            }
        }

        /// Where each platform's live U SPORTS coverage starts when the table gives no per-game link.
        public var defaultURL: URL {
            switch self {
            case .cbcGem: URL(string: "https://gem.cbc.ca/live")!
            case .cbcSports, .cbcTV: URL(string: "https://www.cbc.ca/sports/live")!
            case .cbcYouTube: URL(string: "https://www.youtube.com/@cbcsports/streams")!
            case .iciTouTV: URL(string: "https://ici.tou.tv/")!
            case .tva: URL(string: "https://www.tvasports.ca/")!
            }
        }
    }

    public struct Link: Codable, Hashable, Sendable {
        public var platform: Platform
        public var url: URL
    }

    public var day: Date
    /// Table's sport code, e.g. "Rugby-F", "Soccer-M", "Basketball-F".
    public var sportCode: String
    public var game: String
    public var timeET: String
    public var links: [Link]
    public var id: String { "\(sportCode)|\(day.timeIntervalSince1970)|\(game)" }

    /// Matches the broadcast table's "Rugby-F" style codes to Presto sport names such as "Women's Rugby".
    public func matches(sport: String) -> Bool {
        let parts = sportCode.lowercased().split(separator: "-")
        guard let family = parts.first else { return false }
        let name = sport.lowercased()
        guard name.contains(family) else { return false }
        guard parts.count > 1 else { return true }
        let womens = name.hasPrefix("women")
        return parts[1].hasPrefix("f") || parts[1].hasPrefix("w") ? womens : !womens
    }
}
