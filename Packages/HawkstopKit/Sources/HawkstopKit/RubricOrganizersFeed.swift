import Foundation

public struct OrganizerLink: Identifiable, Hashable, Sendable, Codable {
    public let id: String
    public let title: String
    public let url: URL

    public init(id: String, title: String, url: URL) {
        self.id = id
        self.title = title
        self.url = url
    }
}

/// A named contact from a society's published committee, such as its VP of Events.
public struct OrganizerMember: Identifiable, Hashable, Sendable, Codable {
    public let id: String
    public let name: String
    public let role: String

    public init(id: String, name: String, role: String) {
        self.id = id; self.name = name; self.role = role
    }
}

public struct OrganizerProfile: Identifiable, Hashable, Sendable, Codable {
    public var id: String { organizer.id }
    public let organizer: Organizer
    public let overview: String?
    public let logoURL: URL?
    public let links: [OrganizerLink]
    public let sourceURL: URL
    /// Optional so organizer caches written before committees were read still decode.
    public let committee: [OrganizerMember]?

    public init(organizer: Organizer, overview: String? = nil, logoURL: URL? = nil, links: [OrganizerLink] = [], sourceURL: URL, committee: [OrganizerMember]? = nil) {
        self.organizer = organizer; self.overview = overview; self.logoURL = logoURL
        self.links = links; self.sourceURL = sourceURL; self.committee = committee
    }

    public var members: [OrganizerMember] { committee ?? [] }

    /// Students' Union listings call program and faculty groups associations; everything else is a club.
    public var isAssociation: Bool { organizer.name.localizedCaseInsensitiveContains("association") }
    public var isStudentsUnion: Bool { organizer.isStudentsUnion }
}

extension Organizer {
    /// Societies listed on Rubric or in the Students’ Union club directory.
    public var isStudentsUnion: Bool { id.hasPrefix("rubric-club-") || id.hasPrefix("su-directory-") }

    /// Without a logo of its own, a Laurier office or faculty shows the gold leaf; a student club or association shows the
    /// Students' Union mark. Faculty-run pages listed on Rubric count as Laurier unless they're a student society.
    public var usesLaurierLeaf: Bool {
        guard isStudentsUnion else { return true }
        let text = StudentProfileText.normalized([name])
        let office = [" faculty ", " department ", " office ", " centre ", " center ", " wilfrid laurier university "].contains { text.contains($0) }
        let students = [" student ", " students ", " society ", " association ", " club ", " council ", " union "].contains { text.contains($0) }
        return office && !students
    }
}

public struct RubricOrganizerPage: Sendable, Codable {
    public let profile: OrganizerProfile
    public let events: [CampusEvent]
    public let fetchedAt: Date

    public init(profile: OrganizerProfile, events: [CampusEvent], fetchedAt: Date) {
        self.profile = profile; self.events = events; self.fetchedAt = fetchedAt
    }
}

/// Public society search and landing-page responses, independent of the upcoming-event search.
public enum RubricOrganizersFeed {
    public static let directoryURL = URL(string: "https://campus.hellorubric.com/search?type=societies&country=CA&state=Ontario&universityid=280")!
    public static let officialDirectoryURL = URL(string: "https://www.yourstudentsunion.ca/club-listings")!

    public static func fetchDirectory(session: URLSession = .shared) async throws -> [OrganizerProfile] {
        var profiles: [OrganizerProfile] = []
        var offset = 0
        var total = 0
        repeat {
            let data = try await RubricEventsFeed.request("getUnifiedSearch", details: [
                "firstCall": offset == 0, "sortType": "Date", "desiredType": "societies", "limit": 100,
                "offset": offset, "sortDirection": "ASC", "searchQuery": "", "countryCode": "CA",
                "state": "Ontario", "selectedUniversityId": "280"
            ], session: session, currentURL: directoryURL)
            let page = try directoryPage(data)
            profiles += page.profiles
            total = page.total
            offset += page.count
            if page.count == 0 { break }
        } while offset < total && offset < 1_000
        guard offset >= total else { throw URLError(.dataLengthExceedsMaximum) }
        return mergingOfficialDirectory(profiles)
    }

    public static func fetchPage(for organizer: Organizer, session: URLSession = .shared, now: Date = .now) async throws -> RubricOrganizerPage {
        guard let id = societyID(organizer.id) else { throw URLError(.badURL) }
        let source = URL(string: "https://campus.hellorubric.com/?s=\(id)")!
        let data = try await RubricEventsFeed.request("getSocietyLandingPage", details: [
            "societyid": id, "domain": "campus.hellorubric.com"
        ], session: session, currentURL: source)
        return try parsePage(data, organizer: organizer, now: now)
    }

    public static func parseDirectory(_ data: Data) throws -> [OrganizerProfile] {
        try directoryPage(data).profiles
    }

