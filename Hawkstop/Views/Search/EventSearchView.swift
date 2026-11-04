import SwiftUI
import HawkstopKit

struct EventSearchContent: View {
    @Environment(EventStore.self) private var store
    let query: String
    @Binding var selectedCategory: EventCategory?
    let open: (CampusEvent) -> Void
    private var events: [CampusEvent] { EventBrowsing.search(store.events, query: query, category: selectedCategory) }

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
            }.listRowBackground(Color.clear).listRowSeparator(.hidden)
            Text("\(events.count) \(events.count == 1 ? "event" : "events") found")
                .font(.brand(.subheadline, weight: .medium)).foregroundStyle(HawkstopColors.textSecondary)
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
            if events.isEmpty {
                AppEmptyState(title: "Nothing Here, Yet", message: "Try a different search or choose another category.", icon: .magnifyingGlass)
            } else {
                ForEach(events) { event in EventRow(event: event) { open(event) } }
            }
        }.listStyle(.plain).scrollContentBackground(.hidden)
    }
}
