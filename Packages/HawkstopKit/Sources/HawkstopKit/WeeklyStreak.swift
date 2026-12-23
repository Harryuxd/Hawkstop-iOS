import Foundation

public enum MidasStage: Int, CaseIterable, Sendable {
    case egg = 1, crack = 2, hatch = 3, baby = 4, flight = 8, jersey = 12, youngAdult = 18, adult = 24

    public init(week: Int) {
        self = Self.allCases.last { $0.rawValue <= week } ?? .egg
    }

    public var title: String {
        switch self {
        case .egg: "Golden egg"
        case .crack: "First cracks"
        case .hatch: "Hatchling"
        case .baby: "Baby Midas"
        case .flight: "First flight"
        case .jersey: "First jersey"
        case .youngAdult: "Young adult"
        case .adult: "Adult Midas"
        }
    }

    public var next: Self? { Self.allCases.first { $0.rawValue > rawValue } }

    public func isAccelerated(week: Int) -> Bool {
        guard let next else { return true }
        let duration = next.rawValue - rawValue
        return duration > 1 && week - rawValue >= duration / 2
    }

    // Larger changes toward the end of each stage without skipping any milestone.
    public func growth(week: Int) -> Double {
        guard let next else { return 1 }
        let t = min(1, max(0, Double(week - rawValue) / Double(next.rawValue - rawValue)))
        return t * (0.5 + 0.5 * t)
    }
}

public enum WeeklyStreak {
    public static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        calendar.firstWeekday = 2
        return calendar
    }()

    public static func monday(_ date: Date) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)!.start
    }

    // Laurier 2026–27 calendar. Reading weeks start with Thanksgiving and
    // Family Day. Pause the two weeks spanning the winter campus closure.
    // https://students.wlu.ca/academics/support-and-advising/calendars-and-petitions/important-dates-and-deadlines.html
    public static func isBreak(_ date: Date) -> Bool {
        let parts = calendar.dateComponents([.month, .day], from: monday(date))
        return switch (parts.month!, parts.day!) {
        case (10, 8...14), (2, 15...21), (12, 18...31): true
        default: false
        }
    }

    /// A nil result means the first visit has already been paid, or this is a break.
    public static func checkIn(at now: Date, last: Date?, count: Int) -> Int? {
        let start = monday(now)
        guard !isBreak(start) else { return nil }
        guard let last else { return 1 }
        let previous = monday(last)
        guard previous < start else { return nil }
        var expected = calendar.date(byAdding: .day, value: -7, to: start)!
        while isBreak(expected) {
            expected = calendar.date(byAdding: .day, value: -7, to: expected)!
        }
        return previous == expected ? count + 1 : 1
    }

    public static func points(week: Int) -> Int {
        guard week > 0 else { return 0 }
        return [10, 15, 20, 40, 50, 75, 100][min(week, 7) - 1]
    }
}
