import Foundation
import Testing
@testable import HawkstopKit

@Test func athleticsRetainsIdentityHomeAwayTimezoneAndUnknownTimeWithoutInventingDuration() throws {
    let data = Data(#"""
    [{"date":"2026-11-06T00:00:00","events":[
      {"id":10625,"date":"2026-11-06T18:00:00","time":"6:00 PM","location":"Athletic Complex Gym, Waterloo","location_indicator":"H","status":"A","noplay_text":null,"sport":{"title":"Women's Basketball","shortname":"wbball"},"opponent":{"title":"McMaster","image":{"filename":"l13.png","path":"/images/logos"}},"media":{"tickets":{"url":"https://laurier.universitytickets.com/w/event.aspx?id=1980&p=1"}}},
      {"id":10672,"date":"2026-11-04T19:00:00","time":"7:00 PM","location":"Toronto, Ontario","location_indicator":"A","status":"A","sport":{"title":"Men's Ice Hockey","shortname":"mhockey"},"opponent":{"title":"Toronto"}},
      {"id":10779,"date":"2026-11-07T00:00:00","time":"TBA","location":"","location_indicator":"N","status":"A","sport":{"title":"Cross Country","shortname":"xc"},"opponent":{"title":"OUA Championship"}},
      {"id":10625,"date":"2026-11-06T18:00:00","time":"6:00 PM","sport":{"title":"Women's Basketball"},"opponent":{"title":"McMaster"}},
      {"id":999,"date":"2026-11-08T12:00:00","time":"12:00 PM","status":"A","noplay_text":"Cancelled","sport":{"title":"Baseball"},"opponent":{"title":"Waterloo"}},
      {"id":998,"date":"bad","time":"12:00 PM","sport":{"title":"Baseball"},"opponent":{"title":"Waterloo"}}
    ]}]
    """#.utf8)
    let events = try LaurierAthleticsFeed.parse(data)
    #expect(events.count == 3)
    let home = try #require(events.first { $0.id == "laurier-athletics-10625" })
    #expect(home.title == "Women's Basketball: Laurier vs. McMaster")
    #expect(home.tags == ["Women's Basketball", "Home"])
    #expect(home.startDate == ISO8601DateFormatter().date(from: "2026-11-06T23:00:00Z"))
    #expect(home.endDate == home.startDate)
    #expect(home.calendarBranch == .athletics)
    #expect(home.ticketURL?.host == "laurier.universitytickets.com")
    #expect(home.venue.city == "Waterloo")
    #expect(home.remoteOpponentLogoURL?.absoluteString == "https://laurierathletics.com/images/logos/l13.png")
    let away = try #require(events.first { $0.id == "laurier-athletics-10672" })
    #expect(away.title.contains(" at Toronto"))
    #expect(away.venue.city == "Toronto")
    let tba = try #require(events.first { $0.id == "laurier-athletics-10779" })
    #expect(tba.isTimeTBA)
    #expect(tba.buildingName == "Location TBA")
    #expect(tba.priceLabel.isEmpty)
    #expect(!home.isTimeTBA)
}

@Test func athleticsKeepsPublishedFinalsAndMeetsWithoutInventingScores() throws {
    let data = Data(#"""
    [{"date":"2026-10-04T00:00:00","events":[
      {"id":1,"date":"2026-10-04T13:00:00","time":"1:00 PM","location_indicator":"A","conference":true,"sport":{"title":"Football","shortname":"football"},"opponent":{"title":"Waterloo"},"result":{"status":"L","team_score":"31","opponent_score":"39"}},
      {"id":2,"date":"2026-10-04T15:00:00","time":"3:00 PM","location_indicator":"H","sport":{"title":"Women's Soccer","shortname":"wsoc"},"opponent":{"title":"McMaster"},"result":{"status":"T","team_score":"3","opponent_score":"3"}},
      {"id":3,"date":"2026-10-04T10:00:00","time":"10:00 AM","location_indicator":"N","sport":{"title":"Golf","shortname":"mgolf"},"opponent":{"title":"Badger Invitational"},"result":{"status":"N","team_score":null,"opponent_score":null}},
      {"id":4,"date":"2026-11-06T18:00:00","time":"6:00 PM","location_indicator":"H","sport":{"title":"Men's Basketball","shortname":"mbball"},"opponent":{"title":"McMaster"},"result":{"status":"W","team_score":"","opponent_score":""}}
    ]}]
    """#.utf8)
    let fixtures = try LaurierAthleticsFeed.parse(data).reduce(into: [Int: AthleticsFixture]()) { $0[$1.athletics!.gameID] = $1.athletics }
    #expect(fixtures[1]?.result == .init(outcome: .loss, teamScore: "31", opponentScore: "39"))
    #expect(fixtures[1]?.side == .away)
    #expect(fixtures[1]?.isConference == true)
    #expect(fixtures[2]?.result?.outcome == .tie)
    #expect(fixtures[3]?.result == nil)
    #expect(fixtures[3]?.isMeet == true)
    #expect(fixtures[4]?.result == nil)
    #expect(fixtures[4]?.isMeet == false)
}

@Test func athleticsRejectsAnHTMLResponseInsteadOfReplacingTheFeedWithAnEmptySuccess() {
    #expect(throws: (any Error).self) { try LaurierAthleticsFeed.parse(Data("<html>Temporarily unavailable</html>".utf8)) }
}

@Test func athleticsLiveFeedWhenExplicitlyRequested() async throws {
    guard ProcessInfo.processInfo.environment["HAWKSTOP_LIVE_FEEDS"] == "1" else { return }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "America/Toronto"))
    let november = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1)))
    let events = try await LaurierAthleticsFeed.fetch(month: november)
    #expect(events.count >= 30)
    #expect(events.contains { $0.id == "laurier-athletics-10625" })
    #expect(events.contains { $0.isTimeTBA })
}

@Test func athleticsStageNamesRoundsAndPhasesButNotPromotions() {
    #expect(LaurierAthleticsFeed.stage(type: "P", tournament: "OUA Semifinal") == "OUA Semifinal")
    #expect(LaurierAthleticsFeed.stage(type: "P", tournament: nil) == "Playoffs")
    #expect(LaurierAthleticsFeed.stage(type: "S", tournament: "") == "Exhibition")
    #expect(LaurierAthleticsFeed.stage(type: "R", tournament: "Toronto Early Bird Tournament") == "Toronto Early Bird Tournament")
    #expect(LaurierAthleticsFeed.stage(type: "R", tournament: "Senior Night") == nil)
    #expect(LaurierAthleticsFeed.stage(type: "R", tournament: "Battle of Waterloo") == nil)
    #expect(LaurierAthleticsFeed.stage(type: "R", tournament: nil) == nil)
}
