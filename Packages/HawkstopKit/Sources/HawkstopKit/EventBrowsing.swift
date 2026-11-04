import Foundation

public enum EventBrowsing {
    public static func search(_ events: [CampusEvent], query: String, category: EventCategory? = nil) -> [CampusEvent] {
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines).split(whereSeparator: \.isWhitespace).map(String.init)
        return events.filter { event in
            guard category == nil || event.categories.contains(category!) else { return false }
            let haystack = ([event.title, event.description, event.organizer.name, event.buildingName, event.venue.city] + event.displayTags).joined(separator: " ")
            return words.allSatisfy { haystack.localizedStandardContains($0) }
        }.sorted { $0.startDate < $1.startDate }
    }
}

public struct EventCalendarMonth: Sendable {
    public let start: Date
    public let cells: [Date?]
    public init(containing date: Date, calendar: Calendar = .current) {
        var calendar = calendar
        calendar.firstWeekday = 2
        let monthStart = calendar.dateInterval(of: .month, for: date)!.start
        start = monthStart
        let count = calendar.range(of: .day, in: .month, for: date)!.count
        let offset = (calendar.component(.weekday, from: monthStart) - calendar.firstWeekday + 7) % 7
        var days: [Date?] = Array(repeating: nil, count: offset)
        days += (0..<count).map { calendar.date(byAdding: .day, value: $0, to: monthStart) }
        days += Array(repeating: nil, count: (7 - days.count % 7) % 7)
        cells = days
    }
}

public struct EventCalendarWeek: Sendable {
    public let start: Date
    public let dates: [Date]
    public init(containing date: Date, calendar: Calendar = .current) {
        let offset = (calendar.component(.weekday, from: date) + 5) % 7
        let monday = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: date))!
        start = monday
        dates = (0..<7).map { calendar.date(byAdding: .day, value: $0, to: monday)! }
    }
}
