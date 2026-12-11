import Foundation
import Testing
@testable import HawkstopKit

private let observedFeed = #"""
{"lastPublished": "Tue Nov 03 12:00:07 EST 2026", "events": [{"id": "64b55b7d0a0a5630160029b4be70c8b4", "title": "Hawk Talk and Trivia Night: How to Fix the Democratic Crisis", "url": "https://events.wlu.ca/2026/dec/hawk-talk-and-trivia-night-how-to-fix-the-democratic-crisis.html", "startDate": "2026-12-01T18:30-0500", "endDate": "2026-12-01T20:30-0500", "originalStart": "2026-12-01T18:30-0500", "originalEnd": "2026-12-01T20:30-0500", "description": "Join Professor James Cairns for an exploration of the contemporary challenges facing democracy, followed by pop culture trivia &#8212; with prizes!", "allDay": "false", "featured": "false", "recurringEvent": "false", "additionDetails": [{"icon": "fas fa-map-marker-alt", "text": "One Market (1 Market St., Brantford), The Belmont", "link": ""}, {"icon": "fas fa-ticket-alt", "text": "Register in advance (free)", "link": "https://secureca.imodules.com/s/1681/giving/19/form.aspx?sid=1681&amp;gid=2&amp;pgid=5508&amp;cid=15346"}], "contactDetails": {"name": "", "phone": "", "email": "mybrantfordcampus@wlu.ca"}, "filter1": ["Brantford"], "filter2": ["Alumni", "General Public", "Graduate Students", "Undergraduate Students"], "filter3": ["Academics and Research", "Arts and Culture"], "filter4": ["Brantford Community Connections"], "filter6": ["Faculty of Liberal Arts"]}, {"id": "5f0314cd0a0a5630160029b455c9c4d5", "title": "Open Door Mid-Week Service", "url": "https://events.wlu.ca/recurring/open-door-mid-week-service.html", "startDate": "2026-10-21T17:00-0400", "endDate": "2026-10-21T18:00-0400", "originalStart": "2026-10-21T17:00-0400", "originalEnd": "2026-10-21T18:00-0400", "description": "With shared leadership from faculty, students and staff, we engage in prayer and sacred texts, taking contemplative time with art, music, and more.\r\n\r\n", "allDay": "false", "featured": "false", "recurringEvent": "true", "recurringDetails": {"recurInterval": "1", "recurFrequency": "weekly", "recurDays": ["Wed"], "recurMonth": "day of the month", "recurUntilDate": "2026-12-09T00:00-0500", "recurCancellations": []}, "additionDetails": [{"icon": "fas fa-building", "text": "MLUC Chapel | Luther Building", "link": ""}], "contactDetails": {"name": "Sherry Coman", "phone": "", "email": "scoman@luther.wlu.ca"}, "filter1": ["Waterloo"], "filter2": ["General Public", "Alumni", "Undergraduate Students", "Graduate Students"], "filter3": ["Social"], "filter6": ["Martin Luther University College"]}, {"id": "d48d5bc40a0a56301c12fc3ce63dd8a4", "title": "The Laurier-Brantford International Film Series", "url": "https://events.wlu.ca/recurring/the-laurier-brantford-international-film-series.html", "startDate": "2026-09-24T18:30-0400", "endDate": "2026-09-24T21:30-0400", "originalStart": "2026-09-24T18:30-0400", "originalEnd": "2026-09-24T21:30-0400", "description": "The International Film Series is free to attend. All are welcome, no ticket required. Refreshments are provided!", "allDay": "false", "featured": "false", "recurringEvent": "true", "recurringDetails": {"recurInterval": "2", "recurFrequency": "weekly", "recurDays": ["Thu"], "recurMonth": "day of the month", "recurUntilDate": "2026-12-03T00:00-0500", "recurCancellations": []}, "image": {"url": "https://events.wlu.ca/images/2026/international-film-series-2026.png", "alt": "A banner with four film stills"}, "additionDetails": [], "filter1": ["Brantford"], "filter2": ["General Public", "Graduate Students", "Undergraduate Students"], "filter3": ["Arts and Culture"], "filter4": ["Laurier Hub for Community Solutions"], "filter6": ["Faculty of Human and Social Sciences", "Faculty of Liberal Arts"]}, {"id": "c9620f040a0a56301c12fc3c635257ee", "title": "Program Evaluation Certificate", "url": "https://events.wlu.ca/recurring/program-evaluation-certificate.html", "startDate": "2027-02-10T17:00-0500", "endDate": "2027-02-10T18:30-0500", "originalStart": "2027-02-10T17:00-0500", "originalEnd": "2027-02-10T18:30-0500", "description": "Learn when to use different types of evaluation, about emerging issues on equity in evaluation and how to assess program outcomes while completing your own evaluation plan.", "allDay": "false", "featured": "false", "recurringEvent": "true", "recurringDetails": {"recurInterval": "1", "recurFrequency": "weekly", "recurDays": ["Wed"], "recurMonth": "day of the month", "recurUntilDate": "2027-07-14T00:00-0400", "recurCancellations": []}, "additionDetails": [{"icon": " fas fa-circle-info", "text": "Further Details", "link": "https://ccrla.wlu.ca/learning/program-evaluation-certificate.html"}, {"icon": "fas fa-ticket-alt", "text": "Registration", "link": "https://continuingeducation.wlu.ca/public/category/courseCategoryCertificateProfile.do?method=load&amp;certificateId=1055230"}], "contactDetails": {"name": "Laurier Centre for Community Research, Learning and Action (CCRLA)", "phone": "", "email": "ccrla@wlu.ca"}, "filter1": ["Online"], "filter2": ["Alumni", "General Public", "Graduate Students"], "filter3": ["Academics and Research", "Support and Development", "Workshops"], "filter4": ["Featured Home"]}, {"id": "48c399fd0a0a56302c7f61c7cf75a8bf", "title": "Yoga in the Chapel", "url": "https://events.wlu.ca/recurring/yoga-in-the-chapel.html", "startDate": "2026-09-28T12:10-0400", "endDate": "2026-09-28T12:50-0400", "originalStart": "2026-09-28T12:10-0400", "originalEnd": "2026-09-28T12:50-0400", "description": "Free weekly yoga sessions in Luther&apos;s chapel to de-stress and reconnect for students, staff and faculty at Luther and Laurier.", "allDay": "false", "featured": "false", "recurringEvent": "true", "recurringDetails": {"recurInterval": "1", "recurFrequency": "weekly", "recurDays": ["Mon"], "recurMonth": "day of the month", "recurUntilDate": "2026-11-30T00:00-0500", "recurCancellations": []}, "additionDetails": [{"icon": "fas fa-building", "text": "MLUC Chapel | Luther Building", "link": ""}], "contactDetails": {"name": "Nicole Cantelon", "phone": "", "email": "ncantelon@luther.wlu.ca"}, "filter1": ["Waterloo"], "filter3": ["Wellness"], "filter6": ["Martin Luther University College"]}, {"id": "1b5f0c810a0a56302c7f61c786d87a52", "title": "thirdspace_ Sunday Service", "url": "https://events.wlu.ca/recurring/thirdspace_-sunday-service.html", "startDate": "2026-09-13T10:30-0400", "endDate": "2026-09-13T12:30-0400", "originalStart": "2026-09-13T10:30-0400", "originalEnd": "2026-09-13T12:30-0400", "description": "Join a weekly community worship service that includes music, prayer, conversation and communion. ", "allDay": "false", "featured": "false", "recurringEvent": "true", "recurringDetails": {"recurInterval": "1", "recurFrequency": "weekly", "recurDays": ["Sun"], "recurMonth": "day of the month", "recurUntilDate": "2027-04-04T00:00-0400", "recurCancellations": ["2026-10-11T12:00-0400", "2026-12-27T12:00-0500"]}, "additionDetails": [{"icon": "fas fa-building", "text": "MLUC Chapel | Luther Building", "link": ""}], "contactDetails": {"name": "Anne Anderson", "phone": "", "email": "ananderson@luther.wlu.ca"}, "filter1": ["Waterloo"], "filter2": ["General Public"], "filter3": ["Social"], "filter6": ["Martin Luther University College"]}, {"id": "1b6e5c8e0a0a56302c7f61c7e7b9ec78", "title": "Queer Space Hangouts", "url": "https://events.wlu.ca/recurring/queer-space-hangouts.html", "startDate": "2026-09-30T14:30-0400", "endDate": "2026-09-30T16:00-0400", "originalStart": "2026-09-30T14:30-0400", "originalEnd": "2026-09-30T16:00-0400", "description": "We&apos;re inviting 2SLGBTQQIA-identifying students at Luther and Laurier to come out to our social activities each month.", "allDay": "false", "featured": "false", "recurringEvent": "true", "recurringDetails": {"recurInterval": "1", "recurFrequency": "monthly", "recurDays": [], "recurMonth": "day of the month", "recurUntilDate": "2027-02-24T00:00-0500", "recurCancellations": []}, "additionDetails": [{"icon": "fas fa-building", "text": "MLU 101B | Martin Luther University College", "link": ""}], "filter1": ["Waterloo"], "filter3": ["Social"], "filter6": ["Martin Luther University College"]}, {"id": "1b36b1eb0a0a56302c7f61c75eafd484", "title": "Chilling with Dogs", "url": "https://events.wlu.ca/recurring/chilling-with-dogs.html", "startDate": "2026-09-24T12:30-0400", "endDate": "2026-09-24T13:30-0400", "originalStart": "2026-09-24T12:30-0400", "originalEnd": "2026-09-24T13:30-0400", "description": "Join us to play with friendly dogs every Thursday right on campus in Luther&apos;s chapel.", "allDay": "false", "featured": "false", "recurringEvent": "true", "recurringDetails": {"recurInterval": "1", "recurFrequency": "weekly", "recurDays": ["Thu"], "recurMonth": "day of the month", "recurUntilDate": "2026-11-26T00:00-0500", "recurCancellations": ["2026-10-15T12:00-0400"]}, "additionDetails": [{"icon": "fas fa-building", "text": "MLUC Chapel | Luther Building", "link": ""}], "filter1": ["Waterloo"], "filter3": ["Wellness"], "filter6": ["Martin Luther University College"]}, {"id": "8dad8cf00a0a5630160029b42e3df3d8", "title": "The Master of Education (MEd) Virtual Information Session ", "url": "https://events.wlu.ca/2026/dec/med-virtual-info-session.html", "startDate": "2026-12-01T18:00-0500", "endDate": "2026-12-01T19:00-0500", "originalStart": "2026-12-01T18:00-0500", "originalEnd": "2026-12-01T19:00-0500", "description": "Learn about Laurier&apos;s Master of Education (MEd) program, admissions requirements, and application tips at our virtual information session.", "allDay": "false", "featured": "false", "recurringEvent": "false", "image": {"url": "https://events.wlu.ca/images/2026/med-session.jpg", "alt": "Laurier students walk past the library on the Waterloo campus in the fall"}, "additionDetails": [], "contactDetails": {"name": "Graduate Program Coordinator ", "phone": "", "email": "edugrad@wlu.ca"}, "filter1": ["Waterloo"], "filter2": ["Future Students"], "filter3": ["Information Sessions"], "filter5": ["Graduate (FGPS)"], "filter6": ["Faculty of Education"]}, {"id": "122cf0bb0a0a56301c12fc3cf32dbc28", "title": "The Summit for Creative Community Solutions 2026", "url": "https://events.wlu.ca/2026/nov/the-summit-for-creative-community-solutions-2026.html", "startDate": "2026-11-04T08:30-0500", "endDate": "2026-11-05T15:00-0500", "originalStart": "2026-11-04T08:30-0500", "originalEnd": "2026-11-05T15:00-0500", "description": "Join us for the fifth annual Summit for Creative Community Solutions and take part in two days focused on the meaningful partnerships between communities and universities!", "allDay": "false", "featured": "false", "recurringEvent": "false", "image": {"url": "https://events.wlu.ca/images/2026/summit-2026-event-image", "alt": "The Summit conference logo"}, "additionDetails": [{"icon": " fas fa-circle-info", "text": "More details here!", "link": "https://www.wlu.ca/information-for/community-members/employers/laurier-hub-for-community-solutions/summit.html"}], "filter1": ["Brantford"], "filter2": ["Alumni", "General Public", "Graduate Students", "Undergraduate Students"], "filter3": ["Conferences"], "filter4": ["Laurier Hub for Community Solutions", "Brantford Community Connections"]}, {"id": "59d25cca0a0a56301c12fc3cfe797fbf", "title": "Shifting Claims in News Media of Canadian Workplace Disaster", "url": "https://events.wlu.ca/2026/nov/youre-invited-nov-5-learning-hour-research-presentation.html", "startDate": "2026-11-05T12:00-0500", "endDate": "2026-11-05T13:00-0500", "originalStart": "2026-11-05T12:00-0500", "originalEnd": "2026-11-05T13:00-0500", "description": "Dr. Tim Gawley, Associate Professor Health Studies will discuss how &#8220;claims-making&#8221; shapes the social construction of news about workplace disasters", "allDay": "false", "featured": "false", "recurringEvent": "false", "image": {"url": "https://events.wlu.ca/images/2026/gawley.jpg", "alt": "Tim Gawley"}, "additionDetails": [{"icon": "fas fa-building", "text": "Senate and Board Chamber (OM206)", "link": "https://wilfrid-laurier.zoom.us/j/93556356080?pwd=Q3Tc6NEy9YNMNVNBFAQjavPWSF2Ugo.1#success"}], "filter1": ["Brantford"], "filter2": ["Graduate Students", "Undergraduate Students"], "filter3": ["Academics and Research"], "filter4": ["Research"], "filter6": ["Faculty of Human and Social Sciences", "Faculty of Liberal Arts"]}]}
"""#

@Test func universityFeedPreservesSourcesArtworkAndMultipleCategories() throws {
    let now = ISO8601DateFormatter().date(from: "2026-11-03T12:00:00Z")!
    let events = try LaurierEventsFeed.parse(data: Data(observedFeed.utf8), now: now)
    #expect(!events.isEmpty)
    #expect(events.allSatisfy { $0.calendarBranch == .laurier && $0.source?.url.host == "events.wlu.ca" })
    #expect(events.contains { $0.remotePosterURL != nil })
    #expect(Set(events.map(\.id)).count == events.count)
    #expect(events.contains { $0.categories.count > 1 })
}

@Test func universityRecurrencesKeepStableIdentityAndSkipCanceledDates() throws {
    let now = ISO8601DateFormatter().date(from: "2026-11-03T12:00:00Z")!
    let events = try LaurierEventsFeed.parse(data: Data(observedFeed.utf8), now: now)
    let services = events.filter { $0.title == "thirdspace_ Sunday Service" }
    #expect(!services.isEmpty)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Toronto")!
    #expect(!services.contains { event in
        let parts = calendar.dateComponents([.month, .day], from: event.startDate)
        return parts.month == 12 && parts.day == 27 || parts.month == 10 && parts.day == 11
    })
    let again = try LaurierEventsFeed.parse(data: Data(observedFeed.utf8), now: now.addingTimeInterval(30))
    #expect(events.map(\.id) == again.map(\.id))
}

@Test func universityFeedExtractsZoomAndTeamsLinks() throws {
    let payload = #"""
    {"events":[
      {"id":"zoom","title":"Providing Feedback to Students","url":"https://events.wlu.ca/2026/dec/aspire.html","startDate":"2026-12-01T12:00-0500","filter1":["Online"],"additionDetails":[{"icon":"fas fa-users","text":"Register here to join on Zoom","link":"https://wilfrid-laurier.zoom.us/meeting/register/abc"}]},
      {"id":"teams","title":"Teams Session","url":"https://events.wlu.ca/2026/dec/teams.html","startDate":"2026-12-01T13:00-0500","filter1":["Online"],"description":"Join at https://teams.microsoft.com/l/meetup-join/abc"},
      {"id":"room","title":"Talk","url":"https://events.wlu.ca/2026/dec/talk.html","startDate":"2026-12-01T14:00-0500","filter1":["Brantford"],"additionDetails":[{"icon":"fas fa-building","text":"Senate and Board Chamber (OM206)","link":"https://wilfrid-laurier.zoom.us/j/93556356080"}]}
    ]}
    """#
    let events = try LaurierEventsFeed.parse(data: Data(payload.utf8))
    let zoom = try #require(events.first { $0.id == "wlu-zoom" })
    #expect(zoom.meetingURL?.absoluteString == "https://wilfrid-laurier.zoom.us/meeting/register/abc")
    #expect(zoom.meetingButtonTitle == "Register on Zoom")
    #expect(zoom.prefersMeetingLink)
    #expect(zoom.ticketURL?.host == "events.wlu.ca")
    let teams = try #require(events.first { $0.id == "wlu-teams" })
    #expect(teams.meetingURL?.host == "teams.microsoft.com")
    #expect(teams.meetingButtonTitle == "Join on Teams")
    let room = try #require(events.first { $0.id == "wlu-room" })
    #expect(room.meetingURL?.host == "wilfrid-laurier.zoom.us")
    #expect(room.meetingButtonTitle == "Join on Zoom")
    #expect(!room.prefersMeetingLink)
}

@Test func universityFeedLabelsTicketLinks() throws {
    let payload = #"""
    {"events":[
      {"id":"recital","title":"Laurier Student Recital","url":"https://events.wlu.ca/2026/dec/laurier-student-recital.html","startDate":"2026-12-04T12:00-0500","additionDetails":[{"icon":"fas fa-ticket-alt","text":"Reserve Tickets","link":"https://www.eventbrite.ca/e/1996111665726?aff=oddtdtcreator"}]},
      {"id":"orientation","title":"Orientation","url":"https://events.wlu.ca/2026/dec/gso.html","startDate":"2026-12-04T13:00-0500","additionDetails":[{"icon":"fas fa-ticket-alt","text":"Register now.","link":"https://navigator.wlu.ca/event/1"}]},
      {"id":"piano","title":"Piano Recital","url":"https://events.wlu.ca/2026/nov/piano.html","startDate":"2026-12-04T14:00-0500","additionDetails":[{"icon":"fas fa-ticket-alt","text":"Reserve Tickets","link":""}]}
    ]}
    """#
    let events = try LaurierEventsFeed.parse(data: Data(payload.utf8))
    let recital = try #require(events.first { $0.id == "wlu-recital" })
    #expect(recital.ticketURL?.host == "www.eventbrite.ca")
    #expect(recital.ticketButtonTitle == "Reserve Tickets")
    #expect(events.first { $0.id == "wlu-orientation" }?.ticketButtonTitle == "Register")
    let piano = try #require(events.first { $0.id == "wlu-piano" })
    #expect(piano.ticketURL == piano.source?.url)
    #expect(piano.ticketButtonTitle == nil)
}

@Test func endedEventsAndEventbriteSalesCloseRegistration() throws {
    let payload = #"""
    {"events":[
      {"id":"past","title":"Past Talk","url":"https://events.wlu.ca/2020/jan/talk.html","startDate":"2020-01-10T12:00-0500","endDate":"2020-01-10T13:00-0500"},
      {"id":"recital","title":"Recital","url":"https://events.wlu.ca/2099/dec/recital.html","startDate":"2099-12-04T12:00-0500","additionDetails":[{"icon":"fas fa-ticket-alt","text":"Reserve Tickets","link":"https://www.eventbrite.ca/e/1996111665726"}]}
    ]}
    """#
    let events = try LaurierEventsFeed.parse(data: Data(payload.utf8), now: ISO8601DateFormatter().date(from: "2019-12-01T12:00:00Z")!)
    #expect(try #require(events.first { $0.id == "wlu-past" }).isUpcoming() == false)
    let recital = try #require(events.first { $0.id == "wlu-recital" })
    #expect(recital.ticketAvailability == .unknown)

    let translations = #"{"Sales ended":"Sales ended"}"#
    #expect(LaurierEventsFeed.eventbriteSalesStatus(in: translations) == nil)
    #expect(LaurierEventsFeed.eventbriteSalesStatus(in: #""salesStatus":{"salesStatus":"on_sale","startSalesDate":null}"#) == "on_sale")

    var page = LaurierEventsFeed.PageDetails()
    page.fetchedAt = .now
    #expect(page.isStale(ticketURL: recital.ticketURL))
    page.ticketCheckedURL = recital.ticketURL
    page.ticketSalesStatus = "on_sale"
    #expect(!page.isStale(ticketURL: recital.ticketURL))
    #expect(page.isStale(at: .now.addingTimeInterval(7200), ticketURL: recital.ticketURL))
    page.ticketSalesStatus = "sales_ended"
    #expect(!page.isStale(at: .now.addingTimeInterval(7200), ticketURL: recital.ticketURL))
    #expect(LaurierEventsFeed.applying(page, to: recital).ticketAvailability == .closed)
    page.ticketSalesStatus = "sold_out"
    #expect(LaurierEventsFeed.applying(page, to: recital).ticketAvailability == .soldOut)
}

@Test func universityFeedRejectsInvalidEnvelope() {
    #expect(throws: (any Error).self) { try LaurierEventsFeed.parse(data: Data("<html>unavailable</html>".utf8)) }
}

@Test func universityDateOnlyMissingEndAndEntitiesArePreserved() throws {
    let payload = #"{"events":[{"id":"date-only","title":"Research &amp; Arts &#8212; Day","url":"https://events.wlu.ca/test","startDate":"2026-11-05","filter3":["Academics and Research","Arts and Culture"]}]}"#
    let event = try #require(LaurierEventsFeed.parse(data: Data(payload.utf8)).first)
    #expect(event.isAllDay)
    #expect(event.startDate == event.endDate)
    #expect(event.title == "Research & Arts — Day")
    #expect(event.categories == [.academic, .arts])
    #expect(event.venue.streetAddress.isEmpty)
}

@Test func universityLiveFeedWhenExplicitlyRequested() async throws {
    guard ProcessInfo.processInfo.environment["HAWKSTOP_TEST_LIVE_WLU"] == "1" else { return }
    let events = try await LaurierEventsFeed.fetch()
    #expect(!events.isEmpty)
    #expect(events.allSatisfy { $0.calendarBranch == .laurier })
    print("Live Laurier feed: \(events.count) mapped occurrences, \(events.filter { $0.remotePosterURL != nil }.count) with artwork")
}

@Test func laurierEventPageOmitsTheRelatedEventsWidget() {
    let html = #"""
    <div class="col-xs-12 col-sm-8 content-detail">
    <h1>Providing Feedback to Students</h1>
    <p>For teaching assistants, recognizing how and when to provide feedback.</p>
    <div class="mt-5 related-events desktop"><div class="section-title"><h2 class="title">Related Events</h2></div></div>
    </div>
    <div class="sidebar-detail"></div>
    """#
    let page = LaurierEventsFeed.parsePage(html, url: URL(string: "https://events.wlu.ca/2026/dec/aspire.html")!)
    #expect(page.description == "For teaching assistants, recognizing how and when to provide feedback.")
}

@Test func laurierRegisterButtonToZoomIsTheMeetingLink() {
    let html = #"""
    <div class="col-xs-12 col-sm-8 content-detail">
    <h1>Lazaridis MABE Information Session</h1>
    <p>Discover the MABE program.</p>
    <p><a class="call__action" href="https://zoom.us/webinar/register/9717894061022/WN_abc#/registration">Register to get your Zoom link</a></p>
    </div>
    <div class="sidebar-detail"></div>
    """#
    let page = LaurierEventsFeed.parsePage(html, url: URL(string: "https://events.wlu.ca/2026/dec/lazaridis-mabe-information-session.html")!)
    #expect(page.meetingURL?.host == "zoom.us")
    #expect(page.meetingURL?.path.contains("register") == true)
}

@Test func laurierRegisterByDateClosesRegistration() throws {
    let payload = #"""
    {"events":[{"id":"holiday","title":"Holiday Host","url":"https://events.wlu.ca/2026/nov/holiday-host.html",
      "startDate":"2026-12-01T23:59-0500","endDate":"2026-12-30T23:59-0500","allDay":"true",
      "additionDetails":[{"icon":"fas fa-building","text":"Various locations","link":""}],
      "filter1":["Waterloo","Brantford","Milton","Kitchener"]}]}
    """#
    let event = try #require(LaurierEventsFeed.parse(data: Data(payload.utf8), now: ISO8601DateFormatter().date(from: "2026-11-01T12:00:00Z")!).first)
    #expect(!event.venue.hasPhysicalLocation)
    let html = #"""
    <div class="col-xs-12 col-sm-8 content-detail"><h1>Holiday Host</h1><p>Spots are limited!</p>
    <div class="ewa-rteLine"><a class="call__action gold" href="https://wlu.ca1.qualtrics.com/jfe/form/SV_37y7TsJglFER6Ye">Register by November 20</a></div>
    </div><div class="sidebar-detail"></div>
    """#
    let page = LaurierEventsFeed.parsePage(html, url: event.source!.url)
    #expect(page.actionTitle == "Register by November 20")
    let closed = LaurierEventsFeed.applying(page, to: event)
    let deadline = try #require(closed.registrationClosesAt)
    #expect(deadline == ISO8601DateFormatter().date(from: "2026-11-21T05:00:00Z"))
    #expect(closed.ticketAvailability == .closed)
}

@Test func laurierDeadlineWithoutYearFallsBeforeTheEvent() {
    let january = ISO8601DateFormatter().date(from: "2027-01-15T15:00:00Z")!
    let deadline = LaurierEventsFeed.registrationDeadline(in: "Registration closes Dec. 20th", eventStart: january)
    #expect(deadline == ISO8601DateFormatter().date(from: "2026-12-21T05:00:00Z"))
    #expect(LaurierEventsFeed.registrationDeadline(in: "Register now", eventStart: january) == nil)
}

@Test func inactiveQualtricsFormIsClosed() {
    #expect(LaurierEventsFeed.isInactiveQualtrics(#"{"Message":"This survey is not currently active."}"#))
    #expect(!LaurierEventsFeed.isInactiveQualtrics("<form id='Questions'></form>"))
    var page = LaurierEventsFeed.PageDetails()
    page.actionURL = URL(string: "https://wlu.ca1.qualtrics.com/jfe/form/SV_1")
    page.actionTitle = "Register"
    page.formClosed = true
    let event = CampusEvent(id: "wlu-x", title: "X", subtitle: "", description: "", category: .campus, startDate: .now.addingTimeInterval(86400),
        endDate: .now.addingTimeInterval(90000), venue: CampusVenue(id: "v", name: "Bricker", streetAddress: "Bricker", city: "Waterloo"),
        buildingName: "Bricker", roomNumber: nil, organizer: Organizer(id: "o", name: "O", abbreviation: "O", department: "", campus: ""),
        attendeeCount: 0, priceLabel: "", ticketURL: nil, tags: [], hawkPoints: 0)
    #expect(LaurierEventsFeed.applying(page, to: event).ticketAvailability == .closed)
}

@Test func laurierEventPageAddsPosterWriteUpAndRegistration() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/laurier-event-page.html")
    let page = LaurierEventsFeed.parsePage(try String(contentsOf: url, encoding: .utf8),
        url: URL(string: "https://events.wlu.ca/2026/nov/lazaridis-mfin-waterloo-information-session.html")!)
    #expect(page.posterURL?.absoluteString == "https://events.wlu.ca/images/2026/lazaridis-mfin-information-session.png")
    #expect(page.actionURL?.host == "zoom.us")
    let text = try #require(page.description)
    #expect(text.hasPrefix("Discover the Lazaridis Master of Finance (MFin)"))
    #expect(text.contains("\n• Discover the MFin curriculum and career opportunities\n"))
    #expect(!text.contains("Register to get your Zoom link"))
    #expect(!text.contains("<"))
}
