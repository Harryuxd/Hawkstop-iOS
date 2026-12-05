import SwiftUI
import HawkstopKit

struct EventSearchContent: View {
    @Environment(EventStore.self) private var store
    let query: String
    @Binding var selectedCategory: EventCategory?
    let open: (CampusEvent) -> Void
    var resignSearch: () -> Void = {}
    private var events: [CampusEvent] { EventBrowsing.search(store.index.upcoming, query: query, category: selectedCategory) }
    private var organizers: [OrganizerProfile] {
        let terms = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !terms.isEmpty, selectedCategory == nil else { return [] }
        var titles: [String: [String]] = [:]
        for event in store.events { for host in event.hosts { titles[host.id, default: []].append(event.title) } }
        return store.organizerDirectory.filter { profile in
            EventBrowsing.organizerMatches(profile, query: terms, related: titles[profile.organizer.id] ?? [])
        }
    }

    var body: some View {
        List {
            ScrollView(.horizontal, showsIndicators: false) {
                HawkstopGlassGroup(spacing: 4) {
                    HStack(spacing: 8) {
                        CategoryPillView(title: "All", icon: .icons, tint: HawkstopColors.laurierGold, isSelected: selectedCategory == nil) { selectedCategory = nil }
                        ForEach(EventCategory.allCases) { category in
                            CategoryPillView(title: category.rawValue, icon: category.faIcon, tint: category.tint, isSelected: selectedCategory == category) {
                                selectedCategory = selectedCategory == category ? nil : category
                            }
                        }
                    }
                }.padding(.vertical, 6)
            }
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
            if !organizers.isEmpty {
                Section("Campus Organizers") {
                    ForEach(organizers, id: \.organizer.id) { profile in
                        NavigationLink {
                            CategoryClubDetailView(type: .club(profile.organizer), open: open)
                                .onAppear(perform: resignSearch)
                        } label: {
                            HStack(spacing: 12) {
                                OrganizerMark(profile: profile, event: store.index.organizers.first { $0.organizer.id == profile.organizer.id }, size: 44)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(profile.organizer.name).font(.brand(.subheadline, weight: .semibold))
                                    if !profile.organizer.campus.isEmpty {
                                        Text(profile.organizer.campus).font(.brand(.caption)).foregroundStyle(HawkstopColors.textSecondary)
                                    }
                                }
                            }.padding(.vertical, 4)
                        }.listRowBackground(Color.clear)
                    }
                }
            }
            Text("\(events.count) \(events.count == 1 ? "event" : "events") found")
                .font(.brand(.subheadline, weight: .medium)).foregroundStyle(HawkstopColors.textSecondary)
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
            if events.isEmpty && organizers.isEmpty && store.isLoadingFirstFeed {
                EventListSkeleton(count: 4)
            } else if events.isEmpty && organizers.isEmpty {
                AppEmptyState(title: "Nothing Here, Yet", message: "Try a different search or choose another category.", icon: .magnifyingGlass)
            } else {
                ForEach(events) { event in EventRow(event: event) { resignSearch(); open(event) } }
            }
        }.listStyle(.plain).scrollContentBackground(.hidden)
    }
}
