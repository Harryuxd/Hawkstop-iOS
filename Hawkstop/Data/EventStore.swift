import Foundation
import Observation
import HawkstopKit

@MainActor @Observable
final class EventStore {
    /// Every loaded event; `events` and `index` are the slice for the chosen campus.
    private(set) var allEvents: [CampusEvent] { didSet { applyCampus() } }
    private(set) var events: [CampusEvent] = []
    var campus: HomeCampus = HomeCampus(rawValue: UserDefaults.standard.string(forKey: "homeCampus") ?? "") ?? .all {
        didSet {
            guard campus != oldValue else { return }
            UserDefaults.standard.set(campus.rawValue, forKey: "homeCampus")
            applyCampus()
        }
    }
    private(set) var index = EventIndex()
    private(set) var isRefreshing = false
    private(set) var isLoadingSeason = false
    private(set) var refreshError: String?
    private var refreshedMonths: [String: Date] = [:]
    private var generalRefreshedAt: Date?
    private var unionRefreshedAt: Date?
    private var detailedAt: [String: Date] = [:]
    private(set) var loadingDetailIDs: Set<String> = []
    private var knownTags: [String: CampusEvent] = [:]
    /// Canonical categories/sub-tags resolved by the Groq worker, keyed by event ID, applied in `merged()`.
    @ObservationIgnored private var resolvedTags: [String: ResolvedEventTags] = [:]
    /// The content signature last sent for each event, so a changed title/description re-tags exactly once.
    @ObservationIgnored private var tagSignatures: [String: String] = [:]
    @ObservationIgnored private var isTaggingInFlight = false
    private(set) var createdDrafts: [EventDraft] = []
    private var remoteEvents: [CampusEvent] = []
    @ObservationIgnored private let bundled: [CampusEvent]
    @ObservationIgnored private let cache = EventCacheWriter()
    /// Laurier event pages by URL; the feed omits most posters and full write-ups.
    @ObservationIgnored private var laurierPages: [String: LaurierEventsFeed.PageDetails] = [:]
    @ObservationIgnored private var isLoadingPages = false
    @ObservationIgnored private var isEnrichingUnion = false
    @ObservationIgnored private let notifications = EventNotifications()
    private(set) var toast: AppToast?
    private(set) var contentError: String?
    private var directoryProfiles: [OrganizerProfile] = []
    private(set) var organizerProfiles: [String: RubricOrganizerPage] = [:]
    private(set) var loadingOrganizerIDs: Set<String> = []
    private(set) var organizerErrors: [String: String] = [:]
    @ObservationIgnored private let organizerCache = OrganizerCacheWriter()

    /// The directory includes organizers with no upcoming events. Profiles and event-derived fallbacks share stable IDs.
    var organizerDirectory: [OrganizerProfile] {
        var profiles = Dictionary(directoryProfiles.map { ($0.id, $0) }, uniquingKeysWith: { _, newer in newer })
        for page in organizerProfiles.values { profiles[page.profile.id] = page.profile }
        for event in events {
            for host in event.hosts where profiles[host.id] == nil {
                let source = RubricOrganizersFeed.societyID(host.id).flatMap { URL(string: "https://campus.hellorubric.com/?s=\($0)") }
                    ?? event.source?.url ?? event.ticketURL ?? RubricOrganizersFeed.officialDirectoryURL
                profiles[host.id] = OrganizerProfile(organizer: host.organizer, logoURL: host.logoURL, sourceURL: source)
            }
        }
        return profiles.values.filter { campus.includes($0.organizer) }.sorted { $0.organizer.name.localizedStandardCompare($1.organizer.name) == .orderedAscending }
    }
    private(set) var savedIDs: Set<String>
    private(set) var followedIDs: Set<String>
    private(set) var followedCategoryIDs: Set<String>
    private(set) var registeredIDs: Set<String>
    let saveCounts = EventSaveCounts()
    private let defaults: UserDefaults

