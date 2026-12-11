import Foundation
import Testing
@testable import HawkstopKit

private func draft() -> EventDraft {
    var draft = EventDraft(now: Date(timeIntervalSince1970: 1_800_000_000))
    draft.title = "Paint Night"
    draft.description = "Canvases provided."
    draft.venueName = "Fred Nichols Campus Centre"
    draft.tags = ["Arts & Crafts"]
    draft.organizerID = "arts-council-waterloo"
    draft.organizerName = "Arts Council"
    draft.coHosts = [EventDraftHost(id: "locus-house-council-waterloo", name: "LOCUS House Council")]
    return draft
}

@Test func coHostsBecomeEventCollaboratorsAfterTheLeadHost() {
    let event = draft().event(posterURL: nil)
    #expect(event.isCollaboration)
    #expect(event.hosts.map(\.id) == ["arts-council-waterloo", "locus-house-council-waterloo"])
    #expect(event.hostSummary == "Arts Council & LOCUS House Council")
    #expect(event.isHosted(by: "locus-house-council-waterloo"))

    var solo = draft()
    solo.coHosts = []
    #expect(!solo.event(posterURL: nil).isCollaboration)
}

@Test func organizerPostsUseTheWorkerShapeAndKeepTheDraftEncoding() throws {
    let source = draft()
    let post = OrganizerPost(draft: source, branches: [.residence, .locus], posterURL: URL(string: "https://api.wluhawkstop.ca/v1/organizers/posters/x"))
    #expect(post.id == source.id.lowercased())
    #expect(post.organizerID == "arts-council-waterloo")
    #expect(post.branches == ["residence", "locus"])
    #expect(post.startsAt.hasSuffix("Z"))
    #expect(post.isHosted(by: "locus-house-council-waterloo"))
    #expect(post.eventID == post.event.id)
    #expect(post.event.remotePosterURL == post.posterURL)

    let data = try JSONEncoder().encode(post)
    let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    let draftObject = try #require(object["draft"] as? [String: Any])
    #expect(draftObject["start"] is Double)
    #expect(object["startsAt"] is String)
    let decoded = try OrganizerPostsService.decodePosts(OrganizerPostsService.encodePosts([post]))
    #expect(decoded == [post])
}

@Test func draftsSavedBeforeCoHostsStillDecode() throws {
    var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(draft())) as? [String: Any])
    object.removeValue(forKey: "coHosts")
    let decoded = try JSONDecoder().decode(EventDraft.self, from: JSONSerialization.data(withJSONObject: object))
    #expect(decoded.coHosts == nil)
    #expect(!decoded.event(posterURL: nil).isCollaboration)
}
