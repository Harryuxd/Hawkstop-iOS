import Foundation

/// Laurier's final exam periods, so searches like "before exams" resolve to real dates.
/// Source: https://students.wlu.ca/academics/exams/exam-schedules/index.html — add each new academic year's
/// periods here; once the list runs out, exam phrases stop acting as date filters and are searched as words.
public enum LaurierExamCalendar {
    public struct Period: Sendable, Hashable {
        public let name: String
        /// Midnight Toronto time on the first exam day.
        public let start: Date
        /// Midnight Toronto time after the last exam day.
        public let end: Date
    }

    public static let toronto: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        return calendar
    }()

    public static let periods: [Period] = [
        period("Fall 2026 exams", from: (2026, 12, 12), to: (2026, 12, 23)),
        period("Winter 2027 exams", from: (2027, 4, 15), to: (2027, 4, 30)),
        period("Intersession 2027 exams", from: (2027, 6, 24), to: (2027, 6, 28)),
        period("Spring 2027 exams", from: (2027, 8, 7), to: (2027, 8, 18)),
        period("Summer 2027 exams", from: (2027, 8, 19), to: (2027, 8, 21)),
    ]

    /// The exam period in progress at `now`, else the next one. Back-to-back periods (Spring then Summer)
    /// count as one stretch, since "during exams" means the whole run.
    public static func current(at now: Date = .now, in periods: [Period] = periods) -> Period? {
        guard let index = periods.firstIndex(where: { $0.end > now }) else { return nil }
        var merged = periods[index]
        for next in periods[(index + 1)...] where next.start <= merged.end {
            merged = Period(name: merged.name, start: merged.start, end: max(merged.end, next.end))
        }
        return merged
    }

    /// The next exam period that has not started yet.
    public static func next(after now: Date = .now, in periods: [Period] = periods) -> Period? {
        current(at: now, in: periods.filter { $0.start > now })
    }

    private static func period(_ name: String, from first: (Int, Int, Int), to last: (Int, Int, Int)) -> Period {
        let start = toronto.date(from: DateComponents(year: first.0, month: first.1, day: first.2))!
        let lastDay = toronto.date(from: DateComponents(year: last.0, month: last.1, day: last.2))!
        return Period(name: name, start: start, end: toronto.date(byAdding: .day, value: 1, to: lastDay)!)
    }
}
