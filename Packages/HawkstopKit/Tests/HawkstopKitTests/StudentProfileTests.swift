import Foundation
import Testing
@testable import HawkstopKit

private let start = Date(timeIntervalSince1970: 1_800_000_000)

private func event(_ title: String, description: String = "", category: EventCategory = .campus, host: String = "Host",
                   hoursFromNow: Double = 1) -> CampusEvent {
    let begins = start.addingTimeInterval(hoursFromNow * 3600)
    return CampusEvent(
        id: title, title: title, subtitle: "", description: description,
        category: category, startDate: begins, endDate: begins.addingTimeInterval(3600),
        venue: CampusVenue(id: "v", name: "Venue", streetAddress: "", city: "Waterloo"),
        buildingName: "", roomNumber: nil,
        organizer: Organizer(id: host, name: host, abbreviation: "H", department: "", campus: "Waterloo"),
        attendeeCount: 0, priceLabel: "", ticketURL: nil, tags: [], hawkPoints: 0)
}

@Test func studentTypesMatchWholeWordsAndPhrases() {
    #expect(StudentType.graduate.matches(event("Graduate Students Social")))
    #expect(!StudentType.graduate.matches(event("Undergraduate Research Day")))
    #expect(StudentType.graduate.matches(event("Thesis bootcamp", description: "For Master's and PhD students")))
    #expect(StudentType.mature.matches(event("Coffee hour", description: "Meet other mature students")))
    #expect(!StudentType.mature.matches(event("Premature celebration")))
    #expect(StudentType.international.matches(event("Tax clinic", host: "International Student Support")))
    #expect(StudentType.firstYear.matches(event("First-Year Games Night")))
    #expect(StudentType.residence.matches(organizerName: "Residence Experience"))
    #expect(StudentType.locus.matches(organizerName: "LOCUS Brantford Council"))
    #expect(!StudentType.transfer.matches(organizerName: "Hiking Club"))
}

@Test func storedStudentTypesRoundTripInAStableOrder() {
    let types: Set<StudentType> = [.international, .graduate, .mature]
    #expect(StudentType.encode(types) == "graduate,mature,international")
    #expect(StudentType.decode("graduate,mature,international,unknown") == types)
    #expect(StudentType.decode("").isEmpty)
}

@Test func studentTypeQuestionsCoverEveryTypeOnce() {
    let listed = StudentTypeQuestion.allCases.flatMap(\.types) + [.locus]
    #expect(listed.count == StudentType.allCases.count)
    #expect(Set(listed) == Set(StudentType.allCases))
    #expect(StudentType.withImplied([.firstYear, .commuter]) == [.firstYear, .commuter, .locus])
    #expect(StudentType.withImplied([.upperYear, .commuter, .locus]) == [.upperYear, .commuter])
}

@Test func pickOneQuestionsReplaceTheirOwnAnswerOnly() {
    let start: Set<StudentType> = [.firstYear, .international]
    #expect(StudentTypeQuestion.studies.toggle(.graduate, in: start) == [.graduate, .international])
    #expect(StudentTypeQuestion.studies.toggle(.firstYear, in: start) == [.international])
    #expect(StudentTypeQuestion.background.toggle(.mature, in: start) == [.firstYear, .international, .mature])
    #expect(StudentTypeQuestion.background.toggle(.international, in: start) == [.firstYear])
    #expect(StudentTypeQuestion.normalize([.firstYear, .graduate, .residence, .commuter, .mature, .transfer]) == [.firstYear, .residence, .mature, .transfer])
}

@Test func profileSentenceDescribesTheStudent() {
    #expect(StudentProfileSentence.text(types: [.firstYear, .residence, .international], place: "on the Waterloo campus", interests: [.music, .social, .technology])
        == "You’re a first-year international student living in residence on the Waterloo campus, into social events, music and tech.")
    #expect(StudentProfileSentence.text(types: [.graduate, .mature], place: nil, interests: [])
        == "You’re a mature graduate student.")
    #expect(StudentProfileSentence.text(types: [], place: "on the Milton campus", interests: [.wellness])
        == "You’re a Laurier student on the Milton campus, into wellness.")
    #expect(StudentProfileSentence.text(types: [.upperYear], place: nil, interests: [.social, .music, .hobbies, .arts, .wellness])
        == "You’re an upper-year student, into social events, music, hobbies and 2 more.")
    let highlighted = StudentProfileSentence.pieces(types: [.commuter], place: nil, interests: []).filter(\.isHighlighted).map(\.text)
    #expect(highlighted == ["Laurier student", "commuting to campus"])
}

