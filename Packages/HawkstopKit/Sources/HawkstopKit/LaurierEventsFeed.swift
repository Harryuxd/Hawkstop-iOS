import Foundation

/// Public JSON feed linked by events.wlu.ca itself; no page scraping or credentials.
public enum LaurierEventsFeed {
    public static let endpoint = URL(string: "https://events.wlu.ca/_data/current-live.json")!

    public static func fetch(session: URLSession = .shared, now: Date = .now) async throws -> [CampusEvent] {
        var request = URLRequest(url: endpoint)
        request.timeoutInterval = 30
        request.cachePolicy = .reloadRevalidatingCacheData
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try parse(data: data, now: now)
    }

    public static func parse(data: Data, now: Date = .now) throws -> [CampusEvent] {
        let feed = try JSONDecoder().decode(Feed.self, from: data)
        let dates = DateFormatter()
        dates.locale = Locale(identifier: "en_US_POSIX")
        dates.dateFormat = "yyyy-MM-dd'T'HH:mmZ"
        var seen = Set<String>()
        var output: [CampusEvent] = []
        for row in feed.events {
            guard !row.id.isEmpty, let start = parseDate(row.startDate, formatter: dates),
                  let officialURL = safeURL(row.url), !row.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            let end = row.endDate.flatMap { parseDate($0, formatter: dates) }.map { max(start, $0) } ?? start
            let categories = (row.filter3 ?? []).compactMap(category)
            let campus = (row.filter1 ?? []).map(plainText).joined(separator: ", ")
            let organizerName = row.contactDetails?.name.flatMap { $0.isEmpty ? nil : $0 }
                ?? row.filter6?.first ?? "Wilfrid Laurier University"
            let organizer = Organizer(id: "wlu-organization-" + organizerName.lowercased(), name: plainText(organizerName),
                abbreviation: ProfileIdentity.initials(for: organizerName), department: "Wilfrid Laurier University", campus: campus)
            let details = row.additionDetails ?? []
            let location = details.first { $0.icon.contains("map-marker") || $0.icon.contains("building") }?.text
            let locationName = location.map(plainText) ?? (campus.contains("Online") ? "Online" : "Location on event page")
            let venue = CampusVenue(id: "wlu-venue-" + locationName.lowercased(), name: locationName,
                streetAddress: location.map(plainText) ?? "", city: campus)
            let price = details.first(where: { $0.icon.contains("dollar") }).map { plainText($0.text) } ?? ""
            let ticket = details.first { $0.icon.contains("ticket") && safeURL(plainText($0.link ?? "")) != nil }
            let meeting = details.compactMap { meetingLink(in: $0.link ?? "") }.first ?? meetingLink(in: row.description ?? "")
            let occurrences = occurrenceStarts(row: row, start: start, dates: dates, now: now)
            for occurrence in occurrences {
                let suffix = row.recurringEvent == "true" ? "-\(Int(occurrence.timeIntervalSince1970))" : ""
                let id = "wlu-" + row.id + suffix
                guard seen.insert(id).inserted else { continue }
                var event = CampusEvent(id: id, title: plainText(row.title), subtitle: organizer.name,
                    description: plainText(row.description ?? "See the official event page for details."),
                    category: categories.first ?? .campus, startDate: occurrence,
                    endDate: occurrence.addingTimeInterval(end.timeIntervalSince(start)), venue: venue,
                    buildingName: locationName, roomNumber: nil, organizer: organizer, attendeeCount: 0,
                    priceLabel: price, ticketURL: ticket.flatMap { safeURL(plainText($0.link ?? "")) } ?? officialURL,
                    tags: (row.filter3 ?? []).map(plainText), hawkPoints: 0,
                    source: EventSource(url: officialURL, posterAsset: "branch-laurier", logoAsset: "branch-laurier",
                        registrationStatus: "Listed", contactEmail: row.contactDetails?.email ?? "", importedAt: feed.lastPublished ?? ""))
                event.additionalCategories = Array(categories.dropFirst())
                event.calendarBranch = .laurier
                event.remotePosterURL = row.image.flatMap { safeURL(plainText($0.url)) }
                event.isAllDay = row.allDay == "true" || row.startDate.count == 10
                event.meetingURL = meeting
                event.ticketLabel = ticket.map { plainText($0.text) }
                output.append(event)
            }
        }
        guard feed.events.isEmpty || !output.isEmpty else { throw CocoaError(.coderReadCorrupt) }
        return output.sorted { $0.startDate == $1.startDate ? $0.id < $1.id : $0.startDate < $1.startDate }
    }

