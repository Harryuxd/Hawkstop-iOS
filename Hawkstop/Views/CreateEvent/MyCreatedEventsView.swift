import SwiftUI
import HawkstopKit

/// Local organizer workspace. Its events share the same feed model and detail presentation as imports.
struct MyCreatedEventsView: View {
    @Environment(EventStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var creating = false
    @State private var editing: EventDraft?
    @State private var selected: CampusEvent?
    @State private var deleting: EventDraft?
    @State private var error: String?
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { creating = true } label: { Label("Create Event", systemImage: "plus.circle.fill") }
                } footer: { Text("Create for Residence Education or LOCUS / FYLP. Events and drafts stay on this iPhone.") }
                Section("Your Events") {
                    if store.createdDrafts.isEmpty { Text("Your events will appear here.").foregroundStyle(.secondary) }
                    ForEach(store.createdDrafts.sorted { $0.start > $1.start }) { draft in
                        VStack(alignment: .leading, spacing: 8) {
                            Button { selected = draft.event(posterURL: CreatedEventsStorage.posterURL(draft.posterFilename)) } label: {
                                HStack(spacing: 14) {
                                    DraftCover(draft: draft).frame(width: 60, height: 60).clipShape(RoundedRectangle(cornerRadius: 12))
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(draft.title).font(.brand(.headline))
                                        Text(draft.branch.title).font(.brand(.caption)).foregroundStyle(.secondary)
                                        Text(draft.start, format: .dateTime.month().day().hour().minute()).font(.brand(.caption)).foregroundStyle(.secondary)
                                    }
                                }
                            }.buttonStyle(.plain)
                            HStack {
                                Button("Edit", systemImage: "pencil") { editing = draft }
                                Spacer()
                                Button("Delete", systemImage: "trash", role: .destructive) { deleting = draft }
                            }.font(.brand(.subheadline)).buttonStyle(.borderless)
                        }.padding(.vertical, 6)
                    }
                }
            }
            .navigationTitle("Your Events").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $creating) { CreateEventView { _ in } }
            .sheet(item: $editing) { draft in CreateEventView(editing: draft) { _ in } }
            .eventDetailSheet(item: $selected)
            .confirmationDialog("Delete this event from this iPhone?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
                Button("Delete Event", role: .destructive) {
                    guard let deleting else { return }
                    do { try store.deleteCreatedEvent("created-" + deleting.id) } catch { self.error = "Couldn’t delete the event. Please try again." }
                    self.deleting = nil
                }
                Button("Cancel", role: .cancel) { deleting = nil }
            }
            .alert("Your Events", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
        }
    }
}
