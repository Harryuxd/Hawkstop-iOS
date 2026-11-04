import Foundation
import UserNotifications
import HawkstopKit

/// Local alerts: reminders before saved events, and new events from followed clubs found during a refresh.
@MainActor
final class EventNotifications {
    static let reminderLeads: [(minutes: Int, label: String)] = [(60, "1 hour"), (30, "30 minutes"), (15, "15 minutes")]
    private static let reminderPrefix = "reminder-"
    private static let knownIDsKey = "notifiedKnownEventIDs"
    /// iOS keeps at most 64 pending requests per app; leave room for new-event alerts.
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
    }

    private func isAllowed() async -> Bool {
        let status = await center.notificationSettings().authorizationStatus
        return status == .authorized || status == .provisional || status == .ephemeral
    }

    /// Replaces every pending reminder so changed start times and unsaved events never leave stale alerts.
    func scheduleReminders(for saved: [CampusEvent], now: Date = .now) async {
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.reminderPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        guard await isAllowed() else { return }
        let requests = saved
            .filter { !$0.isAllDay && !$0.isTimeTBA && $0.startDate > now }
            .sorted { $0.startDate < $1.startDate }
            .flatMap { event in
                Self.reminderLeads.compactMap { lead -> (Date, UNNotificationRequest)? in
                    let fireDate = event.startDate.addingTimeInterval(TimeInterval(-lead.minutes * 60))
                    guard fireDate > now else { return nil }
                    let content = UNMutableNotificationContent()
                    content.title = event.title
                    content.body = "Starts in \(lead.label)" + (event.venue.name.isEmpty ? "" : " · \(event.venue.name)")
                    content.sound = .default
                    content.threadIdentifier = "reminders"
                    content.userInfo = ["eventID": event.id]
                    let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
                    let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                    return (fireDate, UNNotificationRequest(identifier: "\(Self.reminderPrefix)\(event.id)-\(lead.minutes)", content: content, trigger: trigger))
                }
            }
            .sorted { $0.0 < $1.0 }
            .prefix(Self.reminderLimit)
        for (_, request) in requests { try? await center.add(request) }
    }

    /// Events not seen in any earlier refresh, hosted by a followed club. The first run only records what exists.
    func announceNewEvents(in events: [CampusEvent], followedIDs: Set<String>, now: Date = .now) async {
        let current = Set(events.map(\.id))
        guard let stored = defaults.stringArray(forKey: Self.knownIDsKey) else {
            defaults.set(Array(current), forKey: Self.knownIDsKey)
            return
        }
        let known = Set(stored)
        // Union, not replace: a source that failed this refresh must not make its events look new next time.
        defaults.set(Array(known.union(current).sorted().suffix(4_000)), forKey: Self.knownIDsKey)
        let fresh = events.filter { event in
            !known.contains(event.id) && event.isUpcoming(at: now) && event.hosts.contains { followedIDs.contains($0.id) }
        }
        guard !fresh.isEmpty, await isAllowed() else { return }
        if fresh.count > 3 {
            let content = UNMutableNotificationContent()
            content.title = "\(fresh.count) new events from clubs you follow"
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
}

/// Shows reminders as banners while the app is open.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = NotificationPresenter()
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