@Test func interestGroupsCoverEveryCategoryOnce() {
    let listed = InterestGroup.all.flatMap(\.categories)
    #expect(listed.count == EventCategory.allCases.count)
    #expect(Set(listed) == Set(EventCategory.allCases))
}

@Test func pickedForYouRanksByScoreThenStartTime() {
    let events = [
        event("Board games", category: .hobbies, hoursFromNow: 1),
        event("Grad students mixer", category: .social, hoursFromNow: 5),
        event("Concert", category: .music, hoursFromNow: 2),
        event("Chem lab safety", category: .academic, hoursFromNow: 3),
        event("Club fair", category: .campus, host: "Followed Club", hoursFromNow: 4),
    ]
    let picked = PickedForYou.rank(events, interests: [.social, .music, .hobbies], types: [.graduate],
                                   isFollowed: { $0.organizer.id == "Followed Club" })
    #expect(picked.map(\.title) == ["Grad students mixer", "Club fair", "Board games", "Concert"])
}

@Test func pickedForYouHidesWithFewerThanThreeMatchesOrNoPicks() {
    let events = [event("Concert", category: .music), event("Lab", category: .academic), event("Run", category: .athletics)]
    #expect(PickedForYou.rank(events, interests: [.music], types: [], isFollowed: { _ in false }).isEmpty)
    #expect(PickedForYou.rank(events, interests: [], types: [], isFollowed: { _ in true }).isEmpty)
    #expect(PickedForYou.rank(events, interests: [.music, .academic, .athletics], types: [], isFollowed: { _ in false }).count == 3)
}

@Test func swipeDeckMixesCategoriesAndSkipsRepeatedTitles() {
    let events = [
        event("Trivia", category: .social, hoursFromNow: 1),
        event("Trivia", category: .social, hoursFromNow: 2),
        event("Karaoke", category: .social, hoursFromNow: 3),
        event("Resume clinic", category: .academic, hoursFromNow: 4),
        event("Yoga", category: .wellness, hoursFromNow: 5),
    ]
    let deck = PickedForYou.swipeDeck(events, limit: 4)
    #expect(deck.map(\.title) == ["Resume clinic", "Trivia", "Yoga", "Karaoke"])
}

@Test func programsSuggestOrganizersAndMatchRelatedEvents() {
    let cs = StudentProgram.find("computer-science")!
    let bba = StudentProgram.find("business-administration")!
    let ux = StudentProgram.find("user-experience-design")!
    #expect(StudentProgram.filter(query: "cs").first == cs)
    #expect(StudentProgram.filter(query: "BBA").first == bba)
    #expect(StudentProgram.filter(campus: "Brantford", isGraduate: false).contains(ux))

    let directory = RubricOrganizersFeed.officialDirectory()
    let csOrgs = cs.suggestedOrganizers(in: directory).map(\.organizer.name)
    #expect(csOrgs.first == "Laurier Computing Society (LCS)")
    #expect(csOrgs.contains("Laurier Women in Computer Science (LWiCS)"))
    #expect(bba.suggestedOrganizers(in: directory).first?.organizer.name == "Lazaridis Students' Society (LazSoc)")
    #expect(ux.suggestedOrganizers(in: directory).first?.organizer.name == "User Experience Design Students Association")

    #expect(cs.matches(event("Careers in Computer Science Panel", host: "Career Centre")))
    #expect(cs.matches(event("Leetcode", host: "Laurier Computing Society (LCS)")))
    #expect(!cs.matches(event("Abnormal Psychology Lecture", host: "Faculty of Science")))
    #expect(StudentProfileSentence.text(types: [.firstYear], program: cs, place: "on the Waterloo campus", interests: [.technology])
        == "You’re a first-year student studying Computer Science on the Waterloo campus, into tech.")
}


