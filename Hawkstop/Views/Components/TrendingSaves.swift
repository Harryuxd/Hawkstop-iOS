import SwiftUI
import HawkstopKit

/// "· 🔥 12" in an event's meta line once enough students have saved it. Inherits the line's font and colour.
struct TrendingSavesMeta: View {
    @Environment(EventStore.self) private var store
    let eventID: String

    var body: some View {
        let count = store.saveCounts.count(for: eventID)
        if store.saveCounts.isTrending(eventID) {
            Text("·")
            HStack(spacing: 3) {
                FAIcon(.fire, size: 10, color: HawkstopColors.orange)
                Text("\(count)").monospacedDigit().contentTransition(.numericText())
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Trending, saved by \(count) students")
        }
    }
}

/// The event page's trending pill, beside the title meta.
struct TrendingSavesBadge: View {
    @Environment(EventStore.self) private var store
    let eventID: String

    var body: some View {
        let count = store.saveCounts.count(for: eventID)
        if store.saveCounts.isTrending(eventID) {
            HStack(spacing: 5) {
                FAIcon(.fire, size: 13, color: HawkstopColors.orange)
                Text("\(count) saved").monospacedDigit().contentTransition(.numericText())
            }
            .font(.openSans(.subheadline, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10).frame(height: 28)
            .background(HawkstopColors.orange.opacity(0.18), in: Capsule())
            .animation(.snappy, value: count)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Trending, saved by \(count) students")
        }
    }
}
