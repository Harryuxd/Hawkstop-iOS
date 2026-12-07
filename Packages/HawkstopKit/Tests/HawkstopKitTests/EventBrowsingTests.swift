import Foundation
import Testing
@testable import HawkstopKit

@Test func searchHandlesWordsAccentsAndCategoryTogether() throws {
    let events = try CurrentEventsStore.events()
    let pottery = try #require(events.first { $0.title == "Pottery Smash" })
    #expect(EventBrowsing.search(events, query: "  POTTERY   smash  ").map(\.id) == [pottery.id])
    #expect(EventBrowsing.search(events, query: "pottery", category: .academic).isEmpty)
    #expect(EventBrowsing.search(events, query: pottery.buildingName).contains { $0.id == pottery.id })
    #expect(EventBrowsing.search(events, query: "  ").count == events.count)
    #expect(EventBrowsing.search(events, query: "unlikely-no-matching-event").isEmpty)
}

@Test func similarEventsShareCategoriesSkipTheOwnSeriesAndRepeatNoTitle() throws {
    let events = try CurrentEventsStore.events()
    let pottery = try #require(events.first { $0.title == "Pottery Smash" })
    let past = pottery.startDate.addingTimeInterval(-86_400 * 30)
    let similar = EventBrowsing.similar(to: pottery, in: events, now: past)
    #expect(!similar.isEmpty && similar.count <= 9)
    #expect(similar.allSatisfy { $0.title != pottery.title && $0.isUpcoming(at: past) })
    #expect(similar.allSatisfy { !Set($0.categories).isDisjoint(with: pottery.categories) || !$0.displayTags.isEmpty })
    #expect(Set(similar.map { $0.title.lowercased() }).count == similar.count)
    #expect(EventBrowsing.keywords("Join the Pottery pottery WORKSHOP, with clay!") == ["pottery", "workshop", "clay"])
}

@Test func calendarAlignsMondayAndHandlesLeapYearsAndYearRollover() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "America/Toronto"))
    let november = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 3)))
    let month = EventCalendarMonth(containing: november, calendar: calendar)
    #expect(month.cells.prefix(6).allSatisfy { $0 == nil })
    #expect(month.cells.compactMap { $0 }.count == 30)
    #expect(month.cells.count % 7 == 0)
    let february = try #require(calendar.date(from: DateComponents(year: 2028, month: 2, day: 15)))
    #expect(EventCalendarMonth(containing: february, calendar: calendar).cells.compactMap { $0 }.count == 29)
    let december = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 1)))
    let january = try #require(calendar.date(byAdding: .month, value: 1, to: december))
    #expect(calendar.component(.year, from: EventCalendarMonth(containing: january, calendar: calendar).start) == 2027)
}

@Test func secondaryCategoriesAreSearchableAndTagsHaveNoPlaceholders() throws {
    let events = try CurrentEventsStore.events()
    let pottery = try #require(events.first { $0.title == "Pottery Smash" })
    #expect(pottery.categories.contains(.arts))
    #expect(pottery.categories.contains(.social))
    #expect(EventBrowsing.search(events, query: "pottery", category: .social).contains { $0.id == pottery.id })
    #expect(events.allSatisfy { !$0.displayTags.contains { $0.lowercased() == "other" } })
    #expect(events.allSatisfy { Set($0.displayTags.map { $0.lowercased() }).count == $0.displayTags.count })
}

@Test func weekCrossesYearBoundaryAndDaylightSavingWithoutLosingDays() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "America/Toronto"))
    for parts in [DateComponents(year: 2027, month: 1, day: 1), DateComponents(year: 2026, month: 11, day: 1)] {
        let date = try #require(calendar.date(from: parts))
        let week = EventCalendarWeek(containing: date, calendar: calendar)
        #expect(week.dates.count == 7)
        #expect(calendar.component(.weekday, from: week.start) == 2)
        #expect(week.dates.contains { calendar.isDate($0, inSameDayAs: date) })
        for (first, second) in zip(week.dates, week.dates.dropFirst()) {
            #expect(calendar.dateComponents([.day], from: first, to: second).day == 1)
        }
    }
    #expect(ProfileIdentity.initials(for: " Harry   Fatukasi ") == "HF")
    #expect(ProfileIdentity.initials(for: "Harry") == "H")
    #expect(ProfileIdentity.initials(for: "") == "?")
}

@Test func cachedEventsRetainAllSourceArtworkAndTimeFlags() throws {
    var event = try #require(CurrentEventsStore.events().first)
    event.remotePosterURL = URL(string: "https://example.com/poster.jpg")
    event.remoteLogoURL = URL(string: "https://example.com/club.png")
    event.remoteOpponentLogoURL = URL(string: "https://example.com/opponent.png")
    event.isTimeTBA = true
    let restored = try JSONDecoder().decode(CampusEvent.self, from: JSONEncoder().encode(event))
    #expect(restored == event)
    #expect(restored.isUpcoming(at: event.startDate.addingTimeInterval(60)))
}
