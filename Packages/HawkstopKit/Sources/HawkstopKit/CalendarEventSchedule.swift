import Foundation

/// Calendar all-day end dates are exclusive. TBA listings must not acquire an invented start time.
public struct CalendarEventSchedule: Sendable {
    public let start: Date
    public let end: Date
    public let isAllDay: Bool

    public init(event: CampusEvent) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        isAllDay = event.isAllDay || event.isTimeTBA
        if isAllDay {
            start = calendar.startOfDay(for: event.startDate)
            let lastDay = calendar.startOfDay(for: max(event.startDate, event.endDate))
            let nextDay = calendar.date(byAdding: .day, value: 1, to: start)!
            // A later midnight is already an exclusive endpoint; partial final days round up.
            let boundary = event.endDate == lastDay ? lastDay : calendar.date(byAdding: .day, value: 1, to: lastDay)!
            end = max(nextDay, boundary)
        } else {
            start = event.startDate
            end = event.endDate > event.startDate ? event.endDate : event.startDate.addingTimeInterval(3600)
        }
    }
}
