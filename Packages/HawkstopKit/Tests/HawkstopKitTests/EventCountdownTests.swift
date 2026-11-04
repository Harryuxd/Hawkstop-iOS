import Foundation
import Testing
@testable import HawkstopKit

@Test func countdownOnlyAppearsForFutureStartsWithinAnHour() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    #expect(EventCountdown.minutes(until: now.addingTimeInterval(3_601), now: now) == nil)
    #expect(EventCountdown.minutes(until: now.addingTimeInterval(3_600), now: now) == 60)
    #expect(EventCountdown.minutes(until: now.addingTimeInterval(180), now: now) == 3)
    #expect(EventCountdown.minutes(until: now.addingTimeInterval(60), now: now) == 1)
    #expect(EventCountdown.minutes(until: now.addingTimeInterval(0.1), now: now) == 1)
    #expect(EventCountdown.minutes(until: now, now: now) == nil)
    #expect(EventCountdown.minutes(until: now.addingTimeInterval(-1), now: now) == nil)
}
