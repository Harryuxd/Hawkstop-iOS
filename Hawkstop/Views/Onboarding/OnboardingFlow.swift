import SwiftUI
import HawkstopKit
import UserNotifications

/// First-launch setup with Midas: campus, who the student is, interests and notifications, then a personalized Home.
/// Every step can be skipped, and answers stay on the device.
struct OnboardingFlow: View {
    @Environment(EventStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(StudentProfileKeys.studentTypes) private var storedTypes = ""
    @AppStorage(StudentProfileKeys.onboardingCompleted) private var completed = false

    enum Step: Hashable { case welcome, campus, identity(StudentTypeQuestion), interests, notify, done }

    @State private var step: Step = .welcome
    @State private var forward = true
    @State private var campus: HomeCampus?
    @State private var types: Set<StudentType> = []
    @State private var interests: Set<EventCategory> = []
    @State private var follows: Set<String> = []
    @State private var variant = InterestVariant.current
    @State private var deck: [CampusEvent]?
    @State private var deckPosition = 0
    @State private var liked: [CampusEvent] = []
    @State private var permission: UNAuthorizationStatus = .notDetermined
    @State private var pickCount = 0
    @State private var didLoad = false

    private var steps: [Step] {
        let allowed = permission == .authorized || permission == .provisional || permission == .ephemeral
        return [.welcome, .campus] + StudentTypeQuestion.allCases.map(Step.identity) + [.interests] + (allowed && step != .notify ? [] : [.notify]) + [.done]
    }

    private var progress: Double {
        let index = steps.firstIndex(of: step) ?? 0
        return Double(index) / Double(max(steps.count - 1, 1))
    }

    private var usesSwipe: Bool { variant == .swipe && (deck == nil || deck!.count >= 5) }

    private var suggestions: [OrganizerProfile] {
        guard !types.isEmpty else { return [] }
        return Array(store.organizerDirectory.filter { profile in types.contains { $0.matches(organizerName: profile.organizer.name) } }.prefix(8))
    }

    var body: some View {
        VStack(spacing: 0) {
            if step != .welcome && step != .done { topBar }
            content
                .id(step)
                .transition(reduceMotion ? .opacity : .asymmetric(
                    insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                    removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            bottomButtons.padding(.horizontal, 24).padding(.bottom, 12).padding(.top, 8)
        }
        .background(HawkstopColors.laurierPurple.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .sensoryFeedback(.selection, trigger: pickCount)
        .onAppear(perform: load)
        .onAppear { store.holdsPermissionPrompt = true }
        .onDisappear { store.holdsPermissionPrompt = false }
        .task { await refreshPermission() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await refreshPermission() } }
        }
        .task(id: "\(step)-\(variant.rawValue)") { await loadDeckIfNeeded() }
    }

    // MARK: Chrome

    private var topBar: some View {
        HStack(spacing: 14) {
            Button { back() } label: {
                Image(systemName: "chevron.left").font(.system(size: 18, weight: .bold)).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Back")
            OnboardingProgressBar(progress: progress)
            Button("Skip") { advance() }
                .font(.appFont(size: 16, weight: .bold, relativeTo: .headline))
                .frame(minWidth: 44, minHeight: 44)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }

    @ViewBuilder private var bottomButtons: some View {
        switch step {
        case .welcome:
            VStack(spacing: 6) {
                OnboardingPrimaryButton(title: "Get started") { advance() }
                OnboardingSecondaryButton(title: "Skip for now") { close() }
            }
        case .campus:
            OnboardingPrimaryButton(title: "Continue", isEnabled: campus != nil) { advance() }
        case .identity, .interests:
            OnboardingPrimaryButton(title: "Continue") { advance() }
        case .notify:
            VStack(spacing: 6) {
                if permission == .denied {
                    OnboardingPrimaryButton(title: "Open Settings") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    }
                    OnboardingSecondaryButton(title: "Continue") { advance() }
                } else {
                    OnboardingPrimaryButton(title: "Turn on notifications") {
                        Task {
                            await EventNotifications().requestPermission()
                            await refreshPermission()
                            store.rescheduleReminders()
                            advance()
                        }
                    }
                    OnboardingSecondaryButton(title: "Not now") { advance() }
                }
            }
        case .done:
            OnboardingPrimaryButton(title: "Show my feed") { close() }
        }
    }

    // MARK: Steps

    @ViewBuilder private var content: some View {
        switch step {
        case .welcome: welcome
        case .campus: scrolling { campusStep }
        case .identity(let question): scrolling { identityStep(question) }
        case .interests:
            if usesSwipe { swipeStep } else { scrolling { chipsStep } }
        case .notify:
            scrolling {
                NotificationPrimerStep(sampleTitle: (liked.first ?? store.index.upcoming.first)?.title, isDenied: permission == .denied)
            }
        case .done: doneStep
        }
    }

    private func scrolling<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            content().padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var welcome: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 12)
            MidasView(pose: .wave).frame(maxHeight: 280)
            VStack(spacing: 10) {
                Text("Hey, I’m Midas!").font(.brand(size: 32, weight: .heavy)).accessibilityAddTraits(.isHeader)
                Text("Let’s set up Hawkstop so Home shows events that fit you. It takes about a minute.")
                    .font(.appFont(size: 17, weight: .medium, relativeTo: .body))
                    .foregroundStyle(.white.opacity(0.8))
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
            .padding(.horizontal, 28)
            Spacer(minLength: 12)
        }
    }

    private var campusStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            OnboardingHeading(title: "Which campus are you on?",
                              subtitle: "Home shows events from here. You can switch anytime from the top of Home.")
            VStack(spacing: 0) {
                MidasPeek(showing: 0.4, height: 74)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 30)
                VStack(spacing: 12) {
                    ForEach(Self.campusChoices, id: \.campus) { choice in
                        OnboardingChoiceCard(title: choice.title, detail: choice.detail, symbol: choice.symbol, isSelected: campus == choice.campus) {
                            campus = choice.campus
                            store.campus = choice.campus
                            pickCount += 1
                        }
                    }
                }
            }
        }
    }

    private static let campusChoices: [(campus: HomeCampus, title: String, detail: String, symbol: String)] = [
        (.waterloo, "Waterloo", "The main campus in uptown Waterloo", "building.columns.fill"),
        (.brantford, "Brantford", "Downtown Brantford, right on the Grand", "building.2.fill"),
        (.milton, "Milton", "Laurier’s newest campus", "leaf.fill"),
        (.all, "More than one", "See events from every campus", "map.fill"),
    ]

    private func identityStep(_ question: StudentTypeQuestion) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            if question != .living {
                MidasView(pose: question == .studies ? .tilt : .hop, trigger: pickCount).frame(height: 110).frame(maxWidth: .infinity)
            }
            OnboardingHeading(title: question.title, subtitle: question.subtitle)
            VStack(spacing: 0) {
                if question == .living {
                    MidasPeek(showing: 0.4, height: 74)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 30)
                }
                VStack(spacing: 12) {
                    ForEach(question.types) { type in
                        OnboardingChoiceCard(title: type.title, detail: type.detail, symbol: type.symbol, isSelected: types.contains(type)) {
                            types = question.toggle(type, in: types)
                            pickCount += 1
                        }
                    }
                }
            }
            Label("Only saved on this phone. Used to suggest events.", systemImage: "lock.fill")
                .font(.appFont(size: 13, weight: .medium, relativeTo: .footnote))
                .foregroundStyle(.white.opacity(0.65))
        }
    }

    private var chipsStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            MidasView(pose: .hop, trigger: pickCount).frame(height: 96).frame(maxWidth: .infinity)
            OnboardingHeading(title: "What are you into?", subtitle: "Pick a few and Midas will put them first on Home.")
            InterestChipsStep(interests: $interests, follows: $follows, suggestions: suggestions) { pickCount += 1 }
            #if DEBUG
            variantSwitch
            #endif
        }
    }

    private var swipeStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            OnboardingHeading(title: "Swipe what’s coming up",
                              subtitle: "Right if you’re interested, left to skip. Interested events go to Saved.")
                .padding(.horizontal, 24).padding(.top, 20)
            Group {
                if let deck {
                    EventSwipeDeck(events: deck, position: $deckPosition, likedCount: liked.count) { event, interested in
                        guard interested else { return }
                        liked.append(event)
                        if !store.savedIDs.contains(event.id) { store.toggleSave(event, announce: false) }
                    }
                } else {
                    SwipeDeckSkeleton()
                }
            }
            .padding(.horizontal, 28)
            #if DEBUG
            variantSwitch.padding(.horizontal, 24)
            #endif
        }
    }

    #if DEBUG
    private var variantSwitch: some View {
        Picker("Interest style", selection: $variant) {
            ForEach(InterestVariant.allCases) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .onChange(of: variant) { _, value in
            UserDefaults.standard.set(value.rawValue, forKey: StudentProfileKeys.onboardingVariant)
        }
    }
    #endif

    private var doneStep: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 12)
            MidasView(pose: .celebrate).frame(maxHeight: 260)
            Text("Your feed is ready").font(.brand(size: 30, weight: .heavy)).accessibilityAddTraits(.isHeader)
            Text(profileSentence)
                .font(.appFont(size: 18, weight: .medium, relativeTo: .body))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            if !liked.isEmpty {
                Label("\(liked.count) \(liked.count == 1 ? "event" : "events") saved for you", systemImage: "checkmark.circle.fill")
                    .font(.appFont(size: 15, weight: .semibold, relativeTo: .subheadline))
                    .labelStyle(SummaryLabelStyle())
            }
            Spacer(minLength: 12)
        }
        .foregroundStyle(.white)
    }

    private var profileSentence: AttributedString {
        let place: String? = switch campus {
        case .none: nil
        case .all: "across every Laurier campus"
        case .some(let campus): "on the \(campus.rawValue) campus"
        }
        let wanted = usesSwipe ? interests.union(liked.map(\.category)) : interests
        return StudentProfileSentence.pieces(types: types, place: place, interests: wanted).reduce(into: AttributedString()) { result, piece in
            var part = AttributedString(piece.text)
            part.foregroundColor = piece.isHighlighted ? HawkstopColors.laurierGold : .white.opacity(0.85)
            if piece.isHighlighted { part.font = .appFont(size: 18, weight: .bold, relativeTo: .body) }
            result += part
        }
    }

    // MARK: Navigation

    private func advance() {
        guard let index = steps.firstIndex(of: step), index + 1 < steps.count else { return close() }
        let next = steps[index + 1]
        if next == .done { apply() }
        forward = true
        withAnimation(.spring(duration: 0.4)) { step = next }
    }

    private func back() {
        guard let index = steps.firstIndex(of: step), index > 0 else { return }
        forward = false
        withAnimation(.spring(duration: 0.4)) { step = steps[index - 1] }
    }

    private func close() {
        completed = true
        OnboardingRouter.shared.isPresented = false
    }

    // MARK: State

    private func load() {
        guard !didLoad else { return }
        didLoad = true
        if UserDefaults.standard.string(forKey: "homeCampus") != nil { campus = store.campus }
        types = StudentTypeQuestion.normalize(StudentType.decode(storedTypes))
        interests = Set(EventCategory.allCases.filter { store.followedCategoryIDs.contains($0.id) })
        follows = store.followedIDs
    }

    /// Saves the answers. Runs before the last screen so Home is already personalized behind it.
    private func apply() {
        storedTypes = StudentType.encode(types)
        let wanted = usesSwipe ? interests.union(liked.map(\.category)) : interests
        for category in EventCategory.allCases where wanted.contains(category) != store.followedCategoryIDs.contains(category.id) {
            store.toggleFollow(category)
        }
        for profile in suggestions where follows.contains(profile.id) != store.followedIDs.contains(profile.id) {
            store.toggleFollow(profile.organizer)
        }
    }

    private func refreshPermission() async {
        permission = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Builds the swipe deck once, waiting for the first feed. Too few events falls back to chips.
    private func loadDeckIfNeeded() async {
        guard step == .interests, variant == .swipe, deck == nil else { return }
        var waited = 0
        while store.isLoadingFirstFeed, waited < 40, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(250))
            waited += 1
        }
        guard !Task.isCancelled else { return }
        let horizon = Date.now.addingTimeInterval(21 * 86_400)
        withAnimation { deck = PickedForYou.swipeDeck(store.index.upcoming.filter { $0.startDate < horizon }) }
    }
}

private struct SummaryLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 10) {
            configuration.icon.foregroundStyle(HawkstopColors.laurierGold)
            configuration.title
        }
    }
}
