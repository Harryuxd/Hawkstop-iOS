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
    @Environment(\.inEventSheetStack) private var inStack
    @Environment(VenueMapStore.self) private var maps
    @Environment(\.openURL) private var openURL
    @ScaledMetric(relativeTo: .caption) private var quickActionHeight = 76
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
    @State private var reporting = false
    @State private var titleScrolledAway = false
    @State private var barBottom: CGFloat = 0
    /// Pushed from an organizer page inside the sheet: leads with Back instead of Close.
    var isPushed = false
    @State private var hasForecast = false
    @State private var event: CampusEvent
    @State private var similarEvents: [CampusEvent] = []
    @State private var similarEvent: CampusEvent?
    /// The organizer page has pushed another page, so the edge swipe belongs to the stack's own back swipe.
    @State private var hostPageCovered = false
    @State private var bucketItem: BucketItem?
    @State private var checkInCelebration: Int?
    /// Set when this sheet slides in over another event's sheet, which Back returns to.
    var onBack: (() -> Void)?

    init(event: CampusEvent, isPushed: Bool = false, onBack: (() -> Void)? = nil) {
        _event = State(initialValue: event)
        self.isPushed = isPushed
        self.onBack = onBack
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
                    let bucketItems = BucketEventMatcher.shared.items(for: event, in: .shared)
                    if !bucketItems.isEmpty {
                        EventBucketItems(items: bucketItems) { bucketItem = $0 }
                    }
                    eventInformation
                    if let details = event.authoredDetails { authoredInformation(details) }
                    if event.mapVenue.hasPhysicalLocation {
                        VStack(alignment: .leading, spacing: 14) {
                            Text("Location").font(.appFont(.headline)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
                            EventDetailMetadata(event: event)
                        }
                    }
                    if !similarEvents.isEmpty { similarSection }
                    Label(sourceNotice, symbol: "info.circle")
                        .font(.appFont(.caption)).foregroundStyle(.white.opacity(0.65))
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
        .task(id: event.id) {
            let base = event, pool = store.index.upcoming
            similarEvents = await Task.detached(priority: .utility) { EventBrowsing.similar(to: base, in: pool) }.value
        }
        .font(.appFont(.body))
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
                // With nothing to sign up for, saving is the one thing to do, so it takes the whole capsule.
                if needsSignUp {
                    floatingRegistration
                    floatingSave
                } else {
                    floatingSaveCapsule
                }
            }
            .padding(.horizontal, 24).padding(.bottom, 18 + sheet.bottomInset)
        }
        .overlay {
            if let points = checkInCelebration {
                CheckInCelebration(points: points) { withAnimation(.easeOut(duration: 0.25)) { checkInCelebration = nil } }
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .appToast(topPadding: max(barBottom, sheet.topInset) + 8)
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
        .fullScreenCover(item: $bucketItem) { item in
            FullScreenEventSheet { BucketDetailSheet(item: item, store: .shared) }
        }
        .sheet(isPresented: $reporting) {
            ReportEventSheet(event: event) { store.showToast("Thanks — we’ll review this event", symbol: "checkmark.circle.fill") }
        }
        .modifier(EdgeSwipeBack(isEnabled: onBack != nil) { onBack?() })
        .overlay(alignment: .leading) {
            if onBack == nil && !isPushed && sheet.isPresented {
                EdgeSwipeStrip(onChanged: sheet.onSwipe, onEnded: sheet.onSwipeEnd)
            }
        }
        .modifier(StackPushes(isEnabled: inStack, event: event, host: $selectedHost, similar: $similarEvent))
        .overlay {
            // Organizer pages slide in over the event inside the same sheet rather than stacking another sheet.
            // The event itself stays outside any navigation stack, whose live safe area would shift it during drag-to-dismiss.
            // Once inside that stack, later pages push onto it: SwiftUI can't navigate a stack nested in another.
            if !inStack, let host = selectedHost {
                NavigationStack {
                    CategoryClubDetailView(type: .club(host), backdropEvent: event) { openedEvent = $0 }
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
                        .background(BackSwipeEnabler())
                        .onAppear { hostPageCovered = false }
                        .onDisappear { hostPageCovered = true }
                }
                .environment(\.inEventSheetStack, true)
                .modifier(EdgeSwipeBack(isEnabled: !hostPageCovered) { withAnimation(.snappy) { selectedHost = nil } })
                .transition(.move(edge: .trailing))
            }
        }
        .overlay {
            if !inStack, let similarEvent {
                EventDetailSheet(event: similarEvent, isPushed: true) { withAnimation(.snappy) { self.similarEvent = nil } }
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
            if let onBack { onBack() } else if sheet.isPresented && !isPushed { sheet.close() } else { dismiss() }
        } share: {
            Button { sharingEvent = event } label: { DetailShareLabel() }
        }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("detail")).maxY } action: { barBottom = $0 }
    }

    /// Three rows per column, scrolling sideways a column at a time.
    private var similarSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Similar events").font(.appFont(.headline)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(rows: Array(repeating: GridItem(.fixed(110), spacing: 16, alignment: .top), count: min(3, similarEvents.count)), alignment: .top, spacing: 20) {
                    ForEach(similarEvents) { similar in
                        OrganizerEventRow(event: similar, showsTags: true) { withAnimation(.snappy) { similarEvent = similar } }
                            .containerRelativeFrame(.horizontal) { width, _ in similarEvents.count > 3 ? width - 72 : width - 48 }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .edgeToEdgeRow(inset: 24)
        }
    }

    private var showsClaim: Bool {
        event.authoredDetails == nil && event.calendarBranch != .athletics && (event.isUpcoming() || hasClaimed)
    }
    private var hasClaimed: Bool { streak.hasClaimed(eventID: event.id) }
    private var claimLimitReached: Bool { !hasClaimed && streak.eventClaimsToday >= StreakStore.dailyEventClaimLimit }

    /// Luma-style action row: equal-width flat tiles that fill the row, the claimable points tile as the one filled primary.
    /// Tiles keep a roomy fixed width and scroll edge to edge, unclipped by the page margins.
    private static let quickActionWidth: CGFloat = 104

    private var quickActions: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                if EventCheckInTile.isShown(for: event, streak: streak) {
                    EventCheckInTile(event: event, width: Self.quickActionWidth, height: quickActionHeight) { points in
                        withAnimation(.snappy) { checkInCelebration = points }
                    }
                }
                if showsClaim { claimPointsAction }
                if event.mapVenue.hasPhysicalLocation {
                    quickAction("Directions", symbol: "location.fill") { openDirections() }
                }
                quickAction(calendarSaved ? "Added to Cal" : "Add to Cal", symbol: calendarSaved ? "calendar.badge.checkmark" : "calendar.badge.plus",
                    selected: calendarSaved) { addingToCalendar = true }
                moreMenu
            }
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .scrollClipDisabled()
        .padding(.horizontal, -24)
        .contentMargins(.horizontal, 24, for: .scrollContent)
    }

    private var moreMenu: some View {
        Menu {
            if showsListingButton, let url = event.ticketURL ?? event.source?.url {
                Button { openURL(url) } label: { Label("Open in Browser", systemImage: "safari") }
            }
            Button { sharingEvent = event } label: { Label("Share Event", systemImage: "square.and.arrow.up") }
            Divider()
            Button(role: .destructive) { reporting = true } label: {
                // Menus drop SwiftUI tints, so the flag is pre-colored to match the red title.
                Label { Text("Report Event") } icon: {
                    Image(uiImage: UIImage(systemName: "flag")!.withTintColor(.systemRed, renderingMode: .alwaysOriginal))
                }
            }
        } label: {
            tileLabel("More", symbol: "ellipsis")
        }
        .buttonStyle(QuickTileStyle(height: quickActionHeight))
        .accessibilityLabel("More actions")
    }

    private func tileLabel(_ title: String, symbol: String) -> some View {
        VStack(spacing: 7) {
            FASymbol(symbol).font(.appFont(.title3)).frame(height: 24)
            Text(title).font(.appFont(.footnote, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 6)
        .frame(width: Self.quickActionWidth)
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
                    // Takes turns showing the coin and the amount, each at full size, instead of squeezing both in.
                    ClaimPointsFlip(points: StreakStore.eventClaimPoints)
                } else {
                    VStack(spacing: 7) {
                        HawkCoin(size: 24, relativeTo: .title3).frame(height: 24)
                        HStack(spacing: 3) {
                            if hasClaimed { FASymbol("checkmark").font(.appFont(.footnote, weight: .semibold)) }
                            Text(claimLabel).font(.appFont(.footnote, weight: .bold)).lineLimit(1).minimumScaleFactor(0.75)
                        }
                    }
                }
            }
            .padding(.horizontal, 6)
            .frame(width: Self.quickActionWidth)
        }
        .buttonStyle(QuickTileStyle(height: quickActionHeight, fill: claimTileClaimable ? HawkstopColors.orange : nil))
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
        Button(action: action) { tileLabel(title, symbol: symbol) }
        .buttonStyle(QuickTileStyle(height: quickActionHeight))
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var organizerCard: some View {
        if event.isCollaboration {
            VStack(alignment: .leading, spacing: 10) {
                Text("Hosted by").font(.appFont(.caption, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                    .accessibilityAddTraits(.isHeader)
                ForEach(event.hosts) { host in hostRow(host) }
            }
        } else if let host = event.hosts.first {
            hostRow(host)
        }
    }

    private func hostRow(_ host: EventHost) -> some View {
        let following = store.followedIDs.contains(host.id)
        return HStack(spacing: 8) {
            Button {
                withAnimation(.snappy) { selectedHost = host.organizer }
            } label: {
                HStack(spacing: 8) {
                    Group {
                        if event.isCollaboration {
                            RemoteTeamLogo(url: host.logoURL, fallback: event.calendarBranch.asset)
                        } else if event.source != nil || ResidenceProgramsDirectory.program(id: host.id) != nil {
                            EventOrganizerLogo(event: event)
                        } else if let logo = host.logoURL {
                            RemoteTeamLogo(url: logo, fallback: event.calendarBranch.asset)
                        } else {
                            OrganizerFallbackLogo(organizer: host.organizer)
                        }
                    }.frame(width: 26, height: 26)
                        .organizerLogoCrop(for: event.isCollaboration || event.source == nil ? nil : event)
                    // Inline, so a wrapped name carries the chevron at the end of its last line. A plain space, not a
                    // no-break one: iOS won't leave one word alone on the last line, so gluing the chevron to the final
                    // word pulls the word before it down too, while a lone chevron is never stranded on a line.
                    Text("\(host.organizer.name) \(Text(Image(faSymbol: "chevron.right", pointSize: 10).renderingMode(.template)).foregroundStyle(.white.opacity(0.4)))")
                        .font(.appFont(.subheadline, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .multilineTextAlignment(.leading)
                        .layoutPriority(1)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .layoutPriority(1)

            Button { store.toggleFollow(host.organizer) } label: {
                Text(following ? "Following" : "Follow").font(.appFont(.subheadline, weight: .semibold)).frame(minHeight: 30)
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
            Text(event.title).font(.appFont(.largeTitle, weight: .semibold))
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
        }
        .detailPanel()
        // The committee row scrolls to the panel's edges and is cut off there, not at the screen.
        .clipShape(RoundedRectangle(cornerRadius: 22))
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("About Event").font(.appFont(.headline)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
            if store.loadingDetailIDs.contains(event.id), event.description.isEmpty || event.description == RubricEventsFeed.placeholderDescription {
                ParagraphSkeleton()
            } else if event.authoredDetails != nil {
                AuthoredDescription(text: event.description).foregroundStyle(.white.opacity(0.88)).tint(.white)
            } else {
                Text(Self.linkified(event.description)).font(.appFont(.body)).lineSpacing(6).foregroundStyle(.white.opacity(0.88))
                    .tint(.white).textSelection(.enabled)
            }
        }
    }

    /// Web addresses and emails in the description become underlined, tappable links.
    static func linkified(_ text: String) -> AttributedString {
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
            Text("Contact").font(.appFont(.headline)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
            Text(event.hostSummary).font(.appFont(.subheadline, weight: .semibold)).foregroundStyle(.white)
            let department = event.organizer.department.trimmingCharacters(in: .whitespacesAndNewlines)
            if !department.isEmpty, department.caseInsensitiveCompare(event.hostSummary) != .orderedSame {
                Text(department).font(.appFont(.subheadline)).foregroundStyle(.white.opacity(0.65))
            }
            if !event.organizer.campus.isEmpty {
                Label(event.organizer.campus, symbol: "building.2").font(.appFont(.subheadline)).foregroundStyle(.white.opacity(0.65))
            }
            if let source = event.source, !source.contactEmail.isEmpty,
               let url = URL(string: "mailto:\(source.contactEmail)") {
                Link(source.contactEmail, destination: url)
                    .font(.appFont(.subheadline))
                    .tint(HawkstopColors.laurierGold)
            } else {
                Text(event.hosts.allSatisfy({ committee(for: $0).isEmpty }) ? "See the original listing for organizer contact details." : "Reach out to a committee member below.")
                    .font(.appFont(.subheadline)).foregroundStyle(.white.opacity(0.65))
            }
            ForEach(event.hosts) { host in
                let members = committee(for: host)
                if !members.isEmpty {
                    CommitteeList(members: members, title: event.isCollaboration ? "\(host.organizer.name) committee" : "Committee",
                        primary: .white, secondary: .white.opacity(0.65), rowInset: 18)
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
                    .font(.appFont(.caption))
            }
            if !(details.bringItems ?? []).isEmpty || !details.whatToBring.isEmpty {
                Text("What to Bring").font(.appFont(.headline))
                if let items = details.bringItems, !items.isEmpty {
                    Label(items.joined(separator: " · "), systemImage: "bag")
                }
                if !details.whatToBring.isEmpty { AuthoredDescription(text: details.whatToBring) }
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
        if store.isPublished(event) { return "Posted on Hawkstop by " + event.hostSummary }
        if event.authoredDetails != nil { return "Created on this iPhone · " + event.calendarBranch.title }
        guard let source = event.source else { return "Demo event" }
        return "Source: \(event.calendarBranch.title) · Updated \(source.importedAt). Check the original listing for updates."
    }
    private var eventEnded: Bool { !event.isUpcoming() }

    private var registrationIsClosed: Bool {
        eventEnded || (event.authoredDetails == nil && !event.ticketAvailability.canRegister)
    }

    /// Laurier games whose only link is the athletics calendar stay in the app. A real ticket page still opens.
    private var showsListingButton: Bool {
        if event.athletics != nil, event.ticketURL == nil { return false }
        return true
    }

    /// Whether the event has a ticket, registration or join link to act on. Without one (a listing that only says what's
    /// on, a game with no ticket page, a created event with no link) the bar offers saving instead. The listing stays
    /// in More.
    private var needsSignUp: Bool {
        guard showsListingButton else { return false }
        if event.authoredDetails != nil { return event.ticketURL != nil }
        if event.prefersMeetingLink { return true }
        if event.athletics != nil { return event.ticketURL != nil }
        switch event.ticketAvailability {
        case .closed, .soldOut, .reserved: return true
        case .open, .unknown: break
        }
        if event.calendarBranch == .studentsUnion { return true }
        return event.ticketButtonTitle != nil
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
        // Laurier Athletics only lists a ticket link for home games, and it goes straight to the ticket office.
        if event.athletics != nil, event.ticketURL != nil { return "Purchase Tickets" }
        if event.calendarBranch != .studentsUnion { return event.ticketButtonTitle ?? (event.athletics != nil ? "View game" : "View event") }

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
                        .font(.appFont(.subheadline, weight: .semibold))
                }
            }
            .font(.appFont(.headline, weight: .bold))
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(SizedGlassButtonStyle(height: registrationHeight, cornerRadius: registrationHeight / 2, tint: registrationIsClosed ? .white : HawkstopColors.laurierGold, prominent: !registrationIsClosed, neutral: registrationIsClosed))
        .shadow(color: registrationIsClosed ? .clear : HawkstopColors.laurierGold.opacity(0.22), radius: 24, y: 8)
        .disabled(registrationIsClosed)
        .accessibilityHint(registrationHint)
    }

    /// Save in the full-width capsule, for events with nothing to sign up for: glass until saved, then gold like the bookmark.
    private var floatingSaveCapsule: some View {
        Button { store.toggleSave(event) } label: {
            HStack(spacing: 10) {
                FASymbol(isSaved ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 18, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                Text(isSaved ? "Saved" : "Save Event")
            }
            .font(.appFont(.headline, weight: .bold))
            .foregroundStyle(isSaved ? HawkstopColors.laurierPurple : .white)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(SizedGlassButtonStyle(height: registrationHeight, cornerRadius: registrationHeight / 2,
            tint: isSaved ? HawkstopColors.laurierGold : .white, prominent: isSaved, neutral: !isSaved))
        .shadow(color: isSaved ? HawkstopColors.laurierGold.opacity(0.22) : .clear, radius: 24, y: 8)
        .animation(.snappy, value: isSaved)
        .accessibilityLabel(isSaved ? "Saved" : "Save Event")
        .accessibilityAddTraits(isSaved ? .isSelected : [])
    }

    private var floatingSave: some View {
        Button { store.toggleSave(event) } label: {
            FASymbol(isSaved ? "bookmark.fill" : "bookmark")
                .font(.system(size: 20, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(isSaved ? HawkstopColors.laurierPurple : .white)
                .frame(width: registrationHeight)
        }
        .buttonStyle(SizedGlassButtonStyle(height: registrationHeight, cornerRadius: registrationHeight / 2,
            tint: isSaved ? HawkstopColors.laurierGold : .white, prominent: isSaved, neutral: !isSaved))
        .shadow(color: isSaved ? HawkstopColors.laurierGold.opacity(0.22) : .clear, radius: 24, y: 8)
        .animation(.snappy, value: isSaved)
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
        maps.openDirections(to: event.mapVenue)
    }
}

#Preview {
    EventDetailSheet(event: MockEventsStore.events()[0])
        .environment(EventStore()).environment(VenueMapStore()).preferredColorScheme(.dark)
}

/// Flat Luma-style tile: a soft translucent fill with no outline, or a solid fill for the primary action.
/// The claimable points tile: flips every few seconds between a large Hawk coin and "+30 pts".
/// Reduce Motion keeps both stacked and still.
private struct ClaimPointsFlip: View {
    let points: Int
    @State private var showsPoints = false
    @State private var angle = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let hold = 2.2
    private static let half = 0.2

    var body: some View {
        Group {
            if reduceMotion {
                VStack(spacing: 7) {
                    HawkCoin(size: 24, relativeTo: .title3).frame(height: 24)
                    Text("+\(points)").font(.appFont(.footnote, weight: .bold))
                }
            } else {
                ZStack {
                    if showsPoints {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text("+\(points)").font(.appFont(size: 26, weight: .heavy, relativeTo: .title2)).monospacedDigit()
                            Text("pts").font(.appFont(.footnote, weight: .bold)).opacity(0.85)
                        }
                        .lineLimit(1).minimumScaleFactor(0.7)
                    } else {
                        HawkCoin(size: 38, relativeTo: .title2)
                    }
                }
                .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
                .task {
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(Self.hold))
                        guard !Task.isCancelled else { return }
                        withAnimation(.easeIn(duration: Self.half)) { angle = 90 }
                        try? await Task.sleep(for: .seconds(Self.half))
                        // Swap faces while edge-on, then come back from the other side.
                        var instant = Transaction()
                        instant.disablesAnimations = true
                        withTransaction(instant) {
                            showsPoints.toggle()
                            angle = -90
                        }
                        withAnimation(.easeOut(duration: Self.half)) { angle = 0 }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityHidden(true)
    }
}

struct QuickTileStyle: ButtonStyle {
    let height: CGFloat
    var fill: Color?
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        configuration.label
            .foregroundStyle(.white.opacity(fill != nil || !isEnabled ? 1 : 0.9))
            .frame(height: height)
            .background(fill ?? .white.opacity(configuration.isPressed ? 0.16 : 0.09), in: shape)
            .opacity(isEnabled ? 1 : 0.6)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}

/// Inside the sheet's organizer stack, organizer pages and similar events push onto that stack.
private struct StackPushes: ViewModifier {
    let isEnabled: Bool
    let event: CampusEvent
    @Binding var host: Organizer?
    @Binding var similar: CampusEvent?

    func body(content: Content) -> some View {
        if isEnabled {
            content
                .navigationDestination(item: $host) { PushedOrganizerPage(host: $0, backdropEvent: event) }
                .navigationDestination(item: $similar) { EventDetailSheet(event: $0, isPushed: true) }
        } else {
            content
        }
    }
}

private struct PushedOrganizerPage: View {
    let host: Organizer
    let backdropEvent: CampusEvent
    @State private var opened: CampusEvent?

    var body: some View {
        CategoryClubDetailView(type: .club(host), backdropEvent: backdropEvent) { opened = $0 }
            .tint(.white)
            .navigationDestination(item: $opened) { EventDetailSheet(event: $0, isPushed: true) }
    }
}
