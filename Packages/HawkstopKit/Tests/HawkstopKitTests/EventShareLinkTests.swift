import Foundation
import Testing
@testable import HawkstopKit

@Test func shareLinkRoundTripsEveryFieldThroughTheWebAndAppURLs() throws {
    let link = EventShareLink(
        eventID: "rubric-12345", title: "C++ & Coffee: 50% off?", startDate: Date(timeIntervalSince1970: 1_797_000_000),
        isDateOnly: true, place: "Lazaridis Hall, Waterloo", organizer: "Laurier Computing Club",
        posterURL: URL(string: "https://cdn.example.com/poster.png?w=800&h=600"),
        sourceURL: URL(string: "https://campus.hellorubric.com/?eid=12345")
    )
    #expect(link.url.host == EventShareLink.host)
    #expect(link.url.absoluteString.hasPrefix("https://wluhawkstop.ca/e/rubric-12345?t="))
    #expect(!link.url.absoluteString.contains("+"))
    #expect(EventShareLink(url: link.url) == link)
    #expect(link.appURL.absoluteString.hasPrefix("hawkstop://e/rubric-12345?"))
    #expect(EventShareLink(url: link.appURL) == link)
}

@Test func shareLinkEscapesIDsAndAcceptsABareID() throws {
    let link = EventShareLink(eventID: "laurier/2026 fall#1")
    #expect(link.url.absoluteString == "https://wluhawkstop.ca/e/laurier%2F2026%20fall%231")
    #expect(EventShareLink(url: link.url)?.eventID == "laurier/2026 fall#1")
    let bare = try #require(EventShareLink(url: URL(string: "https://WLUHAWKSTOP.ca/e/rubric-9/")!))
    #expect(bare.eventID == "rubric-9" && bare.title.isEmpty && bare.startDate == nil)
}

@Test func shareLinkRejectsOtherHostsPathsAndInsecureURLs() throws {
    #expect(EventShareLink(url: URL(string: "https://example.com/e/rubric-1")!) == nil)
    #expect(EventShareLink(url: URL(string: "https://wluhawkstop.ca/v1/health")!) == nil)
    #expect(EventShareLink(url: URL(string: "https://wluhawkstop.ca/e/")!) == nil)
    #expect(EventShareLink(url: URL(string: "https://wluhawkstop.ca/e/a/b")!) == nil)
    #expect(EventShareLink(url: URL(string: "hawkstop://settings/rubric-1")!) == nil)
    let parsed = try #require(EventShareLink(url: URL(string: "https://wluhawkstop.ca/e/x?p=http%3A%2F%2Fa.com%2Fp.png&u=javascript%3Aalert(1)")!))
    #expect(parsed.posterURL == nil && parsed.sourceURL == nil)
    let built = EventShareLink(eventID: "x", posterURL: URL(string: "http://a.com/p.png"))
    #expect(!built.url.absoluteString.contains("p="))
}

@Test func shareLinkKeepsMessagesShort() throws {
    let long = String(repeating: "Very long title ", count: 40)
    let link = EventShareLink(eventID: "x", title: long, posterURL: URL(string: "https://cdn.example.com/" + String(repeating: "a", count: 500)))
    let parsed = try #require(EventShareLink(url: link.url))
    #expect(parsed.title.count == 140 && parsed.title.hasSuffix("…"))
    #expect(parsed.posterURL == nil)
}

@Test func shareLinkTakesTheEventsListingDetails() throws {
    let events = try CurrentEventsStore.events()
    let event = try #require(events.first { $0.source != nil })
    let link = EventShareLink(event: event)
    #expect(link.eventID == event.id && link.title == event.title)
    #expect(link.sourceURL == event.source?.url)
    #expect(EventShareLink(url: link.url)?.eventID == event.id)
}
