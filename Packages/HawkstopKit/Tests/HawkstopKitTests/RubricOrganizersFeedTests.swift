import Foundation
import Testing
@testable import HawkstopKit

private func organizerFixture(_ name: String) throws -> Data {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appending(path: "Fixtures/rubric-organizers/\(name)")
    return try Data(contentsOf: url)
}

private let uxdsaOrganizer = Organizer(id: "rubric-club-13831", name: "User Experience Design Students Association",
    abbreviation: "UE", department: "Laurier student organization", campus: "Laurier")
private let organizerReferenceDate = Date(timeIntervalSince1970: 1_793_743_200) // November 3, 2026, 5 PM Toronto.

@Test func rubricOrganizersDirectoryHasIndependentIdentitiesAndOfficialCampusMatch() throws {
    let profiles = try RubricOrganizersFeed.parseDirectory(organizerFixture("societies-first-page.json"))
    #expect(profiles.count == 100)
    let uxdsa = try #require(profiles.first { $0.id == "rubric-club-13831" })
    #expect(uxdsa.organizer.campus == "Brantford")
    #expect(uxdsa.links.first { $0.id == "instagram" }?.url.absoluteString == "https://www.instagram.com/uxlaurier/")
    #expect(uxdsa.sourceURL.absoluteString == "https://campus.hellorubric.com/?s=13831")
    #expect(profiles.contains { $0.id == "rubric-club-11418" })

    var object = try #require(JSONSerialization.jsonObject(with: organizerFixture("societies-first-page.json")) as? [String: Any])
    object["selectedUniversityId"] = "5"
    let wrongUniversity = try JSONSerialization.data(withJSONObject: object)
    #expect(throws: (any Error).self) { try RubricOrganizersFeed.parseDirectory(wrongUniversity) }
    object["selectedUniversityId"] = 280
    object["results"] = [["societyid": 13831, "title": "User Experience Design Students Association", "image": "https://example.com/logo.png"]]
    let numeric = try RubricOrganizersFeed.parseDirectory(JSONSerialization.data(withJSONObject: object))
    #expect(numeric.map(\.id) == ["rubric-club-13831"])
    object["results"] = [["societyid": "13831", "title": "UX Community", "instagramurl": "https://www.instagram.com/uxlaurier/"]]
    let ambiguousHandle = try RubricOrganizersFeed.parseDirectory(JSONSerialization.data(withJSONObject: object))
    #expect(ambiguousHandle.first?.organizer.campus == "Laurier") // The official directory assigns this handle to two campus entries.
    #expect(RubricOrganizersFeed.societyID("rubric-club-13831") == "13831")
    #expect(RubricOrganizersFeed.societyID("rubric-club-not-a-number") == nil)
    #expect(RubricOrganizersFeed.societyID("su-directory-uxlaurier") == nil)
}

@Test func rubricOrganizerPageIncludesPastHistoryOverviewSocialLinksAndTorontoDates() throws {
    let page = try RubricOrganizersFeed.parsePage(organizerFixture("society-13831.json"), organizer: uxdsaOrganizer, now: organizerReferenceDate)
    #expect(page.profile.organizer.campus == "Brantford")
    #expect(page.profile.overview == "The UXDSA is a collection of UXD students who host formal workshops and informal socials for students to connect with industry professionals and other students in the program.")
    #expect(page.profile.links.map(\.id) == ["instagram", "discord", "linkedin", "email"])
    #expect(page.profile.links.first { $0.id == "email" }?.url.absoluteString == "mailto:contactuxdsa@gmail.com")
    #expect(page.profile.links.first { $0.id == "discord" }?.url.absoluteString == "https://discord.gg/v2TGFhrNgZ")
    #expect(page.profile.logoURL?.lastPathComponent == "8665e73a-bd8f-44be-a3dd-bf8f05f55d28.png")
    #expect(page.fetchedAt == organizerReferenceDate)
    #expect(page.events.count == 7)
    #expect(page.events.filter { !$0.isUpcoming(at: organizerReferenceDate) }.count == 6)
    #expect(page.events.filter { $0.isUpcoming(at: organizerReferenceDate) }.map(\.id) == ["rubric-85825"])
    #expect(page.events.allSatisfy { $0.organizer.id == "rubric-club-13831" && $0.calendarBranch == .studentsUnion })
    #expect(page.events.allSatisfy { $0.remotePosterURL == nil && $0.remoteLogoURL != nil })
    let coOp = try #require(page.events.first { $0.id == "rubric-85355" })
    let iso = ISO8601DateFormatter()
    #expect(coOp.startDate == iso.date(from: "2026-10-21T22:00:00Z"))
    #expect(coOp.endDate == coOp.startDate)
    // The landing-page subtitle is a full address; venuePlace splits it into a clean building name plus street and city.
    #expect(coOp.buildingName == "L1 Lounge")
    #expect(coOp.venue.streetAddress == "1 Market Street, Brantford, ON")
    #expect(coOp.venue.city == "Brantford")
    #expect(coOp.tags.isEmpty) // Landing-page subtitles are venue labels, not event categories.
    #expect(coOp.source?.url.absoluteString == "https://campus.hellorubric.com/?eid=85355")
    #expect(page.events.first?.id == "rubric-48448") // Source sortindex is a rank, not a Unix timestamp.
}

