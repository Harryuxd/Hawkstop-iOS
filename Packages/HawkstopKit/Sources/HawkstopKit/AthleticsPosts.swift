import Foundation

/// A game day posted by Laurier Athletics staff through the Hawkstop worker. A post with `linkedEventID` adds its
/// schedule and notes to that athletics calendar entry; otherwise it becomes its own `athletics-post-<id>` event.
public struct AthleticsPost: Codable, Hashable, Sendable, Identifiable {
    public struct Game: Codable, Hashable, Sendable {
        public var startsAt: Date
        public var opponent: String
        public var location: String?
        public var teamScore: String?
        public var opponentScore: String?
        public init(startsAt: Date, opponent: String, location: String? = nil, teamScore: String? = nil, opponentScore: String? = nil) {
            self.startsAt = startsAt; self.opponent = opponent; self.location = location
            self.teamScore = teamScore; self.opponentScore = opponentScore
        }

        public var result: AthleticsFixture.Result? {
            guard let teamScore, let opponentScore, let us = Int(teamScore), let them = Int(opponentScore) else { return nil }
            return AthleticsFixture.Result(outcome: us > them ? .win : us < them ? .loss : .tie, teamScore: teamScore, opponentScore: opponentScore)
        }
    }

    /// Empty until the worker assigns one.
    public var id: String
    public var teamID: String
    public var teamName: String
    public var sport: String
    public var campus: String
    public var title: String
    public var startsAt: Date
    public var endsAt: Date?
    public var venue: String
    public var city: String?
    public var notes: String?
    public var games: [Game]
    public var linkedEventID: String?
    public var createdAt: Date?
    public var updatedAt: Date?

    public init(id: String = "", teamID: String, teamName: String, sport: String, campus: String, title: String, startsAt: Date,
                endsAt: Date? = nil, venue: String, city: String? = nil, notes: String? = nil, games: [Game] = [], linkedEventID: String? = nil) {
        self.id = id; self.teamID = teamID; self.teamName = teamName; self.sport = sport; self.campus = campus; self.title = title
        self.startsAt = startsAt; self.endsAt = endsAt; self.venue = venue; self.city = city; self.notes = notes
        self.games = games; self.linkedEventID = linkedEventID
    }

    /// Matches the athletics feed's team organizer, so follows, My Teams and campus filtering line up.
    public var organizer: Organizer {
        Organizer(id: teamID, name: teamName, abbreviation: "WLU", department: "Athletics & Recreation", campus: campus)
    }

    public static let idPrefix = "athletics-post-"
    public var eventID: String { linkedEventID ?? Self.idPrefix + id }

    private var site: LaurierAthleticsFeed.Site { campus == "Brantford" ? .brantford : .waterloo }

    private var place: String {
        guard let city, !city.isEmpty, !venue.localizedCaseInsensitiveContains(city) else { return venue }
        return venue + ", " + city
    }

    /// Keeps the linked calendar entry's identity, team, logos and tickets, and replaces its schedule details.
    /// A single game reads as a matchup with its score; several games read as a tournament day under the post's title.
    public func event(enriching base: CampusEvent? = nil) -> CampusEvent {
        let base = base?.athletics == nil ? nil : base
        let feed = base?.athletics
        let single = games.count == 1 ? games[0] : nil
        let opponent = single?.opponent ?? title
        let side: AthleticsFixture.Side = feed?.side ?? ([venue, city ?? ""].contains { $0.localizedCaseInsensitiveContains(campus) } ? .home : .away)
        let organizer = base?.organizer ?? self.organizer
        let schedule = games.map { AthleticsFixture.GameSlot(startsAt: $0.startsAt, opponent: $0.opponent, location: $0.location, result: $0.result) }

        var event = CampusEvent(id: eventID, title: "\(sport): \(single.map { "Laurier vs. \($0.opponent)" } ?? title)", subtitle: sport,
                                description: eventDescription, category: .athletics, startDate: startsAt, endDate: max(endsAt ?? startsAt, startsAt),
                                venue: CampusVenue(id: Self.idPrefix + "venue-" + place.lowercased(), name: venue, streetAddress: venue, city: city ?? ""),
                                buildingName: place, roomNumber: nil, organizer: organizer, attendeeCount: 0,
                                priceLabel: base?.priceLabel ?? "", ticketURL: base?.ticketURL, tags: base?.tags ?? [sport, "Game day"], hawkPoints: 0)
        event.calendarBranch = .athletics
        event.source = base?.source ?? EventSource(url: URL(string: "\(site.host)/calendar?date=\(Self.dayKey(startsAt))")!, posterAsset: "",
                                                   logoAsset: "branch-athletics", registrationStatus: "", contactEmail: "",
                                                   importedAt: ISO8601DateFormatter().string(from: updatedAt ?? startsAt))
        event.remoteLogoURL = base?.remoteLogoURL ?? URL(string: site.host + "/images/logos/site/site.png")
        if let feed, single == nil || feed.opponent.caseInsensitiveCompare(opponent) == .orderedSame {
            event.remoteOpponentLogoURL = base?.remoteOpponentLogoURL
        }
        var fixture = AthleticsFixture(gameID: feed?.gameID ?? syntheticGameID, sport: sport, sportCode: feed?.sportCode ?? String(teamID.dropFirst(site.idPrefix.count)),
                                       opponent: opponent, side: side, isConference: single != nil && feed?.isConference == true,
                                       isMeet: single == nil, result: single?.result ?? (single == nil ? nil : feed?.result))
        fixture.stage = feed?.stage ?? (campus == "Brantford" ? "OCAA" : nil)
        fixture.schedule = schedule.isEmpty ? nil : schedule
        fixture.fanNotes = notes?.isEmpty == false ? notes : nil
        fixture.staffPostID = id
        event.athletics = fixture
        return event
    }

