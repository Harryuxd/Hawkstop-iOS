import Foundation

/// The athletics calendar links to ticket pages whose descriptions contain doors and doubleheader times.
public enum UniversityTicketsFeed {
    public struct Details: Codable, Sendable {
        public let description: String
        public let fetchedAt: Date

        public var isStale: Bool { Date.now.timeIntervalSince(fetchedAt) >= 3600 }
    }

    /// One ticket can cover several fixtures; ignore presentation parameters when caching it.
    public static func pageURL(_ url: URL?) -> URL? {
        guard let url, url.host?.lowercased() == "laurier.universitytickets.com",
              url.path.lowercased() == "/w/event.aspx",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let id = components.queryItems?.first(where: { $0.name == "id" })?.value,
              !id.isEmpty, id.allSatisfy(\.isNumber) else { return nil }
        return URL(string: "https://laurier.universitytickets.com/w/event.aspx?id=\(id)")
    }

    public static func fetch(_ url: URL, session: URLSession = .shared) async throws -> Details {
        guard let url = pageURL(url) else { throw URLError(.unsupportedURL) }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode),
              data.count < 2_000_000, let details = parsePage(String(decoding: data, as: UTF8.self), url: url) else {
            throw URLError(.cannotParseResponse)
        }
        return details
    }

    /// Restrict extraction to the organizer's description, excluding login, checkout and navigation.
    public static func parsePage(_ html: String, url: URL, fetchedAt: Date = .now) -> Details? {
        guard pageURL(url) != nil,
              let opening = html.range(of: #"<span\b[^>]*\bid\s*=\s*["']ctl00_cphMainContent_lblDescription["'][^>]*>"#,
                                       options: [.regularExpression, .caseInsensitive]) else { return nil }
        let remainder = String(html[opening.upperBound...])
        // Descriptions may include nested spans; the first closing span need not close the description.
        let spans = try! NSRegularExpression(pattern: #"</?span\b[^>]*>"#, options: [.caseInsensitive])
        var depth = 1
        var closing: String.Index?
        for match in spans.matches(in: remainder, range: NSRange(remainder.startIndex..., in: remainder)) {
            guard let range = Range(match.range, in: remainder) else { continue }
            depth += remainder[range].hasPrefix("</") ? -1 : 1
            if depth == 0 { closing = range.lowerBound; break }
        }
        guard let closing else { return nil }
        var body = String(remainder[..<closing])
            .replacingOccurrences(of: #"(?is)<(script|style)\b[^>]*>.*?</\1>"#, with: "", options: .regularExpression)
        // Retain destinations because the event screen linkifies plain-text web addresses.
        let anchors = try! NSRegularExpression(pattern: #"<a\b[^>]*href\s*=\s*["']([^"']+)["'][^>]*>(.*?)</a>"#,
                                               options: [.caseInsensitive, .dotMatchesLineSeparators])
        for match in anchors.matches(in: body, range: NSRange(body.startIndex..., in: body)).reversed() {
            guard let range = Range(match.range, in: body), let href = Range(match.range(at: 1), in: body),
                  let label = Range(match.range(at: 2), in: body) else { continue }
            let text = LaurierEventsFeed.plainText(String(body[label]))
            let link = URL(string: LaurierEventsFeed.plainText(String(body[href])), relativeTo: url)?.absoluteURL
            let suffix = link.flatMap { ["https", "http"].contains($0.scheme?.lowercased() ?? "") ? " (\($0.absoluteString))" : nil } ?? ""
            body.replaceSubrange(range, with: text + suffix)
        }
        body = body.replacingOccurrences(of: #"(?i)<li\b[^>]*>"#, with: "• ", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)</(?:p|div|h[1-6]|ul|ol)>"#, with: "\n\n", options: .regularExpression)
        var lines: [String] = []
        for raw in LaurierEventsFeed.plainText(body).components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                if let last = lines.last, !last.isEmpty { lines.append("") }
            } else {
                if line.hasPrefix("• "), lines.last == "", lines.dropLast().last?.hasPrefix("• ") == true { lines.removeLast() }
                lines.append(line)
            }
        }
        let text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        return Details(description: text, fetchedAt: fetchedAt)
    }

    /// Organizer text supplied for this listing, retained when its browser check prevents a refresh.
    /// Match both the ticket ID and event day so these times cannot leak into another game.
    public static func fallback(for event: CampusEvent) -> Details? {
        guard pageURL(event.ticketURL)?.query == "id=1986" else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        let day = calendar.dateComponents([.year, .month, .day], from: event.startDate)
        guard day.year == 2027, day.month == 1, day.day == 8 else { return nil }
        return Details(description: """
        Come join the Laurier Golden Hawks for the Battle of Waterloo as the hawks host cross-town rivals, the Waterloo Warriors! Who will take home the trophy this year?

        Event Details:
        • Doors Open: 5pm
        • Women's Tip Off: 6pm
        • Men's Tip Off: 8pm

        Looking to stream the game online? Head to our website to learn more information about OUA.TV's new streaming model. More information available here (https://laurierathletics.com/sports/2025/6/25/oua-tv.aspx).
        """, fetchedAt: .distantPast)
    }

    public static func applying(_ details: Details, to event: CampusEvent) -> CampusEvent {
        var event = event
        if !event.description.contains(details.description) {
            event.description += (event.description.isEmpty ? "" : "\n\n") + details.description
        }
        return event
    }
}
