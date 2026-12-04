import SwiftUI
import EventKit
import EventKitUI
import HawkstopKit

/// iOS 17's out-of-process editor saves only after the user confirms; no calendar read access.
struct AddToCalendarSheet: UIViewControllerRepresentable {
    let event: CampusEvent
    let completed: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(completed: completed) }

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let editor = EKEventEditViewController()
        editor.eventStore = context.coordinator.store
        editor.editViewDelegate = context.coordinator
        let entry = EKEvent(eventStore: context.coordinator.store)
        let schedule = CalendarEventSchedule(event: event)
        entry.title = event.title
        entry.startDate = schedule.start
        entry.endDate = schedule.end
        entry.isAllDay = schedule.isAllDay
        entry.timeZone = TimeZone(identifier: "America/Toronto")
        entry.location = [event.venue.name, event.roomNumber, event.venue.hasPhysicalLocation ? event.venue.searchQuery : nil]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        entry.notes = (event.authoredDetails == nil ? event.description : RichMarkdown.readableText(event.description)) + (event.isTimeTBA ? "\n\nTime to be announced. Check the organizer’s listing." : "")
        if let authored = event.authoredDetails {
            if authored.attendance.contains(.virtual) { entry.notes = (entry.notes ?? "") + "\n\nJoin online: " + authored.virtualLink }
            let bring = (authored.bringItems ?? []) + (authored.whatToBring.isEmpty ? [] : [RichMarkdown.readableText(authored.whatToBring)])
            if !bring.isEmpty { entry.notes = (entry.notes ?? "") + "\n\nBring: " + bring.joined(separator: ", ") }
        }
        if !schedule.isAllDay && event.endDate <= event.startDate {
            entry.notes = (entry.notes ?? "") + "\n\nEnd time wasn’t provided. Adjust the suggested one-hour duration as needed."
        }
        entry.url = event.ticketURL ?? event.source?.url
        editor.event = entry
        return editor
    }

    func updateUIViewController(_ uiViewController: EKEventEditViewController, context: Context) { }

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let store = EKEventStore()
        let completed: (Bool) -> Void
        init(completed: @escaping (Bool) -> Void) { self.completed = completed }
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            completed(action == .saved)
        }
    }
}
