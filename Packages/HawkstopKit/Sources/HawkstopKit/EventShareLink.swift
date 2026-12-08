import Foundation

/// A Hawkstop web link to one event, e.g. `https://wluhawkstop.ca/e/rubric-123?t=…&s=…`.
/// Events come from several feeds the worker can't look up, so the link carries what its web page shows;
/// the app opens the event by ID from its own feed.
public struct EventShareLink: Hashable, Sendable {
    public static let host = "wluhawkstop.ca"
    /// Opens the app from the event's web page, where Safari won't hand a same-site link to the app.
    public static let appScheme = "hawkstop"
    static let path = "e"

    public let eventID: String
    public var title: String
    public var startDate: Date?
    /// All-day and time-TBA events show only their date.
    public var isDateOnly: Bool
    public var place: String
    public var organizer: String
    public var posterURL: URL?
    public var sourceURL: URL?

    public init(eventID: String, title: String = "", startDate: Date? = nil, isDateOnly: Bool = false,
                place: String = "", organizer: String = "", posterURL: URL? = nil, sourceURL: URL? = nil) {
        self.eventID = eventID
        self.title = title
        self.startDate = startDate
        self.isDateOnly = isDateOnly
        self.place = place
        self.organizer = organizer
        self.posterURL = posterURL
        self.sourceURL = sourceURL
    }

    public init(event: CampusEvent) {
        self.init(
            eventID: event.id,
            title: event.title,
            startDate: event.startDate,
            isDateOnly: event.isAllDay || event.isTimeTBA,
            place: [event.shortPlace, event.venue.city].filter { !$0.isEmpty }.joined(separator: ", "),
            organizer: event.hostSummary,
            posterURL: event.remotePosterURL,
            sourceURL: event.source?.url ?? event.ticketURL
        )
    }

    /// The link people share; opens the app where it's installed, the event's web page elsewhere.
    public var url: URL { build(prefix: "https://\(Self.host)/\(Self.path)/") }

    /// The same link on the app's own scheme.
    public var appURL: URL { build(prefix: "\(Self.appScheme)://\(Self.path)/") }

    /// Reads a link built by `url` or `appURL`. Links from older or trimmed shares may carry the ID alone.
    public init?(url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let segments = components.percentEncodedPath.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        let encodedID: String
        switch components.scheme?.lowercased() {
        case "https" where components.host?.lowercased() == Self.host:
            guard segments.count == 2, segments[0] == Self.path else { return nil }
            encodedID = segments[1]
        case Self.appScheme where components.host?.lowercased() == Self.path:
            guard segments.count == 1 else { return nil }
            encodedID = segments[0]
        default:
            return nil
        }
        guard let id = encodedID.removingPercentEncoding, !id.isEmpty, id.count <= 200 else { return nil }
        var values: [String: String] = [:]
        for pair in (components.percentEncodedQuery ?? "").split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1).map { String($0).replacingOccurrences(of: "+", with: " ") }
            guard let key = parts.first?.removingPercentEncoding, values[key] == nil else { continue }
            values[key] = parts.count > 1 ? parts[1].removingPercentEncoding ?? "" : ""
        }
        self.init(
            eventID: id,
            title: values["t"] ?? "",
            startDate: values["s"].flatMap(TimeInterval.init).map(Date.init(timeIntervalSince1970:)),
            isDateOnly: values["d"] == "1",
            place: values["v"] ?? "",
            organizer: values["o"] ?? "",
            posterURL: values["p"].flatMap(Self.webURL),
            sourceURL: values["u"].flatMap(Self.webURL)
        )
    }

    private func build(prefix: String) -> URL {
        var query: [(String, String)] = []
        func add(_ key: String, _ value: String, limit: Int) {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            query.append((key, trimmed.count > limit ? String(trimmed.prefix(limit - 1)) + "…" : trimmed))
        }
        add("t", title, limit: 140)
        if let startDate { query.append(("s", String(Int(startDate.timeIntervalSince1970)))) }
        if isDateOnly { query.append(("d", "1")) }
        add("v", place, limit: 90)
        add("o", organizer, limit: 90)
        // A long signed CDN URL would crowd out the rest of a message; the page does without it.
        if let poster = posterURL?.absoluteString, Self.webURL(poster) != nil, poster.count <= 400 { query.append(("p", poster)) }
        if let source = sourceURL?.absoluteString, Self.webURL(source) != nil, source.count <= 400 { query.append(("u", source)) }
        let encoded = query.map { "\($0)=\(Self.encode($1))" }.joined(separator: "&")
        return URL(string: prefix + Self.encode(eventID) + (encoded.isEmpty ? "" : "?" + encoded))!
    }

    private static let unreserved = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")

    private static func encode(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
    }

    private static func webURL(_ string: String) -> URL? {
        guard let url = URL(string: string), url.scheme?.lowercased() == "https", url.host != nil else { return nil }
        return url
    }
}
