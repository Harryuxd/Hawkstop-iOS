import SwiftUI
import HawkstopKit

public struct DiscoverView: View {
    @Environment(EventStore.self) private var store
    @State private var query = ""
    @State private var managingEvents = false
    @State private var searchActive = false
    @State private var selectedCategory: EventCategory?
    let open: (CampusEvent) -> Void
    private var searching: Bool { searchActive || !query.isEmpty }

    public var body: some View {
        Group {
            if searching {
                EventSearchContent(query: query, selectedCategory: $selectedCategory, open: open)
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 28) {
                        VStack(alignment: .leading, spacing: 14) {
                            Text("Browse by Category").font(.brand(.title3, weight: .bold))
                            CategoryBrowseChips(campus: "All", open: open)
                        }
                        CampusPhotoSection(open: open)
                        CampusBranchSection(open: open)
                        ClubStrip(open: open)
                        VStack(alignment: .leading, spacing: 14) {
                            Text("Upcoming Events").font(.brand(.title3, weight: .bold))
                            if store.isLoadingFirstFeed {
                                DiscoverGridSkeleton()
                            } else {
                                DiscoverEventGrid(events: Array(store.index.upcoming.prefix(9)), open: open)
                            }
                        }
                    }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 28)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await store.refresh(force: true) }
        .background { CampusBackground() }
        .navigationTitle(searching ? "Search" : "Discover").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar { ToolbarItem(placement: .topBarTrailing) {
            Button { managingEvents = true } label: { Image(systemName: "plus.circle") }.accessibilityLabel("Create and manage events")
        } }
        .sheet(isPresented: $managingEvents) { MyCreatedEventsView() }
        .searchable(text: $query, isPresented: $searchActive, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search events, clubs, venues…")
        .autocorrectionDisabled().textInputAutocapitalization(.never)
        .onChange(of: searchActive) { _, active in if !active { selectedCategory = nil; query = "" } }
    }
}