    /// True until the first live import lands, so screens show skeletons rather than the bundled preview alone.
    var isLoadingFirstFeed: Bool { isRefreshing && remoteEvents.isEmpty }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        #if DEBUG
        if defaults.bool(forKey: "HawkstopResetCache") { try? FileManager.default.removeItem(at: Self.cacheURL) }
        #endif
        let bundled: [CampusEvent]
        do {
            bundled = try CurrentEventsStore.events()
        } catch {
            bundled = []
            contentError = "Couldn’t load the event preview."
        }
        self.bundled = bundled
        allEvents = bundled
        savedIDs = Set(defaults.stringArray(forKey: "savedEventIDs") ?? [])
        followedIDs = Set(defaults.stringArray(forKey: "followedOrganizerIDs") ?? [])
        followedCategoryIDs = Set(defaults.stringArray(forKey: "followedCategoryIDs") ?? [])
        registeredIDs = Set(defaults.stringArray(forKey: "registeredEventIDs") ?? [])
        knownTags = Dictionary(uniqueKeysWithValues: bundled.map { ($0.id, $0) })
        if let data = try? Data(contentsOf: Self.cacheURL), let cached = try? JSONDecoder().decode([CampusEvent].self, from: data) {
            remoteEvents = cached
        }
        if let data = try? Data(contentsOf: Self.pagesURL),
           let pages = try? JSONDecoder().decode([String: LaurierEventsFeed.PageDetails].self, from: data) {
            laurierPages = pages
        }
        directoryProfiles = RubricOrganizersFeed.officialDirectory()
        if let data = try? Data(contentsOf: Self.organizersURL), let snapshot = try? JSONDecoder().decode(OrganizerCacheSnapshot.self, from: data) {
            directoryProfiles = snapshot.directory
            organizerProfiles = snapshot.pages
        }
        createdDrafts = CreatedEventsStorage.read([EventDraft].self, name: "created-events.json") ?? []
        if let data = try? Data(contentsOf: Self.tagsURL), let snapshot = try? JSONDecoder().decode(TagCacheSnapshot.self, from: data),
           snapshot.version == Self.tagCacheVersion {
            resolvedTags = snapshot.tags
            tagSignatures = snapshot.signatures
        }
        allEvents = merged()
        applyCampus()
    }

    private static var cacheURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Hawkstop/remote-events.json")
    }

    private static var organizersURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Hawkstop/organizers.json")
    }

    private static var pagesURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Hawkstop/laurier-pages.json")
    }

    private static var tagsURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Hawkstop/event-tags.json")
    }

    /// Bump whenever the server taxonomy, model, or prompt changes so devices discard stale tags and re-resolve.
    private static let tagCacheVersion = 3

    private static var torontoCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        return calendar
    }

    private enum SourceResult: Sendable {
        case laurier([CampusEvent]), union([CampusEvent]), athletics(month: Date, key: String, [CampusEvent])
        case organizers([OrganizerProfile])
        case failed(String)
    }

    /// Sources load in parallel and each one is shown as soon as it arrives; one unavailable source never clears another.
    func refresh(for date: Date = .now, force: Bool = false) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let calendar = Self.torontoCalendar
        let months = (-1..<3).map { calendar.date(byAdding: .month, value: $0, to: date)! }
        let loadGeneral = force || generalRefreshedAt.map { Date.now.timeIntervalSince($0) > 900 } != false
        let loadUnion = force || unionRefreshedAt.map { Date.now.timeIntervalSince($0) > 900 } != false
        let errors = await load(general: loadGeneral, union: loadUnion, months: months, force: force)
        refreshError = errors.isEmpty ? nil : "Couldn’t refresh " + errors.sorted().joined(separator: " and ") + ". Showing available events."
        await saveCounts.backfill(saved: savedIDs)
        await saveCounts.load(ids: events.filter { $0.isUpcoming() }.map(\.id), force: force)
    }

    /// Completed games back to September give the Sports screen finals and season records.
    func refreshAthleticsSeason(now: Date = .now) async {
        guard !isLoadingSeason else { return }
        isLoadingSeason = true
        defer { isLoadingSeason = false }
        let calendar = Self.torontoCalendar
        let year = calendar.component(.year, from: now) - (calendar.component(.month, from: now) < 8 ? 1 : 0)
        guard let seasonStart = calendar.date(from: DateComponents(year: year, month: 9, day: 1)) else { return }
        var months: [Date] = []
        var month = seasonStart
        let end = calendar.date(byAdding: .month, value: 2, to: now)!
        while month <= end { months.append(month); month = calendar.date(byAdding: .month, value: 1, to: month)! }
        _ = await load(general: false, union: false, months: months, force: false)
    }

    private func load(general: Bool, union: Bool, months: [Date], force: Bool) async -> Set<String> {
        let calendar = Self.torontoCalendar
        let staleMonths = months.compactMap { month -> (Date, String)? in
            let key = "\(calendar.component(.year, from: month))-\(calendar.component(.month, from: month))"
            return force || refreshedMonths[key].map({ Date.now.timeIntervalSince($0) > 900 }) != false ? (month, key) : nil
        }
        var errors = Set<String>()
        await withTaskGroup(of: SourceResult.self) { group in
            if general {
                group.addTask { (try? await SourceResult.laurier(LaurierEventsFeed.fetch())) ?? .failed("Laurier events") }
            }
            if union {
                group.addTask { (try? await SourceResult.union(RubricEventsFeed.fetch())) ?? .failed("Students’ Union events") }
                group.addTask { (try? await SourceResult.organizers(RubricOrganizersFeed.fetchDirectory())) ?? .failed("campus organizers") }
            }
            for (month, key) in staleMonths {
                group.addTask { (try? await SourceResult.athletics(month: month, key: key, LaurierAthleticsFeed.fetch(month: month))) ?? .failed("Athletics") }
            }
            for await result in group {
                switch result {
                case .laurier(let incoming):
                    remoteEvents.removeAll { $0.calendarBranch == .laurier }
                    remoteEvents += incoming.map(withPage)
                    generalRefreshedAt = .now
                case .union(let incoming):
                    // Keep earlier detail (hosts, write-up, end time) until the background pass refreshes it.
                    let previous = Dictionary(remoteEvents.filter { $0.calendarBranch == .studentsUnion && Self.hasDetail($0) }.map { ($0.id, $0) },
                        uniquingKeysWith: { _, latest in latest })
                    remoteEvents.removeAll { $0.calendarBranch == .studentsUnion }
                    for event in incoming where Self.hasDetail(event) { detailedAt[event.id] = .now }
                    remoteEvents += incoming.map { Self.hasDetail($0) ? restoreKnownTags($0) : previous[$0.id] ?? restoreKnownTags($0) }
                    unionRefreshedAt = .now
                    defaults.set(true, forKey: "hasLiveUnionFeed")
                case .athletics(let month, let key, let incoming):
                    remoteEvents.removeAll { $0.calendarBranch == .athletics && calendar.isDate($0.startDate, equalTo: month, toGranularity: .month) }
                    remoteEvents += incoming
                    refreshedMonths[key] = .now
                case .organizers(let incoming):
                    directoryProfiles = incoming
                    saveOrganizers()
                case .failed(let source):
                    errors.insert(source)
                    continue
                }
                allEvents = merged()
            }
        }
        cache.write(remoteEvents, to: Self.cacheURL)
        if general || union { Task { await enrichTags() } }
        if general { Task { await loadLaurierPages() } }
        if union { Task { await loadUnionDetails() } }
        if general || union {
            let events = allEvents, saved = savedEvents, followed = followedIDs
            Task {
                // Once the notifier has this device, it sends new-event pushes; local alerts would duplicate them.
                if !PushRegistration.shared.isActive {
                    await notifications.announceNewEvents(in: events, followedIDs: followed)
                }
                await notifications.scheduleReminders(for: saved)
            }
        }
        return errors
    }

    private func withPage(_ event: CampusEvent) -> CampusEvent {
        guard event.calendarBranch == .laurier, let key = event.source?.url.absoluteString, let page = laurierPages[key] else { return event }
        return LaurierEventsFeed.applying(page, to: event)
    }

    /// Fetches the pages of the nearest upcoming Laurier events, a few at a time, so posters show in lists.
    private func loadLaurierPages(limit: Int = 80) async {
        guard !isLoadingPages else { return }
        isLoadingPages = true
        defer { isLoadingPages = false }
        var seen = Set<String>()
        var pending = allEvents.filter { $0.calendarBranch == .laurier && $0.isUpcoming() }
            .compactMap { event in event.source.map { (page: $0.url, tickets: event.ticketURL) } }
            .filter { laurierPages[$0.page.absoluteString]?.isStale(ticketURL: $0.tickets) != false && seen.insert($0.page.absoluteString).inserted }
            .prefix(limit)
        guard !pending.isEmpty else { return }
        await withTaskGroup(of: (String, LaurierEventsFeed.PageDetails?).self) { group in
            var running = 0
            while running < 4, let next = pending.popFirst() {
                group.addTask { (next.page.absoluteString, try? await LaurierEventsFeed.fetchPage(next.page, ticketURL: next.tickets)) }
                running += 1
            }
            for await (key, page) in group {
                if let page { laurierPages[key] = page }
                if let next = pending.popFirst() {
                    group.addTask { (next.page.absoluteString, try? await LaurierEventsFeed.fetchPage(next.page, ticketURL: next.tickets)) }
                }
            }
        }
        applyLaurierPages()
        await enrichTags()
    }

    private static func hasDetail(_ event: CampusEvent) -> Bool {
        event.description != RubricEventsFeed.placeholderDescription
    }

    /// Rubric names co-hosts only in each event's detail, so every listed event is fetched after the feed is shown.
    private func loadUnionDetails() async {
        guard !isEnrichingUnion else { return }
        isEnrichingUnion = true
        defer { isEnrichingUnion = false }
        var pending = remoteEvents.filter { event in
            event.calendarBranch == .studentsUnion && event.id.hasPrefix("rubric-") && event.isUpcoming()
                && detailedAt[event.id].map({ Date.now.timeIntervalSince($0) < 900 }) != true
        }
        .sorted { $0.startDate < $1.startDate }[...]
        guard !pending.isEmpty else { return }
        var batch: [CampusEvent] = []
        await withTaskGroup(of: CampusEvent?.self) { group in
            var running = 0
            while running < 6, let event = pending.popFirst() {
                group.addTask { try? await RubricEventsFeed.fetchDetails(for: event) }
                running += 1
            }
            for await detailed in group {
                if let detailed { batch.append(detailed) }
                if let event = pending.popFirst() {
                    group.addTask { try? await RubricEventsFeed.fetchDetails(for: event) }
                }
                if batch.count >= 24 { applyUnionDetails(batch); batch.removeAll() }
            }
        }
        applyUnionDetails(batch)
        cache.write(remoteEvents, to: Self.cacheURL)
        await enrichTags()
        await notifications.scheduleReminders(for: savedEvents)
    }

    private func applyUnionDetails(_ batch: [CampusEvent]) {
        guard !batch.isEmpty else { return }
        let detailed = Dictionary(batch.map { ($0.id, restoreKnownTags($0)) }, uniquingKeysWith: { _, latest in latest })
        for id in detailed.keys { detailedAt[id] = .now }
        remoteEvents = remoteEvents.map { detailed[$0.id] ?? $0 }
        allEvents = merged()
    }

    private func applyLaurierPages() {
        remoteEvents = remoteEvents.map(withPage)
        allEvents = merged()
        cache.write(remoteEvents, to: Self.cacheURL)
        if let data = try? JSONEncoder().encode(laurierPages) { try? data.write(to: Self.pagesURL, options: .atomic) }
    }

    /// Later imports win for a repeated ID; bundled records fill in only where no live source replaces them.
    private func merged() -> [CampusEvent] {
        var seen = Set<String>()
        remoteEvents = remoteEvents.reversed().filter { seen.insert($0.id).inserted }.reversed()
        return (fallbackEvents(bundled, remote: remoteEvents).filter { !seen.contains($0.id) } + remoteEvents + createdDrafts.map { $0.event(posterURL: CreatedEventsStorage.posterURL($0.posterFilename)) })
            .map(applyingResolvedTags)
            .sorted { $0.startDate < $1.startDate }
    }

    /// Overlays Groq's canonical categories and sub-tags onto a source event. Athletics and locally created
    /// events keep their on-device tags, so they are never looked up here.
    private func applyingResolvedTags(_ event: CampusEvent) -> CampusEvent {
        guard event.athletics == nil, event.authoredDetails == nil,
              let resolved = resolvedTags[event.id], !resolved.categories.isEmpty else { return event }
        var event = event
        event.category = resolved.categories.first ?? event.category
        event.additionalCategories = Array(resolved.categories.dropFirst())
        // Groq's classification is authoritative: replace the messy source subtitle tag rather than merging it,
        // so a source "Party/BBQ/Social" can't leak back in after the model deliberately left it off.
        event.tags = resolved.tags.map(\.rawValue)
        return event
    }

    func saveCreatedEvent(_ draft: EventDraft) throws -> CampusEvent {
        var updated = createdDrafts.filter { $0.id != draft.id }
        updated.append(draft)
        try CreatedEventsStorage.write(updated, name: "created-events.json")
        createdDrafts = updated
        allEvents = merged()
        return draft.event(posterURL: CreatedEventsStorage.posterURL(draft.posterFilename))
    }

    func deleteCreatedEvent(_ id: String) throws {
        let updated = createdDrafts.filter { "created-" + $0.id != id }
        try CreatedEventsStorage.write(updated, name: "created-events.json")
        createdDrafts = updated
        savedIDs.remove(id)
        registeredIDs.remove(id)
        defaults.set(Array(savedIDs).sorted(), forKey: "savedEventIDs")
        defaults.set(Array(registeredIDs).sorted(), forKey: "registeredEventIDs")
        allEvents = merged()
        updateReminders()
    }

    private func restoreKnownTags(_ incoming: CampusEvent) -> CampusEvent {
        guard let original = knownTags[incoming.id] else { return incoming }
        var event = incoming
        if event.category == .campus && original.category != .campus { event.category = original.category }
        event.additionalCategories = Array(Set(event.additionalCategories + original.categories).subtracting([event.category])).sorted { $0.id < $1.id }
        event.tags += original.displayTags
        return event
    }

    private func fallbackEvents(_ bundled: [CampusEvent], remote: [CampusEvent]) -> [CampusEvent] {
        let hasLiveUnion = defaults.bool(forKey: "hasLiveUnionFeed") || remote.contains { $0.calendarBranch == .studentsUnion }
        return bundled.filter { !hasLiveUnion || $0.calendarBranch != .studentsUnion || savedIDs.contains($0.id) || registeredIDs.contains($0.id) }
    }

    func loadOrganizer(_ organizer: Organizer, force: Bool = false) async {
        guard RubricOrganizersFeed.societyID(organizer.id) != nil,
              !loadingOrganizerIDs.contains(organizer.id),
              force || organizerProfiles[organizer.id].map({ Date.now.timeIntervalSince($0.fetchedAt) >= 900 }) != false else { return }
        loadingOrganizerIDs.insert(organizer.id)
        organizerErrors[organizer.id] = nil
        defer { loadingOrganizerIDs.remove(organizer.id) }
        do {
            let page = try await RubricOrganizersFeed.fetchPage(for: organizer)
            organizerProfiles[organizer.id] = page
            saveOrganizers()
        } catch {
            if !Task.isCancelled { organizerErrors[organizer.id] = "Couldn’t refresh this organizer. Showing available information." }
        }
    }

    private func saveOrganizers() {
        organizerCache.write(OrganizerCacheSnapshot(directory: directoryProfiles, pages: organizerProfiles), to: Self.organizersURL)
    }

    func details(for event: CampusEvent) async -> CampusEvent {
        if event.calendarBranch == .laurier, let url = event.source?.url {
            if laurierPages[url.absoluteString]?.isStale(ticketURL: event.ticketURL) != false {
                loadingDetailIDs.insert(event.id)
                defer { loadingDetailIDs.remove(event.id) }
                guard let page = try? await LaurierEventsFeed.fetchPage(url, ticketURL: event.ticketURL) else { return allEvents.first { $0.id == event.id } ?? withPage(event) }
                laurierPages[url.absoluteString] = page
                applyLaurierPages()
            }
            return allEvents.first { $0.id == event.id } ?? withPage(event)
        }
        guard event.id.hasPrefix("rubric-"), detailedAt[event.id].map({ Date.now.timeIntervalSince($0) < 900 }) != true else {
            return allEvents.first { $0.id == event.id } ?? organizerProfiles[event.organizer.id]?.events.first { $0.id == event.id } ?? event
        }
        loadingDetailIDs.insert(event.id)
        defer { loadingDetailIDs.remove(event.id) }
        do {
            let detailed = applyingResolvedTags(restoreKnownTags(try await RubricEventsFeed.fetchDetails(for: event)))
            if let index = allEvents.firstIndex(where: { $0.id == detailed.id }) {
                remoteEvents.removeAll { $0.id == detailed.id }; remoteEvents.append(detailed)
                allEvents[index] = detailed
            }
            if let page = organizerProfiles[event.organizer.id] {
                organizerProfiles[event.organizer.id] = RubricOrganizerPage(profile: page.profile,
                    events: page.events.map { $0.id == detailed.id ? detailed : $0 }, fetchedAt: page.fetchedAt)
                saveOrganizers()
            }
            detailedAt[detailed.id] = .now
            cache.write(remoteEvents, to: Self.cacheURL)
            return detailed
        } catch { return event }
    }

    /// Athletics stays on every campus: the Golden Hawks play for the whole university.
    private func applyCampus() {
        events = campus == .all ? allEvents : allEvents.filter { $0.athletics != nil || campus.includes($0.organizer) }
        index = EventIndex(events)
    }

    var savedEvents: [CampusEvent] { events.filter { savedIDs.contains($0.id) } }
    var registeredEvents: [CampusEvent] { allEvents.filter { registeredIDs.contains($0.id) } }

    func isRegistered(for event: CampusEvent) -> Bool {
        registeredIDs.contains(event.id)
    }

    func register(for event: CampusEvent) {
        registeredIDs.insert(event.id)
        defaults.set(Array(registeredIDs).sorted(), forKey: "registeredEventIDs")
    }

    func unregister(from event: CampusEvent) {
        registeredIDs.remove(event.id)
        defaults.set(Array(registeredIDs).sorted(), forKey: "registeredEventIDs")
    }

    func toggleRegister(_ event: CampusEvent) {
        if registeredIDs.contains(event.id) {
            unregister(from: event)
        } else {
            register(for: event)
        }
    }
    func toggleSave(_ event: CampusEvent) {
        let saving = savedIDs.insert(event.id).inserted
        if !saving { savedIDs.remove(event.id) }
        defaults.set(Array(savedIDs).sorted(), forKey: "savedEventIDs")
        saveCounts.record(event.id, saved: saving)
        toast = saving ? AppToast(message: "Event saved", symbol: "bookmark.fill") : AppToast(message: "Removed from Saved", symbol: "bookmark.slash")
        updateReminders(askingPermission: saving)
    }

    func showToast(_ message: String, symbol: String) {
        toast = AppToast(message: message, symbol: symbol)
    }

    func dismissToast(_ shown: AppToast) {
        if toast == shown { toast = nil }
    }

    private func updateReminders(askingPermission: Bool = false) {
        let saved = savedEvents
        Task {
            if askingPermission { await notifications.requestPermission() }
            await notifications.scheduleReminders(for: saved)
        }
    }
    func toggleFollow(_ category: EventCategory) {
        if !followedCategoryIDs.insert(category.id).inserted { followedCategoryIDs.remove(category.id) }
        defaults.set(Array(followedCategoryIDs).sorted(), forKey: "followedCategoryIDs")
    }
    func clearSavedEvents() {
        savedIDs.removeAll()
        defaults.set([], forKey: "savedEventIDs")
        updateReminders()
    }
    func isFollowing(_ branch: CampusBranch) -> Bool {
        followedIDs.contains("campus-branch-" + branch.rawValue)
    }

    func toggleFollow(_ branch: CampusBranch) {
        let id = "campus-branch-" + branch.rawValue
        if !followedIDs.insert(id).inserted { followedIDs.remove(id) }
        defaults.set(Array(followedIDs).sorted(), forKey: "followedOrganizerIDs")
    }

    func toggleFollow(_ organizer: Organizer) {
        let following = followedIDs.insert(organizer.id).inserted
        if !following { followedIDs.remove(organizer.id) }
        defaults.set(Array(followedIDs).sorted(), forKey: "followedOrganizerIDs")
        PushRegistration.shared.update(follows: followedIDs)
        if following { Task { await notifications.requestPermission() } }
    }

    /// Background app refresh: reload the feeds so new events from followed clubs are announced.
    func startPushSync() async {
        PushRegistration.shared.update(follows: followedIDs)
        await PushRegistration.shared.registerIfAllowed()
    }

    func backgroundRefresh() async {
        await refresh(force: true)
    }

    // MARK: Auto-tagging

    /// Sends events whose title/description changed since their last classification to the Groq worker and
    /// applies the returned canonical categories and sub-tags. Cached results return immediately; uncached
    /// events are classified a bounded number at a time and the rest are retried on the next pass (the cron
    /// warms them in the meantime). Failures leave the existing deterministic tags untouched.
    func enrichTags() async {
        guard !isTaggingInFlight else { return }
        let pending = allEvents
            .filter { $0.athletics == nil && $0.authoredDetails == nil && $0.isUpcoming() }
            .filter { tagSignatures[$0.id] != Self.tagSignature($0) }
            .sorted { $0.startDate < $1.startDate }
        guard !pending.isEmpty else { return }
        isTaggingInFlight = true
        defer { isTaggingInFlight = false }
        let batch = Array(pending.prefix(150))
        guard let resolved = try? await EventTaggingService.resolve(batch, appKey: PushRegistration.appKey), !resolved.isEmpty else { return }
        let signatures = Dictionary(batch.map { ($0.id, Self.tagSignature($0)) }, uniquingKeysWith: { _, latest in latest })
        for (id, tags) in resolved {
            resolvedTags[id] = tags
            if let signature = signatures[id] { tagSignatures[id] = signature }
        }
        saveTags()
        allEvents = merged()
    }

    /// A stable FNV-1a signature of the fields that drive a classification, matching the worker's hash inputs.
    private static func tagSignature(_ event: CampusEvent) -> String {
        var hash: UInt64 = 1_469_598_103_934_665_603
        for byte in (event.title + "|" + event.description.prefix(600)).utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1_099_511_628_211
        }
        return String(hash, radix: 16)
    }

    private func saveTags() {
        let snapshot = TagCacheSnapshot(version: Self.tagCacheVersion, tags: resolvedTags, signatures: tagSignatures)
        let url = Self.tagsURL
        Task.detached {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
        }
    }
}

