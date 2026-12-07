import SwiftUI
import HawkstopKit

/// A mosaic with feathered title blur and full-colour photos fading into their
/// own sampled colour. Laurier gold carries completion.
struct BucketHybridCardsView: View {
    var store: BucketListStore
    let onSelect: (BucketItem) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if store.filteredItems.isEmpty {
            BucketCardsEmptyState(store: store)
        } else {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(store.cardSections) { section in
                    Section {
                        ForEach(BucketMosaic.rows(section.items, singleColumn: typeSize.isAccessibilitySize)) { row in
                            HStack(spacing: 12) {
                                ForEach(row.items) { item in
                                    HybridCard(item: item, store: store, wide: row.isWide) { onSelect(item) }
                                }
                            }
                        }
                    } header: {
                        HybridSectionHeader(section: section, store: store).padding(.horizontal, 4).padding(.top, 16)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }
}

private struct HybridSectionHeader: View {
    let section: BucketCardSection
    var store: BucketListStore

    var body: some View {
        let done = section.items.filter(store.isCompleted).count
        HStack(alignment: .firstTextBaseline) {
            BucketSectionHeader(section: section)
            Text("\(done)/\(section.items.count)")
                .font(.openSans(size: 13, weight: .bold, relativeTo: .footnote))
                .monospacedDigit()
                .foregroundStyle(done == section.items.count ? .black : HawkstopColors.textSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(done == section.items.count ? HawkstopColors.laurierGold : HawkstopColors.pillBackground, in: Capsule())
                .accessibilityLabel("\(done) of \(section.items.count) experienced")
        }
    }
}

private struct HybridCard: View {
    let item: BucketItem
    var store: BucketListStore
    let wide: Bool
    let open: () -> Void
    @ScaledMetric(relativeTo: .title2) private var wideHeight = 230
    @ScaledMetric(relativeTo: .title2) private var tallHeight = 270

    private var groupedValue: String {
        let done = store.completedOptions(for: item).count
        if done > 0 { return "\(done) of \(item.options(for: store.selectedCampus ?? .waterloo).count) tried" }
        return store.isCompleted(item) ? "Completed" : "To do"
    }

    var body: some View {
        let asset = item.photo(for: store.selectedCampus ?? .waterloo).assetName
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        PhotoColorReader(asset: asset, placeholder: item.category.laurierTone.deep) { color in
            Button(action: open) {
                VStack(alignment: .leading, spacing: 3) {
                    Spacer(minLength: 56)
                    Text(item.category.rawValue)
                        .font(.openSans(size: 13, weight: .semibold, relativeTo: .footnote))
                        .foregroundStyle(.white.opacity(0.82))
                    Text(item.title)
                        .font(.openSans(size: wide ? 24 : 20, weight: .bold, relativeTo: .title2))
                        .lineLimit(4)
                        .minimumScaleFactor(0.8)
                    if wide {
                        Text(item.description)
                            .font(.openSans(size: 14, relativeTo: .subheadline))
                            .foregroundStyle(.white.opacity(0.78))
                            .lineLimit(2)
                    }
                }
                .foregroundStyle(.white)
                .multilineTextAlignment(.leading)
                .padding(16)
                .frame(maxWidth: .infinity, minHeight: wide ? wideHeight : tallHeight, alignment: .bottomLeading)
                .background {
                    FeatherBlur(radius: 24, start: 0.4, end: 0.8) { BucketPhotoFill(asset: asset) }
                        .overlay {
                            LinearGradient(stops: [
                                .init(color: .black.opacity(0.16), location: 0),
                                .init(color: color.opacity(0), location: 0.28),
                                .init(color: color.opacity(0.72), location: 0.68),
                                .init(color: color.opacity(0.95), location: 1),
                            ], startPoint: .top, endPoint: .bottom)
                        }
                }
                .clipShape(shape)
                .contentShape(shape)
            }
            .buttonStyle(.plain)
        }
        .accessibilityLabel("\(item.title), \(item.category.rawValue), \(item.points) points")
        .accessibilityValue(item.isGrouped ? groupedValue : "")
        .accessibilityHint(item.isGrouped ? "Opens experience details to choose what you tried" : "Opens experience details")
        .overlay(alignment: .topTrailing) { BucketCompletionPill(item: item, store: store).padding(4) }
        .bucketCardInteractions(item: item, store: store)
    }
}
