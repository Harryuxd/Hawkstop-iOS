import SwiftUI
import HawkstopKit

/// Ticket descriptions apply to the entire doubleheader, so show both published tip-off times.
struct TicketEventDetailsSection: View {
    @Environment(EventStore.self) private var store
    @State private var event: CampusEvent

    init(event: CampusEvent) { _event = State(initialValue: event) }

    var body: some View {
        Group {
            if let details = store.ticketDetails(for: event) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Event details").font(.brand(.headline)).accessibilityAddTraits(.isHeader)
                    Text(EventDetailSheet.linkified(details.description))
                        .font(.brand(.subheadline)).lineSpacing(5).textSelection(.enabled)
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
            }
        }
        .task(id: event.id) { event = await store.details(for: event) }
    }
}
