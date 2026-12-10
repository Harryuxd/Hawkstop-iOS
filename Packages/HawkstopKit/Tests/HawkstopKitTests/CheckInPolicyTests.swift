import Foundation
import Testing
@testable import HawkstopKit

private let peters = (latitude: 43.47389, longitude: -80.5295)
private let start = Date(timeIntervalSince1970: 1_797_000_000)

private func event(id: String = "e1", start: Date = start, hours: Double = 2, latitude: Double? = peters.latitude) -> CampusEvent {
    CampusEvent(
        id: id, title: "Chess Club", subtitle: "", description: "",
        category: .social, startDate: start, endDate: start.addingTimeInterval(hours * 3600),
        venue: CampusVenue(id: "v", name: "Peters Building", streetAddress: "75 University Ave W", city: "Waterloo",
                           latitude: latitude, longitude: peters.longitude),
        buildingName: "Peters Building", roomNumber: "P327",
        organizer: Organizer(id: "o", name: "Chess Club", abbreviation: "CC", department: "", campus: "Waterloo"),
        attendeeCount: 0, priceLabel: "Free", ticketURL: nil, tags: [], hawkPoints: 0)
}

private func record(for event: CampusEvent, startedAt: Date, uptime: TimeInterval = 1000, confirmed: Bool = false) -> CheckInRecord {
    CheckInRecord(eventID: event.id, title: event.title, eventStart: event.startDate, eventEnd: event.endDate,
                  startedAt: startedAt, startedUptime: uptime, confirmedAt: confirmed ? startedAt.addingTimeInterval(600) : nil)
}

private func reading(metersNorth: Double = 0, accuracy: Double = 10, at date: Date, simulated: Bool = false) -> CheckInReading {
    CheckInReading(latitude: peters.latitude + metersNorth / 111_195, longitude: peters.longitude,
                   horizontalAccuracy: accuracy, timestamp: date, isSimulated: simulated)
}

@Test func onlyOfficialInPersonTimedEventsQualify() {
    #expect(CheckInPolicy.isEligible(event()))
    #expect(!CheckInPolicy.isEligible(event(latitude: nil)))
    var allDay = event(); allDay.isAllDay = true
    #expect(!CheckInPolicy.isEligible(allDay))
    var game = event(); game.calendarBranch = .athletics
    #expect(!CheckInPolicy.isEligible(game))
    var authored = event(); authored.authoredDetails = EventDraft(now: start)
    #expect(!CheckInPolicy.isEligible(authored))
}

@Test func checkInOpensFifteenMinutesEarlyAndClosesTenBeforeTheEnd() {
    let e = event()
    #expect(CheckInPolicy.phase(for: e, now: start.addingTimeInterval(-16 * 60)) == .opensLater(start.addingTimeInterval(-15 * 60)))
    #expect(CheckInPolicy.phase(for: e, now: start.addingTimeInterval(-15 * 60)) == .open)
    #expect(CheckInPolicy.phase(for: e, now: e.endDate.addingTimeInterval(-10 * 60)) == .open)
    #expect(CheckInPolicy.phase(for: e, now: e.endDate.addingTimeInterval(-9 * 60)) == .closed)
    #expect(CheckInPolicy.phase(for: e, now: start.addingTimeInterval(-3 * 86_400)) == .notToday)
}

@Test func readingsMustBeCloseGenuinePreciseAndFresh() {
    let e = event(), now = start
    #expect(CheckInPolicy.problem(with: reading(metersNorth: 90, at: now), at: e, now: now) == nil)
    #expect(CheckInPolicy.problem(with: reading(metersNorth: 400, at: now), at: e, now: now) == .tooFar(meters: 400))
    #expect(CheckInPolicy.problem(with: reading(accuracy: 65, at: now), at: e, now: now) == .imprecise)
    #expect(CheckInPolicy.problem(with: reading(at: now.addingTimeInterval(-30)), at: e, now: now) == .stale)
    #expect(CheckInPolicy.problem(with: reading(at: now, simulated: true), at: e, now: now) == .unverified)
}

@Test func atMostTwoCheckInsAmongOverlappingEvents() {
    let a = event(id: "a"), b = event(id: "b", start: start.addingTimeInterval(1800)), c = event(id: "c", start: start.addingTimeInterval(3600))
    let records = [record(for: a, startedAt: start), record(for: b, startedAt: start.addingTimeInterval(1800))]
    let now = start.addingTimeInterval(3600)
    #expect(CheckInPolicy.blocker(for: a, records: records, now: now) == .alreadyCheckedIn)
    #expect(CheckInPolicy.blocker(for: c, records: records, now: now) == .tooManyAtOnce)
    let later = event(id: "d", start: start.addingTimeInterval(5 * 3600))
    #expect(CheckInPolicy.blocker(for: later, records: records, now: now) == nil)
}

@Test func atMostThreeCheckInsADay() {
    let events = (0..<3).map { event(id: "e\($0)", start: start.addingTimeInterval(Double($0) * 3 * 3600), hours: 1) }
    let records = events.map { record(for: $0, startedAt: $0.startDate, confirmed: true) }
    let fourth = event(id: "e4", start: start.addingTimeInterval(9 * 3600), hours: 1)
    #expect(CheckInPolicy.blocker(for: fourth, records: records, now: fourth.startDate) == .dailyLimit)
}

@Test func expiredPendingCheckInsFreeTheirSlot() {
    let a = event(id: "a"), b = event(id: "b")
    let stale = [record(for: a, startedAt: start)]
    let now = a.endDate.addingTimeInterval(20 * 60)
    #expect(CheckInPolicy.blocker(for: b, records: stale + [record(for: event(id: "x"), startedAt: start)], now: now) == nil)
}

@Test func movingTheClockForwardDoesNotSkipTheStay() {
    let r = record(for: event(), startedAt: start, uptime: 1000)
    #expect(CheckInPolicy.confirmState(for: r, now: start.addingTimeInterval(600), uptime: 1060) == .waiting(remaining: 540))
    #expect(CheckInPolicy.confirmState(for: r, now: start.addingTimeInterval(600), uptime: 1600) == .ready)
    #expect(CheckInPolicy.confirmState(for: r, now: start.addingTimeInterval(600), uptime: 50) == .ready)
    #expect(CheckInPolicy.confirmState(for: r, now: start.addingTimeInterval(3 * 3600), uptime: 99_999) == .expired)
}

@Test func createdEventsCountOnlyWhenAllowedAndKeepTheirPin() {
    var draft = EventDraft(now: start)
    draft.title = "Test"
    draft.venueName = "Somewhere"
    draft.address = "1 King St W, Toronto"
    draft.latitude = 43.6487
    draft.longitude = -79.3774
    let created = draft.event(posterURL: nil)
    #expect(created.venue.latitude == 43.6487)
    #expect(!CheckInPolicy.isEligible(created))
    #expect(CheckInPolicy.isEligible(created, allowingCreated: true))
}
