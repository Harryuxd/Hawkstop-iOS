import SwiftUI
import HawkstopKit

struct CategoriesGridView: View {
    @Environment(EventStore.self) private var store
    let open: (CampusEvent) -> Void
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Follow your curiosity.").font(.brand(.title, weight: .bold))
                Text("A little of everything. All on campus.").foregroundStyle(HawkstopColors.textSecondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14)], spacing: 14) {
                    ForEach(EventCategory.allCases) { category in
                        NavigationLink {
                            CategoryClubDetailView(type: .category(category), open: open)
                        } label: {
                            VStack(alignment: .leading, spacing: 16) {
                                FAIcon(category.faIcon, size: 28, color: category.tint)
                                Text(category.rawValue).font(.brand(.headline)).foregroundStyle(HawkstopColors.textPrimary).multilineTextAlignment(.leading)
                                Text("\(store.index.categoryCounts[category, default: 0]) events").font(.brand(.caption)).foregroundStyle(HawkstopColors.textSecondary)
                            }.frame(maxWidth: .infinity, minHeight: 145, alignment: .leading).padding(18).glassCard()
                        }.buttonStyle(.plain)
                    }
                }
            }.padding(24)
        }.background { PageBackground() }.navigationTitle("Browse").navigationBarTitleDisplayMode(.inline)
    }
}

struct CategoryEventsView: View {
    let category: EventCategory
    var campus = "All"
    let open: (CampusEvent) -> Void
    var body: some View { CategoryClubDetailView(type: .category(category), open: open) }
}

struct CategoryBrowseChips: View {
    let campus: String
    let open: (CampusEvent) -> Void
    private let rows = [Array(EventCategory.allCases.prefix(5)), Array(EventCategory.allCases.dropFirst(5))]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(rows.indices, id: \.self) { row in
                    HStack(spacing: 10) {
                        ForEach(rows[row]) { category in
                            NavigationLink {
                                CategoryClubDetailView(type: .category(category), open: open)
                            } label: {
                                OutlinedCategoryChip(category: category).frame(minHeight: 44)
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }.padding(.vertical, 1)
        }
        .edgeToEdgeRow()
    }
}
