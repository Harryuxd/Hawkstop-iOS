import Foundation
import Testing
@testable import HawkstopKit

private let toronto: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Toronto")!
    return calendar
}()

private func date(_ day: Int, _ hour: Int) -> Date {
    toronto.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
}

private func event(start: Date, end: Date) -> CampusEvent {
    CampusEvent(
        id: "e", title: "Patient Connection", subtitle: "", description: "",
        category: .social, startDate: start, endDate: end,
        venue: CampusVenue(id: "v", name: "Peters Building", streetAddress: "75 University Ave W", city: "Waterloo"),
        buildingName: "", roomNumber: nil, organizer: Organizer(id: "o", name: "Host", abbreviation: "H", department: "", campus: "Waterloo"),
        attendeeCount: 0, priceLabel: "", ticketURL: nil, tags: [], hawkPoints: 0)
}

@Test func multiDayEventsSayWhenTheyStarted() {
    let now = date(11, 1)
    let locale = Locale(identifier: "en_CA")
    #expect(event(start: date(10, 11), end: date(11, 12)).startedLabel(now: now, calendar: toronto, locale: locale) == "Started yesterday")
    #expect(event(start: date(8, 9), end: date(12, 17)).startedLabel(now: now, calendar: toronto, locale: locale) == "Started Tue")
    #expect(event(start: date(1, 9), end: date(20, 17)).startedLabel(now: now, calendar: toronto, locale: locale) == "Started Dec 1")
}

@Test func startedLabelIsOnlyForEventsStillOnFromAnEarlierDay() {
    let now = date(11, 13)
    #expect(event(start: date(10, 11), end: date(11, 12)).startedLabel(now: now, calendar: toronto) == nil)
    #expect(event(start: date(11, 9), end: date(11, 17)).startedLabel(now: now, calendar: toronto) == nil)
    #expect(event(start: date(12, 9), end: date(12, 17)).startedLabel(now: now, calendar: toronto) == nil)
}
