import Foundation
import Testing
@testable import HawkstopKit

private let campusOnly = CampusVenue(
    id: "v", name: "Wilfrid Laurier University Waterloo Campus",
    streetAddress: "Wilfrid Laurier University Waterloo Campus, University Avenue West, Waterloo, ON, Canada",
    city: "Waterloo", latitude: 43.4738, longitude: -80.5275)

private func event(title: String = "Merch Sale", description: String = "", venue: CampusVenue = campusOnly, building: String = "") -> CampusEvent {
    CampusEvent(
        id: "e", title: title, subtitle: "", description: description,
        category: .social, startDate: .now, endDate: .now.addingTimeInterval(3600),
        venue: venue, buildingName: building, roomNumber: nil,
        organizer: Organizer(id: "o", name: "Host", abbreviation: "H", department: "", campus: "Waterloo"),
        attendeeCount: 0, priceLabel: "", ticketURL: nil, tags: [], hawkPoints: 0)
}

@Test func campusOnlyListingsSayTheRoomIsUnknown() {
    let listing = event()
    #expect(listing.placeholderCampus == "Waterloo")
    #expect(listing.shortPlace == "Waterloo campus · Room TBA")
    #expect(!listing.mapVenue.hasPhysicalLocation)
    #expect(!CheckInPolicy.isEligible(listing))
    #expect(event(venue: CampusVenue(id: "v", name: "Laurier Waterloo Campus", streetAddress: "", city: "Waterloo")).placeholderCampus == "Waterloo")
}

@Test func campusOnlyListingsUseABuildingNamedInTheDescription() {
    let bricker = event(description: "<p>Reading circles on the 3rd Floor Bricker Academic Building on Saturdays.</p>")
    #expect(bricker.describedPlace?.place.code == "BA")
    #expect(bricker.shortPlace == "Bricker Academic Building")
    #expect(bricker.mapVenue.hasPhysicalLocation)

    let concourse = event(description: "Stop by the Concourse for merch!")
    #expect(concourse.shortPlace == "Fred Nichols Campus Centre")
    #expect(event(description: "Bring your BU247 notes").describedPlace == nil)
}

@Test func realVenuesAreNotPlaceholders() {
    #expect(event(building: "Science Building").placeholderCampus == nil)
    #expect(event(venue: CampusVenue(id: "v", name: "Peters Building", streetAddress: "75 University Ave W", city: "Waterloo")).placeholderCampus == nil)
}
