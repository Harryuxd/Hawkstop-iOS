import SwiftUI
import HawkstopKit

private enum EventNotice: String, Identifiable {
    case registration, points
    var id: Self { self }
    var title: String {
        switch self {
        case .registration: "You’re exploring a demo"
        case .points: "Hawk Points"
        }
    }
    var message: String {
        switch self {
        case .registration: "Registration will open here once live events are connected. No RSVP has been made."
        case .points: "This demo event shows how Hawk Points will appear. Points aren’t being awarded yet."
        }
    }
}

struct EventDetailSheet: View {
    @Environment(EventStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.eventSheet) private var sheet
    @Environment(VenueMapStore.self) private var maps
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ScaledMetric(relativeTo: .caption) private var quickActionHeight = 66
    @ScaledMetric(relativeTo: .headline) private var registrationHeight = 56
    @State private var notice: EventNotice?
    @State private var sharingEvent: CampusEvent?
    @State private var selectedHost: Organizer?
    @State private var openedEvent: CampusEvent?
    @State private var viewingPoster = false
    @State private var addingToCalendar = false
    @State private var calendarSaved = false
    @State private var titleScrolledAway = false
    @State private var barBottom: CGFloat = 0
    private static let barMaskOverscan: CGFloat = 200
    /// Pushed from an organizer page inside the sheet: leads with Back instead of Close.
    var isPushed = false
    @State private var hasForecast = false
    @State private var event: CampusEvent

    init(event: CampusEvent, isPushed: Bool = false) {
        _event = State(initialValue: event)
        self.isPushed = isPushed
    }

