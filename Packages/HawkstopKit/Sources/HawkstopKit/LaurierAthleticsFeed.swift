import Foundation

/// Public SIDEARM composite calendar used by laurierathletics.com/calendar.
/// One request covers all varsity teams for the requested calendar month.
public enum LaurierAthleticsFeed {
    /// Brantford runs its own SIDEARM site for OCAA/CCAA extramurals, which play tournament days rather than league games.
    public enum Site: String, CaseIterable, Sendable {
        case waterloo, brantford

        var host: String { self == .waterloo ? "https://laurierathletics.com" : "https://brantford.laurierathletics.com" }
        public var idPrefix: String { self == .waterloo ? "laurier-athletics-" : "laurier-brantford-athletics-" }
        var campus: String { self == .waterloo ? "Waterloo" : "Brantford" }
        var teamPrefix: String { self == .waterloo ? "Laurier" : "Laurier Brantford" }
    }

    public static func endpoint(month: Date = .now, site: Site = .waterloo) -> URL {
        var components = URLComponents(string: site.host + "/services/responsive-calendar.ashx")!
        components.queryItems = [URLQueryItem(name: "type", value: "month"), URLQueryItem(name: "sport", value: "0"),
                                URLQueryItem(name: "location", value: "all"), URLQueryItem(name: "date", value: dateKey(month))]
        return components.url!
    }