    public static func parsePage(_ data: Data, organizer: Organizer, now: Date = .now) throws -> RubricOrganizerPage {
        guard let expectedID = societyID(organizer.id),
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["success"] as? Bool == true, identifier(object["societyid"]) == expectedID,
              let name = object["name"] as? String, !name.isEmpty,
              let sections = object["sections"] as? [[String: Any]] else { throw URLError(.cannotParseResponse) }
        let listed = makeProfile(id: expectedID, name: name, values: object, fallbackCampus: organizer.campus)
        let profile = OrganizerProfile(organizer: listed.organizer, overview: listed.overview, logoURL: listed.logoURL,
            links: listed.links, sourceURL: listed.sourceURL, committee: committee(sections))
        var seen = Set<String>()
        let cards = sections.filter { ($0["sectionname"] as? String)?.caseInsensitiveCompare("Events") == .orderedSame }
            .flatMap { $0["array"] as? [[String: Any]] ?? [] }
        let events = cards.compactMap { card -> CampusEvent? in
            guard card["isempty"] == nil, card["draft"] as? Bool != true,
                  let id = identifier(card["eventid"]), seen.insert(id).inserted,
                  let title = card["title"] as? String, !title.isEmpty,
                  let date = card["formatteddate"] as? String, let start = eventDate(date),
                  !(card["eventStatus"] as? String ?? "").localizedCaseInsensitiveContains("cancel") else { return nil }
            let address = RubricEventsFeed.clean(card["subtitle"] as? String ?? "")
            let place = RubricEventsFeed.venuePlace(address: address, campus: profile.organizer.campus)
            let source = URL(string: "https://campus.hellorubric.com/?eid=\(id)")!
            var event = CampusEvent(id: "rubric-" + id, title: RubricEventsFeed.clean(title), subtitle: profile.organizer.name,
                description: RubricEventsFeed.placeholderDescription, category: .campus, startDate: start, endDate: start,
                venue: CampusVenue(id: "rubric-venue-" + id + "-", name: place.name, streetAddress: place.street, city: place.city),
                buildingName: place.name, roomNumber: nil, organizer: profile.organizer, attendeeCount: 0,
                priceLabel: RubricEventsFeed.clean(card["info"] as? String ?? ""), ticketURL: source, tags: [], hawkPoints: 0,
                source: EventSource(url: source, posterAsset: "branch-studentsUnion", logoAsset: "branch-studentsUnion",
                    registrationStatus: "Listed", contactEmail: profile.links.first { $0.id == "email" }?.url.path ?? "",
                    importedAt: now.formatted(.iso8601.year().month().day())))
            event.calendarBranch = .studentsUnion
            let image = card["image"] as? String ?? ""
            if !image.contains("/assets/img/patterns/") { event.remotePosterURL = RubricEventsFeed.safeURL(image) }
            event.remoteLogoURL = profile.logoURL
            return event
        }.sorted { $0.startDate < $1.startDate }
        return RubricOrganizerPage(profile: profile, events: events, fetchedAt: now)
    }

    public static func societyID(_ organizerID: String) -> String? {
        guard organizerID.hasPrefix("rubric-club-") else { return nil }
        return identifier(String(organizerID.dropFirst("rubric-club-".count)))
    }

    public static func officialDirectory() -> [OrganizerProfile] {
        officialClubs.map { club in
            let key = normalizedName(club.name).replacingOccurrences(of: " ", with: "-") + "-" + club.campus.lowercased()
            let organizer = Organizer(id: "su-directory-" + key, name: club.name, abbreviation: ProfileIdentity.initials(for: club.name),
                department: "Laurier student organization", campus: club.campus)
            let links = club.instagramURL.flatMap { RubricEventsFeed.safeURL($0) }.map { [OrganizerLink(id: "instagram", title: "Instagram", url: $0)] } ?? []
            return OrganizerProfile(organizer: organizer, links: links, sourceURL: officialDirectoryURL)
        }
    }

