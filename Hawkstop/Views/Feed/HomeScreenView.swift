import SwiftUI
import HawkstopKit

/// Home from the Hawkstop MVP Figma ("Home", Early iterations): purple campus header with search, category chips,
/// event carousels and the full upcoming list.
public struct HomeScreenView: View {
    @Environment(EventStore.self) private var store
    @AppStorage("profileName") private var profileName = "Harry"
    @AppStorage("profilePhotoFilename") private var profilePhotoFilename = ""
    @State private var profilePhoto: UIImage?
    @State private var category: EventCategory?
    @State private var visibleRows = 20
    @State private var query = ""
    @FocusState private var searchFocused: Bool
    @State private var streakStore = StreakStore.shared
    @State private var showingPointsSheet = false
    /// The Saved row's events, taken when Home appears or refreshes rather than on every save, so saving a card
    /// doesn't insert the row above it and push it off screen.
    @State private var savedShown: Set<String> = []
    @AppStorage(StudentProfileKeys.studentTypes) private var studentTypes = ""
    @AppStorage(StudentProfileKeys.studentProgram) private var studentProgram = ""
    @AppStorage(StudentProfileKeys.onboardingCompleted) private var onboardingCompleted = false
    @AppStorage(StudentProfileKeys.onboardingEligible) private var onboardingEligible = false
    @AppStorage(StudentProfileKeys.personalizeCardDismissed) private var personalizeCardDismissed = false
    let open: (CampusEvent) -> Void
    var discover: () -> Void = { }

