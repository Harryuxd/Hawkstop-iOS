import Foundation
import Testing
@testable import HawkstopKit

private let rubricSearchFixture = #"""
{"selectedUniversityId":"280","totalItemCount":2,"success":true,"results":[
{"sortindex":1793718000,"image":"https://portal.getqpay.com/assets/img/patterns/pattern_3.png","destination":"/?eid=86168","title":"Krispy Kreme Drive TCF Laurier","subtitle":"Other","societyid":13717,"societyname":"The Citizens Foundation - Laurier Chapter (TCF) (Waterloo)","societylogo":"https://resources.hellorubric.com/uploaded_assets/350c6a48-c0c0-4329-8834-39124361c941.png","info":"Free"},
{"sortindex":1794846600,"image":"https://resources.hellorubric.com/uploaded_assets/4d054ba4-1122-4bc4-9ad4-8e3f18803d57.png","destination":"/?eid=91510","title":"AUS Arts Major Trivia","subtitle":"Quiz/Trivia","societyid":13754,"societyname":"Arts Undergraduate Society (AUS) (Waterloo)","societylogo":"https://resources.hellorubric.com/uploaded_assets/b4086d40-84eb-48f1-b477-6b576513f31f.png","info":"Free"}]}
"""#
private let rubricDetailFixture = #"""
{"success":true,"ticketStatus":"Offline","eventDetails":{"eventName":"Krispy Kreme Drive TCF Laurier","eventEndTime":"Tue, 3 Nov 2026 4:00 PM","eventAddress":"75 University Ave W, Waterloo, ON N2L 3C5, Canada","eventLatitude":"43.47469","eventLongitude":"-80.52798","eventOrganizer":"The Citizens Foundation Laurier (TCF Laurier)","eventURL":"https://campus.hellorubric.com/?eid=86168","societyEmail":"tcflaurier@gmail.com","draft":false,"logoUrl":"https://resources.hellorubric.com/uploaded_assets/350c6a48-c0c0-4329-8834-39124361c941.png","hasBannerImage":false,"eventStatus":"Offline","eventDescription":"<p>Krispy Kreme Fundraiser!</p><p>Stop by between classes &amp; support education.</p>"}}
"""#

@Test func rubricFeedPreservesIdentityDatesArtworkAndMultipleCategories() throws {
    let events = try RubricEventsFeed.parse(searchData: Data(rubricSearchFixture.utf8), detailsByID: ["86168": Data(rubricDetailFixture.utf8)])
    let first = try #require(events.first)
    #expect(first.id == "rubric-86168")
    #expect(first.calendarBranch == .studentsUnion)
    #expect(first.endDate.timeIntervalSince(first.startDate) == 6 * 3_600)
    #expect(first.venue.latitude == 43.47469)
    #expect(first.venue.name == "75 University Ave W")
    #expect(first.venue.city == "Waterloo")
    #expect(first.venue.streetAddress == "Waterloo, ON N2L 3C5")
    #expect(first.description.contains("& support education."))
    #expect(!first.description.contains("<p>"))
    #expect(first.remotePosterURL == nil) // A Rubric stock pattern is not an event poster.
    #expect(first.remoteLogoURL?.lastPathComponent == "350c6a48-c0c0-4329-8834-39124361c941.png")
    #expect(first.source?.registrationStatus == "Offline")
    #expect(first.ticketAvailability == .closed)
    #expect(!first.displayTags.contains("Other"))
    let trivia = try #require(events.last)
    #expect(trivia.categories == [.hobbies, .social])
    #expect(trivia.remotePosterURL?.lastPathComponent == "4d054ba4-1122-4bc4-9ad4-8e3f18803d57.png")
    #expect(trivia.endDate == trivia.startDate) // Search has no end time; do not invent a duration.
}

@Test func rubricFeedReadsCityFromTheAddressWhenTheClubOmitsIt() throws {
    let search = rubricSearchFixture.replacingOccurrences(of: "The Citizens Foundation - Laurier Chapter (TCF) (Waterloo)", with: "For The Girls")
    let detail = rubricDetailFixture.replacingOccurrences(
        of: "75 University Ave W, Waterloo, ON N2L 3C5, Canada",
        with: "Laurier Athletic Complex, University Avenue West, Waterloo, ON, Canada")
    let events = try RubricEventsFeed.parse(searchData: Data(search.utf8), detailsByID: ["86168": Data(detail.utf8)])
    let event = try #require(events.first)
    #expect(event.venue.name == "Laurier Athletic Complex")
    #expect(event.venue.streetAddress == "University Avenue West, Waterloo, ON")
    #expect(event.venue.city == "Waterloo")
    #expect(event.organizer.campus == "Laurier")
}

@Test func rubricFeedPrefersTicketStatusOverEventStatus() throws {
    let openSales = rubricDetailFixture.replacingOccurrences(of: "\"ticketStatus\":\"Offline\"", with: "\"ticketStatus\":\"Available\"")
    let events = try RubricEventsFeed.parse(searchData: Data(rubricSearchFixture.utf8), detailsByID: ["86168": Data(openSales.utf8)])
    let first = try #require(events.first)
    #expect(first.source?.registrationStatus == "Available")
    #expect(first.ticketAvailability == .open)
    #expect(TicketAvailability(rubricStatus: "Sold") == .soldOut)
    #expect(TicketAvailability(rubricStatus: "Reserved") == .reserved)
    #expect(TicketAvailability(rubricStatus: "Listed") == .unknown)
}

@Test func rubricFeedRejectsWrongUniversityAndHidesDrafts() throws {
    let wrongUniversity = rubricSearchFixture.replacingOccurrences(of: "\"280\"", with: "\"5\"")
    #expect(throws: (any Error).self) { try RubricEventsFeed.parse(searchData: Data(wrongUniversity.utf8)) }
    let draft = rubricDetailFixture.replacingOccurrences(of: "\"draft\":false", with: "\"draft\":true")
    let events = try RubricEventsFeed.parse(searchData: Data(rubricSearchFixture.utf8), detailsByID: ["86168": Data(draft.utf8)])
    #expect(events.map(\.id) == ["rubric-91510"])
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["HAWKSTOP_RUBRIC_LIVE"] == "1"))
func rubricFeedLiveUniversity280Import() async throws {
    let events = try await RubricEventsFeed.fetch()
    #expect(!events.isEmpty)
    #expect(Set(events.map(\.id)).count == events.count)
    #expect(events.allSatisfy { $0.calendarBranch == .studentsUnion && $0.id.hasPrefix("rubric-") })
    #expect(events.contains { $0.remotePosterURL != nil })
    #expect(events.contains { $0.remoteLogoURL != nil })
    let first = try #require(events.first)
    let detailed = try await RubricEventsFeed.fetchDetails(for: first)
    #expect(detailed.id == first.id)
    #expect(!detailed.venue.streetAddress.isEmpty)
    #expect(!detailed.description.contains("<p>"))
    print("Rubric live import: \(events.count) events; \(events.filter { $0.remotePosterURL != nil }.count) posters; \(events.filter { $0.remoteLogoURL != nil }.count) organization logos")
}
