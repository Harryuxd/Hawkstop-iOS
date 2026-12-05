import Foundation
import Testing
@testable import HawkstopKit

private let waterlooTickets = URL(string: "https://laurier.universitytickets.com/w/event.aspx?id=1986&p=1")!

@Test func ticketDescriptionPreservesDoorsBothTipoffsAndStreamingLink() throws {
    // Structure from the public ticket page; surrounding checkout text must stay out of the app.
    let html = """
    <h1>Laurier Basketball vs Waterloo Warriors - Battle of Waterloo</h1>
    <span id="ctl00_cphMainContent_lblDescription"><p>Come join the Golden Hawks!&nbsp;</p>
    <p><u>Event Details:&nbsp;</u></p><ul>
    <li>Doors Open: <span>5pm</span>&nbsp;</li>
    <li>Women's Tip Off: 6pm&nbsp;</li><li>Men's Tip Off: 8pm&nbsp;</li></ul>
    <p>Stream online. <a href="https://laurierathletics.com/sports/2025/6/25/oua-tv.aspx">More information available here</a>.</p></span>
    <div>Please log in to determine event availability.</div>
    """
    let details = try #require(UniversityTicketsFeed.parsePage(html, url: waterlooTickets))
    #expect(details.description.contains("• Doors Open: 5pm\n• Women's Tip Off: 6pm\n• Men's Tip Off: 8pm"))
    #expect(details.description.contains("Event Details:\n\n"))
    #expect(details.description.contains("More information available here (https://laurierathletics.com/sports/2025/6/25/oua-tv.aspx)"))
    #expect(!details.description.contains("<"))
    #expect(!details.description.contains("log in"))
    #expect(!details.description.contains("&nbsp;"))
}

@Test func ticketParserRejectsBrowserChecksAndEmptyOrIncompleteDescriptions() {
    for html in ["<html><title>Just a moment...</title></html>",
                 "<span id='ctl00_cphMainContent_lblDescription'><p>&nbsp;</p></span>",
                 "<span id='ctl00_cphMainContent_lblDescription'><p>Doors Open: 5pm</p>"] {
        #expect(UniversityTicketsFeed.parsePage(html, url: waterlooTickets) == nil)
    }
    #expect(UniversityTicketsFeed.pageURL(URL(string: "https://laurier.universitytickets.com.evil.example/w/event.aspx?id=1986")) == nil)
    #expect(UniversityTicketsFeed.pageURL(URL(string: "https://laurier.universitytickets.com/w/event.aspx")) == nil)
    #expect(UniversityTicketsFeed.pageURL(waterlooTickets)?.absoluteString == "https://laurier.universitytickets.com/w/event.aspx?id=1986")
}

@Test func battleOfWaterlooFallbackAppliesToBothGamesWithoutChangingTheirStartTimes() throws {
    let games = try ticketFixtures()
    for game in games {
        let fallback = try #require(UniversityTicketsFeed.fallback(for: game))
        #expect(fallback.isStale)
        let enriched = UniversityTicketsFeed.applying(fallback, to: game)
        #expect(enriched.description.contains("Doors Open: 5pm"))
        #expect(enriched.description.contains("Women's Tip Off: 6pm"))
        #expect(enriched.description.contains("Men's Tip Off: 8pm"))
        #expect(enriched.startDate == game.startDate)
        #expect(enriched.endDate == game.endDate)
        #expect(enriched.athletics == game.athletics)
        #expect(enriched.ticketURL == game.ticketURL)
        #expect(UniversityTicketsFeed.applying(fallback, to: enriched) == enriched)
    }
    #expect(UniversityTicketsFeed.fallback(for: try #require(ticketFixtures(day: "2027-01-09").first)) == nil)
    #expect(UniversityTicketsFeed.fallback(for: try #require(ticketFixtures(ticketID: "1987").first)) == nil)
}

private func ticketFixtures(day: String = "2027-01-08", ticketID: String = "1986") throws -> [CampusEvent] {
    let json = """
    [{"events":[
    {"id":10630,"date":"\(day)T18:00:00","time":"6:00 PM","location_indicator":"H",
     "sport":{"title":"Women's Basketball","shortname":"wbball"},"opponent":{"title":"Waterloo"},
     "media":{"tickets":{"url":"https://laurier.universitytickets.com/w/event.aspx?id=\(ticketID)&p=1"}}},
    {"id":10660,"date":"\(day)T20:00:00","time":"8:00 PM","location_indicator":"H",
     "sport":{"title":"Men's Basketball","shortname":"mbball"},"opponent":{"title":"Waterloo"},
     "media":{"tickets":{"url":"https://laurier.universitytickets.com/w/event.aspx?id=\(ticketID)&p=1"}}}
    ]}]
    """
    return try LaurierAthleticsFeed.parse(Data(json.utf8))
}
