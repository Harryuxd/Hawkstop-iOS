import SwiftUI
import HawkstopKit

public enum BucketViewMode: String, CaseIterable, Identifiable {
    case cards = "Campus experiences"
    case roadmap = "Your journey"
    public var id: String { rawValue }
    public var icon: String { self == .cards ? "list.bullet" : "chart.bar.xaxis" }
}

public struct BucketListView: View {
    @State private var store = BucketListStore.shared
    @State private var viewMode: BucketViewMode = .cards
    @State private var selectedItem: BucketItem?

    public init() {}

    public var body: some View {
        BucketSheetView(store: store, viewMode: $viewMode, onSelect: { selectedItem = $0 })
            .accessibilityHidden(selectedItem != nil)
            .allowsHitTesting(selectedItem == nil)
            .fullScreenCover(item: $selectedItem) { item in
                FullScreenEventSheet { BucketDetailSheet(item: item, store: store) }
            }
    }
}

#Preview {
    NavigationStack { BucketListView() }
        .environment(EventStore())
        .environment(VenueMapStore())
}
