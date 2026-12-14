import SwiftUI
import HawkstopKit

/// The Calendar tab's layout for the bucket list: campus and progress on purple, over a light card of search,
/// filter pills and the Hybrid photo cards.
struct BucketSheetView: View {
    @Bindable var store: BucketListStore
    @Binding var viewMode: BucketViewMode
    let onSelect: (BucketItem) -> Void
    @State private var givingFeedback = false
    @State private var feedbackSent = false

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                BucketSheetHeader(store: store, viewMode: $viewMode)
                progress
            }
            .padding(.bottom, 16)
            .background(HawkstopColors.header.padding(.bottom, -56).ignoresSafeArea(edges: .top))
            sheet
        }
        .background(Color.black.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.selection, trigger: viewMode)
        .sensoryFeedback(.selection, trigger: store.selectedCampus)
        .sheet(isPresented: $givingFeedback) {
            BucketFeedbackSheet(campus: store.selectedCampus ?? .waterloo) { feedbackSent = true }
                .presentationDetents([.medium, .large])
        }
        .alert("Thanks!", isPresented: $feedbackSent) { Button("OK") {} } message: { Text("Your feedback went straight to the Hawkstop team.") }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(store.completedCount) of \(store.totalCount) experienced")
                .font(.appFont(size: 13, weight: .semibold, relativeTo: .footnote))
                .foregroundStyle(BucketSheetPalette.headerTitle)
            GeometryReader { geometry in
                Capsule().fill(.white.opacity(0.14))
                    .overlay(alignment: .leading) {
                        Capsule().fill(HawkstopColors.laurierGold)
                            .frame(width: max(12, geometry.size.width * store.progressFraction))
                    }
            }
            .frame(height: 12)
            .animation(.snappy, value: store.progressFraction)
        }
        .padding(.horizontal, 19.6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bucket list progress")
        .accessibilityValue("\(store.completedCount) of \(store.totalCount) experienced, \(store.totalPointsEarned) points")
    }

    private var sheet: some View {
        VStack(spacing: 0) {
            Text(viewMode.rawValue)
                .font(.appFont(size: 19.5, weight: .semibold, relativeTo: .title3)).tracking(-0.32)
                .padding(.top, 16)
                .foregroundStyle(BucketSheetPalette.ink)
                .contentTransition(.opacity)
                .accessibilityAddTraits(.isHeader)
                .frame(minHeight: 44)
                .padding(.top, 9)
                .padding(.bottom, 12)
            BucketSearchField(query: $store.searchQuery)
                .padding(.horizontal, 19.5).padding(.bottom, 10)
            filterRow
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(BucketSheetPalette.sheet)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 56, topTrailingRadius: 56, style: .continuous))
    }

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7.5) {
                BucketSheetFilterMenu(store: store)
                BucketSheetSortMenu(sort: $store.sortOption)
                ForEach([CompletionFilter.uncompleted, .completed]) { filter in
                    BucketSheetPill(title: filter.shortName, isSelected: store.completionFilter == filter) {
                        store.completionFilter = store.completionFilter == filter ? .all : filter
                    }
                }
                ForEach(BucketCategory.allCases) { item in
                    BucketSheetPill(title: item.rawValue, icon: item.faIcon, tint: item.color, isSelected: store.selectedCategory == item) {
                        store.selectedCategory = store.selectedCategory == item ? nil : item
                    }
                }
            }
            .padding(.horizontal, 19.5).padding(.vertical, 1)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .padding(.bottom, 2)
    }

    @ViewBuilder private var content: some View {
        ScrollView {
            BucketFeedbackCard { givingFeedback = true }
                .padding(.horizontal, 16).padding(.top, 4)
            Group {
                if viewMode == .roadmap {
                    BucketRoadmapView(store: store, onSelect: onSelect).padding(.top, 12)
                } else if store.filteredItems.isEmpty {
                    VStack(spacing: 4) {
                        AppEmptyState(title: "No Experiences Found",
                                      message: "Try another search or clear your filters.", icon: .magnifyingGlass, compact: true)
                        Button("Clear search and filters") { store.resetFilters() }
                            .font(.appFont(size: 13, weight: .semibold, relativeTo: .footnote))
                            .foregroundStyle(BucketSheetPalette.ink)
                            .padding(.horizontal, 14)
                            .modifier(BucketSheetPillShape())
                            .buttonStyle(.plain)
                    }
                    .padding(.top, 24)
                } else {
                    BucketHybridCardsView(store: store, onSelect: onSelect)
                }
            }
            .scrollsToTopOnTabReselection()
        }
        .scrollDismissesKeyboard(.interactively)
        .contentMargins(.top, 8, for: .scrollContent)
        .contentMargins(.bottom, 96, for: .scrollContent)
        .overlay(alignment: .top) {
            LinearGradient(colors: [BucketSheetPalette.sheet, BucketSheetPalette.sheet.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 18)
                .allowsHitTesting(false)
        }
        .animation(.snappy, value: viewMode)
    }
}

