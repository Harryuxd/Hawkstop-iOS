import Foundation
import UserNotifications
import HawkstopKit

/// Local alerts: reminders before saved events and events from followed clubs and teams,
/// and new events from followed clubs and teams found during a refresh.
@MainActor
final class EventNotifications {
    static let reminderLeads: [(minutes: Int, label: String)] = [(60, "1 hour"), (30, "30 minutes"), (15, "15 minutes")]
    /// Followed clubs and teams get a lighter cadence than saved events: the evening before, 3 hours, then 30 minutes.
    static let followedLeads = [180, 30]
    private static let reminderPrefix = "reminder-"
    private static let knownIDsKey = "notifiedKnownEventIDs"
    /// iOS keeps at most 64 pending requests per app; the soonest alerts win, leaving room for new-event alerts.
    private static let reminderLimit = 54

    private let center = UNUserNotificationCenter.current()
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Asked the first time a student saves an event or follows a club, never on launch.
    func requestPermission() async {
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        await PushRegistration.shared.registerIfAllowed()
    }

    private func isAllowed() async -> Bool {
        let status = await center.notificationSettings().authorizationStatus
        return status == .authorized || status == .provisional || status == .ephemeral
    }

    /// Replaces every pending reminder so changed start times and unsaved events never leave stale alerts.
    /// Saved events get the full set of reminders; events from followed clubs and teams get the evening before, 3 hours and 30 minutes.
    func scheduleReminders(for saved: [CampusEvent], followed: [CampusEvent] = [], now: Date = .now) async {
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.reminderPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        guard await isAllowed() else { return }
        let savedIDs = Set(saved.map(\.id))
        let followedAlerts = followed
            .filter { !savedIDs.contains($0.id) && $0.isUpcoming(at: now) }
            .flatMap { followingReminders(for: $0, now: now) }
        let requests = saved
            .filter { $0.isUpcoming(at: now) }
            .sorted { $0.startDate < $1.startDate }
            .flatMap { event -> [(Date, UNNotificationRequest)] in
                let eve = dayBeforeReminder(for: event, now: now).map { [$0] } ?? []
                guard !event.isAllDay && !event.isTimeTBA else { return eve }
                return eve + Self.reminderLeads.compactMap { lead -> (Date, UNNotificationRequest)? in
                    let fireDate = event.startDate.addingTimeInterval(TimeInterval(-lead.minutes * 60))
                    guard fireDate > now else { return nil }
                    let content = UNMutableNotificationContent()
                    content.title = event.title
                    content.body = "Starts in \(lead.label)" + Self.place(event)
                    content.sound = .default
                    content.threadIdentifier = "reminders"
                    content.userInfo = ["eventID": event.id]
                    let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
                    let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                    return (fireDate, UNNotificationRequest(identifier: "\(Self.reminderPrefix)\(event.id)-\(lead.minutes)", content: content, trigger: trigger))
                }
            }
            .sorted { $0.0 < $1.0 }
        // Saved reminders keep priority for the limited slots; followed alerts fill what's left, soonest first.
        let savedSlice = Array(requests.prefix(Self.reminderLimit))
        let followedSlice = followedAlerts.sorted { $0.0 < $1.0 }.prefix(Self.reminderLimit - savedSlice.count)
        for (_, request) in savedSlice + followedSlice { try? await center.add(request) }
    }

    private static func place(_ event: CampusEvent) -> String {
        event.shortPlace.isEmpty || event.isOnline ? "" : " · \(event.shortPlace)"
    }

    /// Followed alerts that would land overnight (10 PM to 8 AM Toronto) are dropped; a save opted in to the full set.
    private static func isOvernight(_ date: Date, in calendar: Calendar) -> Bool {
        let hour = calendar.component(.hour, from: date)
        return hour >= 22 || hour < 8
    }

