import SwiftUI
import HawkstopKit

public struct BucketRoadmapView: View {
    @Bindable var store: BucketListStore
    let onSelect: (BucketItem) -> Void
    @State private var activeYear: BucketYear = .year1

    public init(store: BucketListStore, onSelect: @escaping (BucketItem) -> Void) {
        self.store = store
        self.onSelect = onSelect
    }

    private var items: [BucketItem] { store.filteredItems.filter { $0.year == activeYear } }

    public var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Picker("Suggested year", selection: $activeYear) {
                ForEach(BucketYear.allCases) { Text($0.shortTitle).tag($0) }
            }.pickerStyle(.segmented)
            VStack(alignment: .leading, spacing: 8) {
                Text(activeYear.title).font(.brand(.title3, weight: .bold))
                Text(activeYear.subtitle).font(.brand(.subheadline)).foregroundStyle(HawkstopColors.textSecondary)
                ProgressView(value: store.progressFraction(for: activeYear))
                    .tint(HawkstopColors.laurierGold)
                    .accessibilityLabel("\(activeYear.shortTitle) progress")
                Text("\(store.completedCount(for: activeYear)) of \(store.totalCount(for: activeYear)) experienced")
                    .font(.brand(.caption)).foregroundStyle(HawkstopColors.textSecondary)
            }
            Text("A little inspiration for each chapter. Every experience is yours to try at any time.")
                .font(.brand(.subheadline)).foregroundStyle(HawkstopColors.textSecondary)
            if items.isEmpty {
                ContentUnavailableView("No experiences in this chapter", systemImage: "sparkles", description: Text("Choose another year or adjust your search and filters."))
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(items) { item in
                        Button { onSelect(item) } label: {
                            HStack(alignment: .top, spacing: 14) {
                                VStack(spacing: 0) {
                                    Image(systemName: store.isCompleted(item) ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(store.isCompleted(item) ? HawkstopColors.textPrimary : HawkstopColors.textSecondary)
                                    Rectangle().fill(HawkstopColors.divider).frame(width: 1).frame(maxHeight: .infinity).padding(.top, 8)
                                }.frame(width: 24).accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 8) {
                                    // Overlaid so wide photos fill the frame without widening the row.
                                    Color.clear.frame(maxWidth: .infinity).frame(height: 140)
                                        .overlay { Image(item.photo(for: store.selectedCampus ?? .waterloo).assetName).resizable().scaledToFill() }
                                        .clipShape(RoundedRectangle(cornerRadius: 14))
                                        .accessibilityHidden(true)
                                    Text(item.title).font(.brand(.headline, weight: .semibold))
                                    Text("\(item.campus.rawValue) · \(item.points) pts\(item.isGrouped ? " · Choose one or more" : "")")
                                        .font(.brand(.caption)).foregroundStyle(HawkstopColors.textSecondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.bottom, 24)
                            }
                            .foregroundStyle(HawkstopColors.textPrimary)
                            .multilineTextAlignment(.leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityValue(store.isCompleted(item) ? "Completed" : "To do")
                        .accessibilityHint("Opens experience details")
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 24)
        .onChange(of: store.selectedYear) { _, year in if let year { activeYear = year } }
        .onAppear { if let year = store.selectedYear { activeYear = year } }
        .onChange(of: activeYear) { _, year in
            if store.selectedYear != nil, store.selectedYear != year { store.selectedYear = year }
        }
        .sensoryFeedback(.selection, trigger: activeYear)
    }
}
