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

@Test func brantfordTournamentDaysTryoutsAndHostedDaysReadAsTheyAre() throws {
    let data = Data(#"""
    [{"date":"2026-11-01T00:00:00","events":[
      {"id":167,"date":"2026-12-04T00:00:00","time":"","location":"Etobicoke, ON","location_indicator":"A","status":"A","type":"R","sport":{"title":"Men's Basketball","shortname":"mbball"},"opponent":{"title":"Humber ","image":{"filename":"humber.jpg","path":"/images/2021/9/9"}}},
      {"id":170,"date":"2026-11-19T00:00:00","time":"","location":"Laurier Brantford YMCA","location_indicator":"A","status":"A","type":"R","sport":{"title":"Co-Ed Volleyball","shortname":"vball"},"opponent":{"title":"Laurier Brantford"}},
      {"id":140,"date":"2026-09-15T20:45:00","time":"8:45pm","location":"Brantford, ON","location_indicator":"A","status":"A","type":"R","sport":{"title":"Men's Basketball","shortname":"mbball"},"opponent":{"title":"Open Tryouts"}},
      {"id":154,"date":"2026-11-14T00:00:00","time":"","location":"Edmonton, AB","location_indicator":"A","status":"A","type":"R","sport":{"title":"Cross Country","shortname":"xcross"},"opponent":{"title":"National Championships"}},
      {"id":190,"date":"2027-03-02T00:00:00","time":"","location":"Zanchin Automotive Soccer Centre, Vaughan","location_indicator":"A","status":"A","type":"R","sport":{"title":"Women's Indoor Soccer","shortname":"wsoc"},"opponent":{"title":"Regionals"}}
    ]}]
    """#.utf8)
    let events = try LaurierAthleticsFeed.parse(data, site: .brantford)
    #expect(events.count == 5)
    #expect(events.allSatisfy { $0.organizer.campus == "Brantford" && $0.id.hasPrefix("laurier-brantford-athletics-") && $0.athletics?.isMeet == true })

    let away = try #require(events.first { $0.id == "laurier-brantford-athletics-167" })
    #expect(away.title == "Men's Basketball: Tournament at Humber")
    #expect(away.athletics?.side == .away)
    #expect(away.isTimeTBA)
    #expect(away.venue.city == "Etobicoke")
    #expect(away.organizer.id == "laurier-brantford-athletics-mbball")
    #expect(away.remoteOpponentLogoURL?.absoluteString == "https://brantford.laurierathletics.com/images/2021/9/9/humber.jpg")

    let hosted = try #require(events.first { $0.id == "laurier-brantford-athletics-170" })
    #expect(hosted.athletics?.opponent == "Hosted by Laurier Brantford")
    #expect(hosted.athletics?.side == .home)
    #expect(hosted.venue.city == "Brantford")

    let tryout = try #require(events.first { $0.id == "laurier-brantford-athletics-140" })
    #expect(tryout.title == "Men's Basketball: Open Tryouts")
    #expect(tryout.athletics?.stage == "Tryouts")
    #expect(!tryout.isTimeTBA)
    #expect(tryout.athletics?.side == .home)

    let nationals = try #require(events.first { $0.id == "laurier-brantford-athletics-154" })
    #expect(nationals.athletics?.opponent == "National Championships")
    #expect(nationals.athletics?.stage == "Championship")
    #expect(nationals.venue.city == "Edmonton")

    let regionals = try #require(events.first { $0.id == "laurier-brantford-athletics-190" })
    #expect(regionals.venue.city == "Vaughan")
}

@Test func athleticsDescribesPromotionVenueAndDoubleheaderFromTheSchedule() throws {
    let data = Data(#"""
    [{"date":"2027-01-08T00:00:00","events":[
      {"id":10654,"date":"2027-01-08T20:00:00","time":"8:00 PM","location":"Athletic Complex Gym, Waterloo","location_indicator":"H","status":"A","sport":{"title":"Men's Basketball","shortname":"mbball"},"opponent":{"title":"Waterloo","mascot":"Warriors"},"media":{"tickets":{"title":"Tickets","url":"https://laurier.universitytickets.com/w/event.aspx?id=1986&p=1"}},"tournament":{"title":"Battle of Waterloo"}},
      {"id":10632,"date":"2027-01-08T18:00:00","time":"6:00 PM","location":"Athletic Complex Gym, Waterloo","location_indicator":"H","status":"A","sport":{"title":"Women's Basketball","shortname":"wbball"},"opponent":{"title":"Waterloo","mascot":"Warriors"},"media":{"tickets":{"title":"Tickets","url":"https://laurier.universitytickets.com/w/event.aspx?id=1986&p=1"}},"tournament":{"title":"Battle of Waterloo"}},
      {"id":10672,"date":"2027-01-09T19:00:00","time":"7:00 PM","location":"Toronto, Ontario","location_indicator":"A","status":"A","sport":{"title":"Men's Ice Hockey","shortname":"mhockey"},"opponent":{"title":"Toronto","mascot":"Varsity Blues"}}
    ]}]
    """#.utf8)
    let events = try LaurierAthleticsFeed.parse(data)
    let men = try #require(events.first { $0.id == "laurier-athletics-10654" })
    #expect(men.description == "Battle of Waterloo: Men's Basketball, Laurier Golden Hawks vs. Waterloo Warriors. At Athletic Complex Gym, Waterloo. "
        + "Doubleheader: Women's Basketball at 6:00 PM, then Men's Basketball at 8:00 PM. Both games share one ticket page. Tickets are sold through Laurier Athletics.")
    let women = try #require(events.first { $0.id == "laurier-athletics-10632" })
    #expect(women.description.contains("Doubleheader: Women's Basketball at 6:00 PM, then Men's Basketball at 8:00 PM."))
    let away = try #require(events.first { $0.id == "laurier-athletics-10672" })
    #expect(away.description == "Men's Ice Hockey: Laurier Golden Hawks at Toronto Varsity Blues. Away game. At Toronto, Ontario. Check the official athletics calendar for schedule updates.")
}
