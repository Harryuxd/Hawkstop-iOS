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
    @State private var showingSplash = true
    /// Set as the splash starts to leave, so Home settles in underneath it rather than appearing after.
    @State private var revealingHome = false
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
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-CompareHawkReveals") {
                HawkComparison()
            } else {
                content
            }
            #else
            content
            #endif
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { Self.scheduleRefresh() }
            if phase == .active, !showingSplash { Task { await HawkleNotifications.reschedule() } }
        }
        .backgroundTask(.appRefresh(Self.refreshTaskID)) { [store] in
            Self.scheduleRefresh()
            await store.backgroundRefresh()
        }
    }

    private var content: some View {
        ZStack {
            RootTabView()
                // Home eases up from slightly smaller as the splash lifts off it.
                .scaleEffect(revealingHome || UIAccessibility.isReduceMotionEnabled ? 1 : 0.96)
            if showingSplash {
                SplashView {
                    withAnimation(.smooth(duration: 0.55)) { revealingHome = true }
                } onFinished: {
                    showingSplash = false
                }
                .zIndex(1)
            }
        }
            .font(.brand(.body))
            .environment(\.isShowingSplash, showingSplash)
            // Home is drawn in the person's own appearance from the start. Forcing dark here during the splash
            // left a dark Home showing through the fade before it snapped back to light.
            .preferredColorScheme(AppAppearance(rawValue: appearance)?.colorScheme)
            // The splash is always purple, so the status bar stays out of its way rather than flipping colour.
            .statusBarHidden(showingSplash)
            .environment(store)
            .environment(maps)
            .environment(usports)
            .tint(HawkstopColors.laurierGold)
            .task(id: showingSplash) {
                guard !showingSplash else { return }
                await store.startPushSync()
            }
            .task(id: showingSplash) {
                guard !showingSplash else { return }
                await HawkleNotifications.reschedule()
            }
            #if DEBUG
            .task {
                // `-HawkstopWeatherProbe YES` prints one WeatherKit round trip for diagnosing entitlement issues.
                guard UserDefaults.standard.bool(forKey: "HawkstopWeatherProbe") else { return }
                await EventWeatherCache.probe()
            }
            #endif
    }
}
