import SwiftUI
import HawkstopKit
import UserNotifications

/// First-launch setup with Midas: campus, level and program, organizers to follow, interests and notifications, then a personalized Home.
/// Every step can be skipped, and answers stay on the device.
struct OnboardingFlow: View {
    @Environment(EventStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(StudentProfileKeys.studentTypes) private var storedTypes = ""
    @AppStorage(StudentProfileKeys.studentProgram) private var storedProgram = ""
    @AppStorage(StudentProfileKeys.studentCampus) private var storedCampus = ""
    @AppStorage(StudentProfileKeys.onboardingCompleted) private var completed = false

    enum Step: Hashable { case welcome, campus, identity(StudentTypeQuestion), program, organizers, interests, notify, done }

    @State private var step: Step = .welcome
    @State private var forward = true
    @State private var campus: StudyCampus?
    @State private var didAutoSelect = false
    @State private var organizerChoices: [OrganizerSuggestions.Section] = []
    @State private var nextEvents: [String: CampusEvent] = [:]
    @State private var types: Set<StudentType> = []
    @State private var program: StudentProgram?
    @State private var programQuery = ""
    @State private var showAllPrograms = false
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
        return [.welcome, .campus, .identity(.studies), .program, .identity(.living), .identity(.background), .interests, .organizers]
            + (allowed && step != .notify ? [] : [.notify]) + [.done]
    }

    private var progress: Double {
        let index = steps.firstIndex(of: step) ?? 0
        return Double(index) / Double(max(steps.count - 1, 1))
    }

    private var usesSwipe: Bool { variant == .swipe && (deck == nil || deck!.count >= 5) }

    /// Scoring every organizer against the program is too slow to redo on each tap, so the step keeps its own copy.
    /// The first time suggestions arrive, the best ones are followed for the student; they can untick any of them.
    private func refreshOrganizerChoices() {
        let calendar = Self.torontoCalendar
        let answers = StudentType.withImplied(types)
        let councils = ResidenceProgramsDirectory.onboardingMatches(for: answers)
        let byID = Dictionary(store.organizerDirectory.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let sections = OrganizerSuggestions.sections(
            program: program, types: answers, directory: store.organizerDirectory,
            audience: councils.ids.compactMap { byID[$0] }, excluded: councils.excluded,
            popularity: OrganizerSuggestions.schoolYearEventCounts(store.events, calendar: calendar),
            campusTitle: store.campus == .all ? nil : store.campus.rawValue)
        organizerChoices = sections
        var events: [String: CampusEvent] = [:]
        for event in store.index.upcoming { for host in event.hosts where events[host.id] == nil { events[host.id] = event } }
        nextEvents = events
        if !didAutoSelect, !sections.isEmpty {
            didAutoSelect = true
            let wanted = (usesSwipe ? interests.union(liked.map(\.category)) : interests).subtracting([.campus])
            let matches = OrganizerSuggestions.interestMatches(store.events, interests: wanted, calendar: calendar)
            follows.formUnion(OrganizerSuggestions.autoSelection(sections, interestMatches: matches))
        }
    }

    private static let torontoCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        return calendar
    }()

    /// The swipe deck owns horizontal drags, and the organizer rows scroll sideways, so those take a drag from the leading edge only.
    private var canDragBack: Bool {
        guard step != .welcome, step != .done, steps.first != step else { return false }
        return !(step == .interests && usesSwipe)
    }