enum BucketSheetPalette {
    static let sheet = HawkstopColors.sheet
    static let ink = HawkstopColors.sheetInk
    static let inkInverse = HawkstopColors.sheetInkInverse
    static let meta = HawkstopColors.sheetMeta
    static let pillStroke = HawkstopColors.sheetStroke
    static let headerTitle = Color.white.opacity(0.9)
    static let headerSubtitle = Color.white.opacity(0.65)
}

/// Campus thumbnail and picker on the left, the journey toggle on the right.
private struct BucketSheetHeader: View {
    @Bindable var store: BucketListStore
    @Binding var viewMode: BucketViewMode
    @State private var showingPoints = false

    private var campus: BucketCampus { store.selectedCampus ?? .waterloo }

    var body: some View {
        HStack(spacing: 11.4) {
            Image(campus == .brantford ? "campus-brantford" : "campus-waterloo").resizable().scaledToFill()
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 15.5, style: .continuous))
                .accessibilityHidden(true)
            Menu {
                Picker("Campus", selection: $store.selectedCampus) {
                    Text("Waterloo").tag(Optional(BucketCampus.waterloo))
                    Text("Brantford").tag(Optional(BucketCampus.brantford))
                }
            } label: {
                VStack(alignment: .leading, spacing: 1.7) {
                    HStack(spacing: 3.5) {
                        Text(campus.rawValue).font(.appFont(size: 16, weight: .semibold, relativeTo: .headline))
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                    }
                    .foregroundStyle(BucketSheetPalette.headerTitle)
                    Text("Bucket List")
                        .font(.appFont(size: 12.8, weight: .medium, relativeTo: .caption)).tracking(-0.12)
                        .foregroundStyle(BucketSheetPalette.headerSubtitle)
                }
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Campus, \(campus.rawValue)")
            Spacer(minLength: 0)
            // Opens Rewards, as the points on Home do.
            Button { showingPoints = true } label: {
                HStack(spacing: 6) {
                    HawkCoin(size: 22, relativeTo: .subheadline)
                    Text("\(StreakStore.shared.totalPoints)")
                        .font(.appFont(size: 17, weight: .bold, relativeTo: .subheadline))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 13)
                .frame(height: 44)
                .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .animation(.snappy, value: StreakStore.shared.totalPoints)
            .accessibilityLabel("Points, \(StreakStore.shared.totalPoints)")
            .sheet(isPresented: $showingPoints) {
                NavigationStack { PointsStreakView() }
            }
            Button {
                withAnimation(.snappy) { viewMode = viewMode == .cards ? .roadmap : .cards }
            } label: {
                Image(systemName: viewMode == .cards ? "chart.bar.xaxis" : "list.bullet")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(viewMode == .cards ? "Show your journey" : "Show campus experiences")
        }
        .padding(.leading, 19.6).padding(.trailing, 20)
        .frame(height: 51)
        .padding(.top, 3)
    }
}

private struct BucketSearchField: View {
    @Binding var query: String