@Test func rubricOrganizerPageRejectsCrossSocietyDataAndFiltersInvalidCardsAndLinks() throws {
    var object = try #require(JSONSerialization.jsonObject(with: organizerFixture("society-13831.json")) as? [String: Any])
    object["societyid"] = 999
    let wrongSociety = try JSONSerialization.data(withJSONObject: object)
    #expect(throws: (any Error).self) {
        try RubricOrganizersFeed.parsePage(wrongSociety, organizer: uxdsaOrganizer)
    }
    object["societyid"] = "13831"
    object["instagramurl"] = "javascript:alert(1)"
    object["facebookurl"] = ""
    object["discordurl"] = "data:text/html,invalid"
    object["tiktokurl"] = "www.tiktok.com/@uxlaurier"
    object["linkedinurl"] = "file:///tmp/private"
    object["societyemail"] = "name@example.com?subject=unexpected"
    let valid: [String: Any] = ["eventid": "85355", "title": "Past session", "formatteddate": "Wed, 21 Oct 2026, 6.00 PM",
        "sortindex": 2, "upcoming": 0, "subtitle": "1 Market Street, Brantford", "image": "https://example.com/real-poster.jpg"]
    var draft = valid; draft["eventid"] = 99; draft["draft"] = true
    var cancelled = valid; cancelled["eventid"] = 100; cancelled["eventStatus"] = "Cancelled"
    var invalidDate = valid; invalidDate["eventid"] = 101; invalidDate["formatteddate"] = "TBA"
    object["sections"] = [["sectionname": "Events", "array": [valid, valid, draft, cancelled, invalidDate, ["isempty": true]]],
                          ["sectionname": "Merchandise", "array": [valid]]]
    let parsed = try RubricOrganizersFeed.parsePage(JSONSerialization.data(withJSONObject: object), organizer: uxdsaOrganizer)
    #expect(parsed.events.map(\.id) == ["rubric-85355"])
    #expect(parsed.events.first?.remotePosterURL?.absoluteString == "https://example.com/real-poster.jpg")
    #expect(parsed.profile.links.map(\.id) == ["tiktok"])
    #expect(parsed.profile.links.first?.url.absoluteString == "https://www.tiktok.com/@uxlaurier")
}

@Test func rubricOrganizerPastEventDetailsRemainAvailable() throws {
    let page = try RubricOrganizersFeed.parsePage(organizerFixture("society-13831.json"), organizer: uxdsaOrganizer, now: organizerReferenceDate)
    let past = try #require(page.events.first { $0.id == "rubric-85355" })
    let search: [String: Any] = ["success": true, "selectedUniversityId": "280", "totalItemCount": 1, "results": [[
        "sortindex": past.startDate.timeIntervalSince1970, "destination": "/?eid=85355", "title": past.title,
        "subtitle": "Other", "societyid": 13831, "societyname": "User Experience Design Students Association (Brantford)", "info": "Free"
    ]]]
    let detailed = try #require(RubricEventsFeed.parse(searchData: JSONSerialization.data(withJSONObject: search),
        detailsByID: ["85355": organizerFixture("event-85355.json")], now: organizerReferenceDate).first)
    #expect(detailed.id == past.id)
    #expect(!detailed.isUpcoming(at: organizerReferenceDate))
    #expect(detailed.endDate.timeIntervalSince(detailed.startDate) == 2 * 3_600)
    #expect(detailed.venue.latitude == 43.13914)
    #expect(detailed.description != RubricEventsFeed.placeholderDescription)
}

@Test func rubricOfficialDirectoryKeepsSourceWithoutInventingRubricIDs() throws {
    let official = RubricOrganizersFeed.officialDirectory()
    #expect(official.count == 206)
    let uxdsa = try #require(official.first { $0.organizer.name == "User Experience Design Students Association" })
    #expect(uxdsa.organizer.campus == "Brantford")
    #expect(uxdsa.id == "su-directory-user-experience-design-students-association-brantford")
    #expect(Set(official.map(\.id)).count == official.count)
    #expect(uxdsa.overview == nil)
    #expect(uxdsa.sourceURL == RubricOrganizersFeed.officialDirectoryURL)
    #expect(official.allSatisfy { RubricOrganizersFeed.societyID($0.id) == nil })
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["HAWKSTOP_RUBRIC_LIVE"] == "1"))
func rubricOrganizersLiveDirectoryAndPastDetails() async throws {
    let directory = try await RubricOrganizersFeed.fetchDirectory()
    let rubric = directory.filter { RubricOrganizersFeed.societyID($0.id) != nil }
    #expect(rubric.count > 200) // Requires multiple 100-record pages; exact live count may change.
    #expect(Set(directory.map(\.id)).count == directory.count)
    let uxdsa = try #require(directory.first { $0.id == "rubric-club-13831" })
    #expect(uxdsa.organizer.campus == "Brantford")
    #expect(directory.filter { $0.organizer.name == "User Experience Design Students Association" && $0.organizer.campus == "Brantford" }.count == 1)
    #expect(directory.contains { $0.id == "rubric-club-13729" && $0.organizer.name == "UX Laurier (Waterloo)" && $0.organizer.campus == "Waterloo" })
    let page = try await RubricOrganizersFeed.fetchPage(for: uxdsa.organizer)
    #expect(page.profile.overview?.contains("UXD students") == true)
    let past = try #require(page.events.first { $0.id == "rubric-85355" })
    let detailed = try await RubricEventsFeed.fetchDetails(for: past)
    #expect(detailed.id == past.id)
    #expect(detailed.endDate.timeIntervalSince(detailed.startDate) == 2 * 3_600)
    #expect(detailed.venue.latitude == 43.13914)
    #expect(detailed.description != RubricEventsFeed.placeholderDescription)
    print("Rubric organizers: \(rubric.count) live societies, \(directory.count) combined directory entries, \(page.events.count) published UXDSA events")
}

