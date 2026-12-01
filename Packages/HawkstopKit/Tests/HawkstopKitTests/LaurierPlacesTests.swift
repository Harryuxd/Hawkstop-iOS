import Testing
@testable import HawkstopKit

@Test func laurierPlaceCodesResolveToTheNamedBuilding() {
    let venue = CampusVenue(id: "listing", name: "Room 201", streetAddress: "OM", city: "Brantford")
    let resolved = LaurierPlaces.resolve(venue, hints: ["OM 201"])
    #expect(resolved.name == "One Market")
    #expect(resolved.streetAddress == LaurierVenues.oneMarket.streetAddress)
    #expect(resolved.latitude == 43.139095)
    #expect(resolved.longitude == -80.262634)
    #expect(LaurierPlaces.match(in: ["MDC, Brantford"])?.code == "MDC")
    #expect(LaurierPlaces.match(in: ["Meet at GRH"])?.name == "Grand River Hall")
    #expect(LaurierPlaces.roomLabel(for: "105", context: "Grand River Hall, Colborne Street, Brantford, ON", campus: "Brantford") == "GRH 105")
    #expect(LaurierPlaces.roomLabel(for: "75 University Ave W", context: "Waterloo, ON", campus: "Waterloo") == nil)
    #expect(LaurierPlaces.match(in: ["Grand River Hall Residence lounge"])?.code == "GRH")
    #expect(LaurierPlaces.match(in: ["Research and Academic Centre – East"])?.code == "RCE")
    #expect(LaurierPlaces.match(in: ["Research and Academic Centre - West lobby"])?.code == "RCW")
}

@Test func waterlooRoomCodesResolveToTheirBuilding() {
    let lazaridis = LaurierPlaces.find(in: ["LH2062"])
    #expect(lazaridis?.place.name == "Lazaridis Hall")
    #expect(lazaridis?.place.campus == "Waterloo")
    #expect(lazaridis?.room == "2062")
    #expect(LaurierPlaces.find(in: ["BA 201"])?.place.code == "BA")
    #expect(LaurierPlaces.find(in: ["P327"])?.place.name == "Frank C. Peters Building")
    #expect(LaurierPlaces.find(in: ["Fred Nichols Campus Centre"])?.place.code == "FN")

    let venue = CampusVenue(id: "listing", name: "LH2062", streetAddress: "", city: "Waterloo")
    let resolved = LaurierPlaces.resolve(venue)
    #expect(resolved.name == "Lazaridis Hall")
    #expect(resolved.latitude == 43.475063)
    #expect(LaurierPlaces.room(in: venue) == "2062")
}

@Test func laurierPlaceCodesDoNotMatchInsideOtherWords() {
    #expect(LaurierPlaces.match(in: ["Welcome from the committee"]) == nil)
    #expect(LaurierPlaces.match(in: ["Online workshop"]) == nil)
    #expect(LaurierPlaces.match(in: ["Join us for a BA info session"]) == nil)
    #expect(LaurierPlaces.match(in: ["Intro to ML"]) == nil)
    #expect(LaurierPlaces.match(in: ["Room P is upstairs"]) == nil)
    #expect(LaurierPlaces.match(in: ["The Library"]) == nil)
    #expect(LaurierPlaces.match(in: ["SC Johnson Building atrium"])?.code == "SCJ")
}

@Test func knownCampusKeepsOtherCampusBuildingsOut() {
    #expect(LaurierPlaces.find(in: ["LH2062"], campus: "Brantford") == nil)
    #expect(LaurierPlaces.find(in: ["OM"], campus: "Waterloo") == nil)
}
