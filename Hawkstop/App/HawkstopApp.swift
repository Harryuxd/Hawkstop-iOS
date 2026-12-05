import SwiftUI
import BackgroundTasks
import UserNotifications
import HawkstopKit

@main
struct HawkstopApp: App {
    @AppStorage("appAppearance") private var appearance = AppAppearance.system.rawValue
    @UIApplicationDelegateAdaptor(HawkstopAppDelegate.self) private var appDelegate
    @State private var store = EventStore()
    @State private var maps = VenueMapStore()
    @State private var usports = USportsStore()
    @Environment(\.scenePhase) private var scenePhase
    nonisolated static let refreshTaskID = "ca.hawkstop.ios.refresh"

    init() {
        FontAwesomeFontRegistration.registerFonts()
        BrandFont.register()
        UNUserNotificationCenter.current().delegate = NotificationPresenter.shared
    }

    /// iOS decides the exact time; an hour is the earliest it may run.
    nonisolated private static func scheduleRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: refreshTaskID)
        request.earliestBeginDate = .now.addingTimeInterval(3_600)
        try? BGTaskScheduler.shared.submit(request)
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .font(.brand(.body))
                .preferredColorScheme(AppAppearance(rawValue: appearance)?.colorScheme)
                .environment(store)
                .environment(maps)
                .environment(usports)
                .tint(HawkstopColors.laurierGold)
                .task { await store.startPushSync() }
                .task { await HawkleNotifications.reschedule() }
                #if DEBUG
                .task {
                    // `-HawkstopWeatherProbe YES` prints one WeatherKit round trip for diagnosing entitlement issues.
                    guard UserDefaults.standard.bool(forKey: "HawkstopWeatherProbe") else { return }
                    await EventWeatherCache.probe()
                }
                #endif
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { Self.scheduleRefresh() }
            if phase == .active { Task { await HawkleNotifications.reschedule() } }
        }
        .backgroundTask(.appRefresh(Self.refreshTaskID)) { [store] in
            Self.scheduleRefresh()
            await store.backgroundRefresh()
        }
    }
}
