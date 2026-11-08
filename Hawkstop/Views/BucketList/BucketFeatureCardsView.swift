import SwiftUI
import HawkstopKit

/// Variant B, after Matter: paged carousels per category of tall cards whose photo feathers into its own colour.
/// Searches, filters and other sorts show the same cards in one column.
struct BucketFeatureCardsView: View {
    var store: BucketListStore
    let onSelect: (BucketItem) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if store.filteredItems.isEmpty {
            BucketCardsEmptyState(store: store)
        } else {
            let sections = store.cardSections
            let grouped = sections.first?.id != "all"
            LazyVStack(alignment: .leading, spacing: 28) {
                ForEach(sections) { section in
                    VStack(alignment: .leading, spacing: 12) {
                        BucketSectionHeader(section: section).padding(.horizontal, 20)
                        if grouped {
                            ScrollView(.horizontal) {
                                LazyHStack(alignment: .top, spacing: 14) {
                                    ForEach(section.items) { item in
                                        FeatureCard(item: item, store: store) { onSelect(item) }
                                            .containerRelativeFrame(.horizontal) { width, _ in
                                                typeSize.isAccessibilitySize ? width - 40 : min(width * 0.8, 340)
                                            }
                                    }
                                }
                                .scrollTargetLayout()
                            }
                            .scrollTargetBehavior(.viewAligned)
                            .contentMargins(.horizontal, 20, for: .scrollContent)
                            .scrollIndicators(.hidden)
                        } else {
                            LazyVStack(spacing: 22) {
                                ForEach(section.items) { item in
                                    FeatureCard(item: item, store: store) { onSelect(item) }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                }
            }
            .padding(.top, 12)
        }
    }
}

private struct FeatureCard: View {
    let item: BucketItem
    var store: BucketListStore
    let open: () -> Void
    @ScaledMetric(relativeTo: .body) private var height = 400

    private var campusText: String { item.campus == .all ? "Waterloo & Brantford" : item.campus.rawValue }

    var body: some View {
        let asset = item.photo(for: store.selectedCampus ?? .waterloo).assetName
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        VStack(alignment: .leading, spacing: 8) {
            Text(item.category.rawValue)
                .font(.brand(.subheadline, weight: .medium))
                .foregroundStyle(HawkstopColors.textSecondary)
                .padding(.leading, 2)
                .accessibilityHidden(true)
            PhotoColorReader(asset: asset, placeholder: item.category.laurierTone.deep) { color in
                Button(action: open) {
                    VStack(alignment: .leading, spacing: 6) {
                        Spacer(minLength: height * 0.5)
                        Text(campusText)
                            .font(.openSans(size: 14, weight: .semibold, relativeTo: .subheadline))
                            .foregroundStyle(.white.opacity(0.85))
                        Text(item.title)
                            .font(.openSans(size: 20, weight: .bold, relativeTo: .title3))
                            .lineLimit(3)
                        Text(item.description)
                            .font(.openSans(size: 15, relativeTo: .subheadline))
                            .foregroundStyle(.white.opacity(0.78))
                            .lineLimit(3)
                    }
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                    .padding(18)
                    .frame(maxWidth: .infinity, minHeight: height, alignment: .bottomLeading)
                    .background { FeatureArtwork(asset: asset, color: color) }
                    .clipShape(shape)
                    .contentShape(shape)
                    .shadow(color: color.opacity(0.28), radius: 14, y: 8)
                }
                .buttonStyle(.plain)
            }
            .accessibilityLabel("\(item.title), \(item.category.rawValue), \(campusText)")
            .accessibilityHint("Opens experience details")
            .overlay(alignment: .topTrailing) { BucketCompletionPill(item: item, store: store).padding(6) }
        }
        .bucketCardInteractions(item: item, store: store)
    }
}

/// The photo holds the top of the card, then softens through a blurred band into the colour it was sampled for.
private struct FeatureArtwork: View {
    let asset: String
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            let photoHeight = geometry.size.height * 0.64
            ZStack(alignment: .top) {
                color
                BucketPhotoFill(asset: asset).frame(height: photoHeight)
                BucketPhotoFill(asset: asset)
                    .frame(height: photoHeight)
                    .blur(radius: 26, opaque: true)
                    .mask(LinearGradient(stops: [
                        .init(color: .clear, location: 0.35), .init(color: .black, location: 0.75), .init(color: .clear, location: 1),
                    ], startPoint: .top, endPoint: .bottom))
                LinearGradient(stops: [
                    .init(color: color.opacity(0), location: 0.3),
                    .init(color: color.opacity(0.6), location: 0.5),
                    .init(color: color, location: 0.64),
                ], startPoint: .top, endPoint: .bottom)
            }
        }
        .accessibilityHidden(true)
    }
}
