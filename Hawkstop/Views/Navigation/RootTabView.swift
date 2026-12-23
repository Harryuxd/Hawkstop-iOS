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
        switch self {
        case .sports: "tab-sports-hawk"
        case .bucket: "tab-bucket"
        default: nil
        }
    }

    /// The asset icon's colour while its tab is selected.
    var activeTint: Color {
        self == .bucket ? HawkstopColors.olive : HawkstopColors.laurierGold
    }

    /// The bucket is a tall solid glyph, so it stays a point shorter than the frame to match the icon-font glyphs' weight.
    var assetIconHeight: CGFloat { self == .bucket ? 22 : 23 }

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
    @Environment(\.isShowingSplash) private var isShowingSplash
    @Environment(VenueMapStore.self) private var maps
    @State private var tab: AppTab = Self.launchTab
    @State private var selectedEvent: CampusEvent?
    @State private var streakStore = StreakStore.shared
    @State private var showingStreakCelebration = false
    /// Earned while something else was on screen; shown once it closes.
    @State private var celebrationQueued = false
    @AppStorage("pointsIntroSeen") private var pointsIntroSeen = false
    @State private var showingPointsIntro = false
    /// Set when a shared link closes the explainer, so it comes back later instead of counting as seen.
    @State private var pointsIntroDeferred = false
    @State private var openedLink: EventShareLink?
    @State private var notifications = NotificationRouter.shared
    @State private var onboarding = OnboardingRouter.shared
    @AppStorage(StudentProfileKeys.onboardingCompleted) private var onboardingCompleted = false
    @AppStorage(StudentProfileKeys.onboardingEligible) private var onboardingEligible = false
    /// A shared event opened this session, so onboarding waits for the next launch instead of following it.
    @State private var linkOpenedThisSession = false
    /// The splash has gone and Home has settled. State rather than the environment value, so waiting tasks read it live.
    @State private var launchSettled = false
    /// Bumped to rebuild a tab's stack at its root when it's re-tapped with pages pushed.
    @State private var stackIDs: [AppTab: Int] = [:]
    /// Bumped to scroll a tab's root screen to the top when it's re-tapped at its root.
    @State private var reselections: [AppTab: Int] = [:]
    @State private var roots = TabRoots()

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
                    let stackID = stackIDs[item, default: 0]
                    NavigationStack {
                        TabScreen(tab: item, stackID: stackID, roots: roots, selectedTab: $tab, selectedEvent: $selectedEvent)
                            .equatable()
                            .toolbar(.hidden, for: .tabBar)
                    }
                    .id(stackID)
                    .environment(\.tabReselection, reselections[item, default: 0])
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
        .onAppear { StudentProfileKeys.recordEligibility() }
        .task(id: isShowingSplash) {
            guard !isShowingSplash else { return }
            if streakStore.checkWeeklyLogin() {
                celebrationQueued = true
                presentNextSheet()
            }
            await store.refresh()
            await maps.preload(store.events.filter { $0.isUpcoming() && $0.venue.hasPhysicalLocation }.map(\.venue))
        }
        .task(id: isShowingSplash) {
            guard !isShowingSplash else { return }
            // A beat after the splash fades, so the explainer lands on Home rather than with the transition.
            try? await Task.sleep(for: .seconds(0.6))
            launchSettled = true
            presentNextSheet()
        }
        .task(id: openedLink) {
            guard let link = openedLink else { return }
            await open(link)
            guard !Task.isCancelled else { return }
            openedLink = nil
            presentNextSheet()
        }
        .task(id: notifications.openedEventID) {
            guard let eventID = notifications.openedEventID else { return }
            notifications.openedEventID = nil
            if selectedEvent?.id == eventID { return }
            openedLink = EventShareLink(eventID: eventID)
        }
        .onOpenURL { url in
            if let link = EventShareLink(url: url) { openedLink = link }
        }
        .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
            if let url = activity.webpageURL, let link = EventShareLink(url: url) { openedLink = link }
        }
        .onChange(of: selectedEvent == nil) { _, closed in
            if closed { presentNextSheet() }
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
            if phase == .active, !isShowingSplash {
                Task {
                    if streakStore.checkWeeklyLogin() {
                        celebrationQueued = true
                        presentNextSheet()
                    }
                    await store.refresh()
                    await maps.preload(store.events.filter { $0.isUpcoming() && $0.venue.hasPhysicalLocation }.map(\.venue))
                }
            }
        }
        .sheet(isPresented: $showingStreakCelebration, onDismiss: presentNextSheet) {
            #if DEBUG
            let previewWeek = UserDefaults.standard.integer(forKey: "HawkstopPreviewWeek")
            if UserDefaults.standard.bool(forKey: "HawkstopMidasGallery") {
                MidasGallery()
            } else if previewWeek > 0 {
                StreakCelebrationSheet(pointsAwarded: WeeklyStreak.points(week: previewWeek), streakCount: previewWeek)
            } else {
                StreakCelebrationSheet()
            }
            #else
            StreakCelebrationSheet()
            #endif
        }
        .sheet(isPresented: $showingPointsIntro, onDismiss: {
            if pointsIntroDeferred { pointsIntroDeferred = false } else { pointsIntroSeen = true }
            presentNextSheet()
        }) {
            PointsExplainerSheet()
        }
        .fullScreenCover(isPresented: $onboarding.isPresented, onDismiss: presentNextSheet) {
            OnboardingFlow().environment(store)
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
                Button {
                    if tab == item { reselect(item) } else { tab = item }
                } label: {
                    VStack(spacing: 3) {
                        Group {
                            if let asset = item.assetIcon {
                                // The hawk's thin strokes read lighter than the solid glyphs, so it fills the whole frame.
                                Image(asset).renderingMode(.template).resizable().scaledToFit()
                                    .frame(height: item.assetIconHeight)
                                    .foregroundStyle(tab == item ? item.activeTint : color)
                            } else {
                                FAIcon(item.faIcon, size: 21, color: color)
                            }
                        }
                        .frame(width: 23, height: 23)
                        Text(item.rawValue).font(.appFont(size: 12, weight: .semibold, relativeTo: .caption2))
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

    /// One root sheet at a time, never over the splash or an open event: onboarding for new students, then the points
    /// explainer, then this week's streak.
    private func presentNextSheet() {
        guard launchSettled, selectedEvent == nil, openedLink == nil, !onboarding.isPresented, !showingPointsIntro, !showingStreakCelebration else { return }
        if onboardingEligible, !onboardingCompleted, !linkOpenedThisSession {
            onboarding.isPresented = true
        } else if !pointsIntroSeen {
            showingPointsIntro = true
        } else if celebrationQueued {
            celebrationQueued = false
            showingStreakCelebration = true
        }
    }

    /// Opens a shared event once the splash is gone, waiting for a feed refresh when the event isn't loaded yet.
    private func open(_ link: EventShareLink) async {
        linkOpenedThisSession = true
        if onboarding.isPresented, !onboardingCompleted { onboarding.isPresented = false }
        if showingPointsIntro {
            pointsIntroDeferred = true
            showingPointsIntro = false
        }
        showingStreakCelebration = false
        let resolve = { store.event(id: link.eventID) }
        var event = resolve()
        if event == nil {
            var polls = 0
            while store.isRefreshing, polls < 80, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                polls += 1
            }
            event = resolve()
        }
        if event == nil, !Task.isCancelled {
            await store.refresh(for: link.startDate ?? .now)
            event = resolve()
        }
        // A cover presents only once the splash and any closing sheet are gone.
        while !launchSettled, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(200)) }
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled else { return }
        if let event {
            selectedEvent = event
        } else {
            store.showToast("This event is no longer listed", symbol: "calendar.badge.exclamationmark")
        }
    }

    /// Like the system tab bar: pops a pushed tab back to its root, or scrolls its root screen to the top.
    private func reselect(_ item: AppTab) {
        if roots.showing[item] == stackIDs[item, default: 0] {
            reselections[item, default: 0] += 1
        } else {
            // Many pushes are value-less `NavigationLink`s, which no path binding can pop, so the stack is rebuilt.
            stackIDs[item, default: 0] += 1
        }
    }
}

