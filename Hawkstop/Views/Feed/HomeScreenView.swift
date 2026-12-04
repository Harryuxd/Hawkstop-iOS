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
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: .now)) ?? .now
        let followed = upcoming.filter {
            $0.hosts.contains { store.followedIDs.contains($0.id) } || store.isFollowing($0.calendarBranch)
                || !store.followedCategoryIDs.isDisjoint(with: $0.categories.map(\.id))
        }
        return [
            Carousel(title: "Saved", events: store.savedEvents.filter { $0.isUpcoming() && matches($0) }, compact: true),
            Carousel(title: "Happening today", events: upcoming.filter { calendar.isDateInToday($0.startDate) }),
            Carousel(title: "From clubs you follow", events: followed),
            Carousel(title: "Coming up this week", events: upcoming.filter { !calendar.isDateInToday($0.startDate) && $0.startDate < weekEnd }),
        ].filter { !$0.events.isEmpty }
    }

    private var campus: HomeCampus { store.campus }
    private var searching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    public var body: some View {
        let upcoming = store.index.upcoming.filter(matches)
        let results = searching ? EventBrowsing.search(store.index.upcoming, query: query, category: category) : []
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                if searching {
                    searchResults(results)
                } else if store.isLoadingFirstFeed {
                    EventListSkeleton(count: 4).padding(.horizontal, 16).padding(.top, 24)
                } else if upcoming.isEmpty {
                    emptyState.padding(.top, 40)
                } else {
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
                            ProgressView().padding().onAppear { visibleRows += 20 }
                        }
                    }
                    .padding(.horizontal, 16).padding(.top, 4)
                }
            }
            .padding(.bottom, 120)
        }
        .background(HomeScreenView.pageBackground.ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) {
            // Pinned while the feed scrolls beneath it. The chips live in the same container,
            // straddling the header's rounded bottom edge, so they always float on top of it.
            // The page-colour backing keeps the rounded corners opaque as cards pass underneath.
            VStack(spacing: 0) {
                header
                chips.padding(.top, -30).padding(.bottom, 12)
            }
            .background(HomeScreenView.pageBackground)
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await store.refresh(force: true) }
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
            HStack(alignment: .center) {
                profile
                Spacer()
                campusPicker
                Spacer()
                points
            }
            searchField
        }
        .padding(.leading, 26).padding(.trailing, 32)
        .padding(.top, 6)
        .padding(.bottom, 76)
        .background(alignment: .top) {
            ZStack(alignment: .top) {
                UnevenRoundedRectangle(bottomLeadingRadius: 33, bottomTrailingRadius: 33, style: .continuous)
                    .fill(HawkstopColors.laurierPurple)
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
                .font(.openSans(size: 17, weight: .medium))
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

    @ViewBuilder private func searchResults(_ results: [CampusEvent]) -> some View {
        Text(results.isEmpty ? "No matches" : "\(results.count) \(results.count == 1 ? "result" : "results")")
            .font(.openSans(size: 17, weight: .bold, relativeTo: .headline))
            .foregroundStyle(HawkstopColors.textPrimary)
            .padding(.horizontal, 16).padding(.top, 8)
        if results.isEmpty {
            AppEmptyState(title: "No Matches", message: "Try a club, venue or another word.", icon: .magnifyingGlass)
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
                    Text("Current Campus").font(.openSans(size: 12, weight: .bold, relativeTo: .caption))
                        .foregroundStyle(.white.opacity(0.7))
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.9))
                }
                Text(campus.rawValue).font(.openSans(size: 13, weight: .medium, relativeTo: .footnote))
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
            HStack(spacing: 5) {
                HawkCoin(size: 18, relativeTo: .subheadline)
                Text("\(streakStore.totalPoints)")
                    .font(.openSans(size: 15, weight: .bold, relativeTo: .subheadline))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 11)
            .frame(height: 40)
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
            Text(title).font(.openSans(size: 17, weight: .bold, relativeTo: .headline))
                .foregroundStyle(HawkstopColors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            NavigationLink { HomeEventListView(title: title, events: events, open: open) } label: {
                HStack(spacing: 4) {
                    Text("See All").font(.openSans(size: 13, weight: .semibold, relativeTo: .footnote))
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

    private static let pageBackground = HawkstopColors.dynamic(light: UIColor(Color(hex: 0xF5F6F7)), dark: UIColor(Color(hex: 0x0A0A0C)))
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
                Text(title).font(.openSans(size: 14, weight: .semibold, relativeTo: .subheadline))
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

    static let surface = HawkstopColors.dynamic(light: .white, dark: UIColor(Color(hex: 0x1C1C22)))
}

/// The design's "Events today" row: white card with a square poster, title, time, place and a bookmark.
struct HomeEventListRow: View {
    @Environment(EventStore.self) private var store
    let event: CampusEvent
    let open: () -> Void

    private var isSaved: Bool { store.savedIDs.contains(event.id) }

    var body: some View {
        Button(action: open) {
            HStack(alignment: .center, spacing: 14) {
                EventPoster(event: event, maxPixelSize: 240)
                    .frame(width: 72, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(event.title).font(.openSans(size: 15, weight: .bold, relativeTo: .subheadline))
                        .foregroundStyle(HawkstopColors.textPrimary)
                        .lineLimit(2).multilineTextAlignment(.leading)
                        .padding(.trailing, 28)
                    detail(text: time) { FAIcon(.clock, size: 12, color: HawkstopColors.textSecondary) }
                    detail(text: place) { FAOutlinePin(size: 13, color: HawkstopColors.textSecondary) }
                    if !tags.isEmpty {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 5) { ForEach(tags, id: \.self) { EventTagChip(tag: $0).fixedSize() } }
                            EventTagChip(tag: tags[0]).fixedSize()
                        }
                        .padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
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
        .accessibilityLabel(([event.title, time, place] + tags).joined(separator: ", "))
        .accessibilityAction(named: isSaved ? "Unsave" : "Save") { store.toggleSave(event) }
    }

    private var tags: [String] { Array(event.displayTags.prefix(2)) }

    private func detail(text: String, @ViewBuilder icon: () -> some View) -> some View {
        HStack(spacing: 5) {
            icon().frame(width: 16, height: 16).accessibilityHidden(true)
            Text(text).font(.openSans(size: 13, weight: .medium, relativeTo: .footnote))
                .foregroundStyle(HawkstopColors.textSecondary).lineLimit(1)
        }
    }

    private var time: String {
        let calendar = Calendar.current
        let day = calendar.isDateInToday(event.startDate) ? "Today"
            : calendar.isDateInTomorrow(event.startDate) ? "Tomorrow"
            : calendar.isDateInYesterday(event.startDate) ? "Yesterday"
            : event.startDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        if event.isTimeTBA { return "\(day) · Time TBA" }
        if event.isAllDay { return "\(day) · All day" }
        let start = event.startDate.formatted(.dateTime.hour().minute()).brandSpacing.replacingOccurrences(of: " ", with: "").lowercased()
        guard event.endDate > event.startDate, calendar.isDate(event.endDate, inSameDayAs: event.startDate) else { return "\(day) · \(start)" }
        let end = event.endDate.formatted(.dateTime.hour().minute()).brandSpacing.replacingOccurrences(of: " ", with: "").lowercased()
        return "\(day) · \(start)–\(end)"
    }

    private var place: String {
        return event.shortPlace
    }
}

/// "See All" destination for a Home section.
struct HomeEventListView: View {
    let title: String
    let events: [CampusEvent]
    let open: (CampusEvent) -> Void

    var body: some View {
        List { DatedEventList(events: events, open: open) }
            .listStyle(.plain).scrollContentBackground(.hidden)
            .background { CampusBackground() }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
    }
}