    // MARK: Event pages

    /// What an event's own page adds to the feed: most feed records carry no image and only a one-line summary,
    /// while the page has the poster, the full write-up and the registration link.
    public struct PageDetails: Codable, Hashable, Sendable {
        public var posterURL: URL?
        public var description: String?
        public var actionURL: URL?
        public var meetingURL: URL?
        /// The registration button's text, e.g. "Register by November 20".
        public var actionTitle: String?
        /// The registration form itself reported that it no longer takes responses.
        public var formClosed: Bool?
        /// Eventbrite's own sales state for the ticket link, e.g. "on_sale", "sales_ended" or "sold_out".
        public var ticketSalesStatus: String?
        public var ticketCheckedURL: URL?
        public var fetchedAt: Date?

        /// Pages saved before the button text was kept, and registration forms or ticket sales that may have closed since, are fetched again.
        public func isStale(at now: Date = .now, ticketURL: URL? = nil) -> Bool {
            let age = fetchedAt.map { now.timeIntervalSince($0) } ?? .infinity
            if let tickets = actionURL ?? ticketURL, LaurierEventsFeed.isEventbrite(tickets) {
                if ticketCheckedURL != tickets { return true }
                if ticketSalesStatus != "sales_ended" && age > 3600 { return true }
            }
            guard let actionURL else { return false }
            if actionTitle == nil { return true }
            if meetingURL == nil, LaurierEventsFeed.isMeetingService(actionURL) { return true }
            return formClosed != true && age > 6 * 3600
        }
    }

