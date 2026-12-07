import Foundation
import Testing
@testable import HawkstopKit

private func event(title: String, description: String = "") -> CampusEvent {
    CampusEvent(
        id: "athletics-1", title: title, subtitle: "",
        description: description,
        category: .athletics, startDate: .now, endDate: .now,
        venue: CampusVenue(id: "v", name: "University Stadium", streetAddress: "", city: "Waterloo"),
        buildingName: "University Stadium", roomNumber: nil,
        organizer: Organizer(id: "o", name: "Laurier Athletics", abbreviation: "LA", department: "", campus: "Waterloo"),
        attendeeCount: 0, priceLabel: "Free", ticketURL: nil, tags: [], hawkPoints: 0)
}

@Test func athleticsSummaryDescribesTheGame() {
    var game = event(title: "Football: Laurier vs Western")
    var fixture = AthleticsFixture(gameID: 1, sport: "Football", sportCode: "fball", opponent: "Western",
                                   side: .home, isConference: true, isMeet: false, result: nil)
    fixture.stage = "Homecoming"
    game.athletics = fixture
    let summary = BucketMatchingService.summary(for: game)
    #expect(summary.description == "Location: University Stadium, Waterloo. Laurier Golden Hawks football home game vs Western. Homecoming.")
    #expect(summary.organizer == "Laurier Golden Hawks Athletics")

    let rewritten = game.withStage("Exhibition")
    #expect(BucketMatchingService.signature(for: game) != BucketMatchingService.signature(for: rewritten))
}

@Test func ordinaryEventsAreSentAsListed() {
    let meeting = event(title: "General Meeting", description: "Meet the exec.")
    let summary = BucketMatchingService.summary(for: meeting)
    #expect(summary.title == "General Meeting")
    #expect(summary.description == "Location: University Stadium, Waterloo. Meet the exec.")
    #expect(summary.organizer == "Laurier Athletics")
}

@Test func decodedMatchesKeepOnlySentItems() throws {
    let data = Data(#"{"matches":{"rubric-1":[9,404],"rubric-2":[]}}"#.utf8)
    let matches = try BucketMatchingService.decode(data, allowed: [9, 5])
    #expect(matches["rubric-1"] == [9])
    #expect(matches["rubric-2"] == []) // matched nothing, but resolved
}

@Test func listSignatureIgnoresOrderButNotTitles() {
    let items = [BucketMatchCandidate(id: 5, title: "Cheer at Homecoming football"), BucketMatchCandidate(id: 9, title: "Join your first Laurier club")]
    #expect(BucketMatchingService.listSignature(items) == BucketMatchingService.listSignature(items.reversed()))
    let retitled = [items[0], BucketMatchCandidate(id: 9, title: "Join a Laurier club")]
    #expect(BucketMatchingService.listSignature(items) != BucketMatchingService.listSignature(retitled))
}

private extension CampusEvent {
    func withStage(_ stage: String) -> CampusEvent {
        var copy = self
        copy.athletics?.stage = stage
        return copy
    }
}
