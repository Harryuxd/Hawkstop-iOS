import SwiftUI

/// Laurier Athletics staff enter the shared access code here to post game days from the Sports tab.
struct AthleticsStaffSettingsView: View {
    @State private var staff = AthleticsStaff.shared
    @State private var code = ""
    @State private var isVerifying = false
    @State private var problem: String?
    @State private var confirmSignOut = false
    @FocusState private var codeFocused: Bool

    var body: some View {
        Form {
            if staff.isSignedIn {
                Section {
                    Label { Text("Signed in as Athletics staff").font(.brand(.headline)) } icon: {
                        Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
                    }
                    .padding(.vertical, 4)
                } footer: {
                    Text("Use Post game day in the Sports tab to share a schedule, add scores afterwards, or edit and delete posts.")
                }
                Section {
                    Button("Sign Out", role: .destructive) { confirmSignOut = true }
                }
            } else {
                Section {
                    SecureField("Access code", text: $code)
                        .textContentType(.password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .focused($codeFocused)
                        .onSubmit(signIn)
                        .accessibilityHint("The staff access code from Laurier Athletics")
                } header: { Text("Staff Access Code") } footer: {
                    Text("For Laurier Athletics staff. Posts go live for every student as soon as you share them.")
                }
                if let problem {
                    Section {
                        Label { Text(problem) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                            .font(.brand(.subheadline))
                    }
                }
                Section {
                    Button(action: signIn) {
                        HStack {
                            Text(isVerifying ? "Checking…" : "Sign In")
                            if isVerifying { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(isVerifying || code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .navigationTitle("Athletics Staff").navigationBarTitleDisplayMode(.inline)
        .animation(.snappy, value: staff.isSignedIn)
        .confirmationDialog("Sign out of Athletics staff?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign Out", role: .destructive) { staff.signOut() }
        } message: { Text("You’ll need the access code to post again. Your posts stay live.") }
    }

    private func signIn() {
        guard !isVerifying else { return }
        isVerifying = true
        problem = nil
        Task {
            defer { isVerifying = false }
            do {
                try await staff.signIn(code: code)
                code = ""
            } catch {
                problem = error.localizedDescription
                codeFocused = true
            }
        }
    }
}
