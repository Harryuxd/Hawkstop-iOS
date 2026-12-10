#if DEBUG
import SwiftUI
import HawkstopKit

/// Xcode builds only: make check-in events wherever the developer is standing, and reset check-ins to try again.
struct CheckInTestingView: View {
    @Environment(EventStore.self) private var store
    @State private var streak = StreakStore.shared
    @State private var openedEvent: CampusEvent?
    @State private var working = false
    @State private var message: String?

    var body: some View {
        List {
            Section {
                Button {
                    Task { await createEvent() }
                } label: {
                    HStack {
                        Text("Create test check-in event")
                        Spacer()
                        if working { ProgressView() }
                    }
                }
                .disabled(working)
            } footer: {
                Text("Places an event at your current location, starting now and running 2 hours. Check-in rules apply exactly as they do for students.")
            }

            if !store.testCheckInEvents.isEmpty {
                Section("Test events") {
                    ForEach(store.testCheckInEvents) { event in
                        Button { openedEvent = event } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(event.title)
                                Text("\(event.startDate.formatted(date: .omitted, time: .shortened)) to \(event.endDate.formatted(date: .omitted, time: .shortened)) · \(status(for: event))")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Button("Remove test events", role: .destructive) {
                        try? store.removeTestCheckInEvents()
                    }
                }
            }

            Section {
                LabeledContent("Check-ins saved", value: "\(streak.checkIns.count)")
                Button("Reset check-ins", role: .destructive) { streak.resetCheckIns() }
            } footer: {
                Text("Clears check-in records so limits can be tested again. Points already earned stay.")
            }
        }
        .navigationTitle("Check-in testing")
        .navigationBarTitleDisplayMode(.inline)
        .eventDetailSheet(item: $openedEvent)
        .alert("Couldn't create the event", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message ?? "")
        }
    }

    private func status(for event: CampusEvent) -> String {
        guard let record = streak.checkIn(for: event.id) else { return "Not checked in" }
        return record.isConfirmed ? "Confirmed" : "Pending"
    }

    private func createEvent() async {
        working = true
        defer { working = false }
        do {
            let reading = try await EventCheckInService.shared.currentReading()
            openedEvent = try store.addTestCheckInEvent(latitude: reading.latitude, longitude: reading.longitude)
        } catch let error as EventCheckInService.LocationError {
            message = switch error {
            case .denied: "Location is off for Hawkstop."
            case .preciseLocationOff: "Turn on Precise Location for Hawkstop."
            case .unavailable: "No location fix yet. Try again near a window."
            }
        } catch {
            message = error.localizedDescription
        }
    }
}
#endif