    /// The generic event sheet shows only the description, so the schedule, scores and fan notes are written into it.
    public var eventDescription: String {
        var text = "\(sport) — \(teamName). \(title) · \(place)."
        if !games.isEmpty {
            text += "\n\nSchedule"
            for game in games {
                var line = "\n" + Self.time(game.startsAt) + " · vs. " + game.opponent
                if let location = game.location, !location.isEmpty { line += " · " + location }
                if let result = game.result { line += " — \(result.outcome.rawValue) \(result.teamScore)–\(result.opponentScore)" }
                text += line
            }
        }
        if let notes, !notes.isEmpty { text += "\n\nFan notes\n" + notes }
        return text
    }

    /// SIDEARM IDs are positive, so posts without a calendar entry use a stable negative one.
    private var syntheticGameID: Int {
        var hash: UInt64 = 1_469_598_103_934_665_603
        for byte in id.utf8 { hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211 }
        return -Int(hash & 0x7fff_ffff) - 1
    }

    private static let toronto = TimeZone(identifier: "America/Toronto")!

    static func time(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: Locale(identifier: "en_CA"), timeZone: toronto))
    }

    private static func dayKey(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = toronto
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

/// Reads and writes staff game-day posts on the Hawkstop worker. Writes carry the staff code in `X-Athletics-Code`.
public enum AthleticsPostsService {
    public static let base = URL(string: "https://hawkstop-notify.harryuxd.workers.dev/v1/athletics/")!

    public enum Failure: Error, Equatable {
        case wrongCode, notConfigured, tooManyAttempts, notFound, rejected(String), server(Int)
    }

    public static func fetch(appKey: String, session: URLSession = .shared) async throws -> [AthleticsPost] {
        let data = try await send(request("posts", method: "GET", appKey: appKey), session: session)
        return try decoder.decode(PostsResponse.self, from: data).posts
    }

    public static func verify(code: String, appKey: String, session: URLSession = .shared) async throws {
        _ = try await send(request("verify", method: "POST", appKey: appKey, code: code), session: session)
    }

    public static func save(_ post: AthleticsPost, notify: Bool, code: String, appKey: String, session: URLSession = .shared) async throws -> (post: AthleticsPost, notified: Int) {
        var request = request("posts", method: "POST", appKey: appKey, code: code)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try encoder.encode(SaveRequest(post: post, notify: notify))
        let response = try decoder.decode(SaveResponse.self, from: try await send(request, session: session))
        return (response.post, response.notified)
    }

    public static func delete(id: String, code: String, appKey: String, session: URLSession = .shared) async throws {
        let escaped = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-"))) ?? id
        _ = try await send(request("posts/" + escaped, method: "DELETE", appKey: appKey, code: code), session: session)
    }

    private static func request(_ path: String, method: String, appKey: String, code: String? = nil) -> URLRequest {
        var request = URLRequest(url: URL(string: path, relativeTo: base)!, timeoutInterval: 25)
        request.httpMethod = method
        request.setValue(appKey, forHTTPHeaderField: "X-Hawkstop-App")
        if let code { request.setValue(code, forHTTPHeaderField: "X-Athletics-Code") }
        return request
    }

    private static func send(_ request: URLRequest, session: URLSession) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200: return data
        case 401: throw Failure.wrongCode
        case 503: throw Failure.notConfigured
        case 429: throw Failure.tooManyAttempts
        case 404: throw Failure.notFound
        case 400: throw Failure.rejected((try? JSONDecoder().decode(ErrorResponse.self, from: data))?.error ?? "invalid post")
        default: throw Failure.server(status)
        }
    }

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    /// The worker writes whole-second UTC dates; fractional seconds are accepted too.
    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            let formatter = ISO8601DateFormatter()
            if let date = formatter.date(from: text) { return date }
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: text) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid date \(text)"))
        }
        return decoder
    }()

    public static func decodePosts(_ data: Data) throws -> [AthleticsPost] { try decoder.decode([AthleticsPost].self, from: data) }
    public static func encodePosts(_ posts: [AthleticsPost]) throws -> Data { try encoder.encode(posts) }

    private struct PostsResponse: Decodable { let posts: [AthleticsPost] }
    private struct SaveRequest: Encodable { let post: AthleticsPost; let notify: Bool }
    private struct SaveResponse: Decodable { let post: AthleticsPost; let notified: Int }
    private struct ErrorResponse: Decodable { let error: String }
}