    var body: some View {
        VStack(spacing: 0) {
            if step != .welcome && step != .done { topBar }
            let index = steps.firstIndex(of: step) ?? 0
            OnboardingBackSwipe(isEnabled: canDragBack, edgeOnly: step == .organizers,
                                current: page(step), previous: page(index > 0 ? steps[index - 1] : step)) { back(animated: false) }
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
                FAIcon(.chevronRight, size: 18).rotationEffect(.degrees(180)).frame(width: 44, height: 44)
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
        case .identity, .program, .organizers, .interests:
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

    @ViewBuilder private func page(_ step: Step) -> some View {
        switch step {
        case .welcome: welcome
        case .campus: scrolling { campusStep }
        case .identity(let question): scrolling { identityStep(question) }
        case .program: scrolling { programStep }
        case .organizers: organizersStep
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
            OnboardingHeading(title: "Which campus are you at?",
                              subtitle: "We’ll show programs taught there and nearby events. You can switch campus anytime from the top of Home.")
            VStack(spacing: 0) {
                MidasPeek(showing: 0.4, height: 74)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 30)
                VStack(spacing: 12) {
                    ForEach(StudyCampus.allCases) { choice in
                        OnboardingChoiceCard(title: choice.title, detail: choice.detail, icon: choice.faIcon, isSelected: campus == choice) {
                            campus = choice
                            store.campus = HomeCampus(rawValue: choice.feedCampus) ?? .all
                            pickCount += 1
                        }
                    }
                }
            }
        }
    }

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
                        OnboardingChoiceCard(title: type.title, detail: type.detail, icon: type.faIcon, isSelected: types.contains(type)) {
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

    private var filteredPrograms: [StudentProgram] {
        let isGrad: Bool? = types.contains(.graduate) ? true : (types.contains(.firstYear) || types.contains(.upperYear) ? false : nil)
        let campusName = showAllPrograms ? nil : campus?.programCampus
        return StudentProgram.filter(campus: campusName, isGraduate: showAllPrograms ? nil : isGrad, query: programQuery)
    }

    private var programStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            MidasView(pose: .tilt, trigger: pickCount).frame(height: 96).frame(maxWidth: .infinity)
            OnboardingHeading(title: "What’s your program?",
                              subtitle: "You’ll get alerts for related events, and the next step suggests organizers for it.")
            HStack(spacing: 10) {
                FAIcon(.magnifyingGlass, size: 15, color: .white.opacity(0.6))
                TextField("Search programs (e.g. BBA, Computer Science, UX)", text: $programQuery)
                    .font(.appFont(size: 16, weight: .medium, relativeTo: .body))
                    .foregroundStyle(.white)
                    .autocorrectionDisabled()
                if !programQuery.isEmpty {
                    Button {
                        programQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 1) }

            if let selected = program {
                OnboardingChoiceCard(title: selected.title, detail: selected.detail, icon: selected.faIcon, isSelected: true) {
                    program = nil
                    pickCount += 1
                }
                if programQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button {
                        program = nil
                        pickCount += 1
                    } label: {
                        Label("Choose a different program", systemImage: "arrow.triangle.2.circlepath")
                            .font(.appFont(size: 14, weight: .semibold, relativeTo: .subheadline))
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    .buttonStyle(.plain)
                }
            }

            if program == nil || !programQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let list = filteredPrograms.filter { $0.id != program?.id }
                LazyVStack(spacing: 10) {
                    ForEach(list) { item in
                        OnboardingChoiceCard(title: item.title, detail: item.detail, icon: item.faIcon, isSelected: false) {
                            program = item
                            programQuery = ""
                            pickCount += 1
                        }
                    }
                }
                if programQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !showAllPrograms, list.count < StudentProgram.all.count {
                    Button {
                        showAllPrograms = true
                    } label: {
                        Text("Show all \(StudentProgram.all.count) Laurier programs")
                            .font(.appFont(size: 14, weight: .semibold, relativeTo: .subheadline))
                            .foregroundStyle(HawkstopColors.laurierGold)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var organizersStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                OnboardingHeading(title: "Follow organizers",
                                  subtitle: "We picked a few to start. You’ll get a heads-up the evening before, 3 hours before and 30 minutes before their events.")
                    .padding(.horizontal, 24)
                let sections = organizerChoices
                let events = nextEvents
                if sections.isEmpty {
                    Group {
                        if store.isLoadingFirstFeed {
                            ProgressView().tint(.white).frame(maxWidth: .infinity)
                        } else {
                            Text("No organizers to suggest yet. You can follow any organizer from their page.")
                                .font(.appFont(size: 15, weight: .medium, relativeTo: .body))
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }
                    .padding(.horizontal, 24)
                }
                ForEach(sections) { section in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(section.title)
                                .font(.appFont(size: 15, weight: .bold, relativeTo: .subheadline))
                                .foregroundStyle(HawkstopColors.laurierGold)
                                .lineLimit(1)
                                .accessibilityAddTraits(.isHeader)
                            Spacer(minLength: 12)
                            let allFollowed = section.organizers.allSatisfy { follows.contains($0.id) }
                            Button(allFollowed ? "Unfollow all" : "Follow all") {
                                for profile in section.organizers {
                                    if allFollowed { follows.remove(profile.id) } else { follows.insert(profile.id) }
                                }
                                pickCount += 1
                            }
                            .font(.appFont(size: 14, weight: .bold, relativeTo: .footnote))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(minHeight: 44)
                        }
                        .padding(.horizontal, 24)
                        OnboardingChipCloud(items: section.organizers) { profile in
                            OnboardingOrganizerChip(profile: profile, event: events[profile.id], isSelected: follows.contains(profile.id)) {
                                if follows.remove(profile.id) == nil { follows.insert(profile.id) }
                                pickCount += 1
                            }
                        }
                    }
                }
            }
            .padding(.top, 20).padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .task(id: "\(program?.id ?? "")|\(StudentType.encode(types))|\(store.organizerDirectory.count)|\(store.events.count)") {
            refreshOrganizerChoices()
        }
    }

    private var chipsStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            MidasView(pose: .hop, trigger: pickCount).frame(height: 96).frame(maxWidth: .infinity)
            OnboardingHeading(title: "What are you into?", subtitle: "Pick a few and Midas will put them first on Home.")
            InterestChipsStep(interests: $interests) { pickCount += 1 }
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
        let place = campus?.place
        let wanted = usesSwipe ? interests.union(liked.map(\.category)) : interests
        return StudentProfileSentence.pieces(types: types, program: program, place: place, interests: wanted).reduce(into: AttributedString()) { result, piece in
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

    private func back(animated: Bool = true) {
        guard let index = steps.firstIndex(of: step), index > 0 else { return }
        forward = false
        if animated { withAnimation(.spring(duration: 0.4)) { step = steps[index - 1] } } else { step = steps[index - 1] }
    }

    private func close() {
        completed = true
        OnboardingRouter.shared.isPresented = false
    }

    // MARK: State

    private func load() {
        guard !didLoad else { return }
        didLoad = true
        campus = StudyCampus(rawValue: storedCampus)
            ?? (UserDefaults.standard.string(forKey: "homeCampus") != nil ? StudyCampus(feedCampus: store.campus.rawValue) : nil)
        types = StudentTypeQuestion.normalize(StudentType.decode(storedTypes))
        program = StudentProgram.find(storedProgram)
        interests = Set(EventCategory.allCases.filter { store.followedCategoryIDs.contains($0.id) }).union([.campus])
        follows = store.followedIDs
    }

    /// Saves the answers. Runs before the last screen so Home is already personalized behind it.
    private func apply() {
        storedTypes = StudentType.encode(StudentType.withImplied(types))
        storedProgram = program?.id ?? ""
        storedCampus = campus?.rawValue ?? ""
        let wanted = usesSwipe ? interests.union(liked.map(\.category)) : interests
        for category in EventCategory.allCases where wanted.contains(category) != store.followedCategoryIDs.contains(category.id) {
            store.toggleFollow(category)
        }
        for profile in organizerChoices.flatMap(\.organizers) where follows.contains(profile.id) != store.followedIDs.contains(profile.id) {
            store.toggleFollow(profile.organizer)
        }
        store.rescheduleReminders()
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
