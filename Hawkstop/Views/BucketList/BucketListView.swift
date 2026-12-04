import SwiftUI
import HawkstopKit

public enum BucketViewMode: String, CaseIterable, Identifiable {
    case cards = "Experiences"
    case roadmap = "Your journey"
    public var id: String { rawValue }
    public var icon: String { self == .cards ? "list.bullet" : "map" }
}

public struct BucketListView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var store = BucketListStore.shared
    @State private var viewMode: BucketViewMode = .cards
    @State private var selectedItem: BucketItem?
    @State private var showingFilters = false
    @AppStorage("bucketLayoutVariant") private var variant = BucketCardVariant.calendar

    public init() {}

    public var body: some View {
        Group {
            if variant == .calendar {
                BucketSheetView(store: store, viewMode: $viewMode, onSelect: { selectedItem = $0 })
            } else {
                scrollPage
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if viewMode == .cards {
                BucketVariantButton(variant: $variant).padding(.trailing, 18).padding(.bottom, 14)
            }
        }
        .animation(.snappy, value: variant)
        .sheet(isPresented: $showingFilters) { BucketFilterSheet(store: store) }
        .accessibilityHidden(selectedItem != nil)
        .allowsHitTesting(selectedItem == nil)
        .fullScreenCover(item: $selectedItem) { item in
            FullScreenEventSheet { BucketDetailSheet(item: item, store: store) }
        }
    }

    private var scrollPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: viewMode == .cards ? 4 : 20) {
                introduction.padding(.horizontal, 20)
                if viewMode == .roadmap {
                    BucketRoadmapView(store: store, onSelect: { selectedItem = $0 })
                } else if variant == .explore {
                    BucketExploreCardsView(store: store, onSelect: { selectedItem = $0 })
                } else {
                    BucketHybridCardsView(store: store, onSelect: { selectedItem = $0 })
                }
            }
            .padding(.top, 12)
            .padding(.bottom, viewMode == .cards ? 96 : 0)
        }
        .background { BucketPageBackground() }
        .navigationTitle("Bucket List")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $store.searchQuery, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search Laurier experiences")
        .scrollDismissesKeyboard(.interactively)
        .autocorrectionDisabled()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showingFilters = true } label: {
                    Image(systemName: hasFilters ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease")
                        .foregroundStyle(HawkstopColors.accent)
                }
                .tint(HawkstopColors.accent)
                .accessibilityLabel("Filter experiences")
                .accessibilityValue(hasFilters ? "Filters applied" : "All experiences")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Sort by", selection: $store.sortOption) {
                        ForEach(BucketSortOption.allCases) { Text($0.shortTitle).tag($0) }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .foregroundStyle(HawkstopColors.accent)
                }
                .tint(HawkstopColors.accent)
                .accessibilityLabel("Sort experiences")
            }
        }
    }

    private var hasFilters: Bool {
        store.selectedYear != nil || store.selectedCategory != nil || store.completionFilter != .all
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Menu {
                    Picker("Campus", selection: $store.selectedCampus) {
                        Text("Waterloo").tag(Optional(BucketCampus.waterloo))
                        Text("Brantford").tag(Optional(BucketCampus.brantford))
                    }
                } label: {
                    let layout = typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                        : AnyLayout(HStackLayout(spacing: 8))
                    layout {
                        HStack(spacing: 8) {
                            Text(store.selectedCampus?.rawValue ?? "Waterloo")
                                .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                            Image(systemName: "chevron.down").font(.subheadline.weight(.semibold))
                        }
                        if !typeSize.isAccessibilitySize { Spacer() }
                        Text("\(store.totalCount) experiences").font(.brand(.caption))
                            .foregroundStyle(HawkstopColors.textSecondary)
                    }
                    .font(.brand(.title2, weight: .bold))
                    .foregroundStyle(HawkstopColors.textPrimary)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("Campus")
                .accessibilityValue(store.selectedCampus?.rawValue ?? "Waterloo")
                Text("Your Golden Hawk years, one memory at a time.")
                    .font(.brand(.subheadline))
                    .foregroundStyle(HawkstopColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 10) {
                let layout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
                layout {
                    Text("\(store.completedCount) of \(store.totalCount) experienced")
                        .fixedSize(horizontal: false, vertical: true)
                        .font(.brand(.subheadline, weight: .semibold))
                    if !typeSize.isAccessibilitySize { Spacer() }
                    Label { Text("\(store.totalPointsEarned) pts") } icon: { HawkCoin(size: 14, relativeTo: .caption) }
                        .font(.brand(.caption, weight: .semibold))
                        .foregroundStyle(HawkstopColors.textSecondary)
                }
                ProgressView(value: store.progressFraction)
                    .tint(HawkstopColors.laurierGold)
                    .accessibilityLabel("Bucket list progress")
                    .accessibilityValue("\(store.completedCount) of \(store.totalCount) completed")
            }
            UnderlineTabs(
                titles: BucketViewMode.allCases.map(\.rawValue),
                selection: Binding(
                    get: { BucketViewMode.allCases.firstIndex(of: viewMode) ?? 0 },
                    set: { if BucketViewMode.allCases.indices.contains($0) { viewMode = BucketViewMode.allCases[$0] } }
                )
            )
        }
        .sensoryFeedback(.selection, trigger: viewMode)
        .sensoryFeedback(.selection, trigger: store.selectedCampus)
    }
}

/// Light grey in light mode; Discover's purple-to-black glow in dark mode.
private struct BucketPageBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if colorScheme == .dark {
            CampusBackground()
        } else {
            HomeCardStyle.pageBackground.ignoresSafeArea()
        }
    }
}

#Preview {
    NavigationStack { BucketListView() }
        .environment(EventStore())
        .environment(VenueMapStore())
}
