import SwiftUI
import HawkstopKit

struct SavedEventsView: View {
    @Environment(EventStore.self) private var store
    let open: (CampusEvent) -> Void
    var body: some View {
        List {
                BrowseHeader(title: "Saved")
                HStack {
                    Text("Your Shortlist").font(.brand(.title3, weight: .bold))
                    Spacer()
                    Text("\(store.savedEvents.count) events").font(.brand(.caption)).foregroundStyle(HawkstopColors.textSecondary)
                }
                if store.savedEvents.isEmpty {
                    AppEmptyState(title: "Nothing Saved, Yet", message: "Save events you love and find them here.", icon: .bookmark)
                        .padding(.top, 48)
                } else {
                    DatedEventList(events: store.savedEvents.sorted { $0.startDate < $1.startDate }, open: open)
                }
        }.listStyle(.plain).scrollContentBackground(.hidden).background { CampusBackground() }.toolbar(.hidden, for: .navigationBar)
    }
}