    private static func directoryPage(_ data: Data) throws -> (profiles: [OrganizerProfile], count: Int, total: Int) {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any], object["success"] as? Bool == true,
              String(describing: object["selectedUniversityId"] ?? "") == "280",
              let results = object["results"] as? [[String: Any]], let total = object["totalItemCount"] as? Int,
              total >= results.count else { throw URLError(.cannotParseResponse) }
        let profiles = results.compactMap { row -> OrganizerProfile? in
            guard let id = identifier(row["societyid"]), let name = row["title"] as? String, !name.isEmpty else { return nil }
            return makeProfile(id: id, name: name, values: row, fallbackCampus: "Laurier")
        }
        return (profiles, results.count, total)
    }

    private static func makeProfile(id: String, name: String, values: [String: Any], fallbackCampus: String) -> OrganizerProfile {
        let links = socialLinks(values)
        let nameMatches = officialClubs.filter { normalizedName($0.name) == normalizedName(name) }
        let instagram = links.first(where: { $0.id == "instagram" }).flatMap { canonicalInstagram($0.url.absoluteString) }
        let handleMatches = officialClubs.filter { instagram != nil && canonicalInstagram($0.instagramURL) == instagram }
        // Some different campus clubs share an Instagram handle. An unambiguous full name resolves that case.
        let matches = nameMatches.count == 1 ? nameMatches : handleMatches
        let campus = matches.count == 1 ? matches[0].campus : ["Waterloo", "Brantford", "Milton"].first { name.localizedCaseInsensitiveContains("(" + $0 + ")") } ?? fallbackCampus
        let organizer = Organizer(id: "rubric-club-" + id, name: RubricEventsFeed.clean(name), abbreviation: ProfileIdentity.initials(for: name),
            department: RubricEventsFeed.clean(values["club_type"] as? String ?? "Laurier student organization"), campus: campus)
        let overview = (values["description"] as? String).map(RubricEventsFeed.clean).flatMap { $0.isEmpty ? nil : $0 }
        return OrganizerProfile(organizer: organizer, overview: overview,
            logoURL: RubricEventsFeed.safeURL(values["logo_uploaded"] as? String ?? values["image"] as? String ?? ""),
            links: links, sourceURL: URL(string: "https://campus.hellorubric.com/?s=\(id)")!)
    }

    /// Committee cards keep Rubric's order; cards without a person's name are skipped.
    private static func committee(_ sections: [[String: Any]]) -> [OrganizerMember] {
        var seen = Set<String>()
        return sections.filter { ($0["sectionname"] as? String)?.caseInsensitiveCompare("Committee") == .orderedSame }
            .flatMap { $0["array"] as? [[String: Any]] ?? [] }
            .compactMap { card in
                let name = RubricEventsFeed.clean(card["title"] as? String ?? "")
                guard !name.isEmpty, card["isempty"] == nil else { return nil }
                let id = identifier(card["id"]) ?? name
                guard seen.insert(id).inserted else { return nil }
                return OrganizerMember(id: id, name: name, role: RubricEventsFeed.clean(card["subtitle"] as? String ?? ""))
            }
    }

    private static func socialLinks(_ values: [String: Any]) -> [OrganizerLink] {
        var links: [OrganizerLink] = []
        for (id, title) in [("instagram", "Instagram"), ("facebook", "Facebook"), ("discord", "Discord"), ("tiktok", "TikTok"), ("linkedin", "LinkedIn")] {
            guard let raw = values[id + "url"] as? String else { continue }
            let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            let candidate = text.contains(":") ? text : "https://" + text
            if let url = RubricEventsFeed.safeURL(candidate) { links.append(OrganizerLink(id: id, title: title, url: url)) }
        }
        if let user = values["societyemail"] as? String, !user.isEmpty {
            let domain = values["emaildomain"] as? String ?? ""
            let email = user.contains("@") ? user : user + "@" + domain
            if email.contains("@"), !email.hasSuffix("@"), !email.contains(where: { $0.isWhitespace || $0.isNewline }),
               !email.contains("?"), !email.contains("#") {
                var components = URLComponents(); components.scheme = "mailto"; components.path = email
                if let url = components.url { links.append(OrganizerLink(id: "email", title: "Email", url: url)) }
            }
        }
        return links
    }

    private static func mergingOfficialDirectory(_ profiles: [OrganizerProfile]) -> [OrganizerProfile] {
        var seen = Set<String>()
        let unique = profiles.filter { seen.insert($0.id).inserted }
        let names = Set(unique.map { normalizedName($0.organizer.name) })
        let handles = Set(unique.flatMap(\.links).filter { $0.id == "instagram" }.compactMap { canonicalInstagram($0.url.absoluteString) })
        let officialHandleCounts = Dictionary(grouping: officialClubs.compactMap { canonicalInstagram($0.instagramURL) }, by: { $0 }).mapValues(\.count)
        let extra = officialDirectory().filter { profile in
            !names.contains(normalizedName(profile.organizer.name)) && !profile.links.contains { canonicalInstagram($0.url.absoluteString).map { officialHandleCounts[$0] == 1 && handles.contains($0) } == true }
        }
        return (unique + extra).sorted { $0.organizer.name.localizedStandardCompare($1.organizer.name) == .orderedAscending }
    }

    private static func identifier(_ value: Any?) -> String? {
        let text = value.map { String(describing: $0) } ?? ""
        guard !text.isEmpty, text.allSatisfy(\.isNumber), let id = Int(text), id > 0 else { return nil }
        return String(id)
    }
    private static func eventDate(_ text: String) -> Date? {
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/Toronto")
        for format in ["EEE, d MMM yyyy, h.mm a", "EEE, d MMM yyyy, h:mm a", "EEE, d MMM yyyy h:mm a"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }
    private static func canonicalInstagram(_ text: String?) -> String? {
        guard let text, let url = URL(string: text), ["instagram.com", "www.instagram.com"].contains(url.host?.lowercased() ?? "") else { return nil }
        return url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
    }
    private static func normalizedName(_ text: String) -> String {
        RubricEventsFeed.clean(text).replacingOccurrences(of: "\\s*\\((Waterloo|Brantford|Milton)\\)\\s*$", with: "", options: [.regularExpression, .caseInsensitive])
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_CA"))
            .replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private struct OfficialClub: Decodable {
        let name, campus: String
        let instagramURL: String?
    }
    private static let officialClubs: [OfficialClub] = {
        guard let url = Bundle.module.url(forResource: "StudentsUnionClubs", withExtension: "json"), let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([OfficialClub].self, from: data)) ?? []
    }()
}
