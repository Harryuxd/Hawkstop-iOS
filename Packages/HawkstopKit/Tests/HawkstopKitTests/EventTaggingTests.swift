import Foundation
import Testing
@testable import HawkstopKit

@Test func normalizeMapsMessySourceStringsOntoCanonicalTags() {
    #expect(EventTag.normalize("Quiz/Trivia") == .triviaGames)
    #expect(EventTag.normalize("Ball/Dinner/Gala") == .partyNightlife)
    #expect(EventTag.normalize("Party/BBQ/Social") == .partyNightlife)
    #expect(EventTag.normalize("Information Sessions") == .careerCoop)
    #expect(EventTag.normalize("Trip/Camp") == .outdoorsTrips)
    #expect(EventTag.normalize("Food & Drink") == .freeFood)
    #expect(EventTag.normalize("Merch") == .freeStuffMerch)
    #expect(EventTag.normalize("sports and recreation") == .fitnessRec)
}

@Test func normalizeRejectsCategoriesPlaceholdersAndUnknowns() {
    // Browse categories are not sub-tags.
    #expect(EventTag.normalize("Workshops") == nil)
    #expect(EventTag.normalize("Academics and Research") == nil)
    #expect(EventTag.normalize("Music") == nil)
    // Placeholders and ambiguous source buckets are dropped for the model to decide.
    #expect(EventTag.normalize("Other") == nil)
    #expect(EventTag.normalize("Sport/Competition") == nil)
    #expect(EventTag.normalize("   ") == nil)
}

@Test func canonicalTagLabelsRoundTrip() {
    for tag in EventTag.allCases {
        #expect(EventTag.normalize(tag.rawValue) == tag)
        #expect(EventTag(rawValue: tag.rawValue) == tag)
    }
}

@Test func displayTagsDropRawFeedStringsAndKeepCanonicalLabels() {
    var event = CampusEvent(
        id: "rubric-1", title: "AUS Breakfast & Merch Sale", subtitle: "AUS",
        description: "Free breakfast and merch.",
        category: .campus, startDate: .now, endDate: .now,
        venue: CampusVenue(id: "v", name: "Peter's", streetAddress: "", city: "Waterloo"),
        buildingName: "Peter's", roomNumber: nil,
        organizer: Organizer(id: "o", name: "AUS", abbreviation: "AU", department: "", campus: "Waterloo"),
        attendeeCount: 0, priceLabel: "Free", ticketURL: nil,
        tags: ["Party/BBQ/Social", "Food & Drink", "Merch", "Other"], hawkPoints: 0)
    event.additionalCategories = [.social]
    let display = event.displayTags
    // Categories render first, raw feed strings are normalized, placeholders disappear.
    #expect(display.contains("Campus Life"))
    #expect(display.contains("Social"))
    #expect(display.contains("Free Food"))
    #expect(display.contains("Free Stuff & Merch"))
    #expect(display.contains("Party & Nightlife"))
    #expect(!display.contains("Other"))
    #expect(!display.contains("Party/BBQ/Social"))
    #expect(Set(display).count == display.count) // no duplicates
}

@Test func resolvedTagsDecodeFromWorkerShape() throws {
    let json = #"{"tags":{"rubric-1":{"categories":["Technology"],"tags":["Coding & Tech","Free Food"]}}}"#
    struct Response: Decodable { let tags: [String: Raw] }
    struct Raw: Decodable { let categories: [String]; let tags: [String] }
    let decoded = try JSONDecoder().decode(Response.self, from: Data(json.utf8))
    let raw = try #require(decoded.tags["rubric-1"])
    #expect(raw.categories.compactMap(EventCategory.init(rawValue:)) == [.technology])
    #expect(raw.tags.compactMap(EventTag.init(rawValue:)) == [.codingTech, .freeFood])
}