/// Which stack, by ID, is showing its root screen in each tab. Unobserved, so pushes and pops don't update the
/// root view; it's only read when a tab is re-tapped.
@MainActor private final class TabRoots {
    var showing: [AppTab: Int] = [:]
}

extension EnvironmentValues {
    /// Changes when the current tab is re-tapped while its root screen is showing.
    @Entry var tabReselection = 0
    @Entry var isShowingSplash = false
}

extension View {
    /// Scrolls the enclosing vertical scroll view to the top when the tab is re-tapped at its root.
    /// Apply to the scroll view's content.
    func scrollsToTopOnTabReselection() -> some View {
        modifier(ScrollToTopOnTabReselection())
    }
}

private struct ScrollToTopOnTabReselection: ViewModifier {
    @Environment(\.tabReselection) private var reselection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            content
                .id(Self.top)
                .onChange(of: reselection) {
                    withAnimation(reduceMotion ? nil : .snappy) { proxy.scrollTo(Self.top, anchor: .top) }
                }
        }
    }

    private static let top = "tab-reselection-top"
}

/// One tab's root screen. Equal whenever it's the same tab and stack, so switching tabs doesn't re-run every loaded
/// screen's body: the closures it hands down are rebuilt on each root update and would never compare equal.
private struct TabScreen: View, Equatable {
    let tab: AppTab
    let stackID: Int
    let roots: TabRoots
    @Binding var selectedTab: AppTab
    @Binding var selectedEvent: CampusEvent?

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.tab == rhs.tab && lhs.stackID == rhs.stackID }

    var body: some View {
        screen
            // Keyed by stack so a torn-down stack's late `onDisappear` can't clear its replacement's entry.
            .onAppear { roots.showing[tab] = stackID }
            .onDisappear { if roots.showing[tab] == stackID { roots.showing[tab] = nil } }
    }

    @ViewBuilder private var screen: some View {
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
