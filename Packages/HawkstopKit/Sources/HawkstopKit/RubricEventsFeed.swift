import Foundation

/// The public API used by Rubric's university-scoped search and event detail panels.
public enum RubricEventsFeed {
    public static let endpoint = URL(string: "https://api.hellorubric.com")!
    public static let searchURL = URL(string: "https://campus.hellorubric.com/search?type=events&country=CA&state=Ontario&universityid=280")!
    /// Shown until an event's detail request supplies its real description.
    public static let placeholderDescription = "See the organizer’s original listing for details."
    private static let detailEndpoint = "https://appserver.getqpay.com:9090/AppServerSwapnil/event/details"

    public static func fetch(session: URLSession = .shared, now: Date = .now) async throws -> [CampusEvent] {
        var rows: [SearchItem] = []
        var offset = 0
        var total = 0
        while offset < 1_000 {
            let data = try await request("getUnifiedSearch", details: [
                "firstCall": offset == 0, "sortType": "Date", "desiredType": "events", "limit": 100,
                "offset": offset, "sortDirection": "ASC", "searchQuery": "", "countryCode": "CA",
                "state": "Ontario", "selectedUniversityId": "280"
            ], session: session)
            let page = try decodeSearch(data)
            total = page.totalItemCount
            rows += page.results
            offset += page.results.count
            if page.results.isEmpty || offset >= page.totalItemCount { break }
        }
        guard offset >= total else { throw URLError(.dataLengthExceedsMaximum) }
        var seen = Set<String>()
        rows = rows.filter { $0.eventID.map { seen.insert($0).inserted } ?? false }
        // Details are separate read-only requests. Bound enrichment and concurrency; list metadata still covers all results.
        let horizon = now.addingTimeInterval(90 * 86_400)
        let nearby = Array(rows.filter { Date(timeIntervalSince1970: $0.sortindex) <= horizon }.prefix(20))
        var details: [String: DetailEnvelope] = [:]
        await withTaskGroup(of: (String, DetailEnvelope?).self) { group in
            var iterator = nearby.makeIterator()
            func add(_ item: SearchItem) {
                guard let id = item.eventID else { return }
                group.addTask {
                    do {
                        let data = try await request(detailEndpoint, details: ["eventId": id], session: session)
                        return (id, try JSONDecoder().decode(DetailEnvelope.self, from: data))
                    } catch { return (id, nil) }
                }
            }
            for _ in 0..<5 { if let item = iterator.next() { add(item) } }
            for await (id, envelope) in group {
                if let envelope, envelope.success { details[id] = envelope }
                if let item = iterator.next() { add(item) }
            }
        }
        return rows.compactMap { makeEvent($0, detail: $0.eventID.flatMap { details[$0] }, now: now) }
            .sorted { $0.startDate < $1.startDate }
    }

    /// Load the full description, end time, address and current artwork when an event is opened.
    public static func fetchDetails(for event: CampusEvent, session: URLSession = .shared) async throws -> CampusEvent {
        guard event.calendarBranch == .studentsUnion, event.id.hasPrefix("rubric-"),
              let id = event.id.split(separator: "-").last, id.allSatisfy(\.isNumber),
              let clubID = Int(event.organizer.id.split(separator: "-").last ?? "") else { throw URLError(.badURL) }
        let data = try await request(detailEndpoint, details: ["eventId": String(id)], session: session)
        let detail = try JSONDecoder().decode(DetailEnvelope.self, from: data)
        guard detail.success, detail.eventDetails != nil else { throw URLError(.cannotParseResponse) }
        let item = SearchItem(sortindex: event.startDate.timeIntervalSince1970, image: event.remotePosterURL?.absoluteString,
            destination: "/?eid=\(id)", title: event.title, subtitle: event.tags.first ?? "Other", societyid: clubID,
            societyname: event.organizer.name + " (" + event.organizer.campus + ")", societylogo: event.remoteLogoURL?.absoluteString, info: event.priceLabel)
        guard let result = makeEvent(item, detail: detail, now: .now, categoryOverride: event.tags.isEmpty ? event.categories : nil) else { throw URLError(.cannotParseResponse) }
        return result
    }

    /// Pure parsing entry point for recorded public responses and offline validation.
    public static func parse(searchData: Data, detailsByID: [String: Data] = [:], now: Date = .now) throws -> [CampusEvent] {
        let page = try decodeSearch(searchData)
        var seen = Set<String>()
        return page.results.compactMap { item in
            guard let id = item.eventID, seen.insert(id).inserted else { return nil }
            let detail = detailsByID[id].flatMap { try? JSONDecoder().decode(DetailEnvelope.self, from: $0) }
            return makeEvent(item, detail: detail, now: now)
        }.sorted { $0.startDate < $1.startDate }
    }