    private static let toronto: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        return calendar
    }()

    private func matches(_ event: CampusEvent) -> Bool {
        category.map { event.categories.contains($0) } ?? true
    }

    private struct Carousel: Identifiable {
        let title: String
        let events: [CampusEvent]
        var compact = false
        var id: String { title }
    }

    private func carousels(from upcoming: [CampusEvent]) -> [Carousel] {
        let calendar = Self.toronto
        let today = calendar.startOfDay(for: .now)
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: today) ?? .now
        let followed = upcoming.filter {
            store.isFollowedEvent($0)
                || !store.followedCategoryIDs.isDisjoint(with: $0.categories.map(\.id))
        }
        let picked = PickedForYou.rank(
            Array(upcoming.prefix(400)),
            interests: Set(EventCategory.allCases.filter { store.followedCategoryIDs.contains($0.id) }),
            types: StudentType.decode(studentTypes),
            program: StudentProgram.find(studentProgram),
            isFollowed: store.isFollowedEvent)
        return [
            Carousel(title: "Picked for you", events: picked),
            Carousel(title: "Saved", events: upcoming.filter { savedShown.contains($0.id) }, compact: true),
            Carousel(title: "Happening today", events: upcoming.filter { calendar.isDateInToday($0.startDate) }),
            Carousel(title: "From clubs you follow", events: followed),
            Carousel(title: "Coming up this week", events: upcoming.filter { $0.startDate >= today && !calendar.isDateInToday($0.startDate) && $0.startDate < weekEnd }),
        ].filter { !$0.events.isEmpty || ($0.title == "Saved" && !store.archivedSavedEvents.isEmpty) }
    }

    private var campus: HomeCampus { store.campus }
    private var searching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    public var body: some View {
        // The index is built when the catalog changes, so an app left open overnight still holds yesterday's events.
        let now = Date.now
        let upcoming = store.index.upcoming.filter { matches($0) && $0.isUpcoming(at: now) }
        let outcome = searching ? SearchOutcome(events: store.index.upcoming, text: query, category: category) : nil
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                if let outcome {
                    searchResults(outcome)
                } else if store.isLoadingFirstFeed {
                    HomeFeedSkeleton()
                } else if upcoming.isEmpty {
                    emptyState.padding(.top, 40)
                } else {
                    if !onboardingEligible, !onboardingCompleted, !personalizeCardDismissed {
                        personalizeCard.padding(.horizontal, 16).padding(.bottom, 8)
                    }
                    ForEach(carousels(from: upcoming)) { carousel in
                        sectionHeader(carousel.title, events: carousel.events)
                        if carousel.compact {
                            HomeCompactCardRow(events: Array(carousel.events.prefix(10)), open: open)
                        } else {
                            HomeEventCardRow(events: Array(carousel.events.prefix(10)), open: open)
                        }
                    }
                    sectionHeader("All upcoming events", events: upcoming)
                    LazyVStack(spacing: 16) {
                        ForEach(upcoming.prefix(visibleRows)) { event in
                            HomeEventListRow(event: event) { open(event) }
                        }
                        if upcoming.count > visibleRows {
                            HomeEventListRowSkeleton().onAppear { visibleRows += 20 }
                        }
                    }
                    .padding(.horizontal, 16).padding(.top, 4)
                }
            }
            .padding(.bottom, 120)
            .scrollsToTopOnTabReselection()
        }
        .task(id: outcome?.pendingPhrase) { await RelatedSearch.shared.resolve(outcome?.pendingPhrase) }
        // Before the inset: `.refreshable` reaches every scroll view below it, and the chip row would get its own.
        .refreshable {
            await store.refresh(force: true)
            savedShown = store.savedIDs
        }
        .onAppear { savedShown = store.savedIDs }
        .background(HomeScreenView.pageBackground.ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) {
            // Pinned while the feed scrolls beneath it. The chips live in the same container,
            // straddling the header's rounded bottom edge, so they always float on top of it.
            VStack(spacing: 0) {
                header
                chips.padding(.top, -30).padding(.bottom, 12)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar(.hidden, for: .navigationBar)
        .navigationTitle("Home")
        .onChange(of: category) { visibleRows = 20 }
        .onChange(of: campus) { visibleRows = 20 }
        .sensoryFeedback(.selection, trigger: category)
        .sensoryFeedback(.selection, trigger: campus)
        .sheet(isPresented: $showingPointsSheet) {
            NavigationStack { PointsStreakView() }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(spacing: 18) {
            // The picker centres on the screen, under the hawk, whatever the widths of the avatar and points.
            ZStack {
                HStack {
                    profile
                    Spacer()
                    points
                }
                campusPicker
            }
            searchField
        }
        .padding(.horizontal, 24)
        .padding(.top, 6)
        .padding(.bottom, 76)
        .background(alignment: .top) {
            ZStack(alignment: .top) {
                UnevenRoundedRectangle(bottomLeadingRadius: 33, bottomTrailingRadius: 33, style: .continuous)
                    .fill(HawkstopColors.header)
                    .overlay(alignment: .bottomLeading) {
                        Image("home-header-corner")
                            .foregroundStyle(HomeScreenView.pageBackground)
                            .padding(.bottom, 83)
                            .accessibilityHidden(true)
                    }
                Image("team-laurier").resizable().scaledToFit()
                    .frame(width: 81, height: 67).opacity(0.5)
                    .padding(.top, 1000 - 15)
                    .accessibilityHidden(true)
            }
            .padding(.top, -1000)
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
            TextField("Search", text: $query, prompt: Text("Search events, clubs, venues").foregroundStyle(.white.opacity(0.55)))
                .font(.appFont(size: 17, weight: .medium))
                .foregroundStyle(.white).tint(.white)
                .focused($searchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled().textInputAutocapitalization(.never)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(.white.opacity(0.7))
                }
                .buttonStyle(.plain).accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
        .contentShape(Rectangle())
        .onTapGesture { searchFocused = true }
    }

    @ViewBuilder private func searchResults(_ outcome: SearchOutcome) -> some View {
        let results = outcome.shown
        VStack(alignment: .leading, spacing: 10) {
            Text(outcome.isRelated ? "Related events" : results.isEmpty ? "No matches" : "\(results.count) \(results.count == 1 ? "result" : "results")")
                .font(.appFont(size: 17, weight: .bold, relativeTo: .headline))
                .foregroundStyle(HawkstopColors.textPrimary)
            if outcome.isRelated {
                Text("Nothing matched exactly, so these are the closest.")
                    .font(.appFont(.subheadline)).foregroundStyle(HawkstopColors.textSecondary)
            }
            if outcome.query.hasFilters { SearchUnderstoodRow(query: outcome.query) }
        }
        .padding(.horizontal, 16).padding(.top, 8)
        if results.isEmpty {
            if outcome.isFindingRelated {
                RelatedSearchProgress()
            } else {
                AppEmptyState(title: "No Matches", message: "Try a club, venue or another word.", icon: .magnifyingGlass)
            }
        } else {
            LazyVStack(spacing: 16) {
                ForEach(results.prefix(60)) { event in HomeEventListRow(event: event) { open(event) } }
            }
            .padding(.horizontal, 16).padding(.top, 16)
        }
    }

    private var profile: some View {
        NavigationLink { ProfileView() } label: {
            Group {
                if let profilePhoto {
                    Image(uiImage: profilePhoto).resizable().scaledToFill()
                } else {
                    Text(ProfileIdentity.initials(for: profileName))
                        .font(.brand(size: 16, weight: .medium))
                        .foregroundStyle(HawkstopColors.laurierPurple)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.white)
                }
            }
            .frame(width: 36, height: 36)
            .clipShape(Circle())
            .frame(width: 44, height: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Profile and settings")
        .task(id: profilePhotoFilename) {
            let filename = profilePhotoFilename
            profilePhoto = await Task.detached { ProfilePhotoStorage.loadImage(filename: filename) }.value
        }
    }

    private var campusPicker: some View {
        Menu {
            Picker("Campus", selection: Binding(get: { store.campus }, set: { store.campus = $0 })) {
                ForEach(HomeCampus.allCases) { Text($0.rawValue).tag($0) }
            }
        } label: {
            VStack(spacing: 2) {
                HStack(spacing: 6) {
                    Text("Current Campus").font(.appFont(size: 12, weight: .bold, relativeTo: .caption))
                        .foregroundStyle(.white.opacity(0.7))
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.9))
                }
                Text(campus.rawValue).font(.appFont(size: 13, weight: .medium, relativeTo: .footnote))
                    .foregroundStyle(Color(hex: 0xF4F4FE))
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Current campus, \(campus.rawValue)")
    }

    private var points: some View {
        Button {
            showingPointsSheet = true
        } label: {
            HStack(spacing: 6) {
                HawkCoin(size: 22, relativeTo: .subheadline)
                Text("\(streakStore.totalPoints)")
                    .font(.appFont(size: 17, weight: .bold, relativeTo: .subheadline))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 13)
            .frame(height: 44)
            .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.snappy, value: streakStore.totalPoints)
        .accessibilityLabel("Points, \(streakStore.totalPoints)")
    }

    // MARK: Chips and sections

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                HomeChip(title: "All", icon: nil, isSelected: category == nil) { category = nil }
                ForEach(EventCategory.allCases) { item in
                    HomeChip(title: item.rawValue, icon: item.faIcon, isSelected: category == item) {
                        category = category == item ? nil : item
                    }
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 4)
        }
        .fixedSize(horizontal: false, vertical: true)
        .scrollBounceBehavior(.basedOnSize, axes: .vertical)
    }

    private func sectionHeader(_ title: String, events: [CampusEvent]) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.appFont(size: 17, weight: .bold, relativeTo: .headline))
                .foregroundStyle(HawkstopColors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            NavigationLink {
                if title == "Saved" { SavedEventsView(open: open) } else { HomeEventListView(title: title, events: events, open: open) }
            } label: {
                HStack(spacing: 4) {
                    Text("See All").font(.appFont(size: 13, weight: .semibold, relativeTo: .footnote))
                    Image(systemName: "arrowtriangle.right.fill").font(.system(size: 7))
                }
                .foregroundStyle(HawkstopColors.textSecondary)
                .frame(minHeight: 30)
                .contentShape(Rectangle().inset(by: -7))
            }
            .accessibilityLabel("See all \(title.lowercased())")
        }
        .padding(.horizontal, 16)
    }

    /// For students who had Hawkstop before onboarding existed: a one-time invitation instead of an automatic flow.
    private var personalizeCard: some View {
        HStack(spacing: 12) {
            MidasView(pose: .tilt).frame(width: 56, height: 62)
            VStack(alignment: .leading, spacing: 3) {
                Text("Personalize your feed").font(.appFont(size: 16, weight: .bold, relativeTo: .headline))
                Text("Tell Midas what you’re into. It takes a minute.")
                    .font(.appFont(size: 13, weight: .medium, relativeTo: .footnote))
                    .foregroundStyle(.white.opacity(0.8))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { personalizeCardDismissed = true } label: {
                Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).frame(width: 32, height: 32)
            }
            .accessibilityLabel("Dismiss")
        }
        .foregroundStyle(.white)
        .padding(.leading, 12).padding(.trailing, 8).padding(.vertical, 10)
        .background(HawkstopColors.laurierPurple, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onTapGesture { OnboardingRouter.shared.isPresented = true }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Personalize your feed") { OnboardingRouter.shared.isPresented = true }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            AppEmptyState(title: "Your Next Plan Awaits",
                          message: category == nil ? "There are no upcoming events on this campus yet." : "No upcoming \(category!.rawValue) events here yet. Try another category.",
                          icon: .ticket)
            Button("Discover events", action: discover)
                .hawkstopGlassButton(tint: HawkstopColors.laurierGold, prominent: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
    }

    private static let pageBackground = HawkstopColors.dynamic(light: UIColor(Color(hex: 0xF5F6F7)), dark: UIColor(Color(hex: 0x1B1B1B)))
}

