import SwiftUI
import HawkstopKit

public enum EntityDetailType: Hashable, Sendable {
    case category(EventCategory), club(Organizer), branch(CampusBranch), campus(String)
    public var title: String {
        switch self {
        case .category(let category): category.rawValue
        case .club(let club): club.name
        case .branch(let branch): branch.title
        case .campus(let name): "\(name) Campus"
        }
    }
}

public struct CategoryClubDetailView: View {
    @Environment(EventStore.self) private var store
    public let type: EntityDetailType
    public let open: (CampusEvent) -> Void
    /// When pushed from an event sheet, the source event's blurred backdrop carries through so the transition is seamless.
    public let backdropEvent: CampusEvent?
    @State private var query = ""
    @State private var selectedClub: Organizer?
    @State private var eventPeriod = OrganizerEventPeriod.upcoming
    @State private var unionTab = UnionTab.events
    private enum OrganizerEventPeriod: String, CaseIterable { case upcoming = "Upcoming", past = "Past" }
    private enum UnionTab: String, CaseIterable { case events = "Events", clubs = "Clubs", associations = "Associations" }
    private enum OrganizerLayout: String, CaseIterable {
        case dice, mix, luma
        var label: String {
            switch self { case .dice: "DICE"; case .mix: "Mix"; case .luma: "Luma" }
        }
    }
    @AppStorage("organizerProfileLayout") private var organizerLayoutRaw = OrganizerLayout.dice.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lumaCollapsed = false
    @State private var lumaTopInset: CGFloat = 0
    @State private var lumaSearching = false
    @State private var choseEventPeriod = false
    @State private var selectedBranch: CampusBranch?
    @Namespace private var periodSelection
    @Namespace private var layoutSelection

