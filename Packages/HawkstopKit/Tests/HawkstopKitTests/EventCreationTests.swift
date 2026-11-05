import Foundation
import Testing
@testable import HawkstopKit

private func validDraft() -> EventDraft {
    var draft = EventDraft(now: Date(timeIntervalSince1970: 1_800_000_000))
    draft.title = "Residence Games Night"
    draft.description = "Bring a friend."
    draft.venueName = "One Market"
    draft.address = "1 Market Street"
    draft.tags = ["Gaming", "Food"]
    return draft
}

@Test func authoredEventsRoundTripWithCampusAndHybridMetadata() throws {
    var draft = validDraft()
    draft.branch = .locus
    draft.campuses = ["Brantford", "Waterloo"]
    draft.attendance = [.inPerson, .virtual]
    draft.virtualLink = "https://example.org/join"
    draft.requiresRSVP = true
    draft.registrationLink = "https://example.org/register"
    draft.whatToBring = "OneCard"
    draft.audience = "First-year students"
    #expect(draft.validationErrors.isEmpty)
    let restored = try JSONDecoder().decode(EventDraft.self, from: JSONEncoder().encode(draft))
    #expect(restored == draft)
    let event = restored.event(posterURL: nil)
    #expect(event.calendarBranch == .locus)
    #expect(event.organizer.campus == "Brantford, Waterloo")
    #expect(event.authoredDetails?.whatToBring == "OneCard")
    #expect(event.ticketURL == URL(string: draft.registrationLink))
    #expect(event.source == nil)
    #expect(event.hawkPoints == 0)
    let cached = try JSONDecoder().decode(CampusEvent.self, from: JSONEncoder().encode(event))
    #expect(cached == event)
}

@Test func draftValidationCatchesDatesAttendanceAndLinks() {
    var draft = validDraft()
    draft.end = draft.start
    draft.campuses = []
    draft.attendance = [.virtual]
    draft.virtualLink = "javascript:alert(1)"
    draft.requiresRSVP = true
    draft.registrationLink = "invalid"
    draft.tags = []
    #expect(draft.validationErrors.count == 6)
    #expect(EventDraft.webURL("https://example.org") != nil)
    #expect(EventDraft.webURL("file:///tmp/poster") == nil)
}

@Test func calendarScheduleKeepsTimedEventsAndProvidesEditableUnknownEnd() {
    let event = validDraft().event(posterURL: nil)
    let schedule = CalendarEventSchedule(event: event)
    #expect(schedule.start == event.startDate)
    #expect(schedule.end == event.endDate)
    #expect(!schedule.isAllDay)
}

@Test func tbaCalendarEntriesUseTorontoDayAcrossDST() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "America/Toronto"))
    var draft = validDraft()
    draft.start = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1)))
    draft.end = draft.start
    var event = draft.event(posterURL: nil)
    event.isTimeTBA = true
    let schedule = CalendarEventSchedule(event: event)
    #expect(schedule.isAllDay)
    #expect(schedule.start == draft.start)
    #expect(schedule.end.timeIntervalSince(schedule.start) == 25 * 3600)
    event.isTimeTBA = false
    #expect(CalendarEventSchedule(event: event).end == event.startDate.addingTimeInterval(3600))
}

@Test func allDayCalendarEndUsesExclusiveMidnight() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "America/Toronto"))
    var draft = validDraft()
    draft.start = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 4)))
    draft.end = try #require(calendar.date(byAdding: .day, value: 2, to: draft.start))
    var event = draft.event(posterURL: nil)
    event.isAllDay = true
    #expect(CalendarEventSchedule(event: event).end == draft.end)
    draft.end = draft.end.addingTimeInterval(3600)
    event = draft.event(posterURL: nil)
    event.isAllDay = true
    #expect(CalendarEventSchedule(event: event).end == calendar.date(byAdding: .day, value: 3, to: draft.start))
}

@Test func importedCachesWithoutAuthoredMetadataStillDecode() throws {
    let event = try #require(CurrentEventsStore.events().first)
    var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(event)) as? [String: Any])
    object.removeValue(forKey: "authoredDetails")
    let decoded = try JSONDecoder().decode(CampusEvent.self, from: JSONSerialization.data(withJSONObject: object))
    #expect(decoded.authoredDetails == nil)
    #expect(decoded.id == event.id)
}