@Test func studyCampusFiltersProgramsAndOrganizerSectionsLeadWithTheProgram() {
    #expect(StudyCampus.kitchener.feedCampus == "Waterloo")
    #expect(StudyCampus.online.feedCampus == "All campuses")
    #expect(StudyCampus(feedCampus: "Brantford") == .brantford)
    let kitchener = StudentProgram.filter(campus: StudyCampus.kitchener.programCampus)
    #expect(kitchener.map(\.id) == ["social-work"])
    #expect(StudentProgram.filter(campus: StudyCampus.toronto.programCampus, isGraduate: true).map(\.id) == ["business-administration"])
    #expect(StudentType.commuter.faIcon == .house)

    let cs = StudentProgram.find("computer-science")!
    let directory = RubricOrganizersFeed.officialDirectory()
    let busiest = directory.last!
    let sections = OrganizerSuggestions.sections(program: cs, types: [.international], directory: directory,
                                                 popularity: [busiest.id: 4], campusTitle: "Waterloo")
    #expect(sections.first?.id == "program")
    #expect(sections.first?.organizers.first?.organizer.name == "Laurier Computing Society (LCS)")
    #expect(sections.last?.title == "Popular at Waterloo")
    let ids = sections.flatMap(\.organizers).map(\.id)
    #expect(Set(ids).count == ids.count)

    let rows = OrganizerSuggestions.rows(Array(0..<10))
    #expect(rows.count == 4)
    #expect(rows.map(\.first) == [0, 1, 2, 3])
    #expect(OrganizerSuggestions.rows([1, 2]).count == 1)
}

@Test func organizerSuggestionsKeepGroupsForTheRightYearAndPreselectTheBest() {
    func profile(_ id: String, _ name: String) -> OrganizerProfile {
        OrganizerProfile(organizer: Organizer(id: id, name: name, abbreviation: "", department: "", campus: "Brantford"), sourceURL: URL(string: "https://example.com")!)
    }
    let house = profile("brantford-residence-council-brantford", "Brantford Residence Council")
    let upper = profile("upper-year-leadership-council-brantford", "Upper Year Leadership Council")
    let arts = profile("art-hawks-brantford", "Art Hawks")
    let band = profile("rubric-club-1", "Laurier Brantford Band")
    let directory = [house, upper, arts, band]
    let firstYear = OrganizerSuggestions.sections(program: nil, types: [.firstYear, .residence], directory: directory,
                                                  audience: [house, arts], excluded: [upper.id],
                                                  popularity: [upper.id: 9, band.id: 5, arts.id: 2], campusTitle: "Brantford")
    #expect(firstYear.map(\.id) == ["you", "popular"])
    #expect(firstYear[0].organizers.map(\.id) == [house.id, arts.id])
    #expect(!firstYear.flatMap(\.organizers).contains(upper))
    #expect(OrganizerSuggestions.autoSelection(firstYear, interestMatches: [band.id]) == [house.id, arts.id, band.id])

    let calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Toronto")!; return c }()
    let december = calendar.date(from: DateComponents(year: 2026, month: 12, day: 11))!
    let year = OrganizerSuggestions.schoolYear(containing: december, calendar: calendar)
    #expect(year.contains(calendar.date(from: DateComponents(year: 2026, month: 9, day: 3))!))
    #expect(year.contains(calendar.date(from: DateComponents(year: 2027, month: 4, day: 30))!))
    #expect(!year.contains(calendar.date(from: DateComponents(year: 2026, month: 8, day: 30))!))

    #expect(Organizer(id: "wlu-organization-faculty of arts", name: "Faculty of Arts", abbreviation: "", department: "", campus: "").usesLaurierLeaf)
    #expect(!Organizer(id: "su-directory-fossa", name: "Faculty of Science Students' Association - FOSSA", abbreviation: "", department: "", campus: "").usesLaurierLeaf)
    #expect(!band.organizer.usesLaurierLeaf)
}