    public init(type: EntityDetailType, backdropEvent: CampusEvent? = nil, open: @escaping (CampusEvent) -> Void) {
        self.type = type; self.open = open; self.backdropEvent = backdropEvent
    }
    private var club: Organizer? {
        if case .club(let organizer) = type { organizer } else { nil }
    }
    @State private var creatingEvent = false
    @State private var showingCalendar = false
    private var branch: CampusBranch? {
        if case .branch(let branch) = type { branch } else { nil }
    }
    private var campus: String? {
        if case .campus(let name) = type { name } else { nil }
    }
    private var organizerPage: RubricOrganizerPage? {
        club.flatMap { store.organizerProfiles[$0.id] }
    }
    private var organizerProfile: OrganizerProfile? {
        organizerPage?.profile ?? club.flatMap { club in store.organizerDirectory.first { $0.organizer.id == club.id } }
    }
    private var loadingOrganizer: Bool { club.map { store.loadingOrganizerIDs.contains($0.id) } ?? false }
    /// Nothing to list yet and data is still arriving, so the list shows placeholders rather than "Nothing here".
    private var isLoadingEvents: Bool { matchingEvents.isEmpty && (loadingOrganizer || (store.isRefreshing && allEvents.isEmpty)) }
    /// The organizer's Rubric page (write-up, links, committee) hasn't arrived yet.
    private var isLoadingProfile: Bool { loadingOrganizer && organizerPage == nil }
    private var organizerError: String? { club.flatMap { store.organizerErrors[$0.id] } }
    /// Rebuilt only when the store or organizer page changes; the chips, counts and wording all read it every frame.
    @State private var allEvents: [CampusEvent] = []
    /// First event per organizer, for directory row logos.
    @State private var logoEvents: [String: CampusEvent] = [:]
    private func rebuildEvents() {
        var merged = Dictionary((organizerPage?.events ?? []).map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        for event in store.events {
            let matches: Bool
            switch type {
            case .category(let category): matches = event.categories.contains(category)
            case .club(let club): matches = event.isHosted(by: club.id)
            case .branch(let branch): matches = event.calendarBranch == branch
            case .campus(let name): matches = event.organizer.campus.localizedCaseInsensitiveContains(name)
            }
            if matches { merged[event.id] = event }
        }
        allEvents = merged.values.sorted { $0.startDate < $1.startDate }
        rebuildPeriods()
        if isUnion {
            logoEvents = Dictionary(store.events.map { ($0.organizer.id, $0) }, uniquingKeysWith: { first, _ in first })
        }
    }
    /// Both periods, searched and grouped once per change of events or query, so flipping Upcoming / Past is a lookup.
    @State private var periodEvents: [OrganizerEventPeriod: [CampusEvent]] = [:]
    @State private var periodSections: [OrganizerEventPeriod: [EventDaySection]] = [:]
    private func rebuildPeriods() {
        let matches = query.isEmpty ? allEvents : EventBrowsing.search(allEvents, query: query)
        let now = Date.now
        var upcoming: [CampusEvent] = [], past: [CampusEvent] = []
        for event in matches {
            if event.isUpcoming(at: now) { upcoming.append(event) } else { past.append(event) }
        }
        periodEvents = [.upcoming: upcoming, .past: past]
        periodSections = [
            .upcoming: EventDaySection.group(upcoming),
            .past: EventDaySection.group(past).reversed().map { EventDaySection(day: $0.day, events: Array($0.events.reversed())) },
        ]
    }
    private var matchingEvents: [CampusEvent] { periodEvents[eventPeriod] ?? [] }
    private var eventSections: [EventDaySection] { periodSections[eventPeriod] ?? [] }
    private var following: Bool {
        switch type {
        case .category(let category): store.followedCategoryIDs.contains(category.id)
        case .club(let club): store.followedIDs.contains(club.id)
        case .branch(let branch): store.isFollowing(branch)
        case .campus: false
        }
    }
    private var isCategory: Bool { if case .category = type { true } else { false } }
    private var followTitle: String { isCategory ? (following ? "Subscribed" : "Subscribe") : (following ? "Following" : "Follow") }
    private var followAction: String { isCategory ? (following ? "Unsubscribe from" : "Subscribe to") : (following ? "Unfollow" : "Follow") }
    private var isUnion: Bool { branch == .studentsUnion }
    private var followTint: Color {
        if isUnion || club?.isStudentsUnion == true { return HawkstopColors.studentsUnion }
        return HawkstopColors.laurierGold
    }
    /// Students’ Union societies for the Clubs and Associations tabs, narrowed by the search field.
    private var unionOrganizers: [OrganizerProfile] { unionOrganizers(in: unionTab) }
    private func unionOrganizers(in tab: UnionTab) -> [OrganizerProfile] {
        store.organizerDirectory.filter { profile in
            profile.isStudentsUnion && profile.isAssociation == (tab == .associations)
                && (query.isEmpty || EventBrowsing.organizerMatches(profile, query: query))
        }
    }
    private var clubs: [CampusEvent] {
        var seen = Set<String>()
        return allEvents.filter { seen.insert($0.organizer.id).inserted }
    }

    /// Rubric's published links, or the Athletics team directory for varsity teams.
    private var profileLinks: [OrganizerLink] {
        if let links = organizerProfile?.links, !links.isEmpty { return links }
        return club.map(LaurierAthleticsSocial.links(for:)) ?? []
    }
    /// The chip row: Upcoming and Past everywhere, plus the Students’ Union's directory.
    private enum ProfileSection: Hashable { case period(OrganizerEventPeriod), directory(UnionTab) }
    private var profileSections: [ProfileSection] {
        OrganizerEventPeriod.allCases.map(ProfileSection.period) + (isUnion ? [.directory(.clubs), .directory(.associations)] : [])
    }
    private var selectedSection: ProfileSection {
        isUnion && unionTab != .events ? .directory(unionTab) : .period(eventPeriod)
    }
    private func title(_ section: ProfileSection) -> String {
        switch section { case .period(let period): period.rawValue; case .directory(let tab): tab.rawValue }
    }
    private func count(_ section: ProfileSection) -> Int {
        switch section {
        case .period(let period): periodCount(period)
        case .directory(let tab): unionOrganizers(in: tab).count
        }
    }
    private var layout: OrganizerLayout { OrganizerLayout(rawValue: organizerLayoutRaw) ?? .dice }
    private var pageCampus: String? {
        let campus = organizerProfile?.organizer.campus ?? club?.campus ?? self.campus
        return (campus?.isEmpty == false) ? campus : nil
    }
    private var overviewText: String? {
        if let overview = organizerProfile?.overview, !overview.isEmpty { return overview }
        if let branch, !branch.summary.isEmpty { return branch.summary }
        if case .category(let category) = type {
            return "Every \(category.rawValue.lowercased()) event across Laurier, from clubs, the Students’ Union and campus offices."
        }
        if let campus { return "Everything happening at Laurier \(campus): club meetups, Students’ Union events, games and campus programming, in one place." }
        return nil
    }
    private var isLumaPage: Bool { layout == .luma }
    /// The transparent bar over the Luma hero; it fills in once the hero scrolls away or search opens.
    private var lumaHeroUnderBar: Bool { isLumaPage && !lumaCollapsed && !lumaSearching }
    /// The branch an organizer belongs to; the Luma hero is that branch's banner.
    private var heroBranch: CampusBranch {
        if let branch { return branch }
        if club?.isStudentsUnion == true || organizerProfile?.isStudentsUnion == true { return .studentsUnion }
        if isAthleticTeam { return .athletics }
        let counts = Dictionary(grouping: allEvents, by: \.calendarBranch).mapValues(\.count)
        return counts.max { $0.value < $1.value }?.key ?? .laurier
    }
    private func periodCount(_ period: OrganizerEventPeriod) -> Int { periodEvents[period]?.count ?? 0 }
    /// Athletics teams (and the Athletics calendar) talk about games, not events.
    private var isAthleticTeam: Bool {
        if branch == .athletics { return true }
        guard club != nil else { return false }
        let events = allEvents
        guard !events.isEmpty else { return club?.department == "Athletics & Recreation" }
        return events.allSatisfy { $0.calendarBranch == .athletics }
    }
    private var eventNoun: String { isAthleticTeam ? "game" : "event" }
    private var eventNounPlural: String { isAthleticTeam ? "games" : "events" }

    public var body: some View {
        Group {
            switch layout {
            case .dice: listPage
            case .mix: mixPage
            case .luma: lumaPage
            }
        }
        .background { if let backdropEvent { EventDetailBackdrop(event: backdropEvent) } else { PageBackground() } }
        .overlay(alignment: .bottom) { layoutSwitcher }
        .navigationTitle(lumaHeroUnderBar ? "" : type.title).navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(lumaHeroUnderBar ? .hidden : .automatic, for: .navigationBar)
        .toolbar {
            if isLumaPage && !lumaSearching {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { lumaSearching = true } label: {
                        Image(systemName: "magnifyingglass").foregroundStyle(HawkstopColors.textPrimary)
                    }
                    .accessibilityLabel(searchPrompt)
                }
            }
            if let branch {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingCalendar = true } label: {
                        FAIcon(.calendar, size: 17, color: HawkstopColors.textPrimary).frame(width: 24, height: 24)
                    }
                    .accessibilityLabel("\(branch.calendarName) calendar")
                }
            }
            if branch == .residence || branch == .locus {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { creatingEvent = true } label: { Image(systemName: "plus") }.accessibilityLabel("Create event")
                }
            }
        }
        .sheet(isPresented: $creatingEvent) { CreateEventView(branch: branch ?? .residence) { _ in } }
        .navigationDestination(item: $selectedClub) { club in CategoryClubDetailView(type: .club(club), open: open) }
        .navigationDestination(item: $selectedBranch) { branch in CategoryClubDetailView(type: .branch(branch), open: open) }
        .navigationDestination(isPresented: $showingCalendar) {
            if let branch { BranchCalendarView(branch: branch, open: open) }
        }
        .modifier(OrganizerSearch(query: $query, lumaSearching: $lumaSearching, isLuma: isLumaPage,
                                  displayMode: .automatic, prompt: searchPrompt))
        .autocorrectionDisabled().textInputAutocapitalization(.never)
        .scrollDismissesKeyboard(.interactively)
        .sensoryFeedback(.selection, trigger: following)
        // An off-season team opens on its results rather than an empty Upcoming list, until the user picks a tab.
        .onChange(of: store.events, initial: true) { rebuildEvents() }
        .onChange(of: organizerPage?.events) { rebuildEvents() }
        .onChange(of: query) { rebuildPeriods() }
        .onChange(of: periodCount(.upcoming) == 0 && periodCount(.past) > 0, initial: true) { _, onlyPast in
            if onlyPast && !choseEventPeriod { eventPeriod = .past }
        }
        .task(id: club?.id) {
            if let club { await store.loadOrganizer(club) }
        }
        .refreshable {
            if let club { await store.loadOrganizer(club, force: true) }
            else { await store.refresh(force: true) }
        }
    }

    // MARK: List page (DICE)

    private var listPage: some View {
        List {
            diceHeader
            .padding(.vertical, 12).listRowSeparator(.hidden).listRowBackground(Color.clear)
            if isUnion && unionTab != .events {
                unionDirectory
            } else if isLoadingEvents {
                ForEach(0..<4, id: \.self) { _ in
                    OrganizerEventRowSkeleton()
                        .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
                        .listRowSeparator(.hidden).listRowBackground(Color.clear)
                }
            } else if matchingEvents.isEmpty {
                AppEmptyState(title: "Nothing Here, Yet", message: emptyMessage, icon: .ticket)
                    .listRowSeparator(.hidden).listRowBackground(Color.clear)
            } else {
                ForEach(eventSections) { section in
                    Section {
                        ForEach(section.events) { event in
                            OrganizerEventRow(event: event, showsDate: false) { open(event) }
                                .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
                                .listRowSeparator(.hidden).listRowBackground(Color.clear)
                        }
                    } header: {
                        stickyDayHeader(section.day).listRowInsets(EdgeInsets())
                    }
                    .listSectionSeparator(.hidden)
                }
            }
        }
        .listStyle(.plain).scrollContentBackground(.hidden)
        .contentMargins(.bottom, 80, for: .scrollContent)
    }

    // MARK: Luma page

    private static let lumaHeroHeight: CGFloat = 260
    private static let lumaLogoSize: CGFloat = 88

    private var lumaPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                lumaHero.padding(.top, -lumaTopInset)
                lumaProfile.padding(.horizontal, 20)
                Rectangle().fill(HawkstopColors.divider).frame(height: 0.5).padding(.vertical, 20)
                lumaEvents.padding(.horizontal, 20)
            }
            .padding(.bottom, 100)
        }
        .scrollIndicators(.hidden)
        // The hero rises under the bar by the top inset instead of the page ignoring the safe area,
        // so pinned day headers stop below the bar.
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { lumaTopInset = $0 }
    }

    /// The parent branch's banner: its logo scaled up across the hero, tagged with the branch on organizer pages.
    private var lumaHero: some View {
        let height = Self.lumaHeroHeight
        let parent = heroBranch
        return GeometryReader { proxy in
            let stretch = reduceMotion ? 0 : max(0, proxy.frame(in: .scrollView).minY)
            ZStack(alignment: .bottomTrailing) {
                Group {
                    if let campus {
                        Image(Self.campusImage(campus)).resizable().scaledToFill().accessibilityHidden(true)
                    } else if case .category(let category) = type {
                        categoryHero(category)
                    } else {
                        heroArtwork(parent)
                    }
                }
                    .frame(width: proxy.size.width, height: height + stretch)
                    .clipped()
                    .overlay(alignment: .top) {
                        LinearGradient(colors: [.black.opacity(0.3), .clear], startPoint: .top, endPoint: .bottom).frame(height: 110)
                    }
                if club != nil {
                    heroBranchTag(parent)
                        .padding(.trailing, 16).padding(.bottom, 14)
                }
            }
            .frame(width: proxy.size.width, height: height + stretch)
            .offset(y: -stretch)
        }
        .frame(height: height)
        .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).maxY < 110 } action: { collapsed in
            withAnimation(.easeOut(duration: 0.18)) { lumaCollapsed = collapsed }
        }
        .accessibilityElement(children: .contain)
    }

    /// Square tile logos fill the banner edge to edge. Wide transparent wordmarks would crop badly, so they
    /// sit centred between the bar and the overlapping avatar: Laurier and Golden Hawks on white, and the
    /// Students' Union's white Clubs & Associations mark on its own blue.
    private func heroArtwork(_ parent: CampusBranch) -> some View {
        (parent == .studentsUnion ? HawkstopColors.studentsUnion : .white)
            .overlay {
                if parent == .studentsUnion {
                    Image("branch-studentsUnion-hero").resizable().scaledToFit()
                        .padding(.top, 96).padding(.bottom, 52).padding(.horizontal, 48)
                } else if parent == .athletics || parent == .laurier {
                    Image(parent.asset).resizable().scaledToFit()
                        .padding(.top, 100).padding(.bottom, 56).padding(.horizontal, 40)
                } else {
                    Image(parent.asset).resizable().scaledToFill()
                }
            }
            .accessibilityHidden(true)
    }

    /// The category's colour with its icon large and faint, bleeding off the trailing edge.
    private func categoryHero(_ category: EventCategory) -> some View {
        LinearGradient(colors: [category.tint, category.tint.opacity(0.78)], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay(alignment: .trailing) {
                FAIcon(category.faIcon, size: 190, color: .white.opacity(0.16))
                    .rotationEffect(.degrees(-12))
                    .offset(x: 40, y: 24)
            }
            .clipped()
            .accessibilityHidden(true)
    }

    @ViewBuilder private func heroBranchTag(_ parent: CampusBranch) -> some View {
        let tag = HStack(spacing: 7) {
            CampusBranchMark(branch: parent, size: 20)
            Text(parent.title).font(.openSans(size: 13, weight: .semibold, relativeTo: .footnote)).lineLimit(1)
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).opacity(0.8)
        }
        .foregroundStyle(.white)
        .padding(.leading, 5).padding(.trailing, 11).padding(.vertical, 5)
        .background(.ultraThinMaterial.opacity(0.9), in: Capsule())
        .background(.black.opacity(0.2), in: Capsule())
        .environment(\.colorScheme, .dark)
        Button { selectedBranch = parent } label: { tag }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityLabel("Part of \(parent.title)")
            .accessibilityHint("Opens the branch page")
    }

    private var lumaProfile: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom) {
                lumaLogo
                Spacer(minLength: 12)
                if campus == nil { followButton }
            }
            .padding(.top, -Self.lumaLogoSize / 2)
            VStack(alignment: .leading, spacing: 8) {
                Text(type.title).font(.brand(size: 26, weight: .bold)).foregroundStyle(HawkstopColors.textPrimary)
                if let overview = overviewText {
                    ExpandableOverviewText(text: overview)
                        .foregroundStyle(HawkstopColors.textSecondary)
                } else if isLoadingProfile {
                    ParagraphSkeleton(lines: 3).padding(.top, 4)
                }
            }
            HStack(spacing: 6) {
                FAOutlinePin(size: 14, color: HawkstopColors.textSecondary)
                Text([pageCampus ?? store.campus.rawValue, "\(allEvents.count) \(allEvents.count == 1 ? eventNoun : eventNounPlural)"]
                    .joined(separator: " · "))
            }
            .font(.openSans(.subheadline)).foregroundStyle(HawkstopColors.textSecondary)
            profileDetails
        }
    }

    /// Socials, programs, committee and organizers: everything under the bio on the Luma and Mix pages.
    @ViewBuilder private var profileDetails: some View {
        lumaSocialRow
        if let branch { ResidenceProgramsSection(branch: branch) }
        if let members = organizerProfile?.members, !members.isEmpty { CommitteeList(members: members) }
        if isCategory, !clubs.isEmpty, query.isEmpty { categoryOrganizers }
        profileSkeletons(overview: false)
        organizerStatus
    }

    // MARK: Mix page

    /// DICE's centred header over Luma's bio, socials, chips and pinned day sections, without the banner.
    private var mixPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: 14) {
                    organizerLogo(size: 76).accessibilityHidden(true)
                    VStack(spacing: 4) {
                        Text(type.title).font(.brand(.title2, weight: .bold)).multilineTextAlignment(.center)
                        metaLine
                    }
                    if campus == nil { followButton }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 12)
                VStack(alignment: .leading, spacing: 14) {
                    if let overview = overviewText {
                        ExpandableOverviewText(text: overview).foregroundStyle(HawkstopColors.textSecondary)
                    } else if isLoadingProfile {
                        ParagraphSkeleton(lines: 3)
                    }
                    profileDetails
                }
                .padding(.horizontal, 20).padding(.top, 22)
                Rectangle().fill(HawkstopColors.divider).frame(height: 0.5).padding(.vertical, 20)
                lumaEvents.padding(.horizontal, 20)
            }
            .padding(.bottom, 100)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder private var lumaLogo: some View {
        let size = Self.lumaLogoSize
        Group {
            switch type {
            case .branch(let branch): CampusBranchMark(branch: branch, size: size)
            case .campus: CampusBranchMark(branch: .laurier, size: size)
            case .category(let category): CategoryMark(category: category, size: size)
            default: OrganizerMark(profile: organizerProfile, event: allEvents.first, size: size)
            }
        }
        .overlay(Circle().stroke(HawkstopColors.background, lineWidth: 3))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var lumaSocialRow: some View {
        let links = profileLinks
        if !links.isEmpty {
            HStack(spacing: 20) {
                ForEach(links, id: \.id) { link in
                    Link(destination: link.url) {
                        SocialGlyph(id: link.id)
                        .frame(width: 20, height: 20)
                        .foregroundStyle(HawkstopColors.textSecondary)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel(link.title)
                }
            }
            .padding(.leading, -6)
        }
    }

    @ViewBuilder private var lumaEvents: some View {
        VStack(alignment: .leading, spacing: 18) {
            sectionChips
            if isUnion && unionTab != .events {
                LazyVStack(alignment: .leading, spacing: 10) { unionDirectory }
            } else if isLoadingEvents {
                VStack(alignment: .leading, spacing: 12) {
                    SkeletonLine(width: 150, height: 15)
                    ForEach(0..<4, id: \.self) { _ in OrganizerEventRowSkeleton() }
                }
                .accessibilityElement().accessibilityLabel("Loading \(eventNounPlural)")
            } else if matchingEvents.isEmpty {
                AppEmptyState(title: "Nothing Here, Yet", message: emptyMessage, icon: .ticket, compact: true)
                    .frame(maxWidth: .infinity)
            } else {
                LazyVStack(alignment: .leading, spacing: 12, pinnedViews: .sectionHeaders) {
                    ForEach(eventSections) { section in
                        Section {
                            ForEach(section.events) { event in
                                OrganizerEventRow(event: event, showsDate: false) { open(event) }
                            }
                            Color.clear.frame(height: 6)
                        } header: {
                            stickyDayHeader(section.day).padding(.horizontal, -20)
                        }
                    }
                }
            }
        }
    }

    /// The day stays pinned under the bar while its events scroll, so a long day never loses its date.
    private func stickyDayHeader(_ day: Date) -> some View {
        lumaDayHeader(day)
            .textCase(nil)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.vertical, 10)
            .background {
                Rectangle().fill(.ultraThinMaterial)
                    .padding(.bottom, -16)
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 1)],
                                         startPoint: .top, endPoint: .bottom))
            }
    }

    private func lumaDayHeader(_ day: Date) -> some View {
        let sameYear = Calendar.current.isDate(day, equalTo: .now, toGranularity: .year)
        let date = Calendar.current.isDateInToday(day) ? "Today"
            : Calendar.current.isDateInTomorrow(day) ? "Tomorrow"
            : day.formatted(sameYear ? .dateTime.day().month(.wide) : .dateTime.day().month(.wide).year())
        return HStack(spacing: 0) {
            Text(date).foregroundStyle(HawkstopColors.textPrimary)
            Text(" / " + day.formatted(.dateTime.weekday(.wide))).foregroundStyle(HawkstopColors.textSecondary)
        }
        .font(.openSans(size: 17, weight: .semibold, relativeTo: .headline))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// Luma's filter chips with counts; the selected chip's fill slides between them.
    private var sectionChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(profileSections, id: \.self) { section in
                    let selected = selectedSection == section
                    Button { select(section) } label: {
                        HStack(spacing: 6) {
                            Text(title(section))
                            Text("\(count(section))").monospacedDigit()
                                .foregroundStyle(selected ? HawkstopColors.background.opacity(0.7) : HawkstopColors.textSecondary)
                        }
                        .font(.openSans(.subheadline, weight: .semibold))
                        .foregroundStyle(selected ? HawkstopColors.background : HawkstopColors.textPrimary)
                        .padding(.horizontal, 14).frame(height: 36)
                        .background {
                            if selected {
                                Capsule().fill(HawkstopColors.textPrimary)
                                    .matchedGeometryEffect(id: "period", in: periodSelection)
                            } else {
                                Capsule().stroke(HawkstopColors.divider, lineWidth: 1)
                            }
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityLabel(accessibilityTitle(section))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.vertical, 1)
            .animation(selectionAnimation, value: selectedSection)
        }
        .edgeToEdgeRow()
        .sensoryFeedback(.selection, trigger: selectedSection)
    }

    private func accessibilityTitle(_ section: ProfileSection) -> String {
        switch section {
        case .period(let period): "\(period.rawValue) \(eventNounPlural), \(count(section))"
        case .directory(let tab): "\(tab.rawValue), \(count(section))"
        }
    }

    /// Only the selection highlight springs. The list below swaps instantly; animating hundreds of
    /// row insertions and removals is what made switching sections stutter.
    private var selectionAnimation: Animation? { reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82) }

    private func select(_ section: ProfileSection) {
        switch section {
        case .period(let period):
            unionTab = .events
            selectPeriod(period)
        case .directory(let tab):
            unionTab = tab
        }
    }

    private func selectPeriod(_ period: OrganizerEventPeriod) {
        choseEventPeriod = true
        eventPeriod = period
    }

    // MARK: Floating layout switcher

    private var layoutSwitcher: some View {
        HStack(spacing: 2) {
            ForEach(OrganizerLayout.allCases, id: \.self) { option in
                let selected = layout == option
                Button {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.8)) { organizerLayoutRaw = option.rawValue }
                } label: {
                    Text(option.label)
                        .font(.openSans(size: 13, weight: .bold, relativeTo: .footnote))
                        .foregroundStyle(selected ? Color.black : HawkstopColors.textPrimary)
                        .padding(.horizontal, 16).frame(height: 34)
                        .background {
                            if selected {
                                Capsule().fill(HawkstopColors.laurierGold)
                                    .matchedGeometryEffect(id: "layout", in: layoutSelection)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel("\(option.label) layout")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .floatingCapsuleSurface()
        .padding(.bottom, 12)
        .sensoryFeedback(.selection, trigger: organizerLayoutRaw)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Profile layout")
    }

    // MARK: Category organizers

    private var categoryOrganizers: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Organizers in this Category").font(.brand(.headline))
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(rows: Array(repeating: GridItem(.fixed(52), spacing: 10), count: min(3, clubs.count)), spacing: 20) {
                    ForEach(clubs) { event in
                        Button { selectedClub = event.organizer } label: {
                            HStack(spacing: 12) {
                                if event.source != nil {
                                    EventOrganizerLogo(event: event).frame(width: 40, height: 40)
                                        .organizerLogoCrop(for: event, background: .white)
                                }
                                Text(event.organizer.name).font(.brand(.subheadline, weight: .medium))
                                    .foregroundStyle(HawkstopColors.textPrimary)
                                    .lineLimit(2).multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                            .frame(width: 230, alignment: .leading)
                            .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .edgeToEdgeRow()
        }
    }

    private static func campusImage(_ name: String) -> String { "campus-" + name.lowercased() }

    private var followButton: some View {
        Button { toggleFollow() } label: {
            HStack(spacing: 6) {
                Image(systemName: following ? "checkmark" : "plus")
                    .font(.system(size: 12, weight: .bold))
                    .contentTransition(.symbolEffect(.replace))
                Text(followTitle)
            }
            .font(.openSans(.subheadline, weight: .semibold))
        }
        .buttonStyle(ProfileFollowButtonStyle(following: following, tint: followTint))
        .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: following)
        .accessibilityLabel("\(followAction) \(type.title)")
    }

    private func toggleFollow() {
        switch type {
        case .category(let category): store.toggleFollow(category)
        case .club(let club): store.toggleFollow(club)
        case .branch(let branch): store.toggleFollow(branch)
        case .campus: break
        }
    }

    // MARK: DICE and Luma variant headers

    @ViewBuilder private func organizerLogo(size: CGFloat) -> some View {
        switch type {
        case .club:
            OrganizerMark(profile: organizerProfile, event: allEvents.first, size: size)
        case .branch(let branch):
            CampusBranchMark(branch: branch, size: size)
        case .campus:
            CampusBranchMark(branch: .laurier, size: size)
        case .category(let category):
            CategoryMark(category: category, size: size)
        }
    }

    private var metaLine: some View {
        HStack(spacing: 6) {
            Text("\(allEvents.count) \(allEvents.count == 1 ? eventNoun : eventNounPlural)")
            if let campus = pageCampus, self.campus == nil { Text("·"); Text(campus) }
        }.font(.brand(.subheadline)).foregroundStyle(HawkstopColors.textSecondary)
    }

    private var diceHeader: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(spacing: 14) {
                organizerLogo(size: 76).accessibilityHidden(true)
                VStack(spacing: 4) {
                    Text(type.title).font(.brand(.title2, weight: .bold)).multilineTextAlignment(.center)
                    metaLine
                }
                if campus == nil { followButton }
            }
            .frame(maxWidth: .infinity)
            variantExtras(overviewHeading: true, showsLinks: true)
            if isUnion { sectionChips } else { eventPeriodHeader }
        }
    }

    @ViewBuilder private func variantExtras(overviewHeading: Bool, showsLinks: Bool) -> some View {
        if let overview = overviewText {
            if overviewHeading {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Overview").font(.brand(.headline))
                    ExpandableOverviewText(text: overview)
                }
            } else {
                ExpandableOverviewText(text: overview)
            }
        }
        if let branch { ResidenceProgramsSection(branch: branch) }
        if let members = organizerProfile?.members, !members.isEmpty { CommitteeList(members: members) }
        if isCategory, !clubs.isEmpty, query.isEmpty { categoryOrganizers }
        if showsLinks { variantLinks(compact: false) }
        profileSkeletons(overview: overviewText == nil)
        organizerStatus
    }

    /// Stand-ins for the write-up, links and committee while the organizer page loads.
    @ViewBuilder private func profileSkeletons(overview: Bool) -> some View {
        if isLoadingProfile {
            VStack(alignment: .leading, spacing: 18) {
                if overview { ParagraphSkeleton(lines: 3) }
                if profileLinks.isEmpty {
                    HStack(spacing: 20) {
                        ForEach(0..<4, id: \.self) { _ in SkeletonBlock(cornerRadius: 11).frame(width: 22, height: 22) }
                    }
                }
                if organizerProfile?.members.isEmpty != false {
                    VStack(alignment: .leading, spacing: 12) {
                        SkeletonLine(width: 96, height: 14)
                        ForEach(0..<2, id: \.self) { _ in DirectoryRowSkeleton() }
                    }
                }
            }
            .accessibilityElement().accessibilityLabel("Loading organizer details")
        }
    }

    @ViewBuilder private func variantLinks(compact: Bool) -> some View {
        let links = profileLinks
        if !links.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(links, id: \.id) { link in socialLink(link, compact: compact) }
                }.padding(.vertical, compact ? 0 : 4)
            }
            .edgeToEdgeRow()
        }
    }

    private func socialLink(_ link: OrganizerLink, compact: Bool) -> some View {
        Link(destination: link.url) {
            SocialGlyph(id: link.id)
                .frame(width: compact ? 16 : 20, height: compact ? 16 : 20)
                .frame(width: compact ? 26 : 30, height: compact ? 26 : 30)
        }
        .hawkstopGlassButton(shape: .circle)
        .accessibilityLabel(link.title)
        .help(link.title)
    }

    @ViewBuilder private var organizerStatus: some View {
        if let error = organizerError, let club {
            VStack(alignment: .leading, spacing: 8) {
                Text(error).font(.brand(.caption)).foregroundStyle(HawkstopColors.textSecondary)
                Button("Retry") { Task { await store.loadOrganizer(club, force: true) } }
                    .font(.brand(.caption, weight: .semibold)).hawkstopGlassButton()
            }
        }
    }

    private var eventPeriodHeader: some View {
        HStack {
            Text("\(eventPeriod == .upcoming ? "Upcoming" : "Past") \(eventNounPlural)").font(.brand(.headline))
            Spacer()
            periodToggle
        }
    }

    /// Sliding segmented control: the gold thumb travels between segments, each a full 36pt target.
    private var periodToggle: some View {
        HStack(spacing: 0) {
            ForEach(OrganizerEventPeriod.allCases, id: \.self) { period in
                let selected = eventPeriod == period
                Button { selectPeriod(period) } label: {
                    Text(period.rawValue)
                        .font(.openSans(size: 13, weight: .bold, relativeTo: .footnote))
                        .foregroundStyle(selected ? Color.black : HawkstopColors.textSecondary)
                        .padding(.horizontal, 14).frame(height: 32)
                        .background {
                            if selected {
                                Capsule().fill(HawkstopColors.laurierGold)
                                    .matchedGeometryEffect(id: "period", in: periodSelection)
                                    .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityLabel("\(period.rawValue) \(eventNounPlural), \(periodCount(period))")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(HawkstopColors.textPrimary.opacity(0.08), in: Capsule())
        .animation(selectionAnimation, value: eventPeriod)
        .sensoryFeedback(.selection, trigger: eventPeriod)
    }

    private var searchPrompt: String {
        guard isUnion else { return "Search events" }
        switch unionTab {
        case .events: return "Search events"
        case .clubs: return "Search clubs"
        case .associations: return "Search associations"
        }
    }

    @ViewBuilder private var unionDirectory: some View {
        if unionOrganizers.isEmpty && store.isRefreshing && query.isEmpty {
            ForEach(0..<6, id: \.self) { _ in
                DirectoryRowSkeleton()
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
        } else if unionOrganizers.isEmpty {
            AppEmptyState(title: "Nothing Here, Yet",
                message: query.isEmpty ? "Pull to refresh to load the Students’ Union directory." : "Try a different name or acronym, like UXDSA.",
                icon: .users)
                .listRowSeparator(.hidden).listRowBackground(Color.clear)
        } else {
            ForEach(unionOrganizers) { profile in
                Button { selectedClub = profile.organizer } label: {
                    HStack(spacing: 12) {
                        OrganizerMark(profile: profile, event: logoEvents[profile.organizer.id], size: 44)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(profile.organizer.name).font(.brand(.subheadline, weight: .semibold))
                                .foregroundStyle(HawkstopColors.textPrimary).multilineTextAlignment(.leading)
                            if !profile.organizer.campus.isEmpty {
                                Text(profile.organizer.campus).font(.brand(.caption)).foregroundStyle(HawkstopColors.textSecondary)
                            }
                        }
                        Spacer(minLength: 8)
                        FAIcon(.chevronRight, size: 11, color: HawkstopColors.textSecondary)
                    }.padding(.vertical, 4).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .listRowBackground(Color.clear)
                .listRowSeparatorTint(HawkstopColors.divider)
            }
        }
    }

    private var emptyMessage: String {
        if !query.isEmpty { return "Try a different \(eventNoun), date, or location." }
        if branch == .residence || branch == .locus {
            return "No events yet. Use + to create an event on this iPhone, or open the official calendar from the top right."
        }
        if branch != nil {
            return eventPeriod == .past ? "No past \(eventNounPlural) are available for this branch yet." : "No upcoming \(eventNounPlural) are listed for this branch yet."
        }
        if let campus {
            return eventPeriod == .past ? "No past events are listed for \(campus) yet." : "No upcoming events are listed for \(campus) yet."
        }
        if club?.id.hasPrefix("su-directory-") == true {
            return "Event history is not linked in the Students’ Union directory. Use the organizer links above."
        }
        if isCategory {
            return eventPeriod == .past ? "No past \(type.title.lowercased()) events yet." : "No upcoming \(type.title.lowercased()) events right now. Check back soon."
        }
        if eventPeriod == .past { return "No published past \(eventNounPlural) are available for this organizer." }
        return "Follow along. New \(eventNounPlural) will appear here."
    }
}

/// The calendar sheet's row — square poster, title, a time · place line, then the host — in adaptive
/// colors so it reads on the organizer page in both light mode and the dark event-sheet backdrop.
struct OrganizerEventRow: View {
    let event: CampusEvent
    /// Off under a day header, where the row only needs the time.
    var showsDate = true
    /// A line of tag chips under the host. They don't scroll, so they can sit inside a sideways-scrolling grid.
    var showsTags = false
    let open: () -> Void

    private var timeText: String {
        if !showsDate {
            if event.isAllDay { return "All day" }
            if event.isTimeTBA { return "Time TBA" }
            return event.startDate.formatted(date: .omitted, time: .shortened).brandSpacing
        }
        if Calendar.current.isDateInToday(event.startDate) {
            if event.isAllDay { return "Today, All day" }
            if event.isTimeTBA { return "Today, Time TBA" }
            return "Today, " + event.startDate.formatted(date: .omitted, time: .shortened).brandSpacing
        }
        if Calendar.current.isDateInTomorrow(event.startDate) {
            if event.isAllDay { return "Tomorrow, All day" }
            if event.isTimeTBA { return "Tomorrow, Time TBA" }
            return "Tomorrow, " + event.startDate.formatted(date: .omitted, time: .shortened).brandSpacing
        }
        let day = event.startDate.formatted(.dateTime.month(.abbreviated).day())
        if event.isAllDay || event.isTimeTBA { return day }
        return day + ", " + event.startDate.formatted(date: .omitted, time: .shortened).brandSpacing
    }

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                EventPoster(event: event)
                    .frame(width: 71, height: 71)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(event.title)
                        .font(.openSans(size: 15.5, weight: .semibold, relativeTo: .subheadline)).tracking(-0.29)
                        .foregroundStyle(HawkstopColors.textPrimary)
                        .lineLimit(showsTags ? 1 : 2).multilineTextAlignment(.leading)
                    HStack(spacing: 3.5) {
                        FAIcon(.calendar, size: 11, color: HawkstopColors.textSecondary).frame(width: 12, height: 12)
                        Text(timeText).layoutPriority(1)
                        if !event.shortPlace.isEmpty {
                            Text("·")
                            Image(systemName: "location.fill").font(.system(size: 9))
                            Text(event.shortPlace)
                        }
                    }
                    .font(.openSans(size: 12.85, weight: .medium, relativeTo: .caption)).tracking(-0.14)
                    .foregroundStyle(HawkstopColors.textSecondary).lineLimit(1)
                    HStack(spacing: 4) {
                        HostLogos(event: event, size: 16)
                        Text(event.hostSummary).font(.openSans(size: 13, weight: .medium, relativeTo: .footnote)).lineLimit(1)
                    }
                    .foregroundStyle(HawkstopColors.textSecondary)
                    if showsTags && !event.displayTags.isEmpty {
                        Color.clear.frame(height: 24)
                        .overlay(alignment: .leading) {
                            HStack(spacing: 5) {
                                ForEach(event.displayTags.prefix(4), id: \.self) { DetailTagChip(tag: $0, compact: true).fixedSize() }
                            }
                        }
                        .mask(LinearGradient(stops: [.init(color: .black, location: 0.85), .init(color: .clear, location: 1)],
                                             startPoint: .leading, endPoint: .trailing))
                        .padding(.top, 2)
                        .accessibilityElement().accessibilityLabel("Tags: " + event.displayTags.joined(separator: ", "))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
            .compositingGroup()
            .opacity(event.isUpcoming() ? 1 : 0.45)
        }
        .buttonStyle(.plain)
    }
}

/// Mirrors `OrganizerEventRow`: square poster, title, meta line, host.
private struct OrganizerEventRowSkeleton: View {
    var body: some View {
        HStack(spacing: 12) {
            SkeletonBlock(cornerRadius: 24).frame(width: 71, height: 71)
            VStack(alignment: .leading, spacing: 8) {
                SkeletonLine(height: 13)
                SkeletonLine(width: 160, height: 10)
                SkeletonLine(width: 110, height: 10)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHidden(true)
    }
}

/// A logo circle and two lines, for directory and committee rows.
private struct DirectoryRowSkeleton: View {
    var body: some View {
        HStack(spacing: 12) {
            SkeletonBlock(cornerRadius: 22).frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 7) {
                SkeletonLine(width: 170, height: 12)
                SkeletonLine(width: 90, height: 10)
            }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHidden(true)
    }
}

/// A link's platform mark, sized by its frame. X has no bundled mark, so it is drawn as its letterform.
private struct SocialGlyph: View {
    let id: String
    var body: some View {
        if ["instagram", "facebook", "discord", "tiktok", "linkedin"].contains(id) {
            Image("social-" + id).resizable().scaledToFit()
        } else if id == "x" {
            GeometryReader { proxy in
                Text("𝕏").font(.system(size: proxy.size.height, weight: .bold))
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
        } else {
            Image(systemName: id == "email" ? "envelope" : "globe").resizable().scaledToFit()
        }
    }
}

/// Follow is the branch tint filled; Following drops to a quiet wash so the checkmark carries the state.
private struct ProfileFollowButtonStyle: ButtonStyle {
    let following: Bool
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var fillText: Color { tint == HawkstopColors.laurierGold ? .black : .white }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.leading, 14).padding(.trailing, 16)
            .frame(height: 36)
            .foregroundStyle(following ? HawkstopColors.textPrimary : fillText)
            .background(following ? HawkstopColors.textPrimary.opacity(0.1) : tint, in: Capsule())
            .contentShape(Capsule())
            .fixedSize()
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

/// Luma keeps its hero clear: the search field exists only after the magnifier is tapped, and closing it clears the query.
/// Every other layout keeps the pull-down drawer.
private struct OrganizerSearch: ViewModifier {
    @Binding var query: String
    @Binding var lumaSearching: Bool
    let isLuma: Bool
    let displayMode: SearchFieldPlacement.NavigationBarDrawerDisplayMode
    let prompt: String

    func body(content: Content) -> some View {
        if !isLuma {
            content.searchable(text: $query, placement: .navigationBarDrawer(displayMode: displayMode), prompt: prompt)
        } else if lumaSearching {
            content
                .searchable(text: $query, isPresented: $lumaSearching, placement: .navigationBarDrawer(displayMode: .always), prompt: prompt)
                .onChange(of: lumaSearching) { _, open in if !open { query = "" } }
        } else {
            content
        }
    }
}

/// Squeezes slightly under the finger, for chips and segmented controls.
private struct PressScaleButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1)
            .animation(.snappy(duration: 0.16), value: configuration.isPressed)
    }
}

private extension View {
    /// Liquid Glass on iOS 26, a material capsule before it.
    @ViewBuilder func floatingCapsuleSurface() -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular, in: .capsule)
        } else {
            background(.regularMaterial, in: Capsule())
                .overlay(Capsule().stroke(HawkstopColors.divider, lineWidth: 0.5))
                .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
        }
    }
}

/// A category's icon on its colour, in the round organizer-logo shape.
private struct CategoryMark: View {
    let category: EventCategory
    let size: CGFloat
    var body: some View {
        Circle().fill(category.tint)
            .overlay(FAIcon(category.faIcon, size: size * 0.42, color: .white))
            .frame(width: size, height: size)
    }
}
