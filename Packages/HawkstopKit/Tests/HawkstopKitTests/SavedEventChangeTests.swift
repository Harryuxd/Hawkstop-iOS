import Foundation
import Testing
@testable import HawkstopKit

private let now = Date(timeIntervalSince1970: 1_797_000_000)

private func saved(_ id: String, title: String = "Trivia Night", hours: Double = 48, venue: String = "Turret",
                   branch: CampusBranch = .studentsUnion) -> CampusEvent {
    let begins = now.addingTimeInterval(hours * 3600)
    var event = CampusEvent(
        id: id, title: title, subtitle: "", description: "",
        category: .social, startDate: begins, endDate: begins.addingTimeInterval(3600),
        venue: CampusVenue(id: venue, name: venue, streetAddress: "75 University Ave W", city: "Waterloo"),
        buildingName: "", roomNumber: nil,
        organizer: Organizer(id: "host", name: "Hawk Club", abbreviation: "HC", department: "", campus: "Waterloo"),
        attendeeCount: 0, priceLabel: "", ticketURL: nil, tags: [], hawkPoints: 0)
    event.calendarBranch = branch
    return event
}

@Test func savedEventChangesCatchCancellationsReschedulesMovesAndRemovals() {
    let previous = Dictionary(uniqueKeysWithValues: [
        saved("a"), saved("b"), saved("c"), saved("d"), saved("e", hours: 24 * 60), saved("f", branch: .laurier), saved("g", hours: 1),
    ].map { ($0.id, $0) })
    let live = [
        saved("a", title: "CANCELLED: Trivia Night"),
        saved("b", hours: 50),
        saved("c", venue: "Concourse"),
        saved("z", hours: 24 * 30),
    ]
    let changes = SavedEventChange.detect(previous: previous, live: live, refreshed: [.studentsUnion], now: now)
    let kinds = Dictionary(uniqueKeysWithValues: changes.map { ($0.event.id, $0.kind) })
    #expect(kinds["a"] == .cancelled(postponed: false))
    #expect(kinds["b"] == .rescheduled(from: now.addingTimeInterval(48 * 3600)))
    #expect(kinds["c"] == .moved(from: "Turret"))
    #expect(kinds["d"] == .removed)
    // Past the feed's last listed date, from a calendar that didn't refresh, or about to start: not reported.
    #expect(kinds["e"] == nil)
    #expect(kinds["f"] == nil)
    #expect(kinds["g"] == nil)
    #expect(changes.first { $0.event.id == "d" }?.body.contains("taken off the Students’ Union calendar") == true)
    #expect(SavedEventChange.detect(previous: ["a": live[0]], live: live, refreshed: [.studentsUnion], now: now).isEmpty)
    // The notifier covers Students' Union and one-off Laurier events, except Students' Union venues, which its source lacks.
    #expect(SavedEventChange(event: saved("rubric-42"), kind: .removed).isSentByServer)
    #expect(!SavedEventChange(event: saved("rubric-42"), kind: .moved(from: "Turret")).isSentByServer)
    #expect(SavedEventChange(event: saved("wlu-658950f6"), kind: .moved(from: "Turret")).isSentByServer)
    #expect(!SavedEventChange(event: saved("wlu-658950f6-1797000000"), kind: .removed).isSentByServer)
}