@Test func rubricOrganizerPageListsCommitteeContactsInOrder() throws {
    let page = try RubricOrganizersFeed.parsePage(organizerFixture("society-13831.json"), organizer: uxdsaOrganizer, now: organizerReferenceDate)
    #expect(page.profile.members.map(\.name) == ["Jayden Ko", "Luke Ruscica", "Eddie Bissell Simmons"])
    #expect(page.profile.members.first { $0.name == "Luke Ruscica" }?.role == "VP of Events")
    #expect(page.profile.isStudentsUnion)
    #expect(page.profile.isAssociation)
}

@Test func organizerSearchFindsClubAcronymsAndHandles() throws {
    let profiles = try RubricOrganizersFeed.parseDirectory(organizerFixture("societies-first-page.json"))
    let uxdsa = try #require(profiles.first { $0.id == "rubric-club-13831" })
    #expect(EventBrowsing.organizerMatches(uxdsa, query: "uxdsa"))
    #expect(EventBrowsing.organizerMatches(uxdsa, query: "UXDSA"))
    #expect(EventBrowsing.organizerMatches(uxdsa, query: "uxlaurier"))
    #expect(EventBrowsing.organizerMatches(uxdsa, query: "user experience"))
    #expect(!EventBrowsing.organizerMatches(uxdsa, query: "csa"))
    #expect(EventBrowsing.acronyms(for: "Bachelor of Social Work Students' Association").contains("bswsa"))
}

@Test func rubricCollaborationKeepsListingHostFirstAndNamesEveryHost() throws {
    // Listed from UXDSA's page, but LBSC owns the Rubric listing and UXDSA is the collaborator.
    let search: [String: Any] = ["success": true, "selectedUniversityId": "280", "totalItemCount": 1, "results": [[
        "sortindex": 1_793_822_400, "destination": "/?eid=85825", "title": "Sticker Design Challenge | UXDSA x LBSC",
        "subtitle": "Sport/Competition", "societyid": 13831, "societyname": "User Experience Design Students Association (Brantford)", "info": "Free"
    ]]]
    let event = try #require(RubricEventsFeed.parse(searchData: JSONSerialization.data(withJSONObject: search),
        detailsByID: ["85825": organizerFixture("event-85825.json")], now: organizerReferenceDate).first)
    #expect(event.organizer.id == "rubric-club-16387")
    #expect(event.organizer.name == "Laurier Brantford Sticker Club")
    #expect(event.isCollaboration)
    #expect(event.hosts.map(\.id) == ["rubric-club-16387", "rubric-club-13831"])
    #expect(event.hosts.last?.organizer.name == "User Experience Design Students Association")
    #expect(event.hosts.last?.logoURL != nil)
    #expect(event.isHosted(by: "rubric-club-13831"))
    #expect(event.hostSummary == "Laurier Brantford Sticker Club & User Experience Design Students Association")
    #expect(event.category == .hobbies)
}

@Test func soloEventsHaveOneHostAndCompetitionsOnlyBecomeAthleticsForSport() {
    #expect(RubricEventsFeed.categories(for: "Sport/Competition", text: "Intramural basketball tournament") == [.athletics])
    #expect(RubricEventsFeed.categories(for: "Sport/Competition", text: "Sticker design challenge") == [.hobbies])
    let event = CampusEvent(id: "solo", title: "Hack night", subtitle: "", description: "", category: .technology,
        startDate: organizerReferenceDate, endDate: organizerReferenceDate,
        venue: CampusVenue(id: "v", name: "LH", streetAddress: "", city: "Waterloo"), buildingName: "LH", roomNumber: nil,
        organizer: uxdsaOrganizer, attendeeCount: 0, priceLabel: "", ticketURL: nil, tags: [], hawkPoints: 0)
    #expect(event.hosts.map(\.id) == [event.organizer.id])
    #expect(!event.isCollaboration)
}
