import Foundation
import Testing
@testable import HawkstopKit

private func instant(_ value: String) -> Date {
    ISO8601DateFormatter().date(from: value)!
}

@Test func torontoWeeklyLogin() {
    let sunday = instant("2026-03-09T03:59:59Z")
    let monday = instant("2026-03-09T04:00:00Z")
    #expect(WeeklyStreak.checkIn(at: sunday, last: nil, count: 0) == 1)
    #expect(WeeklyStreak.checkIn(at: monday, last: sunday, count: 1) == 2)
    #expect(WeeklyStreak.checkIn(at: instant("2026-03-16T03:59:59Z"), last: monday, count: 2) == nil)
    #expect(WeeklyStreak.checkIn(at: instant("2026-03-23T04:00:00Z"), last: monday, count: 23) == 1)
    #expect(WeeklyStreak.checkIn(at: sunday, last: monday, count: 2) == nil)
}

@Test func academicBreaksPauseGrowth() {
    let fall = instant("2026-10-05T12:00:00Z")
    #expect(WeeklyStreak.checkIn(at: instant("2026-10-15T12:00:00Z"), last: fall, count: 8) == nil)
    #expect(WeeklyStreak.checkIn(at: instant("2026-10-19T12:00:00Z"), last: fall, count: 8) == 9)
    #expect(WeeklyStreak.checkIn(at: instant("2027-01-04T12:00:00Z"), last: instant("2026-12-19T12:00:00Z"), count: 12) == 13)
    #expect(WeeklyStreak.checkIn(at: instant("2027-02-22T12:00:00Z"), last: instant("2027-02-09T12:00:00Z"), count: 23) == 24)
}

@Test func growthMilestones() {
    #expect(MidasStage.allCases.map(\.rawValue) == [1,2,3,4,8,12,18,24])
    for stage in MidasStage.allCases {
        #expect(MidasStage(week: stage.rawValue) == stage)
        if let next = stage.next { #expect(MidasStage(week: next.rawValue - 1) == stage) }
    }
    #expect(MidasStage(week: 0) == .egg)
    #expect(MidasStage(week: 52) == .adult)
    let fastWeeks = (1...24).filter { MidasStage(week: $0).isAccelerated(week: $0) }
    #expect(fastWeeks == [6,7,10,11,15,16,17,21,22,23,24])
    #expect(WeeklyStreak.points(week: 0) == 0)
    #expect(WeeklyStreak.points(week: 24) == 100)
}
