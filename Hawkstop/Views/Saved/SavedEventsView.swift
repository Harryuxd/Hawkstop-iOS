import SwiftUI
import HawkstopKit

/// Saved events: what's coming up, then an archive of saved events that have already happened.
struct SavedEventsView: View {
    @Environment(EventStore.self) private var store
    let open: (CampusEvent) -> Void
    @State private var showingArchive = false

    var body: some View {
        let upcoming = store.savedEvents.filter { $0.isUpcoming() }
        let archived = store.archivedSavedEvents
        let upcomingSections = EventDaySection.group(upcoming)
        let archivedSections = showingArchive ? Array(EventDaySection.group(archived).reversed()) : []
        List {
            if upcoming.isEmpty {
                AppEmptyState(title: "Nothing Coming Up", message: "Save events you love and find them here.", icon: .bookmark)
                    .padding(.vertical, 32)
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            } else {
                DatedEventList(sections: upcomingSections, open: open)
            }
            if !archived.isEmpty {
                Section {
                    if showingArchive {
                        DatedEventList(sections: archivedSections, open: open)
                            .opacity(0.7)
                    }
                } header: {
                    Button { withAnimation(.snappy) { showingArchive.toggle() } } label: {
                        HStack {
                            Label("Archive · \(archived.count) past", systemImage: "archivebox")
                                .font(.openSans(.subheadline, weight: .semibold))
                            Spacer()
                            Image(systemName: "chevron.down").font(.footnote.weight(.semibold))
                                .rotationEffect(.degrees(showingArchive ? 0 : -90))
                        }
                        .foregroundStyle(HawkstopColors.textSecondary)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(showingArchive ? "Hides past saved events" : "Shows past saved events")
                }
            }
        }
        .listStyle(.plain).scrollContentBackground(.hidden)
        .dayTitleBar("Saved", days: (upcomingSections + archivedSections).map(\.day))
        .background { PageBackground() }
        .navigationTitle("Saved").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}