    public static func fetchPage(_ url: URL, ticketURL: URL? = nil, session: URLSession = .shared) async throws -> PageDetails {
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw URLError(.badServerResponse)
        }
        var page = parsePage(String(decoding: data, as: UTF8.self), url: url)
        page.fetchedAt = .now
        if let form = page.actionURL, isQualtricsForm(form) {
            page.formClosed = await qualtricsFormClosed(form, session: session)
        }
        if let tickets = page.actionURL ?? ticketURL, isEventbrite(tickets) {
            page.ticketSalesStatus = await eventbriteSalesStatus(tickets, session: session)
            page.ticketCheckedURL = tickets
        }
        return page
    }

    static func isEventbrite(_ url: URL) -> Bool {
        url.host?.lowercased().contains("eventbrite.") == true
    }

    /// Eventbrite embeds the listing's state as `"salesStatus":{"salesStatus":"sales_ended",…}`. The visible
    /// "Sales ended" text also appears in every page's translation table, so only the structured field is trusted.
    static func eventbriteSalesStatus(_ url: URL, session: URLSession) async -> String? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
        return eventbriteSalesStatus(in: String(decoding: data, as: UTF8.self))
    }

    static func eventbriteSalesStatus(in html: String) -> String? {
        firstGroup(#""salesStatus"\s*:\s*\{\s*"salesStatus"\s*:\s*"([a-z_]+)""#, in: html)
    }

    static func isQualtricsForm(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host == "qualtrics.com" || host.hasSuffix(".qualtrics.com")
    }

    /// Qualtrics serves an inactive survey as a normal page whose message says it "is not currently active".
    static func qualtricsFormClosed(_ url: URL, session: URLSession) async -> Bool? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
        return isInactiveQualtrics(String(decoding: data, as: UTF8.self))
    }

    static func isInactiveQualtrics(_ html: String) -> Bool {
        html.contains("InactiveSurvey") || html.localizedCaseInsensitiveContains("survey is not currently active")
    }

    /// "Register by November 20" closes at the end of that day in Toronto. A date without a year takes the event's year,
    /// or the previous year when that would land well after the event.
    public static func registrationDeadline(in text: String, eventStart: Date) -> Date? {
        let pattern = #"(?i)\b(?:register|registration|rsvp|sign[- ]?up|apply|deadline)\b[^.\n]{0,40}?\b(?:by|before|until|closes?(?: on)?|deadline(?: is)?:?)\s+(?:(?:mon|tues|wednes|thurs|fri|satur|sun)day,?\s+)?([a-z]{3,9})\.?\s+(\d{1,2})(?:st|nd|rd|th)?(?:,?\s+(\d{4}))?"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let monthRange = Range(match.range(at: 1), in: text), let dayRange = Range(match.range(at: 2), in: text),
              let month = monthNumber(String(text[monthRange])), let day = Int(text[dayRange]) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        let eventYear = calendar.component(.year, from: eventStart)
        func endOfDay(_ year: Int) -> Date? {
            calendar.date(from: DateComponents(year: year, month: month, day: day)).flatMap { calendar.date(byAdding: .day, value: 1, to: $0) }
        }
        if let yearRange = Range(match.range(at: 3), in: text), let year = Int(text[yearRange]) { return endOfDay(year) }
        guard let candidate = endOfDay(eventYear) else { return nil }
        return candidate.timeIntervalSince(eventStart) > 31 * 86400 ? endOfDay(eventYear - 1) : candidate
    }

    private static func monthNumber(_ name: String) -> Int? {
        let months = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"]
        let key = name.lowercased()
        guard key.count >= 3, let index = months.firstIndex(where: { $0.hasPrefix(key) }) else { return nil }
        return index + 1
    }

    public static func parsePage(_ html: String, url: URL) -> PageDetails {
        var details = PageDetails()
        var content = section(of: html, from: #"class="[^"]*content-detail[^"]*""#, to: #"<div[^>]*class="[^"]*sidebar-detail"#) ?? ""
        // The page appends an empty related-events widget after the write-up. Its events load in the browser, so the HTML only contributes the heading.
        if let marker = content.range(of: #"class="[^"]*\brelated-events\b"#, options: .regularExpression),
           let start = content[..<marker.lowerBound].range(of: "<div", options: .backwards) {
            content = String(content[..<start.lowerBound])
        }
        if let src = firstGroup(#"<img[^>]+src="([^"]+)""#, in: content), let poster = URL(string: src, relativeTo: url)?.absoluteURL,
           safeURL(poster.absoluteString) != nil {
            details.posterURL = poster
        }
        let action = firstGroup(#"<a[^>]+class="[^"]*call__action[^"]*"[^>]*href="([^"]+)""#, in: content)
            ?? firstGroup(#"<a[^>]+href="([^"]+)"[^>]*class="[^"]*call__action"#, in: content)
        details.actionURL = action.flatMap { URL(string: plainText($0), relativeTo: url)?.absoluteURL }.flatMap { safeURL($0.absoluteString) }
        if details.actionURL != nil {
            details.actionTitle = firstGroup(#"<a[^>]+call__action[^>]*>(.*?)</a>"#, in: content)
                .map { plainText($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
        }
        // "Register to get your Zoom link" buttons only carry the meeting link in their href.
        details.meetingURL = meetingLink(in: html) ?? details.actionURL.flatMap { isMeetingService($0) ? $0 : nil }

        var body = content
            .replacingOccurrences(of: #"(?s)^.*?</h1>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?s)<p>\s*<a[^>]+call__action.*?</p>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?s)<a[^>]+call__action.*?</a>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)<li[^>]*>"#, with: "• ", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)</p>"#, with: "</p>\n", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)</h[2-6]>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"(?s)</div>\s*$"#, with: "", options: .regularExpression)
        // One blank line between paragraphs, none between bullets.
        var lines: [String] = []
        for line in plainText(body).replacingOccurrences(of: "\u{00A0}", with: " ").components(separatedBy: .newlines) {
            let text = line.trimmingCharacters(in: .whitespaces)
            if text.isEmpty {
                if let last = lines.last, !last.isEmpty { lines.append("") }
            } else {
                if text.hasPrefix("• "), lines.last == "", lines.dropLast().last?.hasPrefix("• ") == true { lines.removeLast() }
                lines.append(text)
            }
        }
        body = descriptionWithoutRelatedEvents(lines.joined(separator: "\n"))
        details.description = body.isEmpty ? nil : body
        return details
    }

    /// The event with its page's poster, write-up and registration link filled in where the feed had none.
    public static func applying(_ page: PageDetails, to event: CampusEvent) -> CampusEvent {
        let summary = event.description
        let description = page.description.map { full in
            let cleaned = descriptionWithoutRelatedEvents(full)
            return cleaned.count >= summary.count || summary.hasPrefix("See the official") ? cleaned : descriptionWithoutRelatedEvents(summary)
        } ?? descriptionWithoutRelatedEvents(summary)
        var updated = CampusEvent(id: event.id, title: event.title, subtitle: event.subtitle, description: description,
            category: event.category, startDate: event.startDate, endDate: event.endDate, venue: event.venue,
            buildingName: event.buildingName, roomNumber: event.roomNumber, organizer: event.organizer,
            attendeeCount: event.attendeeCount, priceLabel: event.priceLabel,
            ticketURL: page.actionURL ?? event.ticketURL,
            tags: event.tags, hawkPoints: event.hawkPoints, source: event.source)
        updated.isAllDay = event.isAllDay
        updated.isTimeTBA = event.isTimeTBA
        updated.remotePosterURL = event.remotePosterURL ?? page.posterURL
        updated.remoteLogoURL = event.remoteLogoURL
        updated.remoteOpponentLogoURL = event.remoteOpponentLogoURL
        updated.additionalCategories = event.additionalCategories
        updated.calendarBranch = event.calendarBranch
        updated.athletics = event.athletics
        updated.meetingURL = page.meetingURL ?? event.meetingURL
        updated.ticketLabel = page.actionURL != nil ? (page.actionTitle ?? event.ticketLabel) : event.ticketLabel
        updated.ticketsSoldOut = page.ticketSalesStatus == "sold_out" ? true : nil
        if page.formClosed == true || page.ticketSalesStatus == "sales_ended" {
            updated.registrationClosesAt = page.fetchedAt ?? .distantPast
        } else {
            updated.registrationClosesAt = registrationDeadline(in: page.actionTitle ?? "", eventStart: event.startDate)
                ?? registrationDeadline(in: description, eventStart: event.startDate)
        }
        return updated
    }

    /// Drops a "Related Events" heading the page widget leaves behind, including copies already stored from an earlier parse.
    static func descriptionWithoutRelatedEvents(_ text: String) -> String {
        var lines = text.components(separatedBy: "\n")
        if let index = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare("Related Events") == .orderedSame }) {
            lines = Array(lines[..<index])
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func section(of html: String, from start: String, to end: String) -> String? {
        guard let lower = html.range(of: start, options: .regularExpression) else { return nil }
        let rest = html[lower.upperBound...]
        let upper = rest.range(of: end, options: .regularExpression)?.lowerBound ?? rest.endIndex
        return String(rest[..<upper])
    }

    private static func firstGroup(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }

    private static func parseDate(_ string: String, formatter: DateFormatter) -> Date? {
        if string.count == 10 {
            let dateOnly = DateFormatter()
            dateOnly.locale = Locale(identifier: "en_US_POSIX")
            dateOnly.timeZone = TimeZone(identifier: "America/Toronto")!
            dateOnly.dateFormat = "yyyy-MM-dd"
            return dateOnly.date(from: string)
        }
        if let date = formatter.date(from: string) { return date }
        return ISO8601DateFormatter().date(from: string)
    }

    private static func category(_ label: String) -> EventCategory? {
        switch label.lowercased() {
        case "academics and research", "information sessions", "conferences": .academic
        case "arts and culture": .arts
        case "music": .music
        case "social": .social
        case "sports and recreation": .athletics
        case "support and development", "workshops": .workshops
        case "wellness": .wellness
        default: nil
        }
    }

    /// Zoom, Teams, Google Meet, and Webex links published on a Laurier listing.
    static func meetingLink(in text: String) -> URL? {
        let decoded = plainText(text)
        guard let regex = try? NSRegularExpression(pattern: #"https?://[^\s<>"']+"#) else { return nil }
        let range = NSRange(decoded.startIndex..., in: decoded)
        for match in regex.matches(in: decoded, range: range) {
            guard let slice = Range(match.range, in: decoded) else { continue }
            var raw = String(decoded[slice])
            while let last = raw.last, ".,);".contains(last) { raw.removeLast() }
            if let url = safeURL(raw), isMeetingService(url) { return url }
        }
        return nil
    }

    static func isMeetingService(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        let services = ["zoom.us", "teams.microsoft.com", "teams.live.com", "meet.google.com", "webex.com"]
        return services.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    private static func safeURL(_ string: String) -> URL? {
        guard let url = URL(string: string), ["https", "http"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else { return nil }
        return url
    }

    /// Preserve readable source text without embedding markup in event descriptions.
    static func plainText(_ string: String) -> String {
        var result = string.replacingOccurrences(of: "(?i)<br\\s*/?>|</p>|</li>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        let numeric = try! NSRegularExpression(pattern: "&#(x[0-9a-fA-F]+|[0-9]+);")
        for match in numeric.matches(in: result, range: NSRange(result.startIndex..., in: result)).reversed() {
            guard let range = Range(match.range, in: result), let digits = Range(match.range(at: 1), in: result) else { continue }
            let token = String(result[digits])
            let number = token.lowercased().hasPrefix("x") ? UInt32(token.dropFirst(), radix: 16) : UInt32(token)
            if let number, let scalar = UnicodeScalar(number) { result.replaceSubrange(range, with: String(scalar)) }
        }
        for (entity, replacement) in [("&nbsp;", " "), ("&quot;", "\""), ("&apos;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&ndash;", "–"), ("&mdash;", "—"), ("&rsquo;", "’"), ("&lsquo;", "‘"), ("&amp;", "&")] {
            result = result.replacingOccurrences(of: entity, with: replacement)
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func occurrenceStarts(row: Record, start: Date, dates: DateFormatter, now: Date) -> [Date] {
        guard row.recurringEvent == "true", let rule = row.recurringDetails,
              let until = parseDate(rule.recurUntilDate, formatter: dates), until >= start else { return [start] }
        // The university's hh-events.js uses moment.parseZone: recurrence retains the
        // initial numeric UTC offset. Match that published behavior rather than guessing.
        let suffix = String(row.startDate.suffix(5))
        let sign = suffix.first == "-" ? -1 : 1
        let hours = Int(suffix.dropFirst().prefix(2)) ?? 0
        let minutes = Int(suffix.suffix(2)) ?? 0
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: sign * (hours * 3600 + minutes * 60))!
        calendar.firstWeekday = 1
        let interval = max(1, min(1_000, Int(rule.recurInterval) ?? 1))
        let windowStart = now.addingTimeInterval(-32 * 86_400)
        let windowEnd = min(until, now.addingTimeInterval(550 * 86_400))
        let cancellations = rule.recurCancellations.compactMap { parseDate($0, formatter: dates) }
        var occurrences: [Date] = []
        func append(_ date: Date) {
            if date >= start && date <= until && date >= windowStart && date <= windowEnd &&
                !cancellations.contains(where: { calendar.isDate($0, inSameDayAs: date) }) { occurrences.append(date) }
        }
        switch rule.recurFrequency {
        case "daily", "weekly":
            let weekly = rule.recurFrequency == "weekly"
            let baseWeek = calendar.dateInterval(of: .weekOfYear, for: start)!.start
            let dayNames = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
            let weekdays = rule.recurDays?.compactMap { dayNames.firstIndex(of: $0).map { $0 + 1 } } ?? []
            var cursor = start
            for _ in 0..<10_000 {
                if cursor > windowEnd { break }
                let distance = calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: cursor)).day ?? 0
                if weekly {
                    let weekDistance = calendar.dateComponents([.day], from: baseWeek, to: calendar.startOfDay(for: cursor)).day ?? 0
                    let wanted = weekdays.isEmpty ? calendar.component(.weekday, from: cursor) == calendar.component(.weekday, from: start) : weekdays.contains(calendar.component(.weekday, from: cursor))
                    if wanted && (weekDistance / 7) % interval == 0 { append(cursor) }
                } else if distance % interval == 0 { append(cursor) }
                cursor = calendar.date(byAdding: .day, value: 1, to: cursor)!
            }
        case "monthly", "yearly":
            let original = calendar.dateComponents([.year, .month, .day, .hour, .minute, .weekday, .weekdayOrdinal], from: start)
            for index in 0..<1_000 {
                let component: Calendar.Component = rule.recurFrequency == "yearly" ? .year : .month
                let monthBase = calendar.date(byAdding: component, value: index * interval, to: calendar.dateInterval(of: .month, for: start)!.start)!
                if monthBase > windowEnd { break }
                var parts = calendar.dateComponents([.year, .month], from: monthBase)
                parts.hour = original.hour; parts.minute = original.minute
                if rule.recurMonth == "day of the week" && component == .month {
                    parts.weekday = original.weekday; parts.weekdayOrdinal = original.weekdayOrdinal
                } else { parts.day = original.day }
                guard let occurrence = calendar.date(from: parts), calendar.component(.month, from: occurrence) == parts.month else { continue }
                append(occurrence)
            }
        default:
            // An unknown rule must never manufacture extra occurrences.
            append(start)
        }
        return occurrences
    }

    private struct Feed: Decodable { let lastPublished: String?; let events: [Record] }
    private struct Record: Decodable {
        let id, title, url, startDate: String
        let endDate, description, allDay, recurringEvent: String?
        let image: ImageRecord?
        let additionDetails: [Detail]?
        let contactDetails: Contact?
        let filter1, filter3, filter6: [String]?
        let recurringDetails: Recurrence?
    }
    private struct ImageRecord: Decodable { let url: String }
    private struct Detail: Decodable { let icon, text: String; let link: String? }
    private struct Contact: Decodable { let name, email: String? }
    private struct Recurrence: Decodable {
        let recurInterval, recurFrequency, recurUntilDate: String
        let recurDays: [String]?
        let recurMonth: String?
        let recurCancellations: [String]
    }
}