    /// The evening before, then 3 hours and 30 minutes before, for an event from a followed club or team.
    /// All-day entries and games without a set time get the evening before and 9 AM on the day instead.
    private func followingReminders(for event: CampusEvent, now: Date) -> [(Date, UNNotificationRequest)] {
        var toronto = Calendar(identifier: .gregorian)
        toronto.timeZone = TimeZone(identifier: "America/Toronto")!
        let untimed = event.isAllDay || event.isTimeTBA
        let game = event.athletics != nil
        let startsAt = event.startDate.formatted(date: .omitted, time: .shortened)
        func alert(_ key: String, at fireDate: Date?, heading: String, gameHeading: String, when: String) -> (Date, UNNotificationRequest)? {
            guard let fireDate, fireDate > now else { return nil }
            let content = UNMutableNotificationContent()
            content.title = game ? "\(gameHeading): \(event.title)" : "\(event.hostSummary) · \(heading)"
            content.body = (game ? "" : event.title + " · ") + when + Self.place(event)
            content.sound = .default
            content.threadIdentifier = "following"
            content.userInfo = ["eventID": event.id]
            let trigger = UNCalendarNotificationTrigger(dateMatching: toronto.dateComponents(in: toronto.timeZone, from: fireDate)
                .filteringToMinute(), repeats: false)
            return (fireDate, UNNotificationRequest(identifier: "\(Self.reminderPrefix)\(event.id)-following-\(key)", content: content, trigger: trigger))
        }
        let day = toronto.startOfDay(for: event.startDate)
        let eve = toronto.date(byAdding: .day, value: -1, to: day).flatMap { toronto.date(bySettingHour: 18, minute: 0, second: 0, of: $0) }
        let tomorrow = event.isTimeTBA ? "Tomorrow · time to be announced" : event.isAllDay ? "Tomorrow" : "Tomorrow at \(startsAt)"
        var alerts = [alert("eve", at: eve, heading: "tomorrow", gameHeading: "Game tomorrow", when: tomorrow)]
        if untimed {
            alerts.append(alert("day", at: toronto.date(bySettingHour: 9, minute: 0, second: 0, of: day), heading: "happening today",
                                gameHeading: "Game day", when: event.isTimeTBA ? "Today · time to be announced" : "Today"))
        } else {
            for minutes in Self.followedLeads {
                let fireDate = event.startDate.addingTimeInterval(TimeInterval(-minutes * 60))
                guard !Self.isOvernight(fireDate, in: toronto) else { continue }
                alerts.append(minutes == 180
                    ? alert("180", at: fireDate, heading: "in 3 hours", gameHeading: "Game day", when: "Starts at \(startsAt)")
                    : alert("30", at: fireDate, heading: "starting soon", gameHeading: "Starting soon", when: "Starts at \(startsAt)"))
            }
        }
        return alerts.compactMap { $0 }
    }

    /// A heads-up at 6 PM Toronto time the evening before. All-day entries and games without a set time
    /// carry a placeholder clock time (23:59 or midnight), so this is their only reminder.
    private func dayBeforeReminder(for event: CampusEvent, now: Date) -> (Date, UNNotificationRequest)? {
        var toronto = Calendar(identifier: .gregorian)
        toronto.timeZone = TimeZone(identifier: "America/Toronto")!
        let day = toronto.startOfDay(for: event.startDate)
        guard let eve = toronto.date(byAdding: .day, value: -1, to: day),
              let fireDate = toronto.date(bySettingHour: 18, minute: 0, second: 0, of: eve), fireDate > now else { return nil }
        let content = UNMutableNotificationContent()
        content.title = event.title
        let when = event.isTimeTBA ? "Tomorrow · time to be announced"
            : event.isAllDay ? "Tomorrow" : "Tomorrow at " + event.startDate.formatted(date: .omitted, time: .shortened)
        content.body = when
            + Self.place(event)
        content.sound = .default
        content.threadIdentifier = "reminders"
        content.userInfo = ["eventID": event.id]
        let components = toronto.dateComponents(in: toronto.timeZone, from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(calendar: toronto, timeZone: toronto.timeZone,
            year: components.year, month: components.month, day: components.day, hour: 18, minute: 0), repeats: false)
        return (fireDate, UNNotificationRequest(identifier: "\(Self.reminderPrefix)\(event.id)-eve", content: content, trigger: trigger))
    }