    static func request(_ method: String, details: [String: Any], session: URLSession, currentURL: URL = searchURL) async throws -> Data {
        var details = details
        details["device"] = "web_portal"; details["version"] = 4
        details["currentUrl"] = currentURL.absoluteString
        let json = String(decoding: try JSONSerialization.data(withJSONObject: details), as: UTF8.self)
        var components = URLComponents()
        components.queryItems = [URLQueryItem(name: "endpoint", value: method), URLQueryItem(name: "details", value: json)]
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"; request.timeoutInterval = 25
        request.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        // URLComponents preserves '+' in queries, while form decoders interpret it as a space.
        request.httpBody = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
        return data
    }

    private static func decodeSearch(_ data: Data) throws -> SearchPage {
        let page = try JSONDecoder().decode(SearchPage.self, from: data)
        guard page.success, page.selectedUniversityId == "280" else { throw URLError(.cannotParseResponse) }
        return page
    }

    private static func makeEvent(_ item: SearchItem, detail envelope: DetailEnvelope?, now: Date, categoryOverride: [EventCategory]? = nil) -> CampusEvent? {
        guard let id = item.eventID, item.sortindex > 0, !item.title.isEmpty else { return nil }
        let detail = envelope?.success == true ? envelope?.eventDetails : nil
        guard detail?.draft != true else { return nil }
        let eventStatus = detail?.eventStatus ?? ""
        guard !eventStatus.localizedCaseInsensitiveContains("cancel") else { return nil }
        // The public event page shows "Online sales are currently closed" from ticketStatus, not eventStatus.
        let status = envelope?.ticketStatus ?? (eventStatus.isEmpty ? "Listed" : eventStatus)
        let start = Date(timeIntervalSince1970: item.sortindex)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/Toronto")
        formatter.dateFormat = "EEE, d MMM yyyy h:mm a"
        let end = detail?.eventEndTime.flatMap(formatter.date(from:)).map { max(start, $0) } ?? start
        // Collaborations appear on every host's page; the listing's own society stays the primary host.
        let societyID = detail?.societyId ?? item.societyid
        let collaborators = envelope?.collaboratorDetails ?? []
        let listedName = collaborators.first { $0.societyId == societyID }?.societyName
        let name = clean(listedName ?? detail?.eventOrganizer ?? strippingCampus(item.societyname))
        let campus = campusName(in: item.societyname)
        let address = clean(detail?.eventAddress ?? "")
        let place = venuePlace(address: address, campus: campus)
        let venue = CampusVenue(id: "rubric-venue-" + (detail?.eventLatitude ?? item.eventID ?? id) + "-" + (detail?.eventLongitude ?? ""),
            name: place.name, streetAddress: place.street, city: place.city,
            latitude: detail?.eventLatitude.flatMap(Double.init), longitude: detail?.eventLongitude.flatMap(Double.init))
        let organizer = Organizer(id: "rubric-club-\(societyID)", name: name,
            abbreviation: ProfileIdentity.initials(for: name), department: "Laurier student organization", campus: campus)
        let title = clean(detail?.eventName ?? item.title)
        let categories = categoryOverride ?? categories(for: item.subtitle, text: title + " " + (detail?.eventDescription ?? ""))
        let url = safeURL(detail?.eventURL ?? "") ?? URL(string: "https://campus.hellorubric.com/?eid=\(id)")!
        let tag = clean(item.subtitle)
        var event = CampusEvent(id: "rubric-" + id, title: title, subtitle: name,
            description: detail.map { clean($0.eventDescription ?? placeholderDescription) } ?? placeholderDescription,
            category: categories.first ?? .campus, startDate: start, endDate: end, venue: venue,
            buildingName: place.name, roomNumber: nil, organizer: organizer, attendeeCount: 0,
            priceLabel: clean(item.info ?? ""), ticketURL: url,
            tags: tag.lowercased() == "other" ? [] : [tag], hawkPoints: 0,
            source: EventSource(url: url, posterAsset: "branch-studentsUnion", logoAsset: "branch-studentsUnion",
                registrationStatus: status, contactEmail: detail?.societyEmail ?? "", importedAt: now.formatted(.iso8601.year().month().day())))
        event.calendarBranch = .studentsUnion
        event.additionalCategories = Array(categories.dropFirst())
        let image = detail?.hasBannerImage == true ? detail?.bannerImageURL : item.image
        if let image, !image.contains("/assets/img/patterns/") { event.remotePosterURL = safeURL(image) }
        event.remoteLogoURL = safeURL(detail?.logoUrl ?? item.societylogo ?? "")
        let hosts = collaborators.sorted { ($0.societyId == societyID ? 0 : 1) < ($1.societyId == societyID ? 0 : 1) }
            .reduce(into: [EventHost]()) { hosts, row in
                let hostID = "rubric-club-\(row.societyId)"
                guard !hosts.contains(where: { $0.id == hostID }) else { return }
                let hostName = row.societyId == societyID ? name : clean(row.societyName)
                hosts.append(EventHost(organizer: row.societyId == societyID ? organizer : Organizer(id: hostID, name: hostName,
                    abbreviation: ProfileIdentity.initials(for: hostName), department: "Laurier student organization", campus: campus),
                    logoURL: safeURL(row.logoUploaded ?? "")))
            }
        if hosts.count > 1 { event.collaborators = hosts }
        return event
    }

