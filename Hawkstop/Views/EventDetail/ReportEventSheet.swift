import SwiftUI
import HawkstopKit

enum EventReportReason: String, CaseIterable, Identifiable {
    case inaccurate = "Wrong date, time or location"
    case cancelled = "Event is cancelled"
    case spam = "Spam or scam"
    case inappropriate = "Inappropriate or offensive"
    case unsafe = "Safety concern"
    case other = "Something else"
    var id: Self { self }
}

/// Sends event reports to the Hawkstop notifier, which forwards them to the moderation Discord channel.
/// The webhook lives only on the worker, so it can't be pulled out of the app binary.
@MainActor
enum EventReporter {
    private static let endpoint = URL(string: "https://hawkstop-notify.harryuxd.workers.dev/v1/reports")!

    static func send(event: CampusEvent, reason: EventReportReason, details: String) async throws {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(PushRegistration.appKey, forHTTPHeaderField: "X-Hawkstop-App")
        let body: [String: String] = [
            "eventID": event.id,
            "title": event.title,
            "host": event.hostSummary,
            "venue": event.venue.name,
            "start": event.startDate.ISO8601Format(),
            "url": (event.source?.url ?? event.ticketURL)?.absoluteString ?? "",
            "reason": reason.rawValue,
            "details": details,
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
    }
}

struct ReportEventSheet: View {
    let event: CampusEvent
    let onSent: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var reason: EventReportReason?
    @State private var details = ""
    @State private var sending = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(EventReportReason.allCases) { option in
                        Button { reason = option } label: {
                            HStack {
                                Text(option.rawValue).foregroundStyle(.primary)
                                Spacer()
                                if reason == option {
                                    Image(systemName: "checkmark").foregroundStyle(HawkstopColors.laurierGold).fontWeight(.semibold)
                                }
                            }
                        }
                        .accessibilityAddTraits(reason == option ? .isSelected : [])
                    }
                } header: {
                    Text("What’s wrong with “\(event.title)”?")
                }
                Section {
                    TextField("Add details (optional)", text: $details, axis: .vertical)
                        .lineLimit(3...6)
                } footer: {
                    Text("Reports are anonymous and reviewed by the Hawkstop team.")
                }
            }
            .font(.openSans(.body))
            .navigationTitle("Report Event")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if sending { ProgressView() } else {
                        Button("Send") { send() }.disabled(reason == nil).fontWeight(.semibold)
                    }
                }
            }
            .alert("Couldn’t send report", isPresented: $failed) {
                Button("OK", role: .cancel) { }
            } message: {
                Text("Check your connection and try again.")
            }
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled(sending)
    }

    private func send() {
        guard let reason else { return }
        sending = true
        Task {
            do {
                try await EventReporter.send(event: event, reason: reason,
                    details: String(details.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000)))
                dismiss()
                onSent()
            } catch {
                failed = true
            }
            sending = false
        }
    }
}
