import SwiftUI
import HawkstopKit

/// Execs, social media and marketing teams add their organization's posting code here, then post from Create Event.
struct OrganizerAccessSettingsView: View {
    @State private var access = OrganizerAccess.shared
    @State private var removing: ResidenceProgram?

    var body: some View {
        Form {
            Section {
                if access.programs.isEmpty {
                    Text("You haven’t added an organization yet.").foregroundStyle(.secondary)
                }
                ForEach(access.programs) { program in
                    HStack(spacing: 12) {
                        ResidenceProgramBadge(program: program, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(program.name).font(.brand(.headline))
                            Text(program.campus ?? "All campuses").font(.brand(.caption)).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                    .swipeActions { Button("Remove", role: .destructive) { removing = program } }
                    .contextMenu { Button("Remove", systemImage: "minus.circle", role: .destructive) { removing = program } }
                }
                NavigationLink { AddOrganizerAccessView() } label: { Label("Add Organization", systemImage: "plus.circle.fill") }
            } header: { Text("You Can Post For") } footer: {
                Text("Residence Experience and LOCUS councils and affinity groups can publish events. Ask your organization’s lead or advisor for its posting code; everyone on your team can use the same one.")
            }
            Section {
                NavigationLink { MyCreatedEventsView() } label: { Label("Posted Events", systemImage: "calendar") }
            } footer: {
                Text("Edit or delete your organization’s events, or remove it from events it co-hosts.")
            }
        }
        .navigationTitle("Organization Posting").navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Remove \(removing?.name ?? "this organization")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let removing { access.remove(removing.id) }
                removing = nil
            }
        } message: { Text("You’ll need the posting code to post for it again. Its events stay live.") }
    }
}

private struct AddOrganizerAccessView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var access = OrganizerAccess.shared
    @State private var program: ResidenceProgram?
    @State private var code = ""
    @State private var isVerifying = false
    @State private var problem: String?
    @FocusState private var codeFocused: Bool

    private var groups: [(title: String, programs: [ResidenceProgram])] {
        let available = ResidenceProgramsDirectory.all.filter { !access.canPost(for: $0.id) }
        let affinity = available.filter { $0.campus == nil }
        return ([("Affinity Groups", affinity)] + EventDraft.allCampuses.map { campus in (campus, available.filter { $0.campus == campus }) })
            .filter { !$0.1.isEmpty }
    }

    var body: some View {
        Form {
            Section {
                Picker("Organization", selection: $program) {
                    Text("Choose").tag(ResidenceProgram?.none)
                    ForEach(groups, id: \.title) { group in
                        Section(group.title) {
                            ForEach(group.programs) { Text($0.name).tag(Optional($0)) }
                        }
                    }
                }
                .pickerStyle(.navigationLink)
                SecureField("Posting code", text: $code)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .focused($codeFocused)
                    .onSubmit(add)
            } footer: {
                Text("Posts go live for every student as soon as you publish them, and followers are notified.")
            }
            if let problem {
                Section {
                    Label { Text(problem) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                        .font(.brand(.subheadline))
                }
            }
            Section {
                Button(action: add) {
                    HStack {
                        Text(isVerifying ? "Checking…" : "Add Organization")
                        if isVerifying { Spacer(); ProgressView() }
                    }
                }
                .disabled(isVerifying || program == nil || code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .navigationTitle("Add Organization").navigationBarTitleDisplayMode(.inline)
    }

    private func add() {
        guard !isVerifying, let program else { return }
        isVerifying = true
        problem = nil
        Task {
            defer { isVerifying = false }
            do {
                try await access.add(program, code: code)
                dismiss()
            } catch {
                problem = error.localizedDescription
                codeFocused = true
            }
        }
    }
}
