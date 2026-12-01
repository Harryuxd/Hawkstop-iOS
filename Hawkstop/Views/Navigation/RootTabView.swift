import SwiftUI
import HawkstopKit

enum AppTab: String, CaseIterable, Identifiable {
    case home = "Home", discover = "Discover", calendar = "Calendar", bucket = "Bucket", sports = "Sports", campus = "Campus", safety = "Safety"
    var id: Self { self }

    var faIcon: FontAwesomeIcon {
        switch self {
        case .home: .house
        case .discover: .compass
        case .calendar: .calendar
        case .bucket: .listCheck
        case .sports: .personRunning
        case .campus: .map
        case .safety: .shield
        }
    }
}

struct RootTabView: View {
    @Environment(EventStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @Environment(VenueMapStore.self) private var maps
    @State private var tab: AppTab = Self.launchTab
    @State private var selectedEvent: CampusEvent?
    @State private var streakStore = StreakStore.shared
    @State private var showingStreakCelebration = false

    /// Selected tab: Laurier purple in light mode, white in dark mode for contrast on dark surfaces.
    static let activeTabColor = HawkstopColors.dynamic(light: UIColor(HawkstopColors.laurierPurpleLight), dark: .white)

    /// `-HawkstopInitialTab Calendar` opens a tab directly for profiling.
    private static var launchTab: AppTab {
        #if DEBUG
        UserDefaults.standard.string(forKey: "HawkstopInitialTab").flatMap(AppTab.init(rawValue:)) ?? .home
        #else
        .home
        #endif
    }

    var body: some View {
        ZStack {
            CampusBackground()
            if #available(iOS 26, *) {
                TabView(selection: $tab) {
                    ForEach(AppTab.allCases) { item in
                        Tab(value: item) {
                            NavigationStack { screen(for: item) }
                        } label: {
                            Label { Text(item.rawValue) } icon: { Image(uiImage: item.faIcon.templateImage()) }
                        }
                    }
                }
                .tint(Self.activeTabColor)
            } else {
                TabView(selection: $tab) {
                    ForEach(AppTab.allCases) { item in
                        NavigationStack {
                            screen(for: item)
                                .toolbar(.hidden, for: .tabBar)
                        }
                        .tag(item)
                    }
                }
                .toolbar(.hidden, for: .tabBar)
                .safeAreaInset(edge: .bottom) { legacyTabBar }
            }
        }
        .alert("Couldn’t open Apple Maps", isPresented: Binding(get: { maps.launchFailed }, set: { maps.launchFailed = $0 })) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Try opening Maps on your device, then request directions again.")
        }
        .sensoryFeedback(.selection, trigger: tab)
        .task {
            await store.refresh()
            await maps.preload(store.events.filter { $0.isUpcoming() && $0.venue.hasPhysicalLocation }.map(\.venue))
            let check = streakStore.checkDailyLogin()
            if check.awarded {
                showingStreakCelebration = true
            }
        }
        #if DEBUG
        .task {
            // `-HawkstopShowStreak YES` opens the streak celebration for design review.
            if UserDefaults.standard.bool(forKey: "HawkstopShowStreak") { showingStreakCelebration = true }
        }
        .task {
            // `-HawkstopTabTour YES` cycles tabs so tab-switch hitches can be profiled without UI automation.
            guard UserDefaults.standard.bool(forKey: "HawkstopTabTour") else { return }
            for item in [AppTab.discover, .calendar, .home, .discover, .calendar, .home] {
                try? await Task.sleep(for: .seconds(4))
                tab = item
            }
        }
        #endif
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    await store.refresh()
                    await maps.preload(store.events.filter { $0.isUpcoming() && $0.venue.hasPhysicalLocation }.map(\.venue))
                    let check = streakStore.checkDailyLogin()
                    if check.awarded {
                        showingStreakCelebration = true
                    }
                }
            }
        }
        .sheet(isPresented: $showingStreakCelebration) {
            StreakCelebrationSheet()
        }
        .appToast()
        .eventDetailSheet(item: $selectedEvent)
    }

    @ViewBuilder
    private func screen(for tab: AppTab) -> some View {
        switch tab {
        case .home: HomeScreenView(open: { selectedEvent = $0 }, discover: { self.tab = .discover })
        case .discover: DiscoverView { selectedEvent = $0 }
        case .calendar: EventCalendarView { selectedEvent = $0 }
        case .bucket: BucketListView()
        case .sports: SportsView { selectedEvent = $0 }
        case .campus: CampusMapView { selectedEvent = $0 }
        case .safety: SafetyView()
        }
    }

    private var legacyTabBar: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { item in
                Button { tab = item } label: {
                    VStack(spacing: 5) {
                        FAIcon(item.faIcon, size: 19, color: tab == item ? Self.activeTabColor : HawkstopColors.textSecondary)
                        Text(item.rawValue).font(.brand(.caption2, weight: .semibold))
                    }
                    .foregroundStyle(tab == item ? Self.activeTabColor : HawkstopColors.textSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 54)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == item ? .isSelected : [])
            }
        }
        .padding(8)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(HawkstopColors.cardStroke))
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
    }
}

#Preview {
    RootTabView()
        .environment(EventStore())
        .environment(VenueMapStore())
        .environment(USportsStore())
}