/// A category filter pill: white with a hairline, gold when selected.
private struct HomeChip: View {
    let title: String
    let icon: FontAwesomeIcon?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { FAIcon(icon, size: 14, color: isSelected ? .black : HawkstopColors.accent) }
                Text(title).font(.appFont(size: 14, weight: .semibold, relativeTo: .subheadline))
                    .foregroundStyle(isSelected ? .black : HawkstopColors.textPrimary)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 41)
            .background {
                Capsule().fill(isSelected ? HawkstopColors.laurierGold : HomeChip.surface)
                    .shadow(color: .black.opacity(0.06), radius: 6, y: 3)
            }
            .overlay(Capsule().stroke(isSelected ? .clear : HawkstopColors.cardStroke, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    static let surface = HawkstopColors.dynamic(light: .white, dark: UIColor(Color(hex: 0x2A2A2A)))
}

/// The Calendar sheet's row on a white card: poster, title, a time · attendance · place line, the host in its
/// accent colour, and a bookmark.
struct HomeEventListRow: View {
    @Environment(EventStore.self) private var store
    let event: CampusEvent
    let open: () -> Void

    private var isSaved: Bool { store.savedIDs.contains(event.id) }

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                EventPoster(event: event, maxPixelSize: 240)
                    .frame(width: 71, height: 71)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(event.title)
                        .font(.appFont(size: 15.5, weight: .semibold, relativeTo: .subheadline))
                        .foregroundStyle(HawkstopColors.textPrimary)
                        .lineLimit(2).multilineTextAlignment(.leading)
                        .padding(.trailing, 28)
                    metaLine
                    HStack(spacing: 4) {
                        HostLogos(event: event, size: 16)
                        Text(event.hostSummary).font(.appFont(size: 13, weight: .semibold, relativeTo: .footnote))
                            .foregroundStyle(HomeEventCard.accent(for: event.organizer.id))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .homeRowCardSurface()
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            Button { store.toggleSave(event) } label: {
                Image(isSaved ? "card-bookmark-saved" : "card-bookmark")
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isSaved ? "Unsave \(event.title)" : "Save \(event.title)")
            .sensoryFeedback(.selection, trigger: isSaved)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel([event.title, time, event.shortPlace, event.hostSummary].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAction(named: isSaved ? "Unsave" : "Save") { store.toggleSave(event) }
    }

    private var metaLine: some View {
        HStack(spacing: 3.5) {
            FAIcon(.calendar, size: 11, color: HawkstopColors.textSecondary).frame(width: 12, height: 12)
            Text(time).layoutPriority(1)
            TrendingSavesMeta(eventID: event.id)
            if !event.shortPlace.isEmpty {
                Text("·")
                EventPlaceIcon(event: event, color: HawkstopColors.textSecondary)
                Text(event.shortPlace)
            }
        }
        .font(.appFont(size: 12.85, weight: .medium, relativeTo: .caption))
        .foregroundStyle(HawkstopColors.textSecondary)
        .lineLimit(1)
    }

    private var time: String {
        if let started = event.startedLabel() { return started }
        let calendar = Calendar.current
        let day = calendar.isDateInToday(event.startDate) ? "Today"
            : calendar.isDateInTomorrow(event.startDate) ? "Tomorrow"
            : event.startDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        if event.isAllDay { return day + ", All day" }
        if event.isTimeTBA { return day + ", Time TBA" }
        return day + ", " + event.startDate.formatted(date: .omitted, time: .shortened).brandSpacing
    }
}

/// "See All" destination for a Home section.
struct HomeEventListView: View {
    let title: String
    let events: [CampusEvent]
    let open: (CampusEvent) -> Void

    var body: some View {
        let sections = EventDaySection.group(events)
        List { DatedEventList(sections: sections, open: open) }
            .listStyle(.plain).scrollContentBackground(.hidden)
            .dayTitleBar(title, days: sections.map(\.day))
            .background { PageBackground() }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
    }
}