    var body: some View {
        HStack(spacing: 8) {
            FAIcon(.magnifyingGlass, size: 13, color: BucketSheetPalette.meta).frame(width: 16, height: 16)
            TextField("Search Laurier experiences", text: $query)
                .font(.appFont(size: 14, weight: .medium, relativeTo: .subheadline))
                .foregroundStyle(BucketSheetPalette.ink)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 15))
                        .foregroundStyle(BucketSheetPalette.meta)
                        .frame(width: 32, height: 32).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 12).padding(.trailing, 4)
        .frame(minHeight: 40)
        .background(BucketSheetPalette.sheet, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(BucketSheetPalette.pillStroke, lineWidth: 1))
    }
}

private struct BucketSheetPillShape: ViewModifier {
    var isSelected = false
    func body(content: Content) -> some View {
        content
            .frame(height: 32)
            .background(isSelected ? BucketSheetPalette.ink : BucketSheetPalette.sheet, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(isSelected ? BucketSheetPalette.ink : BucketSheetPalette.pillStroke, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct BucketSheetPill: View {
    let title: String
    var icon: FontAwesomeIcon?
    var tint: Color = BucketSheetPalette.ink
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { FAIcon(icon, size: 15, color: isSelected ? BucketSheetPalette.inkInverse : tint).frame(width: 16, height: 16) }
                Text(title).font(.appFont(size: 13, weight: .semibold, relativeTo: .footnote))
                    .foregroundStyle(isSelected ? BucketSheetPalette.inkInverse : BucketSheetPalette.ink)
                    .lineLimit(1)
            }
            .padding(.horizontal, 11)
            .modifier(BucketSheetPillShape(isSelected: isSelected))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}

/// The sliders pill: every filter in one menu, plus a reset.
private struct BucketSheetFilterMenu: View {
    @Bindable var store: BucketListStore
    private var isFiltering: Bool {
        store.selectedYear != nil || store.selectedCategory != nil || store.completionFilter != .all
    }

    var body: some View {
        Menu {
            Picker("Status", selection: $store.completionFilter) {
                ForEach(CompletionFilter.allCases) { Text($0.rawValue).tag($0) }
            }
            Picker("Suggested year", selection: $store.selectedYear) {
                Text("Any year").tag(BucketYear?.none)
                ForEach(BucketYear.allCases) { Text($0.shortTitle).tag(Optional($0)) }
            }
            Picker("Category", selection: $store.selectedCategory) {
                Text("All categories").tag(BucketCategory?.none)
                ForEach(BucketCategory.allCases) { Text($0.rawValue).tag(Optional($0)) }
            }
            if isFiltering {
                Button("Clear filters", role: .destructive) {
                    store.selectedYear = nil; store.selectedCategory = nil; store.completionFilter = .all
                }
            }
        } label: {
            Image(systemName: "slider.horizontal.3").font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isFiltering ? BucketSheetPalette.inkInverse : BucketSheetPalette.ink)
                .frame(width: 40)
                .modifier(BucketSheetPillShape(isSelected: isFiltering))
        }
        .accessibilityLabel(isFiltering ? "Filters, active" : "Filters")
    }
}

private struct BucketSheetSortMenu: View {
    @Binding var sort: BucketSortOption
    var body: some View {
        Menu {
            Picker("Sort", selection: $sort) {
                ForEach(BucketSortOption.allCases) { Text($0.shortTitle).tag($0) }
            }
        } label: {
            HStack(spacing: 6) {
                Text(sort == .idAsc ? "Sort" : sort.shortTitle).font(.appFont(size: 13, weight: .semibold, relativeTo: .footnote))
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
            }
            .foregroundStyle(BucketSheetPalette.ink)
            .padding(.horizontal, 12.5)
            .modifier(BucketSheetPillShape())
        }
        .accessibilityLabel("Sort experiences, \(sort.shortTitle)")
    }
}

private extension BucketCategory {
    var faIcon: FontAwesomeIcon {
        switch self {
        case .athletics: .personRunning
        case .social: .users
        case .academics: .book
        case .food: .utensils
        case .milestone: .trophy
        }
    }
}