    private var isSaved: Bool { store.savedIDs.contains(event.id) }
    private func committee(for host: EventHost) -> [OrganizerMember] { store.organizerProfiles[host.id]?.profile.members ?? [] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                GeometryReader { geometry in
                    // Held at rest while the sheet moves: the live value wobbles a few points mid-drag and would resize the poster.
                    let offset = sheet.isMoving ? sheet.topInset : geometry.frame(in: .named("detail")).minY
                    EventPoster(event: event, maxPixelSize: 1200)
                        // The status bar overlap shrinks as the sheet is dragged down; respecting it would slide the artwork mid-drag.
                        .ignoresSafeArea()
                        .frame(width: geometry.size.width, height: 370 + (reduceMotion ? 0 : max(offset, 0)))
                        .blur(radius: reduceMotion ? 0 : min(max(-offset * 0.08, 0), 30))
                        .overlay(alignment: .top) {
                            if !reduceTransparency { HeroEdgeBlur(top: true).frame(height: 120) }
                        }
                        .overlay(alignment: .bottom) {
                            if !reduceTransparency { HeroEdgeBlur(top: false).frame(height: 190) }
                        }
                        // Contain both edge effects before feathering into the sheet backdrop.
                        .clipped()
                        .mask {
                            VStack(spacing: 0) {
                                LinearGradient(
                                    stops: [
                                        .init(color: .clear, location: 0),
                                        .init(color: .white.opacity(0.6), location: 0.55),
                                        .init(color: .white, location: 1)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                                .frame(height: 80)
                                Color.white
                                LinearGradient(
                                    stops: [
                                        .init(color: .white, location: 0),
                                        .init(color: .white.opacity(0.65), location: 0.35),
                                        .init(color: .white.opacity(0.2), location: 0.72),
                                        .init(color: .clear, location: 0.96),
                                        .init(color: .clear, location: 1)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                                .frame(height: 150)
                            }
                        }
                        .offset(y: reduceMotion ? 0 : -max(offset, 0))
                }
                .frame(height: 330)
                .contentShape(Rectangle())
                .onTapGesture { if event.remotePosterURL != nil { viewingPoster = true } }
                .accessibilityElement()
                .accessibilityLabel("Poster for \(event.title)")
                .accessibilityAddTraits(event.remotePosterURL != nil ? .isButton : [])
                .accessibilityHint(event.remotePosterURL != nil ? "Opens the full poster" : "")
                VStack(alignment: .leading, spacing: 26) {
                    eventHeading
                    quickActions
                    EventTagList(tags: event.displayTags)
                    eventInformation
                    if let details = event.authoredDetails { authoredInformation(details) }
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Location").font(.openSans(.headline)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
                        EventDetailMetadata(event: event)
                    }
                    Label(sourceNotice, symbol: "info.circle")
                        .font(.openSans(.caption)).foregroundStyle(.white.opacity(0.65))
                    if hasForecast { WeatherAttributionRow() }
                }.padding(.horizontal, 24).padding(.bottom, 110)
            }
            .padding(.top, sheet.topInset)
            .eventSheetScroll()
        }
        .task(id: event.id) {
            event = await store.details(for: event)
            for host in event.hosts {
                guard !Task.isCancelled else { return }
                await store.loadOrganizer(host.organizer)
            }
        }
        .font(.openSans(.body))
        .coordinateSpace(name: "detail")
        .scrollIndicators(.hidden)
        .background { EventDetailBackdrop(event: event) }
        .overlay(alignment: .top) {
            // The same backdrop as the page, cut to the bar, so the bar reads as part of the sheet.
            if titleScrolledAway {
                EventDetailBackdrop(event: event)
                    .mask(alignment: .top) {
                        // Reaches up past the safe area so nothing scrolls visibly behind the status bar.
                        VStack(spacing: 0) {
                            Color.black.frame(height: Self.barMaskOverscan + barBottom)
                            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 28)
                        }
                        .offset(y: -Self.barMaskOverscan)
                    }
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .top) { toolbar }
        .overlay(alignment: .bottom) { floatingRegistration }
        .appToast(bottomPadding: 110)
        .alert(item: $notice) { item in
            Alert(title: Text(item.title), message: Text(item.message), dismissButton: .default(Text("Got it")))
        }
        .sheet(item: $sharingEvent) { EventShareSheet(event: $0) }
        .sheet(isPresented: $addingToCalendar) {
            AddToCalendarSheet(event: event) { saved in
                calendarSaved = saved
                addingToCalendar = false
            }
        }
        .sheet(isPresented: $viewingPoster) { PosterViewer(event: event) }
        .overlay {
            // Organizer pages slide in over the event inside the same sheet rather than stacking another sheet.
            // The event itself stays outside any navigation stack, whose live safe area would shift it during drag-to-dismiss.
            if let host = selectedHost {
                NavigationStack {
                    CategoryClubDetailView(type: .club(host)) { openedEvent = $0 }
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button { withAnimation(.snappy) { selectedHost = nil } } label: {
                                    Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold))
                                }
                                .accessibilityLabel("Back to event")
                            }
                        }
                        .navigationDestination(item: $openedEvent) { EventDetailSheet(event: $0, isPushed: true) }
                }
                .transition(.move(edge: .trailing))
            }
        }
        // The cover pads for the status bar and home indicator itself; a navigation stack would add them again.
        .ignoresSafeArea(.container, edges: isPushed ? .vertical : [])
        .toolbar(.hidden, for: .navigationBar)
        .presentationDragIndicator(.hidden)
        .sensoryFeedback(.selection, trigger: isSaved)
        .preferredColorScheme(.dark)
        .environment(\.colorScheme, .dark)
    }

    private var toolbar: some View {
        HawkstopGlassGroup {
            HStack {
                Button { if sheet.isPresented && !isPushed { sheet.close() } else { dismiss() } } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 28, height: 32)
                }
                .hawkstopGlassButton(shape: .circle)
                .accessibilityLabel(isPushed ? "Back" : "Close event")
                Spacer(minLength: 12)
                if titleScrolledAway {
                    Text(event.title).font(.openSans(.headline, weight: .semibold)).foregroundStyle(.white)
                        .lineLimit(1)
                        .transition(.opacity.combined(with: .offset(y: 6)))
                        .accessibilityHidden(true)
                }
                Spacer(minLength: 12)
                Button { sharingEvent = event } label: {
                    Label("Share", symbol: "square.and.arrow.up").font(.openSans(.subheadline, weight: .semibold)).frame(minHeight: 32)
                }.hawkstopGlassButton()
            }
        }
        .padding(.horizontal, 20).padding(.top, max(sheet.topInset - 6, 8))
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("detail")).maxY } action: { barBottom = $0 }
    }

    private var quickActions: some View {
        HawkstopGlassGroup {
            HStack(spacing: 10) {
                if event.hawkPoints > 0 {
                    quickAction("Hawk Points", symbol: "sparkles") { notice = .points }
                }
                quickAction(isSaved ? "Saved" : "Save", symbol: isSaved ? "bookmark.fill" : "bookmark", selected: isSaved) { store.toggleSave(event) }
                quickAction("Directions", symbol: "location.fill") { openDirections() }
                quickAction(calendarSaved ? "Added to Cal" : "Add to Cal", symbol: calendarSaved ? "calendar.badge.checkmark" : "calendar.badge.plus") { addingToCalendar = true }
            }.padding(.vertical, 6)
        }
    }

    private func quickAction(_ title: String, symbol: String, selected: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                if title == "Hawk Points" {
                    HStack(spacing: 3) {
                        Text("+\(event.hawkPoints)")
                        FASymbol(symbol)
                    }.font(.openSans(.title3))
                } else {
                    FASymbol(symbol).font(.openSans(.title3))
                }
                Text(title).font(.openSans(.footnote, weight: .semibold))
            }.frame(maxWidth: .infinity)
        }
        .buttonStyle(SizedGlassButtonStyle(height: quickActionHeight, cornerRadius: 12, tint: .white, neutral: true))
        .accessibilityLabel(title == "Hawk Points" ? "\(event.hawkPoints) Hawk Points, demo" : title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var organizerCard: some View {
        if event.isCollaboration {
            VStack(alignment: .leading, spacing: 10) {
                Text("Hosted by").font(.openSans(.caption, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                    .accessibilityAddTraits(.isHeader)
                ForEach(event.hosts) { host in hostRow(host) }
            }
        } else if let host = event.hosts.first {
            hostRow(host)
        }
    }

    private func hostRow(_ host: EventHost) -> some View {
        let following = store.followedIDs.contains(host.id)
        return HStack(spacing: 10) {
            Button {
                withAnimation(.snappy) { selectedHost = host.organizer }
            } label: {
                HStack(spacing: 8) {
                    Group {
                        if event.isCollaboration {
                            RemoteTeamLogo(url: host.logoURL, fallback: event.calendarBranch.asset)
                        } else if event.source != nil {
                            EventOrganizerLogo(event: event)
                        } else {
                            Text(host.organizer.abbreviation).font(.openSans(.caption, weight: .bold))
                        }
                    }.frame(width: 26, height: 26).clipShape(Circle())
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(host.organizer.name)
                            .font(.openSans(.subheadline, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85))
                            .multilineTextAlignment(.leading)
                            .layoutPriority(1)
                        FASymbol("chevron.right")
                            .font(.openSans(.caption2))
                            .foregroundStyle(.white.opacity(0.4))
                            .alignmentGuide(.firstTextBaseline) { $0.height * 0.72 }
                            .fixedSize()
                    }
                    .layoutPriority(1)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .layoutPriority(1)

            Button { store.toggleFollow(host.organizer) } label: {
                Text(following ? "Following" : "Follow").font(.openSans(.subheadline, weight: .semibold)).frame(minHeight: 30)
            }.buttonStyle(DetailFollowButtonStyle())
                .fixedSize()
                .accessibilityLabel("\(following ? "Unfollow" : "Follow") \(host.organizer.name)")
        }
    }

    private var eventHeading: some View {
        let titleThreshold = sheet.topInset + 36
        return VStack(alignment: .leading, spacing: 16) {
            EventWeatherBadge(event: event, hasForecast: $hasForecast)
            Text(event.title).font(.openSans(.largeTitle, weight: .semibold))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: Bool.self) { $0.frame(in: .named("detail")).maxY < titleThreshold } action: { away in
                    withAnimation(.snappy(duration: 0.25)) { titleScrolledAway = away }
                }
            organizerCard
            EventDetailFacts(event: event).padding(.top, 8)
            if event.attendeeCount > 0 { AvatarStack(count: event.attendeeCount) }
        }
    }

    private var eventInformation: some View {
        VStack(alignment: .leading, spacing: 24) {
            aboutSection
            if event.authoredDetails == nil {
                Divider().overlay(.white.opacity(0.12))
                contactSection
            }
        }.detailPanel()
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("About Event").font(.openSans(.headline)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
            if store.loadingDetailIDs.contains(event.id), event.description.isEmpty || event.description == RubricEventsFeed.placeholderDescription {
                ParagraphSkeleton()
            } else if event.authoredDetails != nil {
                AuthoredDescription(text: event.description).foregroundStyle(.white.opacity(0.88)).tint(.white)
            } else {
                Text(Self.linkified(event.description)).font(.openSans(.body)).lineSpacing(6).foregroundStyle(.white.opacity(0.88))
                    .tint(.white).textSelection(.enabled)
            }
        }
    }

    /// Web addresses and emails in the description become underlined, tappable links.
    private static func linkified(_ text: String) -> AttributedString {
        var result = AttributedString(text)
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return result }
        for match in detector.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let url = match.url, let range = Range(match.range, in: text),
                  let start = AttributedString.Index(range.lowerBound, within: result),
                  let end = AttributedString.Index(range.upperBound, within: result) else { continue }
            result[start..<end].link = url
            result[start..<end].underlineStyle = .single
            result[start..<end].foregroundColor = .white
        }
        return result
    }

    private var contactSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Contact").font(.openSans(.headline)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
            Text(event.hostSummary).font(.openSans(.subheadline, weight: .semibold)).foregroundStyle(.white)
            Text(event.organizer.department).font(.openSans(.subheadline)).foregroundStyle(.white.opacity(0.65))
            Label(event.organizer.campus, symbol: "building.2").font(.openSans(.subheadline)).foregroundStyle(.white.opacity(0.65))
            if let source = event.source, !source.contactEmail.isEmpty,
               let url = URL(string: "mailto:\(source.contactEmail)") {
                Link(source.contactEmail, destination: url)
                    .font(.openSans(.subheadline))
                    .tint(HawkstopColors.laurierGold)
            } else {
                Text(event.hosts.allSatisfy({ committee(for: $0).isEmpty }) ? "See the original listing for organizer contact details." : "Reach out to a committee member below.")
                    .font(.openSans(.subheadline)).foregroundStyle(.white.opacity(0.65))
            }
            ForEach(event.hosts) { host in
                let members = committee(for: host)
                if !members.isEmpty {
                    CommitteeList(members: members, title: event.isCollaboration ? "\(host.organizer.name) committee" : "Committee",
                        primary: .white, secondary: .white.opacity(0.65), avatarFill: .white.opacity(0.1))
                        .padding(.top, 6)
                }
            }
        }
    }

    private func authoredInformation(_ details: EventDraft) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(details.campuses.joined(separator: " · "), systemImage: "building.2")
            Label(details.audience, systemImage: "person.2")
            if let credit = details.pexelsPhoto {
                Link("Photo by " + credit.photographer + " on Pexels", destination: credit.photoURL)
                    .font(.openSans(.caption))
            }
            if !details.whatToBring.isEmpty {
                Text("What to Bring").font(.openSans(.headline))
                AuthoredDescription(text: details.whatToBring)
            }
            if details.attendance.contains(.virtual), let url = EventDraft.webURL(details.virtualLink) {
                Link(destination: url) { Label("Join Online", systemImage: "video") }
            }
            if let url = EventDraft.webURL(details.instagramLink) {
                Link(destination: url) { Label("Instagram Post", systemImage: "arrow.up.right.square") }
            }
        }.foregroundStyle(.white).padding(20).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 24))
    }

    private var sourceNotice: String {
        if event.authoredDetails != nil { return "Created on this iPhone · " + event.calendarBranch.title }
        guard let source = event.source else { return "Demo event" }
        return "Source: \(event.calendarBranch.title) · Updated \(source.importedAt). Check the original listing for updates."
    }
    private var registrationIsClosed: Bool {
        event.authoredDetails == nil && event.calendarBranch == .studentsUnion && !event.ticketAvailability.canRegister
    }

    private var registrationButtonTitle: String {
        if event.authoredDetails != nil { return event.ticketURL != nil ? "Register" : "Add to Calendar" }
        if event.prefersMeetingLink, let title = event.meetingButtonTitle { return title }
        if event.calendarBranch != .studentsUnion { return "View event" }
        switch event.ticketAvailability {
        case .closed: return "Registration closed"
        case .soldOut: return "Sold out"
        case .reserved: return "Tickets reserved"
        case .open, .unknown: break
        }

        let trimmed = event.priceLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        if lower.isEmpty || lower.contains("free") || lower == "$0" || lower == "$0.00" {
            return "Register for free"
        }
        if trimmed.starts(with: "$") {
            return "Register \(trimmed)"
        } else if Double(trimmed) != nil {
            return "Register $\(trimmed)"
        } else {
            return "Register \(trimmed)"
        }
    }

    private var floatingRegistration: some View {
        Button {
            if event.authoredDetails != nil {
                if let url = event.ticketURL { openURL(url) } else { addingToCalendar = true }
                return
            }
            store.register(for: event)
            let destination = (event.prefersMeetingLink ? event.meetingURL : nil) ?? event.ticketURL ?? event.source?.url
            if let url = destination { openURL(url) } else { notice = .registration }
        } label: {
            HStack(spacing: 10) {
                if event.prefersMeetingLink {
                    FASymbol("video.fill").font(.system(size: 18, weight: .semibold))
                } else {
                    FAIcon(addsToCalendar ? .calendarPlus : (registrationIsClosed ? .lock : .ticket), size: 18)
                }
                Text(registrationButtonTitle)
                if !addsToCalendar && !registrationIsClosed {
                    FASymbol("arrow.up.right")
                        .font(.openSans(.subheadline, weight: .semibold))
                }
            }
            .font(.openSans(.headline, weight: .bold))
            .padding(.horizontal, 30)
        }
        .buttonStyle(SizedGlassButtonStyle(height: registrationHeight, cornerRadius: registrationHeight / 2, tint: registrationIsClosed ? .white : HawkstopColors.laurierGold, prominent: !registrationIsClosed, neutral: registrationIsClosed))
        .shadow(color: registrationIsClosed ? .clear : HawkstopColors.laurierGold.opacity(0.22), radius: 24, y: 8)
        .padding(.horizontal, 24).padding(.bottom, 18 + sheet.bottomInset)
        .disabled(registrationIsClosed)
        .accessibilityHint(registrationHint)
    }

    private var registrationHint: String {
        if addsToCalendar { return "Adds this event to your calendar" }
        switch event.ticketAvailability {
        case .closed: return "Online sales are currently closed"
        case .soldOut: return "Tickets are sold out"
        case .reserved: return "All tickets are reserved"
        case .open, .unknown:
            if event.prefersMeetingLink { return "Opens the online meeting link" }
            return "Opens the organizer’s original listing and current ticket availability"
        }
    }

    private var addsToCalendar: Bool { event.authoredDetails != nil && event.ticketURL == nil }

    private func openDirections() {
        maps.openDirections(to: event.venue)
    }
}

#Preview {
    EventDetailSheet(event: MockEventsStore.events()[0])
        .environment(EventStore()).environment(VenueMapStore()).preferredColorScheme(.dark)
}
