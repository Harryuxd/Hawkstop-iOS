import SwiftUI
import HawkstopKit

enum AppTab: String, CaseIterable, Identifiable {
    case home = "Home", discover = "Discover", calendar = "Calendar", bucket = "Bucket", sports = "Sports"
    var id: Self { self }

    var faIcon: FontAwesomeIcon {
        switch self {
        case .home: .house
        case .discover: .compass
        case .calendar: .calendar
        case .bucket: .listCheck
        case .sports: .personRunning
        }
    }

    /// Template image drawn instead of `faIcon`.
    var assetIcon: String? {
        self == .sports ? "tab-sports-hawk" : nil
    }

    /// Pages whose content ends in a rounded edge just above the black tab bar. Calendar draws its own on the day card.
    var hasCurvedBottom: Bool {
        switch self {
        case .home, .discover, .bucket, .sports: true
        case .calendar: false
        }
    }
}

/// Ends a tab page at the tab bar with a 56pt rounded bottom on black, matching the calendar's day card.
private struct CurvedTabPage: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled {
            content
                // A mask taller than the page, so headers drawn into the top safe area aren't clipped.
                .mask(alignment: .bottom) {
                    UnevenRoundedRectangle(bottomLeadingRadius: 56, bottomTrailingRadius: 56, style: .continuous)
                        .padding(.top, -200)
                }
                .padding(.bottom, RootTabView.tabBarHeight)
                .background(Color.black.ignoresSafeArea())
        } else {
            content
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
            PageBackground()
            TabView(selection: $tab) {
                ForEach(AppTab.allCases) { item in
                    NavigationStack {
                        TabScreen(tab: item, selectedTab: $tab, selectedEvent: $selectedEvent)
                            .equatable()
                            .toolbar(.hidden, for: .tabBar)
                    }
                    .modifier(CurvedTabPage(enabled: item.hasCurvedBottom))
                    .tag(item)
                }
            }
            .toolbar(.hidden, for: .tabBar)
            .safeAreaInset(edge: .bottom) { tabBar }
            // The keyboard slides over the tab bar instead of lifting it and the pages.
            .ignoresSafeArea(.keyboard, edges: .bottom)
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

    /// Height of the tab bar above the bottom safe area. Tab pages don't inherit the bar's inset, so screens that
    /// must end at the bar (rather than scroll under it) pad by this.
    static let tabBarHeight: CGFloat = 45

    /// Solid black strip, icon over label (Figma: Hawkstop-MVP 15058:1370). The 48pt items deliberately
    /// overhang the 45pt frame into the home-indicator area, leaving a little room under the labels.
    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { item in
                let color: Color = tab == item ? .white : .white.opacity(0.6)
                Button { tab = item } label: {
                    VStack(spacing: 3) {
                        Group {
                            if let asset = item.assetIcon {
                                // The hawk's thin strokes read lighter than the solid glyphs, so it fills the whole frame.
                                Image(asset).renderingMode(.template).resizable().scaledToFit()
                                    .foregroundStyle(tab == item ? HawkstopColors.laurierGold : color)
                            } else {
                                FAIcon(item.faIcon, size: 21, color: color)
                            }
                        }
                        .frame(width: 23, height: 23)
                        Text(item.rawValue).font(.openSans(size: 12, weight: .semibold, relativeTo: .caption2))
                            .lineLimit(1).minimumScaleFactor(0.8)
                            .frame(height: 15)
                    }
                    .foregroundStyle(color)
                    .frame(maxWidth: .infinity).frame(height: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == item ? .isSelected : [])
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 13)
        .frame(height: Self.tabBarHeight, alignment: .top)
        .background(Color.black.ignoresSafeArea())
    }
}

/// One tab's root screen. Equal whenever it's the same tab, so switching tabs doesn't re-run every loaded
/// screen's body: the closures it hands down are rebuilt on each root update and would never compare equal.
private struct TabScreen: View, Equatable {
    let tab: AppTab
    @Binding var selectedTab: AppTab
    @Binding var selectedEvent: CampusEvent?

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.tab == rhs.tab }

    var body: some View {
        switch tab {
        case .home: HomeScreenView(open: { selectedEvent = $0 }, discover: { selectedTab = .discover })
        case .discover: DiscoverView { selectedEvent = $0 }
        case .calendar: EventCalendarView { selectedEvent = $0 }
        case .bucket: BucketListView()
        case .sports: SportsView { selectedEvent = $0 }
        }
    }
}

#Preview {
    RootTabView()
        .environment(EventStore())
        .environment(VenueMapStore())
        .environment(USportsStore())
}
