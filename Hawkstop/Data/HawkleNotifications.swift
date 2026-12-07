import Foundation
import UserNotifications

/// "A new Hawkle is out" alerts. The word changes at midnight Toronto time, but the alert waits until a
/// reasonable morning hour. The next week is scheduled as one-off requests (not one repeating trigger), so
/// today's alert can be dropped once today's word is already played. Rescheduled on launch, on return to the
/// app, after each finished game and when the setting changes, so the week never runs out.
@MainActor
enum HawkleNotifications {
    /// Settings toggle; on by default once the student has allowed notifications.
    static let enabledKey = "notifyHawkle"
    static let hour = 9
    private static let prefix = "hawkle-"
    /// Stays well inside iOS's 64 pending requests alongside event reminders.
    private static let daysAhead = 7

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    /// Asks for permission the first time a game is finished (it's when the next word is most interesting),
    /// then schedules.
    static func requestPermissionAndReschedule() async {
        await EventNotifications().requestPermission()
        await reschedule()
    }

    static func reschedule(now: Date = .now) async {
        let center = UNUserNotificationCenter.current()
        let stale = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: stale)

        guard isEnabled else { return }
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }

        let store = HawkleStore.shared
        store.rollOverIfNeeded()
        let calendar = HawkleWords.torontoCalendar
        let today = calendar.startOfDay(for: now)
        for offset in 0..<daysAhead {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let fireDate = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day),
                  fireDate > now else { continue }
            let dayIndex = HawkleWords.dayIndex(for: fireDate)
            // Already solved (or used up) today's word before the alert: nothing new to announce.
            if dayIndex == store.day, store.isComplete { continue }

            let content = UNMutableNotificationContent()
            content.title = "A new Hawkle is out"
            content.body = "Hawkle #\(dayIndex + 1) is ready. Can you get today's Laurier word in six?"
            content.sound = .default
            content.threadIdentifier = "hawkle"
            content.userInfo = ["hawkleDay": dayIndex]

            var components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            components.timeZone = calendar.timeZone
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: "\(prefix)\(dayIndex)", content: content, trigger: trigger))
        }
    }
}