    public static func fetch(month: Date = .now, site: Site = .waterloo, session: URLSession = .shared) async throws -> [CampusEvent] {
        var request = URLRequest(url: endpoint(month: month, site: site))
        request.timeoutInterval = 25
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode), data.count < 10_000_000 else {
            throw FeedError.invalidResponse
        }
        return try parse(data, site: site)
    }

    /// Also useful for retained response fixtures; no scraping or browser session is required.
    public static func parse(_ data: Data, site: Site = .waterloo, importedAt: Date = .now) throws -> [CampusEvent] {
        let days = try JSONDecoder().decode([Day].self, from: data)
        var seen = Set<Int>()
        let games = days.flatMap { $0.events ?? [] }.filter { seen.insert($0.id).inserted }
        // Games listed under one ticket page are a doubleheader (women's then men's basketball, typically).
        let byTicket = Dictionary(grouping: games.filter { ticketURL($0) != nil }) { ticketURL($0)!.absoluteString }
        return games
            .compactMap { game in
                guard site == .waterloo else { return brantfordEvent(from: game, importedAt: importedAt) }
                let companions = ticketURL(game).flatMap { byTicket[$0.absoluteString] }?.filter { $0.id != game.id } ?? []
                return event(from: game, companions: companions, importedAt: importedAt)
            }
            .sorted { $0.startDate < $1.startDate }
    }

    /// Brantford lists a tournament day under its host college ("Humber" in Etobicoke), its own hosted days under
    /// "Laurier Brantford", and marks nearly everything away, so the side comes from the host and venue instead.
    /// Tournament days carry no start time; tryouts do.
    private static func brantfordEvent(from game: Game, importedAt: Date) -> CampusEvent? {
        let site = Site.brantford
        guard let sport = game.sport?.title?.trimmingCharacters(in: .whitespacesAndNewlines), !sport.isEmpty,
              let host = game.opponent?.title?.trimmingCharacters(in: .whitespacesAndNewlines), !host.isEmpty,
              let start = localDate(game.date) else { return nil }
        let noPlay = [game.noplay_text, game.status].compactMap { $0 }.joined(separator: " ").lowercased()
        guard !noPlay.contains("cancel"), !noPlay.contains("postpon") else { return nil }
        let time = game.time?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let timeTBA = time.isEmpty || time.localizedCaseInsensitiveContains("TBA") || time.localizedCaseInsensitiveContains("TBD")
        let venueName = game.location?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let location = venueName.isEmpty ? "Location TBA" : venueName
        let pieces = location.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        let city: String = if pieces.count > 1 {
            pieces.last!.count == 2 ? pieces[pieces.count - 2] : pieces.last!
        } else { location.localizedCaseInsensitiveContains("Brantford") ? "Brantford" : "" }

        let lowered = host.lowercased()
        let isTryout = lowered.contains("tryout")
        let isHosting = lowered.hasPrefix("laurier brantford")
        let isChampionship = ["championship", "regional", "provincial", "national"].contains { lowered.contains($0) }
        let isIndividual = individualSports.contains(sport.lowercased())
        let label: String
        let kind: String
        if isTryout { label = "Open Tryouts"; kind = "Tryouts" }
        else if isHosting { label = "Hosted by Laurier Brantford"; kind = isIndividual ? "Home meet" : "Home tournament" }
        else if isChampionship { label = host; kind = host }
        else { label = (isIndividual ? "Meet at " : "Tournament at ") + host; kind = isIndividual ? "Meet" : "Tournament" }
        let side: AthleticsFixture.Side = isTryout || isHosting || location.localizedCaseInsensitiveContains("Brantford") ? .home : .away

        var details = "\(sport) — Laurier Brantford Golden Hawks. \(label)"
        details += location == "Location TBA" ? "." : " · \(location)."
        if isTryout { details += " Open to Laurier Brantford students; bring your student ID." }
        else if !isHosting && !isChampionship { details += " A tournament day with several games against OCAA teams." }
        if timeTBA && !isTryout { details += " Game times are posted closer to the day." }
        details += " Check Laurier Brantford Athletics for schedule updates."

        let organizer = Organizer(id: site.idPrefix + (game.sport?.shortname ?? sport.lowercased()), name: "\(site.teamPrefix) \(sport)",
                                  abbreviation: "WLU", department: "Athletics & Recreation", campus: site.campus)
        var event = CampusEvent(id: site.idPrefix + "\(game.id)", title: "\(sport): \(label)", subtitle: sport, description: details,
                                category: .athletics, startDate: start, endDate: start,
                                venue: CampusVenue(id: site.idPrefix + "venue-" + location.lowercased(), name: location, streetAddress: location, city: city),
                                buildingName: location, roomNumber: nil, organizer: organizer, attendeeCount: 0,
                                priceLabel: isTryout ? "Free" : "", ticketURL: nil, tags: [sport, kind], hawkPoints: 0)
        event.calendarBranch = .athletics
        event.isTimeTBA = timeTBA
        event.source = EventSource(url: URL(string: "\(site.host)/calendar?date=\(dateKey(start))")!, posterAsset: "", logoAsset: "branch-athletics",
                                   registrationStatus: "", contactEmail: "", importedAt: ISO8601DateFormatter().string(from: importedAt))
        event.remoteLogoURL = URL(string: site.host + "/images/logos/site/site.png")
        if !isTryout, let image = game.opponent?.image, let filename = image.filename, !filename.isEmpty {
            let path = (image.path ?? "/images/logos").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            var imageURL = URLComponents(string: site.host)!
            imageURL.path = "/" + path + "/" + filename
            event.remoteOpponentLogoURL = imageURL.url
        }
        event.athletics = AthleticsFixture(gameID: game.id, sport: sport, sportCode: game.sport?.shortname ?? sport.lowercased(),
                                           opponent: label, side: side, isConference: false, isMeet: true, result: result(game.result))
        event.athletics?.stage = isTryout ? "Tryouts" : isChampionship ? "Championship" : "OCAA"
        return event
    }

    private static func ticketURL(_ game: Game) -> URL? {
        game.media?.tickets?.url.flatMap { URL(string: $0) }.flatMap { url in
            ["https", "http"].contains(url.scheme?.lowercased() ?? "") ? url : nil
        }
    }

    /// Schedule copy available before the ticket page's organizer description has loaded.
    static func details(sport: String, matchup: String, opponent: String, mascot: String?, homeAway: String, venue: String,
                        promotion: String?, timeTBA: Bool, hasTickets: Bool, companions: [(sport: String, time: String)], time: String) -> String {
        let rival = [opponent, mascot?.trimmingCharacters(in: .whitespaces)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
        var lines: [String] = []
        if let promotion, !promotion.isEmpty {
            lines.append("\(promotion): \(sport), Laurier Golden Hawks \(matchup) \(rival).")
        } else {
            lines.append("\(sport): Laurier Golden Hawks \(matchup) \(rival). \(homeAway) game.")
        }
        if !venue.isEmpty { lines.append("At \(venue).") }
        if timeTBA { lines.append("Start time is to be announced.") }
        if !companions.isEmpty {
            let all = ([(sport, time)] + companions).sorted { minutes($0.time) < minutes($1.time) }
            let list = all.map { "\($0.sport)\($0.time.isEmpty ? "" : " at \($0.time)")" }
            lines.append("Doubleheader: \(list.joined(separator: ", then ")). Both games share one ticket page.")
        }
        lines.append(hasTickets ? "Tickets are sold through Laurier Athletics." : "Check the official athletics calendar for schedule updates.")
        return lines.joined(separator: " ")
    }

    /// "6:00 PM" → minutes after midnight, for ordering a doubleheader; unknown times sort last.
    private static func minutes(_ time: String) -> Int {
        let parts = time.uppercased().split { $0 == ":" || $0 == " " }
        guard parts.count >= 2, let hour = Int(parts[0]), let minute = Int(parts[1]) else { return .max }
        return hour % 12 * 60 + minute + (parts.count > 2 && parts[2] == "PM" ? 720 : 0)
    }

    private static func event(from game: Game, companions: [Game] = [], importedAt: Date) -> CampusEvent? {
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
            let ticket = ticketURL(game)
            let title = "\(sport): Laurier \(matchup) \(opponent)"
            let details = details(sport: sport, matchup: matchup, opponent: opponent, mascot: game.opponent?.mascot, homeAway: homeAway,
                                  venue: venueName, promotion: game.tournament?.title?.trimmingCharacters(in: .whitespaces),
                                  timeTBA: timeTBA, hasTickets: ticket != nil,
                                  companions: companions.compactMap { other in
                                      other.sport?.title.map { ($0.trimmingCharacters(in: .whitespaces), other.time?.trimmingCharacters(in: .whitespaces) ?? "") }
                                  }, time: time)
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
    private struct Opponent: Decodable { let title: String?; let mascot: String?; let image: OpponentImage? }
    private struct OpponentImage: Decodable { let path: String?; let filename: String? }
    private struct Media: Decodable { let tickets: Ticket? }
    private struct Ticket: Decodable { let url: String? }
    private struct Tournament: Decodable { let title: String? }
}
