import Foundation
import Testing
@testable import HawkstopKit

@Test func fixturesHaveStableIdentityAndValidDates() {
    let first = MockEventsStore.events(relativeTo: Date(timeIntervalSince1970: 1_800_000_000))
    let second = MockEventsStore.events(relativeTo: Date(timeIntervalSince1970: 1_800_086_400))
    #expect(first.map(\.id) == second.map(\.id))
    #expect(Set(first.map(\.id)).count == first.count)
    #expect(first.allSatisfy { $0.endDate > $0.startDate && $0.ticketURL == nil })
}

@Test func loungeRoutesToItsBuildingAndVenuesAreDeduplicated() {
    let events = MockEventsStore.events()
    let uno = events.first { $0.id == "uno" }
    #expect(uno?.venue == LaurierVenues.oneMarket)
    #expect(uno?.roomNumber == "Level 1 Lounge")
    #expect(Set(events.map(\.venue)).count == 3)
    #expect(events.allSatisfy { !$0.venue.streetAddress.isEmpty && $0.venue.city == "Brantford" })
}

@Test func currentRubricImportUsesRealDatesAndSourceLinks() throws {
    let events = try CurrentEventsStore.events()
    #expect(events.count == 9)
    #expect(events.contains { $0.id == "rubric-80168" && $0.title == "Dias de los Muertos" })
    #expect(Set(events.map(\.id)).count == events.count)
    let cutoff = Date(timeIntervalSince1970: 1_793_595_600) // November 2, 2026, Toronto midnight.
    #expect(events.allSatisfy { $0.startDate >= cutoff && $0.endDate >= $0.startDate })
    #expect(events.allSatisfy { $0.source?.url.host == "campus.hellorubric.com" && $0.attendeeCount == 0 && $0.hawkPoints == 0 })
    #expect(events.allSatisfy { $0.venue.latitude != nil && $0.venue.longitude != nil })
}

@Test func fontAwesomeGlyphsAndRegistrationWork() {
    FontAwesomeFontRegistration.registerFonts()
    #expect(!FontAwesomeIcon.allCases.isEmpty)
    #expect(!FontAwesomeIcon.house.rawValue.isEmpty)
    #expect(FontAwesomeIcon.compass.sfFallback == "safari.fill")
}

