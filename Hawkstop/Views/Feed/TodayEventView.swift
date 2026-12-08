import SwiftUI
import HawkstopKit

struct TodayEventView: View {
    @Environment(EventStore.self) private var store
    @State private var category: EventCategory?
    let open: (CampusEvent) -> Void
    private var filtered: [CampusEvent] { store.events.filter { category == nil || $0.category == category } }
    var body: some View {
        let sections = EventDaySection.group(filtered)
        List {
            Picker("Category", selection: $category) {
                Text("All events").tag(EventCategory?.none)
                ForEach(EventCategory.allCases) { Text($0.rawValue).tag(Optional($0)) }
            }.listRowBackground(Color.clear).listRowSeparator(.hidden)
            DatedEventList(sections: sections, open: open)
        }.listStyle(.plain).scrollContentBackground(.hidden).background { PageBackground() }
            .dayTitleBar("Events", days: sections.map(\.day))
            .navigationTitle("Events").navigationBarTitleDisplayMode(.inline)
    }
}
