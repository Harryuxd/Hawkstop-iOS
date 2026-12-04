import SwiftUI
import HawkstopKit

private enum EventNotice: String, Identifiable {
    case registration
    var id: Self { self }
    var title: String {
        switch self {
        case .registration: "You’re exploring a demo"
        }
    }
    var message: String {
        switch self {
        case .registration: "Registration will open here once live events are connected. No RSVP has been made."
        }
    }
}

struct EventDetailSheet: View {
    @Environment(EventStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.eventSheet) private var sheet
    @Environment(VenueMapStore.self) private var maps
    @Environment(\.openURL) private var openURL
    @ScaledMetric(relativeTo: .caption) private var quickActionHeight = 80
    @ScaledMetric(relativeTo: .headline) private var registrationHeight = 56
    @State private var notice: EventNotice?
    @State private var streak = StreakStore.shared
    @State private var justClaimed = false
    @State private var sharingEvent: CampusEvent?
    @State private var selectedHost: Organizer?
    @State private var openedEvent: CampusEvent?
    @State private var viewingPoster = false
    @State private var addingToCalendar = false
    @State private var calendarSaved = false
    @State private var titleScrolledAway = false
    @State private var barBottom: CGFloat = 0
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
                DetailHeroArtwork { EventPoster(event: event, maxPixelSize: 1200) }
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
                    if LaurierPlaces.resolve(event.venue, hints: [event.buildingName, event.roomNumber ?? ""]).hasPhysicalLocation {
                        VStack(alignment: .leading, spacing: 14) {
                            Text("Location").font(.openSans(.headline)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
                            EventDetailMetadata(event: event)
                        }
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
                DetailBarBackdrop(barBottom: barBottom) { EventDetailBackdrop(event: event) }
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .top) { toolbar }
        .overlay(alignment: .bottom) {
            HStack(spacing: 12) {
                floatingRegistration
                floatingSave
            }
            .padding(.horizontal, 24).padding(.bottom, 18 + sheet.bottomInset)
        }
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
                                        .foregroundStyle(.white)
                                }
                                .tint(.white)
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
        DetailSheetToolbar(title: event.title, showsTitle: titleScrolledAway, closeLabel: isPushed ? "Back" : "Close event") {
            if sheet.isPresented && !isPushed { sheet.close() } else { dismiss() }
        } share: {
            Button { sharingEvent = event } label: { DetailShareLabel() }
        }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("detail")).maxY } action: { barBottom = $0 }
    }

    private var showsClaim: Bool {
        event.authoredDetails == nil && event.calendarBranch != .athletics && (event.isUpcoming() || hasClaimed)
    }
    private var hasClaimed: Bool { streak.hasClaimed(eventID: event.id) }
    private var claimLimitReached: Bool { !hasClaimed && streak.eventClaimsToday >= StreakStore.dailyEventClaimLimit }

    private static let quickActionWidth: CGFloat = 108

    private var quickActions: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HawkstopGlassGroup {
                HStack(spacing: 10) {
                    if showsClaim { claimPointsAction }
                    quickAction("Directions", symbol: "location.fill") { openDirections() }
                    quickAction(calendarSaved ? "Added to Cal" : "Add to Cal", symbol: calendarSaved ? "calendar.badge.checkmark" : "calendar.badge.plus") { addingToCalendar = true }
                }.padding(.vertical, 6)
            }
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .padding(.horizontal, -24)
        .contentMargins(.horizontal, 24, for: .scrollContent)
    }

    @ViewBuilder private var claimPointsAction: some View {
        Button {
            guard !hasClaimed, !claimLimitReached, event.isUpcoming() else { return }
            switch streak.claimEventPoints(eventID: event.id, title: event.title) {
            case .claimed(let amount):
                justClaimed = true
                store.showToast("+\(amount) Hawk Points", symbol: "checkmark.circle.fill")
            case .alreadyClaimed, .dailyLimitReached:
                break
            }
        } label: {
            Group {
                if claimTileClaimable {
                    HStack(spacing: 6) {
                        HawkCoin(size: 30, relativeTo: .title3)
                        Text(claimLabel).font(.openSans(.title3, weight: .bold)).lineLimit(1)
                    }
                } else {
                    VStack(spacing: 6) {
                        HawkCoin(size: 24, relativeTo: .subheadline)
                        HStack(spacing: 3) {
                            if hasClaimed {
                                FASymbol("checkmark").font(.openSans(.subheadline, weight: .semibold))
                            }
                            Text(claimLabel).font(.openSans(.subheadline, weight: .semibold)).lineLimit(1)
                        }
                    }
                }
            }.frame(width: Self.quickActionWidth).foregroundStyle(.white)
        }
        .buttonStyle(SizedGlassButtonStyle(height: quickActionHeight, cornerRadius: 12,
            tint: claimTileClaimable ? HawkstopColors.orange : .white,
            prominent: claimTileClaimable, neutral: !claimTileClaimable))
        .disabled(hasClaimed || claimLimitReached)
        .sensoryFeedback(.success, trigger: justClaimed)
        .accessibilityLabel(claimAccessibilityLabel)
        .accessibilityHint(claimLimitReached ? "You can claim points from \(StreakStore.dailyEventClaimLimit) events a day. Come back tomorrow." : "")
    }

    private var claimTileClaimable: Bool { !hasClaimed && !claimLimitReached }

    private var claimLabel: String {
        if hasClaimed { return "Claimed" }
        if claimLimitReached { return "Limit reached" }
        return "+\(StreakStore.eventClaimPoints)"
    }

    private var claimAccessibilityLabel: String {
        if hasClaimed { return "\(StreakStore.eventClaimPoints) Hawk Points claimed" }
        if claimLimitReached { return "Daily points limit reached" }
        return "Claim \(StreakStore.eventClaimPoints) Hawk Points"
    }

    private func quickAction(_ title: String, symbol: String, selected: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                FASymbol(symbol).font(.openSans(.title3))
                Text(title).font(.openSans(.subheadline, weight: .semibold)).lineLimit(1)
            }.frame(width: Self.quickActionWidth)
        }
        .buttonStyle(SizedGlassButtonStyle(height: quickActionHeight, cornerRadius: 12, tint: .white, neutral: true))
        .accessibilityLabel(title)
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
                    }.frame(width: 26, height: 26)
                        .organizerLogoCrop(for: event.isCollaboration || event.source == nil ? nil : event)
                    HStack(alignment: .top, spacing: 4) {
                        Text(host.organizer.name)
                            .font(.openSans(.subheadline, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85))
                            .multilineTextAlignment(.leading)
                            .layoutPriority(1)
                        // A hidden line of the name's font gives the chevron the first line's exact height to centre in.
                        Text("A").font(.openSans(.subheadline, weight: .medium)).hidden()
                            .overlay {
                                FASymbol("chevron.right")
                                    .font(.openSans(.caption2))
                                    .foregroundStyle(.white.opacity(0.4))
                                    .fixedSize()
                            }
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
            HStack(spacing: 8) {
                EventWeatherBadge(event: event, hasForecast: $hasForecast)
                TrendingSavesBadge(eventID: event.id)
            }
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
            let department = event.organizer.department.trimmingCharacters(in: .whitespacesAndNewlines)
            if !department.isEmpty, department.caseInsensitiveCompare(event.hostSummary) != .orderedSame {
                Text(department).font(.openSans(.subheadline)).foregroundStyle(.white.opacity(0.65))
            }
            if !event.organizer.campus.isEmpty {
                Label(event.organizer.campus, symbol: "building.2").font(.openSans(.subheadline)).foregroundStyle(.white.opacity(0.65))
            }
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
    private var eventEnded: Bool { !event.isUpcoming() }

    private var registrationIsClosed: Bool {
        eventEnded || (event.authoredDetails == nil && !event.ticketAvailability.canRegister)
    }

    private var registrationButtonTitle: String {
        if eventEnded { return "Event ended" }
        if event.authoredDetails != nil { return event.ticketURL != nil ? "Register" : "Add to Calendar" }
        switch event.ticketAvailability {
        case .closed: return "Registration closed"
        case .soldOut: return "Sold out"
        case .reserved: return "Tickets reserved"
        case .open, .unknown: break
        }
        if event.prefersMeetingLink, let title = event.meetingButtonTitle { return title }
        if event.calendarBranch != .studentsUnion { return event.ticketButtonTitle ?? "View event" }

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
                } else if event.usesEventbrite && !registrationIsClosed {
                    // Eventbrite orange disappears against Laurier gold without its own backing.
                    Image("eventbrite-logo").resizable().scaledToFit().frame(height: 15)
                        .frame(width: 28, height: 28)
                        .background(.white, in: Circle())
                        .accessibilityHidden(true)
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
        .disabled(registrationIsClosed)
        .accessibilityHint(registrationHint)
    }

    private var floatingSave: some View {
        Button { store.toggleSave(event) } label: {
            FASymbol(isSaved ? "bookmark.fill" : "bookmark")
                .font(.system(size: 20, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: registrationHeight)
        }
        .buttonStyle(SizedGlassButtonStyle(height: registrationHeight, cornerRadius: registrationHeight / 2, tint: .white, neutral: true))
        .accessibilityLabel(isSaved ? "Saved" : "Save")
        .accessibilityAddTraits(isSaved ? .isSelected : [])
    }

    private var registrationHint: String {
        if eventEnded { return "This event has already ended" }
        if addsToCalendar { return "Adds this event to your calendar" }
        switch event.ticketAvailability {
        case .closed: return event.calendarBranch == .studentsUnion ? "Online sales are currently closed" : "Registration for this event has closed"
        case .soldOut: return "Tickets are sold out"
        case .reserved: return "All tickets are reserved"
        case .open, .unknown:
            if event.prefersMeetingLink { return "Opens the online meeting link" }
            if event.ticketButtonTitle != nil { return "Opens the ticket or registration page" }
            return "Opens the organizer’s original listing and current ticket availability"
        }
    }

    private var addsToCalendar: Bool { event.authoredDetails != nil && event.ticketURL == nil && !eventEnded }

    private func openDirections() {
        maps.openDirections(to: event.venue)
    }
}

#Preview {
    EventDetailSheet(event: MockEventsStore.events()[0])
        .environment(EventStore()).environment(VenueMapStore()).preferredColorScheme(.dark)
}