    /// Prompts the student to come back and confirm a pending check-in once they've stayed long enough.
    /// Its own prefix keeps `scheduleReminders` from clearing it.
    func scheduleCheckInConfirmation(eventID: String, title: String, after delay: TimeInterval) async {
        await requestPermission()
        guard await isAllowed() else { return }
        let content = UNMutableNotificationContent()
        content.title = "Confirm your check-in"
        content.body = "Open \(title) and tap Confirm to collect \(CheckInPolicy.points) Hawk Points."
        content.sound = .default
        content.threadIdentifier = "check-ins"
        content.userInfo = ["eventID": eventID]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, delay), repeats: false)
        try? await center.add(UNNotificationRequest(identifier: "checkin-\(eventID)", content: content, trigger: trigger))
    }

    func cancelCheckInConfirmation(eventID: String) {
        center.removePendingNotificationRequests(withIdentifiers: ["checkin-\(eventID)"])
        center.removeDeliveredNotifications(withIdentifiers: ["checkin-\(eventID)"])
    }

    /// Events not seen in any earlier refresh from something the student follows or their program. The first run only records what exists.
    /// `isFollowed` decides who the student follows; `skip` leaves out events the server already pushes.
    func announceNewEvents(in events: [CampusEvent], isFollowed: (CampusEvent) -> Bool, skip: (CampusEvent) -> Bool = { _ in false }, now: Date = .now) async {
        let current = Set(events.map(\.id))
        guard let stored = defaults.stringArray(forKey: Self.knownIDsKey) else {
            defaults.set(Array(current), forKey: Self.knownIDsKey)
            return
        }
        let known = Set(stored)
        // Union, not replace: a source that failed this refresh must not make its events look new next time.
        defaults.set(Array(known.union(current).sorted().suffix(4_000)), forKey: Self.knownIDsKey)
        let fresh = events.filter { event in
            !known.contains(event.id) && event.isUpcoming(at: now) && isFollowed(event) && !skip(event)
        }
        guard !fresh.isEmpty, await isAllowed() else { return }
        if fresh.count > 3 {
            let content = UNMutableNotificationContent()
            content.title = "\(fresh.count) new events for you"
            content.body = fresh.prefix(3).map(\.title).joined(separator: ", ")
            content.sound = .default
            content.threadIdentifier = "new-events"
            try? await center.add(UNNotificationRequest(identifier: "new-events-\(Int(now.timeIntervalSince1970))", content: content, trigger: nil))
            return
        }
        for event in fresh {
            let content = UNMutableNotificationContent()
            content.title = "New from \(event.hostSummary)"
            content.body = event.title + " · " + event.startDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
            content.sound = .default
            content.threadIdentifier = "new-events"
            content.userInfo = ["eventID": event.id]
            try? await center.add(UNNotificationRequest(identifier: "new-\(event.id)", content: content, trigger: nil))
        }
    }

    /// Tells the student when a saved event is cancelled, rescheduled, moved or taken off its calendar, once per change.
    func announceChanges(_ changes: [SavedEventChange]) async {
        let told = Set(defaults.stringArray(forKey: Self.changeKeysKey) ?? [])
        let serverWatches = PushRegistration.shared.watchesSaves
        let fresh = changes.filter { !told.contains($0.key) && !(serverWatches && $0.isSentByServer) }
        guard !fresh.isEmpty else { return }
        defaults.set(Array(told.union(fresh.map(\.key)).sorted().suffix(500)), forKey: Self.changeKeysKey)
        guard await isAllowed() else { return }
        for change in fresh {
            let content = UNMutableNotificationContent()
            content.title = change.title
            content.body = change.body
            content.sound = .default
            content.threadIdentifier = "saved-changes"
            content.userInfo = ["eventID": change.event.id]
            try? await center.add(UNNotificationRequest(identifier: "change-\(change.key)", content: content, trigger: nil))
        }
    }

    private static let changeKeysKey = "savedEventChangeKeys"
}

/// Hands a tapped notification's event to the root view, which opens it once launch has settled.
@MainActor @Observable
final class NotificationRouter {
    static let shared = NotificationRouter()
    var openedEventID: String?
    /// Set by the check-in reminder, so the event's check-in tile confirms as soon as it appears.
    var confirmingCheckInEventID: String?
}

/// Shows reminders as banners while the app is open, and opens the event when one is tapped.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = NotificationPresenter()
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping @Sendable (UNNotificationPresentationOptions) -> Void) {
        DispatchQueue.main.async {
            completionHandler([.banner, .list, .sound])
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping @Sendable () -> Void) {
        let request = response.notification.request
        let isDefaultAction = response.actionIdentifier == UNNotificationDefaultActionIdentifier
        let eventID = request.content.userInfo["eventID"] as? String
        let confirming = request.identifier.hasPrefix("checkin-")
        // UIKit's response completion updates scene snapshots and must run on the main queue.
        // The async delegate bridge can invoke it on a worker thread, even after MainActor.run.
        DispatchQueue.main.async {
            defer { completionHandler() }
            guard isDefaultAction, let eventID else { return }
            let router = NotificationRouter.shared
            if confirming { router.confirmingCheckInEventID = eventID }
            router.openedEventID = eventID
        }
    }
}

private extension DateComponents {
    /// Calendar triggers match on every set field; keep only the date, hour and minute.
    func filteringToMinute() -> DateComponents {
        DateComponents(calendar: calendar, timeZone: timeZone, year: year, month: month, day: day, hour: hour, minute: minute)
    }
}
