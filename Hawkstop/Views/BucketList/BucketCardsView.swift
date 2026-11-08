import SwiftUI
import HawkstopKit

/// Matches HomeEventListRow, with bucket metadata and a completion accessory.
public struct BucketCardsView: View {
    @Bindable var store: BucketListStore
    let onSelect: (BucketItem) -> Void

    public init(store: BucketListStore, onSelect: @escaping (BucketItem) -> Void) {
        self.store = store
        self.onSelect = onSelect
    }

    public var body: some View {
        Section {
            if store.filteredItems.isEmpty {
                ContentUnavailableView {
                    Label("No experiences found", systemImage: "magnifyingglass")
                } description: {
                    Text("Try another search or clear your filters.")
                } actions: {
                    Button("Clear search and filters") { store.resetFilters() }
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            } else {
                ForEach(store.filteredItems) { item in
                    BucketExperienceRow(item: item, store: store) { onSelect(item) }
                }
            }
        } header: {
            HStack {
                Text(store.completionFilter == .all ? "All experiences" : store.completionFilter.rawValue)
                Spacer()
                Text("\(store.filteredItems.count)").monospacedDigit()
            }
            .font(.brand(.subheadline, weight: .semibold))
            .foregroundStyle(HawkstopColors.textSecondary)
            .textCase(nil)
            .padding(.vertical, 4)
        }
    }
}

private struct BucketExperienceRow: View {
    let item: BucketItem
    var store: BucketListStore
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .footnote) private var metadataIconSize = 16
    private var completed: Bool { store.isCompleted(item) }
    private var campusText: String { item.campus == .all ? "Waterloo & Brantford" : item.campus.rawValue }

    var body: some View {
        Button(action: open) {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
            layout {
                Image(item.photo(for: store.selectedCampus ?? .waterloo).assetName)
                    .resizable().scaledToFill()
                    .frame(width: 72, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .font(.openSans(size: 15, weight: .bold, relativeTo: .subheadline))
                        .foregroundStyle(HawkstopColors.textPrimary)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.trailing, typeSize.isAccessibilitySize ? 0 : 28)
                    HStack(spacing: 5) {
                        Image(systemName: item.category.icon).font(.caption).frame(width: metadataIconSize, height: metadataIconSize)
                        Text("\(item.category.rawValue) · \(item.points) pts")
                    }
                    .font(.openSans(size: 13, weight: .medium, relativeTo: .footnote))
                    .foregroundStyle(HawkstopColors.textSecondary)
                    HStack(spacing: 5) {
                        HomeCardLocationPin()
                        Text(campusText)
                    }
                    .font(.openSans(size: 13, weight: .medium, relativeTo: .footnote))
                    .foregroundStyle(HawkstopColors.textSecondary)
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            }
            .homeRowCardSurface()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.title), \(item.category.rawValue), \(campusText), \(item.points) points")
        .accessibilityValue(completed ? "Completed" : "To do")
        .accessibilityHint("Opens experience details")
        .overlay(alignment: .topTrailing) {
            Button { store.toggleCompleted(item: item) } label: {
                Image(systemName: completed ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(completed ? HawkstopColors.laurierGold : HawkstopColors.textSecondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(completed ? "Mark \(item.title) as to do" : "Mark \(item.title) as experienced")
            .accessibilityValue(completed ? "Completed" : "To do")
        }
        .contextMenu {
            Button(completed ? "Mark as to do" : "Mark as experienced", systemImage: completed ? "arrow.uturn.backward" : "checkmark.circle") {
                store.toggleCompleted(item: item)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button { store.toggleCompleted(item: item) } label: {
                Label(completed ? "Undo" : "Complete", systemImage: completed ? "arrow.uturn.backward" : "checkmark")
            }.tint(HawkstopColors.laurierPurple)
        }
        .accessibilityAction(named: completed ? "Mark as to do" : "Mark as experienced") { store.toggleCompleted(item: item) }
        .sensoryFeedback(.selection, trigger: completed)
        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
}
