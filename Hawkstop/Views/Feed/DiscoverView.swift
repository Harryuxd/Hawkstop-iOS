import SwiftUI
import HawkstopKit

public struct DiscoverView: View {
    @Environment(EventStore.self) private var store
    @State private var query = ""
    @State private var creatingEvent = false
    @State private var playingHawkle = false
    private static let createFill = HawkstopColors.dynamic(light: UIColor(HawkstopColors.laurierPurpleLight), dark: UIColor(HawkstopColors.laurierGold))
    private static let createInk = HawkstopColors.dynamic(light: .white, dark: .black)
    @State private var searchActive = false
    @State private var selectedCategory: EventCategory?
    @FocusState private var searchFieldFocused: Bool
    let open: (CampusEvent) -> Void
    private var searching: Bool { searchActive || !query.isEmpty }

    public var body: some View {
        Group {
            if searching {
                EventSearchContent(query: query, selectedCategory: $selectedCategory, open: open, resignSearch: resignSearch)
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 28) {
                        VStack(alignment: .leading, spacing: 14) {
                            Text("Browse by Category").font(.brand(.title3, weight: .bold))
                            CategoryBrowseChips(campus: "All", open: open)
                        }
                        DailyGameSection { playingHawkle = true }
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
                    }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 96)
                    .scrollsToTopOnTabReselection()
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await store.refresh(force: true) }
        .background { PageBackground(plain: true) }
        .navigationTitle(searching ? "Search" : "Discover").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .overlay(alignment: .bottomTrailing) {
            if !searching {
                Button { creatingEvent = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Self.createInk)
                        .frame(width: 56, height: 56)
                        .background(Self.createFill, in: Circle())
                        .overlay(Circle().stroke(.white.opacity(0.18), lineWidth: 1))
                        .shadow(color: .black.opacity(0.25), radius: 10, y: 5)
                }
                .buttonStyle(.plain)
                .padding(.trailing, 18).padding(.bottom, 14)
                .accessibilityLabel("Create event")
                .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.snappy, value: searching)
        .sheet(isPresented: $creatingEvent) { CreateEventView { _ in } }
        .fullScreenCover(isPresented: $playingHawkle) { HawkleView() }
        .searchable(text: $query, isPresented: $searchActive, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search events, clubs, venues…")
        .modifier(SearchFieldFocus(isFocused: $searchFieldFocused))
        .autocorrectionDisabled().textInputAutocapitalization(.never)
        .onChange(of: searchActive) { _, active in if !active { selectedCategory = nil; query = "" } }
    }

    private func resignSearch() {
        searchFieldFocused = false
        dismissEditingKeyboard()
    }
}

private struct SearchFieldFocus: ViewModifier {
    var isFocused: FocusState<Bool>.Binding

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.searchFocused(isFocused)
        } else {
            content
        }
    }
}
