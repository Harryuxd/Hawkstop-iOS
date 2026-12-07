import Foundation
import Testing
@testable import HawkstopKit

private let toronto = LaurierExamCalendar.toronto
private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0) -> Date {
    toronto.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
}
/// Monday, Dec 7, 2026 at noon: five days before Fall 2026 exams start on Dec 12.
private let monday = date(2026, 12, 7, 12)

private func event(_ title: String, description: String = "", start: Date, city: String = "Waterloo",
                   tags: [String] = [], price: String = "") -> CampusEvent {
    CampusEvent(
        id: title, title: title, subtitle: "", description: description,
        category: .campus, startDate: start, endDate: start.addingTimeInterval(3600),
        venue: CampusVenue(id: "v", name: "Venue", streetAddress: "", city: city),
        buildingName: "", roomNumber: nil,
        organizer: Organizer(id: "o", name: "Host", abbreviation: "H", department: "", campus: city),
        attendeeCount: 0, priceLabel: price, ticketURL: nil, tags: tags, hawkPoints: 0)
}

@Test func beforeExamsEndsWhenFallExamsStart() {
    let query = EventSearchQuery.parse("free food before exams", now: monday)
    #expect(query.dateRange == DateInterval(start: date(2026, 12, 7), end: date(2026, 12, 12)))
    #expect(query.dateLabel == "Before exams · until Dec 11")
    #expect(query.concepts.map(\.label) == ["Free Food"])
}

@Test func duringAndAfterExamsUseTheCalendar() {
    let during = EventSearchQuery.parse("study spots during finals", now: monday)
    #expect(during.dateRange == DateInterval(start: date(2026, 12, 12), end: date(2026, 12, 24)))
    #expect(during.dateLabel == "During exams · Dec 12–23")

    let after = EventSearchQuery.parse("parties after exams", now: monday)
    #expect(after.dateRange?.start == date(2026, 12, 24))
    #expect(after.concepts.first?.tags == [.partyNightlife])
}

@Test func backToBackSpringAndSummerExamsAreOneStretch() {
    let query = EventSearchQuery.parse("exam season", now: date(2027, 8, 1))
    #expect(query.dateRange == DateInterval(start: date(2027, 8, 7), end: date(2027, 8, 22)))
}

@Test func examPhrasesPastTheCalendarSearchTheWord() {
    let query = EventSearchQuery.parse("before exams", now: date(2027, 9, 1))
    #expect(query.dateRange == nil)
    #expect(query.concepts.map(\.words) == [["exams"]])
}

@Test func relativeDatesUseTorontoDays() {
    #expect(EventSearchQuery.parse("tonight", now: monday).dateRange == DateInterval(start: date(2026, 12, 7, 17), end: date(2026, 12, 8, 4)))
    #expect(EventSearchQuery.parse("tomorrow", now: monday).dateRange == DateInterval(start: date(2026, 12, 8), end: date(2026, 12, 9)))
    #expect(EventSearchQuery.parse("this weekend", now: monday).dateRange == DateInterval(start: date(2026, 12, 11, 17), end: date(2026, 12, 14)))
    #expect(EventSearchQuery.parse("this week", now: monday).dateRange == DateInterval(start: date(2026, 12, 7), end: date(2026, 12, 14)))
    #expect(EventSearchQuery.parse("next week", now: monday).dateRange == DateInterval(start: date(2026, 12, 14), end: date(2026, 12, 21)))
    let friday = EventSearchQuery.parse("trivia on friday", now: monday)
    #expect(friday.dateRange == DateInterval(start: date(2026, 12, 11), end: date(2026, 12, 12)))
    #expect(friday.dateLabel == "Friday")
}

@Test func campusAndFillerWordsBecomeFiltersNotKeywords() {
    let query = EventSearchQuery.parse("any events happening in Brantford", now: monday)
    #expect(query.campus == "Brantford")
    #expect(query.concepts.isEmpty)
}

@Test func searchMatchesSynonymsTagsAndDates() {
    let destressor = event("Final Exam De-Stressor", description: "Colouring and cookies.", start: date(2026, 12, 9, 14), tags: ["Mental Health"])
    let pizza = event("Chess Club Meeting", description: "Pizza provided!", start: date(2026, 12, 8, 18))
    let exams = event("Holiday Social", start: date(2026, 12, 15, 18), tags: ["Free Food"])
    let brantford = event("Snack Break", start: date(2026, 12, 9, 10), city: "Brantford", tags: ["Free Food"])
    let events = [destressor, pizza, exams, brantford]

    #expect(EventBrowsing.search(events, query: "somewhere to destress", now: monday) == [destressor])
    #expect(EventBrowsing.search(events, query: "free food before exams", now: monday).map(\.title) == ["Chess Club Meeting", "Snack Break"])
    #expect(EventBrowsing.search(events, query: "food in brantford", now: monday) == [brantford])
    #expect(EventBrowsing.search(events, query: "chess", now: monday) == [pizza])
    #expect(EventBrowsing.search(events, query: "chess trivia", now: monday).isEmpty) // every concept still has to match
}

@Test func freeMatchesFreePriceOrFreeTags() {
    let listed = event("Open Skate", start: date(2026, 12, 8, 12), price: "Free")
    let paid = event("Gala", start: date(2026, 12, 8, 12), price: "$20")
    #expect(EventBrowsing.search([listed, paid], query: "free", now: monday) == [listed])
}

@Test func shortWordsMatchWholeWordsOnly() {
    let said = event("Talk", description: "She said hello.", start: date(2026, 12, 8, 12))
    let ai = event("AI Night", start: date(2026, 12, 8, 12))
    #expect(EventBrowsing.search([said, ai], query: "ai", now: monday) == [ai])
}

@Test func relatedSearchRanksTheInterpretationAndKeepsFilters() {
    let crafts = event("Knitting Circle", start: date(2026, 12, 8, 12), tags: ["Arts & Crafts"])
    let painting = event("Paint Night", description: "Painting with friends.", start: date(2026, 12, 9, 12))
    let later = event("Pottery Painting", start: date(2026, 12, 20, 12))
    let query = EventSearchQuery.parse("something to do with my hands this week", now: monday)
    #expect(query.unrecognized == "hands")
    #expect(query.phrase == "something to do with my hands")
    #expect(EventBrowsing.search([crafts, painting, later], query: query).isEmpty)

    let interpretation = SearchInterpretation(tags: [.artsCrafts], keywords: ["knitting", "painting"])
    let related = EventBrowsing.related([crafts, painting, later], query: query, interpretation: interpretation)
    #expect(related == [crafts, painting]) // "Pottery Painting" is outside this week
}