private struct TagCacheSnapshot: Codable, Sendable {
    var version: Int
    var tags: [String: ResolvedEventTags]
    var signatures: [String: String]
}

/// Encodes and writes the cache away from the main actor. Snapshots are versioned so an older one never overwrites a newer one.
@MainActor private final class EventCacheWriter {
    private var version = 0
    private let disk = EventCacheDisk()

    func write(_ events: [CampusEvent], to url: URL) {
        version += 1
        let version = version
        Task { await disk.write(events, version: version, to: url) }
    }
}

private actor EventCacheDisk {
    private var written = 0

    func write(_ events: [CampusEvent], version: Int, to url: URL) {
        guard version > written, let data = try? JSONEncoder().encode(events) else { return }
        written = version
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}


private struct OrganizerCacheSnapshot: Sendable, Codable {
    let directory: [OrganizerProfile]
    let pages: [String: RubricOrganizerPage]
}

@MainActor private final class OrganizerCacheWriter {
    private var version = 0
    private let disk = OrganizerCacheDisk()

    func write(_ snapshot: OrganizerCacheSnapshot, to url: URL) {
        version += 1
        let version = version
        Task { await disk.write(snapshot, version: version, to: url) }
    }
}

private actor OrganizerCacheDisk {
    private var written = 0
    func write(_ snapshot: OrganizerCacheSnapshot, version: Int, to url: URL) {
        guard version > written, let data = try? JSONEncoder().encode(snapshot) else { return }
        written = version
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}
