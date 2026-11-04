import Foundation

/// Public SIDEARM composite calendar used by laurierathletics.com/calendar.
/// One request covers all varsity teams for the requested calendar month.
public enum LaurierAthleticsFeed {
    public static func endpoint(month: Date = .now) -> URL {
        var components = URLComponents(string: "https://laurierathletics.com/services/responsive-calendar.ashx")!
        components.queryItems = [URLQueryItem(name: "type", value: "month"), URLQueryItem(name: "sport", value: "0"),
                                URLQueryItem(name: "location", value: "all"), URLQueryItem(name: "date", value: dateKey(month))]
        return components.url!
    }

    public static func fetch(month: Date = .now, session: URLSession = .shared) async throws -> [CampusEvent] {
        var request = URLRequest(url: endpoint(month: month))
        request.timeoutInterval = 25
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode), data.count < 10_000_000 else {
            throw FeedError.invalidResponse
        }
        return try parse(data)
    }

    /// Also useful for retained response fixtures; no scraping or browser session is required.
    public static func parse(_ data: Data, importedAt: Date = .now) throws -> [CampusEvent] {
        let days = try JSONDecoder().decode([Day].self, from: data)
        var seen = Set<Int>()
        let games = days.flatMap { $0.events ?? [] }
        return games.filter { seen.insert($0.id).inserted }.compactMap { event(from: $0, importedAt: importedAt) }.sorted { $0.startDate < $1.startDate }
    }

    private static func event(from game: Game, importedAt: Date) -> CampusEvent? {
            guard let sport = game.sport?.title?.trimmingCharacters(in: .whitespacesAndNewlines), !sport.isEmpty,
                  let opponent = game.opponent?.title?.trimmingCharacters(in: .whitespacesAndNewlines), !opponent.isEmpty,
                  let start = localDate(game.date) else { return nil }
            let noPlay = [game.noplay_text, game.status].compactMap { $0 }.joined(separator: " ").lowercased()
            guard !noPlay.contains("cancel"), !noPlay.contains("postpon") else { return nil }
            let time = game.time?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let timeTBA = time.isEmpty || time.localizedCaseInsensitiveContains("TBA") || time.localizedCaseInsensitiveContains("TBD")
            let venueName = game.location?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            // Do not default an away venue to Waterloo. Keep the source's actual location text.
            let location = venueName.isEmpty ? "Location TBA" : venueName
            let pieces = location.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            let provinces = ["ontario", "quebec", "alberta", "british columbia", "manitoba", "new brunswick", "nova scotia", "saskatchewan", "newfoundland and labrador", "prince edward island"]
            let city = pieces.count > 1 ? (provinces.contains(pieces.last!.lowercased()) ? pieces[pieces.count - 2] : pieces.last!) : ""
            let indicator = game.location_indicator?.uppercased() ?? ""
            let matchup = indicator == "A" ? "at" : "vs."
            let homeAway = indicator == "H" ? "Home" : indicator == "A" ? "Away" : "Neutral"
            let scheduleURL = URL(string: "https://laurierathletics.com/calendar?date=\(dateKey(start))")!
            let ticket = game.media?.tickets?.url.flatMap { URL(string: $0) }.flatMap { url in
                ["https", "http"].contains(url.scheme?.lowercased() ?? "") ? url : nil
            }
            let title = "\(sport): Laurier \(matchup) \(opponent)"
            var details = "\(sport) — Laurier Golden Hawks \(matchup) \(opponent). \(homeAway) game."
            if let tournament = game.tournament?.title, !tournament.isEmpty { details += " \(tournament)." }
            if timeTBA { details += " Start time is to be announced." }
            details += " Check the official athletics calendar for schedule updates and ticket information."
            let organizer = Organizer(id: "laurier-athletics-\(game.sport?.shortname ?? sport.lowercased())", name: "Laurier \(sport)", abbreviation: "WLU", department: "Athletics & Recreation", campus: "Waterloo")
            var event = CampusEvent(id: "laurier-athletics-\(game.id)", title: title, subtitle: sport, description: details,
                                    category: .athletics, startDate: start, endDate: start,
                                    venue: CampusVenue(id: "laurier-athletics-venue-" + location.lowercased(), name: location, streetAddress: venueName, city: city),
                                    buildingName: location, roomNumber: nil, organizer: organizer, attendeeCount: 0,
                                    priceLabel: "", ticketURL: ticket, tags: [sport, homeAway], hawkPoints: 0)
            event.calendarBranch = .athletics
            event.isTimeTBA = timeTBA
            event.source = EventSource(url: scheduleURL, posterAsset: "", logoAsset: "branch-athletics", registrationStatus: "", contactEmail: "", importedAt: ISO8601DateFormatter().string(from: importedAt))
            event.remoteLogoURL = URL(string: "https://laurierathletics.com/images/logos/site/site.png")
            if let image = game.opponent?.image, let filename = image.filename, !filename.isEmpty {
                let path = (image.path ?? "/images/logos").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                var imageURL = URLComponents(string: "https://laurierathletics.com")!
                imageURL.path = "/" + path + "/" + filename
                event.remoteOpponentLogoURL = imageURL.url
            }
            let side: AthleticsFixture.Side = indicator == "H" ? .home : indicator == "A" ? .away : .neutral
            event.athletics = AthleticsFixture(gameID: game.id, sport: sport, sportCode: game.sport?.shortname ?? sport.lowercased(),
                                               opponent: opponent, side: side, isConference: game.conference ?? false,
                                               isMeet: isMeet(sport: sport, opponent: opponent), result: result(game.result))
            event.athletics?.stage = stage(type: game.type, tournament: game.tournament?.title)
            return event
    }

    /// SIDEARM game types: R regular season, S exhibition/preseason, P postseason. Regular-season tournament
    /// titles are often promotions ("Home Opener", "Senior Night"), so only competition-like names are kept.
    static func stage(type: String?, tournament: String?) -> String? {
        let trimmed = tournament?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let title: String? = trimmed.isEmpty ? nil : trimmed
        switch type?.uppercased() {
        case "P": return title ?? "Playoffs"
        case "S": return title ?? "Exhibition"
        default:
            guard let title else { return nil }
            let competition = ["tournament", "invitational", "cup", "classic", "championship", "showcase", "preseason", "exhibition", "playoff", "final", "round"]
            return competition.contains { title.lowercased().contains($0) } ? title : nil
        }
    }

    private static let individualSports: Set<String> = ["swimming", "golf", "cross country", "track & field", "track and field", "nordic skiing", "rowing", "curling"]
    private static func isMeet(sport: String, opponent: String) -> Bool {
        if individualSports.contains(sport.lowercased()) { return true }
        return ["invitational", "championship", "classic", "open", "tri-meet", "meet", "regatta"].contains { opponent.lowercased().contains($0) }
    }

    /// Only published finals with both scores become results; "N" (no score) and blanks stay unplayed.
    private static func result(_ result: GameResult?) -> AthleticsFixture.Result? {
        guard let result, let outcome = result.status.flatMap(AthleticsFixture.Outcome.init(rawValue:)),
              let team = result.team_score?.trimmingCharacters(in: .whitespaces), !team.isEmpty,
              let opponent = result.opponent_score?.trimmingCharacters(in: .whitespaces), !opponent.isEmpty else { return nil }
        return AthleticsFixture.Result(outcome: outcome, teamScore: team, opponentScore: opponent)
    }

    private static func dateKey(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/Toronto")!
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
    private static func localDate(_ text: String) -> Date? {
        let iso = ISO8601DateFormatter()
        if let date = iso.date(from: text) { return date }
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: text) { return date }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/Toronto")!
        formatter.isLenient = false
        for pattern in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd"] {
            formatter.dateFormat = pattern
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }
    public enum FeedError: Error { case invalidResponse }
    private struct Day: Decodable { let events: [Game]? }
    private struct Game: Decodable {
        let id: Int
        let date: String
        let time: String?
        let location: String?
        let location_indicator: String?
        let status: String?
        let type: String?
        let noplay_text: String?
        let sport: Sport?
        let opponent: Opponent?
        let media: Media?
        let tournament: Tournament?
        let conference: Bool?
        let result: GameResult?
    }
    private struct GameResult: Decodable { let status: String?; let team_score: String?; let opponent_score: String? }
    private struct Sport: Decodable { let title: String?; let shortname: String? }
    private struct Opponent: Decodable { let title: String?; let image: OpponentImage? }
    private struct OpponentImage: Decodable { let path: String?; let filename: String? }
    private struct Media: Decodable { let tickets: Ticket? }
    private struct Ticket: Decodable { let url: String? }
    private struct Tournament: Decodable { let title: String? }
}
