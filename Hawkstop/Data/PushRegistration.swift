import UIKit
import HawkstopKit
import UserNotifications

/// Sends this device's push token and followed organizers to the Hawkstop notifier, whose cron pushes new events.
/// The app key only keeps casual traffic out; the notifier stores nothing beyond tokens and organizer IDs.
@MainActor
final class PushRegistration {
    static let shared = PushRegistration()
    private static let endpoint = URL(string: "https://api.wluhawkstop.ca/v1/devices")!
    static let appKey = "090d9da7fbf8a6fb4b6b8dde4869bae32931a58535b99dfb"
    private static let syncedKey = "pushSyncedFollows"
    private static let watchesSavesKey = "pushWatchesSaves"
    private static let laurierEventsKey = "pushLaurierEvents"
    /// Follow IDs the notifier can match against the Students' Union and Laurier calendars.
    private static let pushedFollowPrefixes = ["rubric-club-", "laurier-athletics-", "laurier-brantford-athletics-", "wlu-organization-"]
    private static let pushedBranches: Set<String> = ["campus-branch-studentsUnion", "campus-branch-laurier"]

    static func authorize(_ request: inout URLRequest) {
        request.setValue(appKey, forHTTPHeaderField: "X-Hawkstop-App")
    }

    private var token: String?
    private var follows: Set<String> = []
    private var syncTask: Task<Void, Never>?

    /// True once the notifier has this device's follows, so the app stops posting its own new-event alerts.
    var isActive: Bool { UserDefaults.standard.string(forKey: Self.syncedKey) != nil }
    /// True once the notifier checks this phone's saved events, so the app leaves those alerts to it.
    var watchesSaves: Bool { isActive && UserDefaults.standard.bool(forKey: Self.watchesSavesKey) }
    /// True once the notifier pushes new Laurier-calendar events and followed calendars, not just clubs and teams.
    var pushesLaurierEvents: Bool { isActive && UserDefaults.standard.bool(forKey: Self.laurierEventsKey) }

    /// Whether the notifier already pushes this new event to this phone, so the app shouldn't announce it too.
    func pushes(_ event: CampusEvent, followed: Set<String>) -> Bool {
        guard isActive else { return false }
        let hosts = event.hosts.map(\.id) + [event.organizer.id]
        if event.id.hasPrefix("rubric-") {
            if hosts.contains(where: { $0.hasPrefix("rubric-club-") && followed.contains($0) }) { return true }
            return pushesLaurierEvents && followed.contains("campus-branch-studentsUnion")
        }
        guard pushesLaurierEvents, event.id.hasPrefix("wlu-"), event.calendarBranch == .laurier else { return false }
        return followed.contains(event.organizer.id) || followed.contains("campus-branch-laurier")
    }

    func registerIfAllowed() async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }
        UIApplication.shared.registerForRemoteNotifications()
    }

    func didRegister(deviceToken: Data) {
        token = deviceToken.map { String(format: "%02x", $0) }.joined()
        // Re-send on every launch so the notifier recovers if it lost this device.
        UserDefaults.standard.removeObject(forKey: Self.syncedKey)
        sync()
    }

    func update(follows: Set<String>) {
        self.follows = follows.filter { id in Self.pushedBranches.contains(id) || Self.pushedFollowPrefixes.contains { id.hasPrefix($0) } }
        sync()
    }

    private func sync() {
        guard let token else { return }
        let follows = follows.sorted()
        let saveID = EventSaveCounts.deviceID()
        let signature = token + "|" + saveID + "|" + follows.joined(separator: ",")
        guard UserDefaults.standard.string(forKey: Self.syncedKey) != signature else { return }
        syncTask?.cancel()
        syncTask = Task {
            // Follow taps arrive in bursts; send the settled list.
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            #if DEBUG
            let environment = "sandbox"
            #else
            let environment = "production"
            #endif
            var request = URLRequest(url: Self.endpoint)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(Self.appKey, forHTTPHeaderField: "X-Hawkstop-App")
            request.httpBody = try? JSONSerialization.data(withJSONObject: ["token": token, "environment": environment, "follows": follows, "saveID": saveID])
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode == 200 else { return }
            let reply = try? JSONDecoder().decode(DeviceResponse.self, from: data)
            UserDefaults.standard.set(reply?.watchesSaves ?? false, forKey: Self.watchesSavesKey)
            UserDefaults.standard.set(reply?.laurierEvents ?? false, forKey: Self.laurierEventsKey)
            UserDefaults.standard.set(signature, forKey: Self.syncedKey)
        }
    }
}

private struct DeviceResponse: Decodable { let watchesSaves: Bool?; let laurierEvents: Bool? }

final class HawkstopAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in PushRegistration.shared.didRegister(deviceToken: deviceToken) }
    }
}