    /// Club listings put the campus in the society name. "Laurier" only means the listing never named one.
    static func campusName(in societyName: String) -> String {
        if societyName.localizedCaseInsensitiveContains("Brantford") { return "Brantford" }
        if societyName.localizedCaseInsensitiveContains("Milton") { return "Milton" }
        if societyName.localizedCaseInsensitiveContains("Waterloo") { return "Waterloo" }
        return "Laurier"
    }

    /// Splits a Rubric address so the place name and the city are separate. A generic campus yields to a city written in the address.
    static func venuePlace(address: String, campus: String) -> (name: String, street: String, city: String) {
        let parts = address.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let cities = ["Waterloo", "Brantford", "Milton", "Kitchener", "Toronto"]
        let namedCity = parts.compactMap { part in cities.first { part.localizedCaseInsensitiveContains($0) } }.first
        let city = campus == "Laurier" ? (namedCity ?? campus) : campus
        var body = parts
        if body.last?.localizedCaseInsensitiveCompare("Canada") == .orderedSame { body.removeLast() }
        guard let name = body.first, !name.isEmpty else {
            return (address.isEmpty ? "Location on event page" : address, address, city)
        }
        let street = body.count > 1 ? body.dropFirst().joined(separator: ", ") : address
        let campus = ["Waterloo", "Brantford", "Milton"].first { city.localizedCaseInsensitiveContains($0) }
        let label = LaurierPlaces.roomLabel(for: name, context: street, campus: campus) ?? name
        return (label, street, city)
    }

    private static func strippingCampus(_ name: String) -> String {
        name.replacingOccurrences(of: "\\s*\\((Brantford|Waterloo|Milton|Laurier)[^)]*\\)\\s*$", with: "", options: [.regularExpression, .caseInsensitive])
    }

    /// Rubric's "Sport/Competition" also covers design, case and pitch contests; only real sport reads as Athletics.
    private static let sportPattern =
        "\\b(sports?|athletic\\w*|tournament|league|intramural\\w*|basketball|soccer|volleyball|hockey|football|badminton|tennis|pickleball|cricket|dodgeball|curling|swim\\w*|run|5k|fitness|yoga|golf|bowling|climbing|ultimate frisbee)\\b"

    static func categories(for source: String, text: String = "") -> [EventCategory] {
        if source.lowercased() == "sport/competition" {
            return text.range(of: sportPattern, options: [.regularExpression, .caseInsensitive]) != nil ? [.athletics] : [.hobbies]
        }
        return switch source.lowercased() {
        case "ball/dinner/gala", "party/bbq/social": [.social]
        case "class/workshop": [.workshops]
        case "industry/career": [.academic]
        case "quiz/trivia": [.hobbies, .social]
        case "show/performance": [.arts]
        case "sport/competition": [.athletics]
        case "trip/camp": [.wellness, .social]
        default: [.campus]
        }
    }
    static func safeURL(_ text: String) -> URL? {
        guard let url = URL(string: text), ["https", "http"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else { return nil }
        return url
    }
    static func clean(_ text: String) -> String {
        var result = text.replacingOccurrences(of: "(?i)<br\\s*/?>|</p>|</div>|</li>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression)
        for (entity, value) in [("&nbsp;", " "), ("&amp;", "&"), ("&quot;", "\""), ("&#39;", "'"), ("&rsquo;", "’"), ("&ndash;", "–"), ("&mdash;", "—")] { result = result.replacingOccurrences(of: entity, with: value) }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private struct SearchPage: Decodable {
        let success: Bool
        let selectedUniversityId: String
        let totalItemCount: Int
        let results: [SearchItem]
    }
    private struct SearchItem: Decodable, Sendable {
        let sortindex: Double
        let image: String?
        let destination, title, subtitle: String
        let societyid: Int
        let societyname: String
        let societylogo, info: String?
        var eventID: String? {
            guard let url = URL(string: destination, relativeTo: URL(string: "https://campus.hellorubric.com")),
                  let components = URLComponents(url: url, resolvingAgainstBaseURL: true),
                  let id = components.queryItems?.first(where: { $0.name == "eid" })?.value,
                  !id.isEmpty, id.allSatisfy(\.isNumber) else { return nil }
            return id
        }
    }
    private struct DetailEnvelope: Decodable, Sendable {
        let success: Bool
        let eventDetails: Details?
        let ticketStatus: String?
        let collaboratorDetails: [Collaborator]?
    }
    private struct Collaborator: Decodable, Sendable {
        let societyName: String
        let societyId: Int
        let logoUploaded: String?
    }
    private struct Details: Decodable, Sendable {
        let eventName: String?
        let eventEndTime, eventAddress, eventLatitude, eventLongitude: String?
        let eventOrganizer, eventURL, societyEmail, logoUrl: String?
        let draft, hasBannerImage: Bool?
        let societyId: Int?
        let bannerImageURL, eventStatus, eventDescription: String?
    }
}
