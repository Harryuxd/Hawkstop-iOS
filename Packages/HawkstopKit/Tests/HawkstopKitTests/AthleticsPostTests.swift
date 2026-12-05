import Foundation
import Testing
@testable import HawkstopKit

private let workerJSON = Data(#"""
{"posts":[{"id":"9b0c7e0e-3c1f-4a55-a1b4-2f7d1c8e6a10","teamID":"laurier-brantford-athletics-mbball","teamName":"Laurier Brantford Men's Basketball",
"sport":"Men's Basketball","campus":"Brantford","title":"Tournament at Humber","startsAt":"2026-12-06T14:00:00Z","endsAt":"2026-12-06T22:00:00.000Z",
"venue":"Humber Athletics Centre","city":"Etobicoke","notes":"Free admission.","linkedEventID":"laurier-brantford-athletics-4521",
"games":[{"startsAt":"2026-12-06T14:00:00Z","opponent":"Humber","location":"Court 1","teamScore":"71","opponentScore":"64"},
{"startsAt":"2026-12-06T18:00:00Z","opponent":"Sheridan","location":"Court 2"}],"createdAt":"2026-12-04T20:00:00Z","updatedAt":"2026-12-04T20:00:00Z"}]}
"""#.utf8)

private func brantfordFeedEvent() throws -> CampusEvent {
    let data = Data(#"""
    [{"date":"2026-12-06T00:00:00","events":[{"id":4521,"date":"2026-12-06T00:00:00","time":"TBA","location":"Humber College, Etobicoke, ON","sport":{"title":"Men's Basketball","shortname":"mbball"},"opponent":{"title":"Humber","image":{"filename":"humber.png"}}}]}]
    """#.utf8)
    return try #require(LaurierAthleticsFeed.parse(data, site: .brantford).first)
}

@Test func workerPostsDecodeWithWholeAndFractionalSecondDates() throws {
    let posts = try AthleticsPostsService.decoder.decode([String: [AthleticsPost]].self, from: workerJSON)["posts"]!
    #expect(posts.count == 1)
    #expect(posts[0].endsAt == ISO8601DateFormatter().date(from: "2026-12-06T22:00:00Z"))
    #expect(posts[0].games[0].result == AthleticsFixture.Result(outcome: .win, teamScore: "71", opponentScore: "64"))
    #expect(posts[0].games[1].result == nil)
    let roundTrip = try AthleticsPostsService.decodePosts(AthleticsPostsService.encodePosts(posts))
    #expect(roundTrip == posts)
}

@Test func linkedPostEnrichesItsCalendarEntryAndKeepsTheTeam() throws {
    let post = try AthleticsPostsService.decoder.decode([String: [AthleticsPost]].self, from: workerJSON)["posts"]![0]
    let base = try brantfordFeedEvent()
    let event = post.event(enriching: base)
    #expect(event.id == base.id)
    #expect(event.organizer == base.organizer)
    #expect(event.organizer.campus == "Brantford")
    #expect(event.remoteOpponentLogoURL == base.remoteOpponentLogoURL)
    #expect(event.isTimeTBA == false)
    #expect(event.buildingName == "Humber Athletics Centre, Etobicoke")
    let fixture = try #require(event.athletics)
    #expect(fixture.isMeet)
    #expect(fixture.opponent == "Tournament at Humber")
    #expect(fixture.gameID == 4521)
    #expect(fixture.stage == "OCAA")
    #expect(fixture.result == nil)
    #expect(fixture.schedule?.map(\.opponent) == ["Humber", "Sheridan"])
    #expect(fixture.schedule?.first?.result?.outcome == .win)
    #expect(fixture.fanNotes == "Free admission.")
    #expect(fixture.staffPostID == post.id)
    #expect(event.description.contains("Schedule\n"))
    #expect(event.description.contains("vs. Humber · Court 1 — W 71–64"))
    #expect(event.description.hasSuffix("Fan notes\nFree admission."))
}

@Test func standalonePostUsesTheFeedTeamIdentityAndASingleGameReadsAsAResult() {
    var post = AthleticsPost(id: "abc12345", teamID: "laurier-athletics-wvball", teamName: "Laurier Women's Volleyball", sport: "Women's Volleyball",
                             campus: "Waterloo", title: "Alumni Game", startsAt: Date(timeIntervalSince1970: 1_800_000_000),
                             venue: "Athletic Complex", city: "Waterloo",
                             games: [.init(startsAt: Date(timeIntervalSince1970: 1_800_000_000), opponent: "Alumni", teamScore: "1", opponentScore: "3")])
    let event = post.event()
    #expect(event.id == "athletics-post-abc12345")
    #expect(event.organizer.id == "laurier-athletics-wvball")
    #expect(event.organizer.name == "Laurier Women's Volleyball")
    #expect(event.calendarBranch == .athletics)
    #expect(event.category == .athletics)
    #expect(event.title == "Women's Volleyball: Laurier vs. Alumni")
    #expect(event.athletics?.isMeet == false)
    #expect(event.athletics?.opponent == "Alumni")
    #expect(event.athletics?.side == .home)
    #expect(event.athletics?.result?.outcome == .loss)
    #expect(event.athletics?.sportCode == "wvball")
    #expect((event.athletics?.gameID ?? 0) < 0)
    #expect(event.buildingName == "Athletic Complex, Waterloo")

    post.games = []
    #expect(post.event().athletics?.isMeet == true)
    #expect(post.event().athletics?.opponent == "Alumni Game")
    #expect(post.event().athletics?.schedule == nil)
}

@Test func fixturesCachedBeforeStaffPostsStillDecode() throws {
    let old = Data(#"{"gameID":1,"sport":"Soccer","sportCode":"msoc","opponent":"Guelph","side":"home","isConference":true,"isMeet":false}"#.utf8)
    let fixture = try JSONDecoder().decode(AthleticsFixture.self, from: old)
    #expect(fixture.schedule == nil && fixture.fanNotes == nil && fixture.staffPostID == nil)
}
