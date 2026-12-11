import SwiftUI
import HawkstopKit

/// Events published by the organizations this iPhone can post for, plus any older events that never left it.
struct MyCreatedEventsView: View {
    @Environment(EventStore.self) private var store
    @State private var access = OrganizerAccess.shared
    @State private var creating = false
    @State private var editingDraft: EventDraft?
    @State private var editingPost: IdentifiedPost?
    @State private var selected: CampusEvent?
    @State private var pending: PendingRemoval?
    @State private var working = false
    @State private var error: String?

    private struct IdentifiedPost: Identifiable {
        let post: OrganizerPost
        var id: String { post.id }
    }

    private enum PendingRemoval {
        case post(OrganizerPost)
        case coHost(OrganizerPost, ResidenceProgram)
        case local(EventDraft)
    }

    private var hosted: [OrganizerPost] {
        store.organizerPosts.filter { access.canPost(for: $0.organizerID) }.sorted { $0.draft.start > $1.draft.start }
    }

    private var coHosted: [(post: OrganizerPost, program: ResidenceProgram)] {
        store.organizerPosts.filter { !access.canPost(for: $0.organizerID) }
            .sorted { $0.draft.start > $1.draft.start }
            .flatMap { post in access.programs.filter { post.coHostIDs.contains($0.id) }.map { (post, $0) } }
    }

    var body: some View {
        List {
            if !access.programs.isEmpty {
                Section {
                    Button { creating = true } label: { Label("Create Event", systemImage: "plus.circle.fill") }
                }
            }
            Section("Published") {
                if hosted.isEmpty { Text("Events your organizations publish will appear here.").foregroundStyle(.secondary) }
                ForEach(hosted, id: \.id) { post in
                    row(post.draft, posterURL: post.posterURL) {
                        Button("Edit", systemImage: "pencil") { editingPost = IdentifiedPost(post: post) }
                        Spacer()
                        Button("Delete", systemImage: "trash", role: .destructive) { pending = .post(post) }
                    }
                }
            }
            if !coHosted.isEmpty {
                Section("Co-hosting") {
                    ForEach(coHosted, id: \.post.id) { item in
                        row(item.post.draft, posterURL: item.post.posterURL) {
                            Text("As \(item.program.name)").foregroundStyle(.secondary).lineLimit(1)
                            Spacer()
                            Button("Remove", systemImage: "person.crop.circle.badge.minus", role: .destructive) { pending = .coHost(item.post, item.program) }
                        }
                    }
                }
            }
            if !store.createdDrafts.isEmpty {
                Section {
                    ForEach(store.createdDrafts.sorted { $0.start > $1.start }) { draft in
                        row(draft, posterURL: CreatedEventsStorage.posterURL(draft.posterFilename)) {
                            Button("Publish", systemImage: "paperplane") { editingDraft = draft }
                            Spacer()
                            Button("Delete", systemImage: "trash", role: .destructive) { pending = .local(draft) }
                        }
                    }
                } header: { Text("Only on This iPhone") } footer: { Text("Created before publishing was available. Publish one to share it with students.") }
            }
        }
        .navigationTitle("Posted Events").navigationBarTitleDisplayMode(.inline)
        .disabled(working)
        .overlay { if working { ProgressView() } }
        .refreshable { await store.refreshOrganizerPosts() }
        .task { await store.refreshOrganizerPosts() }
        .sheet(isPresented: $creating) { CreateEventView { _ in } }
        .sheet(item: $editingDraft) { draft in CreateEventView(editing: draft) { _ in } }
        .sheet(item: $editingPost) { item in CreateEventView(publishedPost: item.post) { _ in } }
        .eventDetailSheet(item: $selected)
        .confirmationDialog(confirmTitle, isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
            Button(confirmButton, role: .destructive) { if let pending { remove(pending) } }
            Button("Cancel", role: .cancel) { pending = nil }
        } message: { Text(confirmMessage) }
        .alert("Posted Events", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
    }

    private func row<Actions: View>(_ draft: EventDraft, posterURL: URL?, @ViewBuilder actions: () -> Actions) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { selected = draft.event(posterURL: posterURL) } label: {
                HStack(spacing: 14) {
                    DraftCover(draft: draft).frame(width: 60, height: 60).clipShape(RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(draft.title).font(.brand(.headline))
                        Text(([draft.organizerName ?? draft.branch.title] + (draft.coHosts ?? []).map(\.name)).joined(separator: " · "))
                            .font(.brand(.caption)).foregroundStyle(.secondary).lineLimit(2)
                        Text(draft.start, format: .dateTime.month().day().hour().minute()).font(.brand(.caption)).foregroundStyle(.secondary)
                    }
                }
            }.buttonStyle(.plain)
            HStack { actions() }.font(.brand(.subheadline)).buttonStyle(.borderless)
        }.padding(.vertical, 6)
    }

    private var confirmTitle: String {
        switch pending {
        case .post: "Delete this event?"
        case .coHost(_, let program): "Remove \(program.name) as co-host?"
        case .local: "Delete this event from this iPhone?"
        case nil: ""
        }
    }
    private var confirmButton: String {
        if case .coHost = pending { return "Remove Co-host" }
        return "Delete Event"
    }
    private var confirmMessage: String {
        switch pending {
        case .post: "It disappears for every student, including co-hosts’ followers."
        case .coHost(let post, _): "The event stays up, hosted by \(post.draft.organizerName ?? "its organizer")."
        default: ""
        }
    }

    private func remove(_ removal: PendingRemoval) {
        pending = nil
        switch removal {
        case .local(let draft):
            do { try store.deleteCreatedEvent("created-" + draft.id) } catch { self.error = "Couldn’t delete the event. Please try again." }
        case .post(let post): delete(post.id, as: post.organizerID)
        case .coHost(let post, let program): delete(post.id, as: program.id)
        }
    }

    /// The worker deletes the event for its lead host and only drops the co-host for anyone else.
    private func delete(_ postID: String, as organizerID: String) {
        working = true
        Task {
            defer { working = false }
            do {
                let updated = try await access.authorized(as: organizerID) {
                    try await OrganizerPostsService.delete(id: postID, credentials: $0, appKey: PushRegistration.appKey)
                }
                if let updated { store.applyOrganizerPost(updated) } else { store.removeOrganizerPost(id: postID) }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
