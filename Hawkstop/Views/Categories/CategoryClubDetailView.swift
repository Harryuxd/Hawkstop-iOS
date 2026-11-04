import SwiftUI
import MapKit
import HawkstopKit

public enum EntityDetailType: Hashable, Sendable {
    case category(EventCategory), club(Organizer), branch(CampusBranch)
    public var title: String {
        switch self { case .category(let category): category.rawValue; case .club(let club): club.name; case .branch(let branch): branch.title }
    }
}

public struct CategoryClubDetailView: View {
    @Environment(EventStore.self) private var store
    public let type: EntityDetailType
    public let open: (CampusEvent) -> Void
    @State private var query = ""
    @State private var selectedClub: Organizer?
    @State private var showingMap = false
    @State private var eventPeriod = OrganizerEventPeriod.upcoming
    private enum OrganizerEventPeriod: String, CaseIterable { case upcoming = "Upcoming", past = "Past" }

    public init(type: EntityDetailType, open: @escaping (CampusEvent) -> Void) {
        self.type = type; self.open = open
    }
    private var club: Organizer? {
        if case .club(let organizer) = type { organizer } else { nil }
    }
    private var branch: CampusBranch? {
        if case .branch(let branch) = type { branch } else { nil }
    }
    private var organizerPage: RubricOrganizerPage? {
        club.flatMap { store.organizerProfiles[$0.id] }
    }
    private var organizerProfile: OrganizerProfile? {
        organizerPage?.profile ?? club.flatMap { club in store.organizerDirectory.first { $0.organizer.id == club.id } }
    }
    private var loadingOrganizer: Bool { club.map { store.loadingOrganizerIDs.contains($0.id) } ?? false }
    private var organizerError: String? { club.flatMap { store.organizerErrors[$0.id] } }
    private var allEvents: [CampusEvent] {
        var merged = Dictionary((organizerPage?.events ?? []).map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        for event in store.events {
            let matches: Bool
            switch type {
            case .category(let category): matches = event.categories.contains(category)
            case .club(let club): matches = event.organizer.id == club.id
            case .branch(let branch): matches = event.calendarBranch == branch
            }
            if matches { merged[event.id] = event }
        }
        return merged.values.sorted { $0.startDate < $1.startDate }
    }
    private var matchingEvents: [CampusEvent] {
        let matches = EventBrowsing.search(allEvents, query: query)
        guard !isCategory else { return matches }
        return matches.filter { $0.isUpcoming() == (eventPeriod == .upcoming) }
    }
    private var eventSections: [EventDaySection] {
        let sections = EventDaySection.group(matchingEvents)
        guard !isCategory, eventPeriod == .past else { return sections }
        return sections.reversed().map { EventDaySection(day: $0.day, events: Array($0.events.reversed())) }
    }
    private var following: Bool {
        switch type {
        case .category(let category): store.followedCategoryIDs.contains(category.id)
        case .club(let club): store.followedIDs.contains(club.id)
        case .branch(let branch): store.isFollowing(branch)
        }
    }
    private var isCategory: Bool { if case .category = type { true } else { false } }
    private var followTitle: String { isCategory ? (following ? "Subscribed" : "Subscribe") : (following ? "Following" : "Follow") }
    private var followAction: String { isCategory ? (following ? "Unsubscribe from" : "Subscribe to") : (following ? "Unfollow" : "Follow") }
    private var tint: Color {
        switch type { case .category(let category): category.tint; case .club, .branch: HawkstopColors.laurierPurple }
    }
    private var clubs: [CampusEvent] {
        var seen = Set<String>()
        return allEvents.filter { seen.insert($0.organizer.id).inserted }
    }

    public var body: some View {
        List {
            VStack(alignment: .leading, spacing: 24) {
                header
                if !isCategory { organizerDetails }
                HStack(spacing: 12) {
                    Button {
                        switch type {
                        case .category(let category): store.toggleFollow(category)
                        case .club(let club): store.toggleFollow(club)
                        case .branch(let branch): store.toggleFollow(branch)
                        }
                    } label: {
                        Label(followTitle, symbol: following ? "checkmark" : "plus")
                            .font(.brand(.subheadline, weight: .semibold)).padding(.horizontal, 12).padding(.vertical, 5)
                    }.buttonStyle(FollowButtonStyle(selected: following))
                        .accessibilityLabel("\(followAction) \(type.title)")
                    if !isCategory, !allEvents.isEmpty {
                        Button { showingMap = true } label: {
                            HStack(spacing: 7) { FAIcon(.map, size: 15); Text("Map").font(.brand(.subheadline, weight: .semibold)) }
                                .padding(.horizontal, 8).padding(.vertical, 5)
                        }.hawkstopGlassButton()
                    }
                }
                if !isCategory {
                    UnderlineTabs(titles: OrganizerEventPeriod.allCases.map(\.rawValue), selection: Binding(
                        get: { eventPeriod == .upcoming ? 0 : 1 },
                        set: { eventPeriod = $0 == 0 ? .upcoming : .past }
                    ))
                }
                if case .category = type, !clubs.isEmpty, query.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Organizers in this Category").font(.brand(.headline))
                        ForEach(clubs) { event in
                            Button { selectedClub = event.organizer } label: {
                                HStack(spacing: 12) {
                                    if event.source != nil {
                                        EventOrganizerLogo(event: event).frame(width: 40, height: 40)
                                            .background(.white, in: RoundedRectangle(cornerRadius: 10))
                                            .clipShape(RoundedRectangle(cornerRadius: 10))
                                    }
                                    Text(event.organizer.name).font(.brand(.subheadline, weight: .medium))
                                        .foregroundStyle(HawkstopColors.textPrimary)
                                    Spacer()
                                    FAIcon(.chevronRight, size: 11, color: HawkstopColors.textSecondary)
                                }.padding(.vertical, 6).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }.padding(.vertical, 12).listRowSeparator(.hidden).listRowBackground(Color.clear)
            if matchingEvents.isEmpty, loadingOrganizer {
                EventListSkeleton(count: 3)
            } else if matchingEvents.isEmpty {
                AppEmptyState(title: "Nothing Here, Yet", message: emptyMessage, icon: .ticket)
                    .listRowSeparator(.hidden).listRowBackground(Color.clear)
            } else { DatedEventList(sections: eventSections, open: open).id(isCategory ? "category" : eventPeriod.rawValue) }
        }
        .listStyle(.plain).scrollContentBackground(.hidden)
        .background { CampusBackground() }
        .navigationTitle(type.title).navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .navigationDestination(item: $selectedClub) { club in CategoryClubDetailView(type: .club(club), open: open) }
        .navigationDestination(isPresented: $showingMap) { EntityEventMap(events: allEvents) }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search events")
        .autocorrectionDisabled().textInputAutocapitalization(.never)
        .scrollDismissesKeyboard(.interactively)
        .sensoryFeedback(.selection, trigger: following)
        .task(id: club?.id) {
            if let club { await store.loadOrganizer(club) }
        }
        .refreshable {
            if let club { await store.loadOrganizer(club, force: true) }
            else { await store.refresh(force: true) }
        }
    }

    @ViewBuilder private var organizerDetails: some View {
        if let overview = organizerProfile?.overview, !overview.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Overview").font(.brand(.headline))
                ExpandableOverviewText(text: overview)
            }
        }
        if let branch {
            VStack(alignment: .leading, spacing: 8) {
                Text("Overview").font(.brand(.headline))
                ExpandableOverviewText(text: branch.summary)
            }
            Link(destination: branch.website) {
                Label("Official calendar", systemImage: "arrow.up.right")
                    .font(.brand(.caption, weight: .semibold))
            }.hawkstopGlassButton()
        }
        if let profile = organizerProfile {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(profile.links, id: \.id) { link in
                        Link(destination: link.url) {
                            Group {
                                if ["instagram", "facebook", "discord", "tiktok", "linkedin"].contains(link.id) {
                                    Image("social-" + link.id)
                                } else {
                                    Image(systemName: link.id == "email" ? "envelope" : "link")
                                }
                            }
                            .symbolRenderingMode(.monochrome)
                            .font(.system(size: 20))
                            .frame(width: 30, height: 30)
                        }
                        .hawkstopGlassButton(shape: .circle)
                        .accessibilityLabel(link.title)
                        .help(link.title)
                    }
                    Link(destination: profile.sourceURL) {
                        Label("Organizer page", systemImage: "arrow.up.right")
                            .font(.brand(.caption, weight: .semibold))
                    }.hawkstopGlassButton()
                }.padding(.vertical, 4)
            }
        }
        if loadingOrganizer {
            ProgressView("Loading organizer and event history").font(.brand(.caption))
        }
        if let error = organizerError, let club {
            VStack(alignment: .leading, spacing: 8) {
                Text(error).font(.brand(.caption)).foregroundStyle(HawkstopColors.textSecondary)
                Button("Retry") { Task { await store.loadOrganizer(club, force: true) } }
                    .font(.brand(.caption, weight: .semibold)).hawkstopGlassButton()
            }
        }
    }

    private var emptyMessage: String {
        if !query.isEmpty { return "Try a different event, date, or location." }
        if branch == .residence || branch == .locus {
            return "This branch’s event feed is not connected yet. Open its official calendar above."
        }
        if branch != nil {
            return eventPeriod == .past ? "No past events are available for this branch yet." : "No upcoming events are listed for this branch yet."
        }
        if club?.id.hasPrefix("su-directory-") == true {
            return "Event history is not linked in the Students’ Union directory. Use the organizer links above."
        }
        return !isCategory && eventPeriod == .past ? "No published past events are available for this organizer." : "Follow along. New events will appear here."
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            Group {
                switch type {
                case .category(let category):
                    RoundedRectangle(cornerRadius: 20).fill(tint.opacity(0.12))
                        .overlay(FAIcon(category.faIcon, size: 31, color: tint)).frame(width: 72, height: 72)
                case .club:
                    OrganizerMark(profile: organizerProfile, event: allEvents.first, size: 72)
                case .branch(let branch):
                    CampusBranchMark(branch: branch, size: 72)
                }
            }.accessibilityHidden(true)
            Text(type.title).font(.brand(.title, weight: .bold))
            HStack(spacing: 8) {
                Text("\(allEvents.count) \(allEvents.count == 1 ? "event" : "events")")
                if let campus = organizerProfile?.organizer.campus ?? club?.campus, !campus.isEmpty { Text("·"); Text(campus) }
            }.font(.brand(.subheadline)).foregroundStyle(HawkstopColors.textSecondary)
        }
    }
}

private struct EntityEventMap: View {
    @Environment(VenueMapStore.self) private var maps
    let events: [CampusEvent]
    private var venues: [CampusVenue] {
        var seen = Set<String>()
        return events.map(\.venue).filter(\.hasPhysicalLocation).filter { seen.insert($0.id).inserted }
    }
    var body: some View {
        Map {
            ForEach(venues) { venue in
                if let coordinate = maps.coordinate(for: venue) { Marker(venue.name, coordinate: coordinate).tint(HawkstopColors.laurierGold) }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .safeAreaInset(edge: .bottom) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(venues) { venue in
                        Button { maps.openDirections(to: venue) } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(venue.name).font(.brand(.headline))
                                Text("Walking directions").font(.brand(.caption)).foregroundStyle(HawkstopColors.textSecondary)
                            }.padding(16)
                        }.hawkstopGlassButton(shape: .roundedRectangle(radius: 18))
                    }
                }.padding(16)
            }.background(.regularMaterial)
        }
        .navigationTitle("Event locations").navigationBarTitleDisplayMode(.inline)
        .task { for venue in venues { guard !Task.isCancelled else { return }; await maps.load(venue) } }
    }
}
