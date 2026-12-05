import Testing
@testable import HawkstopKit

struct LaurierAthleticsSocialTests {
    @Test func matchesGenderedTeams() {
        #expect(LaurierAthleticsSocial.links(forTeamNamed: "Laurier Men's Hockey").first?.url.absoluteString == "https://www.instagram.com/lauriermhockey/")
        #expect(LaurierAthleticsSocial.links(forTeamNamed: "Laurier Women's Ice Hockey").first?.url.absoluteString == "https://www.instagram.com/laurierwhockey/")
        #expect(LaurierAthleticsSocial.links(forTeamNamed: "Laurier Women’s Basketball").map(\.id) == ["instagram", "x"])
    }

    @Test func matchesSharedAndUngenderedTeams() {
        #expect(LaurierAthleticsSocial.links(forTeamNamed: "Laurier Football").map(\.id) == ["instagram", "x", "facebook"])
        #expect(LaurierAthleticsSocial.links(forTeamNamed: "Laurier Men's Cross Country").first?.url.absoluteString == "https://www.instagram.com/laurierxctrack/")
        #expect(LaurierAthleticsSocial.links(forTeamNamed: "Laurier Women's Swimming").count == 2)
    }

    @Test func skipsUnlistedTeams() {
        #expect(LaurierAthleticsSocial.links(forTeamNamed: "Laurier Ringette").isEmpty)
        #expect(LaurierAthleticsSocial.links(forTeamNamed: "Laurier Men's Lacrosse").isEmpty)
    }
}
