import SwiftUI
import HawkstopKit

/// Sends bucket-list feedback to the team's Discord through the Worker, which holds the webhook.
@MainActor enum BucketFeedbackReporter {
    private static let endpoint = URL(string: "https://api.wluhawkstop.ca/v1/bucket-feedback")!

    static func send(_ fields: [String: String]) async throws {
        var body = fields
        body["platform"] = "iOS"
        body["appVersion"] = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(PushRegistration.appKey, forHTTPHeaderField: "X-Hawkstop-App")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
    }
}

struct BucketFeedbackSheet: View {
    enum Kind: String, CaseIterable, Identifiable {
        case missing = "Missing experience"
        case general = "General feedback"
        var id: String { rawValue }
    }

    /// Set when the feedback is about one experience.
    var item: BucketItem?
    var campus: BucketCampus = .waterloo
    let onSent: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var kind: Kind = .missing
    @State private var suggestion = ""
    @State private var feedbackCampus = "Waterloo"
    @State private var reason = "Doesn't belong"
    @State private var message = ""
    @State private var contact = ""
    @State private var sending = false
    @State private var failed = false

    private static let reasons = ["Doesn't belong", "Wrong details", "Wrong photo", "Points feel off", "Hard to do as a student", "Something else"]
    private static let campuses = ["Waterloo", "Brantford", "Both campuses"]

    private func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var canSend: Bool {
        if item != nil { return reason != "Something else" || !trimmed(message).isEmpty }
        return kind == .missing ? !trimmed(suggestion).isEmpty : !trimmed(message).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                if let item {
                    Section {
                        Text(item.title).font(.appFont(.body, weight: .semibold))
                        BrandMenuPicker(selection: $reason, options: Self.reasons.map { ($0, $0) }) { Text("What’s up?") }
                    }
                    Section("Details") {
                        TextField(reason == "Something else" ? "Tell us what’s off" : "Anything else? (optional)",
                                  text: $message, axis: .vertical).lineLimit(3...6)
                    }
                } else {
                    Section {
                        Picker("Feedback", selection: $kind) {
                            ForEach(Kind.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    }
                    if kind == .missing {
                        Section {
                            TextField("e.g. Skate at Waterloo Park’s rink", text: $suggestion)
                            BrandMenuPicker(selection: $feedbackCampus, options: Self.campuses.map { ($0, $0) }) { Text("Campus") }
                        } header: {
                            Text("Experience")
                        }
                        Section("Why it belongs") {
                            TextField("What makes it a Laurier thing? (optional)", text: $message, axis: .vertical).lineLimit(3...6)
                        }
                    } else {
                        Section {
                            TextField("What’s good, what’s missing, what doesn’t fit?", text: $message, axis: .vertical).lineLimit(4...8)
                        } header: {
                            Text("Feedback")
                        }
                    }
                }
                Section {
                    TextField("Reddit username or email (optional)", text: $contact)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                } footer: {
                    Text("Only add this if you’re happy for us to follow up. Feedback goes straight to the Hawkstop team.")
                }
            }
            .navigationTitle(item == nil ? "Bucket List Feedback" : "Experience Feedback").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if sending { ProgressView() } else {
                        Button("Send", action: send).disabled(!canSend)
                    }
                }
            }
            .alert("Couldn’t send feedback", isPresented: $failed) { Button("OK") {} } message: { Text("Check your connection and try again.") }
            .onAppear { feedbackCampus = campus == .brantford ? "Brantford" : "Waterloo" }
        }
    }

    private func send() {
        var fields = ["message": trimmed(message), "contact": trimmed(contact)]
        if let item {
            fields["kind"] = "item"
            fields["itemID"] = String(item.id)
            fields["itemTitle"] = item.title
            fields["reason"] = reason
            fields["campus"] = campus.rawValue
        } else if kind == .missing {
            fields["kind"] = "missing"
            fields["suggestion"] = trimmed(suggestion)
            fields["campus"] = feedbackCampus
        } else {
            fields["kind"] = "general"
            fields["campus"] = campus.rawValue
        }
        sending = true
        Task {
            do {
                try await BucketFeedbackReporter.send(fields)
                sending = false
                dismiss()
                onSent()
            } catch {
                sending = false
                failed = true
            }
        }
    }
}

/// The Bucket tab's invitation for testers to suggest or flag experiences.
struct BucketFeedbackCard: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                FASymbol("lightbulb")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.black)
                    .frame(width: 40, height: 40)
                    .background(HawkstopColors.laurierGold, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Help shape the bucket list")
                        .font(.appFont(size: 15, weight: .semibold, relativeTo: .subheadline))
                        .foregroundStyle(BucketSheetPalette.ink)
                    Text("Suggest a missing experience or tell us what doesn’t fit.")
                        .font(.appFont(size: 13, relativeTo: .footnote))
                        .foregroundStyle(BucketSheetPalette.meta)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                FASymbol("chevron.right").font(.appFont(.caption2)).foregroundStyle(BucketSheetPalette.meta)
            }
            .padding(12)
            .background(BucketSheetPalette.pillStroke.opacity(0.35), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens a form that sends feedback to the Hawkstop team")
    }
}
