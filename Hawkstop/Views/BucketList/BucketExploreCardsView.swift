import SwiftUI
import HawkstopKit

/// Variant A, after Tinder Explore: a mosaic of duotone photos washed in a Laurier colour per category,
/// with a feathered blur under the title.
struct BucketExploreCardsView: View {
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
                                    ExploreCard(item: item, store: store, wide: row.isWide) { onSelect(item) }
                                }
                            }
                        }
                    } header: {
                        BucketSectionHeader(section: section).padding(.horizontal, 4).padding(.top, 16)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }
}

private struct ExploreCard: View {
    let item: BucketItem
    var store: BucketListStore
    let wide: Bool
    let open: () -> Void
    @ScaledMetric(relativeTo: .title2) private var wideHeight = 220
    @ScaledMetric(relativeTo: .title2) private var tallHeight = 270

    var body: some View {
        let tone = item.category.laurierTone
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        Button(action: open) {
            VStack(alignment: .leading, spacing: 2) {
                Spacer(minLength: 56)
                Text(item.category.rawValue)
                    .font(.openSans(size: 13, weight: .semibold, relativeTo: .footnote))
                    .foregroundStyle(.white.opacity(0.82))
                Text(item.title)
                    .font(.openSans(size: wide ? 26 : 22, weight: .bold, relativeTo: .title2))
                    .lineLimit(4)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(.white)
            .multilineTextAlignment(.leading)
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: wide ? wideHeight : tallHeight, alignment: .bottomLeading)
            .background {
                FeatherBlur(radius: 20, start: 0.5, end: 0.9) {
                    BucketPhotoFill(asset: item.photo(for: store.selectedCampus ?? .waterloo).assetName)
                        .grayscale(1)
                        .contrast(1.08)
                        .colorMultiply(tone.wash)
                }
                .overlay {
                    LinearGradient(stops: [
                        .init(color: .black.opacity(0.18), location: 0),
                        .init(color: tone.deep.opacity(0), location: 0.3),
                        .init(color: tone.deep.opacity(0.88), location: 1),
                    ], startPoint: .top, endPoint: .bottom)
                }
            }
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.title), \(item.category.rawValue), \(item.points) points")
        .accessibilityHint("Opens experience details")
        .overlay(alignment: .topTrailing) { BucketCompletionPill(item: item, store: store).padding(4) }
        .bucketCardInteractions(item: item, store: store)
    }
}
