import SwiftUI
import MapKit
import HawkstopKit

public enum EntityDetailType: Hashable, Sendable {
    case category(EventCategory), club(Organizer)
    public var title: String {
        switch self { case .category(let category): category.rawValue; case .club(let club): club.name }
    }
}

public struct CategoryClubDetailView: View {
    @Environment(EventStore.self) private var store
    public let type: EntityDetailType
    public let open: (CampusEvent) -> Void
    @State private var query = ""
    @State private var selectedClub: Organizer?
    @State private var showingMap = false

    public init(type: EntityDetailType, open: @escaping (CampusEvent) -> Void) {
        self.type = type; self.open = open
    }
    private var allEvents: [CampusEvent] {
        store.events.filter {
            switch type {
            case .category(let category): $0.categories.contains(category)
            case .club(let club): $0.organizer.id == club.id
            }
        }.sorted { $0.startDate < $1.startDate }
    }
    private var matchingEvents: [CampusEvent] { EventBrowsing.search(allEvents, query: query) }
    private var following: Bool {
        switch type {
        case .category(let category): store.followedCategoryIDs.contains(category.id)
        case .club(let club): store.followedIDs.contains(club.id)
        }
    }
    private var isCategory: Bool { if case .category = type { true } else { false } }
    private var followTitle: String { isCategory ? (following ? "Subscribed" : "Subscribe") : (following ? "Following" : "Follow") }
    private var followAction: String { isCategory ? (following ? "Unsubscribe from" : "Subscribe to") : (following ? "Unfollow" : "Follow") }
    private var tint: Color {
        switch type { case .category(let category): category.tint; case .club: HawkstopColors.laurierGold }
    }
    private var clubs: [CampusEvent] {
        var seen = Set<String>()
        return allEvents.filter { seen.insert($0.organizer.id).inserted }
    }

    public var body: some View {
        List {
            VStack(alignment: .leading, spacing: 24) {
                header
                HStack(spacing: 12) {
                    Button {
                        switch type {
                        case .category(let category): store.toggleFollow(category)
                        case .club(let club): store.toggleFollow(club)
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
                if case .category = type, !clubs.isEmpty, query.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Clubs in this Category").font(.brand(.headline))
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
            if matchingEvents.isEmpty {
                AppEmptyState(title: "Nothing Here, Yet", message: query.isEmpty ? "Follow along. New events will appear here." : "Try a different event, date, or location.", icon: .ticket)
                    .listRowSeparator(.hidden).listRowBackground(Color.clear)
            } else { DatedEventList(events: matchingEvents, open: open) }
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
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            Group {
                switch type {
                case .category(let category):
                    RoundedRectangle(cornerRadius: 20).fill(tint.opacity(0.12))
                        .overlay(FAIcon(category.faIcon, size: 31, color: tint)).frame(width: 72, height: 72)
                case .club:
                    if let event = allEvents.first, event.source != nil {
                        EventOrganizerLogo(event: event).frame(width: 72, height: 72)
                            .background(.white, in: RoundedRectangle(cornerRadius: 20))
                            .clipShape(RoundedRectangle(cornerRadius: 20))
                    } else {
                        RoundedRectangle(cornerRadius: 20).fill(tint.opacity(0.12))
                            .overlay(FAIcon(.users, size: 31, color: tint)).frame(width: 72, height: 72)
                    }
                }
            }.accessibilityHidden(true)
            Text(type.title).font(.brand(.title, weight: .bold))
            HStack(spacing: 8) {
                Text("\(allEvents.count) \(allEvents.count == 1 ? "event" : "events")")
                if case .club(let club) = type { Text("·"); Text(club.campus) }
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
