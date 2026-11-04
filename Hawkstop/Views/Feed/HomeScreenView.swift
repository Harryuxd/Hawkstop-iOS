import SwiftUI
import HawkstopKit

private enum HomeFeed: String, CaseIterable, Identifiable {
    case forYou = "For You", following = "Following", saved = "Saved"
    var id: Self { self }
}

public struct HomeScreenView: View {
    @Environment(EventStore.self) private var store
    @State private var feed = HomeFeed.forYou
    let open: (CampusEvent) -> Void
    var discover: () -> Void = { }

    private var sections: [EventDaySection] {
        switch feed {
        case .forYou: store.index.upcomingSections
        case .following:
            EventDaySection.group(store.index.upcoming.filter {
                $0.hosts.contains { store.followedIDs.contains($0.id) } || store.isFollowing($0.calendarBranch) || !store.followedCategoryIDs.isDisjoint(with: $0.categories.map(\.id))
            })
        case .saved: EventDaySection.group(store.savedEvents)
        }
    }
    private var spotlight: CampusEvent? { store.index.upcoming.first }

    public var body: some View {
        let sections = sections
        List {
            if !store.isLoadingFirstFeed, let spotlight {
                HStack(spacing: 7) {
                    FAIcon(.star, size: 12, color: HawkstopColors.laurierGold)
                    Text("Featured on campus").font(.brand(.caption, weight: .semibold))
                }.frame(maxWidth: .infinity).padding(.vertical, 9)
                    .background(HawkstopColors.pillBackground, in: Capsule())
                    .listRowSeparator(.hidden).listRowBackground(Color.clear)
                EventRow(event: spotlight) { open(spotlight) }
            }
            Picker("Your events", selection: $feed) {
                ForEach(HomeFeed.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).listRowSeparator(.hidden).listRowBackground(Color.clear)

            if store.isLoadingFirstFeed && feed != .saved {
                EventListSkeleton(count: 6)
            } else if sections.isEmpty {
                VStack {
                    AppEmptyState(title: feed == .saved ? "Nothing Saved, Yet" : "Your Next Plan Awaits",
                                  message: feed == .saved ? "Save events you love and find them here." : "Follow a club or subscribe to a category to bring its events into your feed.",
                                  icon: feed == .saved ? .bookmark : .ticket)
                    Button("Discover events", action: discover)
                        .hawkstopGlassButton(tint: HawkstopColors.laurierGold, prominent: true)
                }.listRowSeparator(.hidden).listRowBackground(Color.clear)
            } else { DatedEventList(sections: sections, open: open) }
        }
        .listStyle(.plain).scrollContentBackground(.hidden)
        .refreshable { await store.refresh(force: true) }
        .background { CampusBackground() }
        .navigationTitle("Home").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ProfileToolbarItem(placement: .topBarLeading)
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { EventTicketsView() } label: { FAIcon(.ticket, size: 19) }.accessibilityLabel("Event tickets")
            }
        }
        .sensoryFeedback(.selection, trigger: feed)
    }
}

