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
                            Text("Browse by Category").sectionTitleFont()
                            CategoryBrowseChips(campus: "All", open: open)
                        }
                        DailyGameSection { playingHawkle = true }
                        CampusPhotoSection(open: open)
                        CampusBranchSection(open: open)
                        ClubStrip(open: open)
                        VStack(alignment: .leading, spacing: 14) {
                            Text("Upcoming Events").sectionTitleFont()
                            if store.isLoadingFirstFeed {
                                DiscoverGridSkeleton()
                            } else {
                                DiscoverEventGrid(events: Array(store.allIndex.upcoming.prefix(9)), open: open)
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
        // No title: the search field is the header, as on Android.
        .safeAreaInset(edge: .top, spacing: 0) { searchBar }
        .toolbar(.hidden, for: .navigationBar)
        .overlay(alignment: .bottomTrailing) {
            if !searching && !OrganizerAccess.shared.programs.isEmpty {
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
        .onChange(of: searchFieldFocused) { _, focused in if focused { searchActive = true } }
        .onChange(of: searchActive) { _, active in if !active { selectedCategory = nil; query = "" } }
    }

    private var searchBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.primary)
                    .accessibilityHidden(true)
                TextField("Search events, clubs, venues…", text: $query)
                    .font(.brand(size: 17))
                    .focused($searchFieldFocused)
                    .submitLabel(.search)
                    .onSubmit(resignSearch)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 18)).foregroundStyle(.primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
            .background(Self.fieldFill, in: Capsule())
            .overlay(Capsule().stroke(.black.opacity(0.07), lineWidth: 0.7))
            .shadow(color: .black.opacity(0.05), radius: 10, y: 3)
            .contentShape(Capsule())
            .onTapGesture { searchFieldFocused = true }
            if searching {
                Button {
                    resignSearch()
                    searchActive = false
                } label: {
                    Image(systemName: "xmark").font(.system(size: 17, weight: .semibold)).foregroundStyle(.primary)
                        .frame(width: 44, height: 44)
                        .background(Self.fieldFill, in: Circle())
                        .overlay(Circle().stroke(.black.opacity(0.07), lineWidth: 0.7))
                        .shadow(color: .black.opacity(0.05), radius: 10, y: 3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close search")
                .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 11)
        .background { PageBackground(plain: true) }
    }

    private static let fieldFill = HawkstopColors.dynamic(light: UIColor(red: 0.984, green: 0.984, blue: 0.984, alpha: 1),
                                                          dark: UIColor(red: 0.173, green: 0.173, blue: 0.180, alpha: 1))

    private func resignSearch() {
        searchFieldFocused = false
        dismissEditingKeyboard()
    }
}

