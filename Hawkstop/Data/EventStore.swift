import Foundation
import Observation
import HawkstopKit

@MainActor @Observable
final class EventStore {
    /// Every loaded event; `events` and `index` are the slice for the chosen campus.
    private(set) var allEvents: [CampusEvent] { didSet { applyCampus() } }
    private(set) var events: [CampusEvent] = []
    /// Every varsity game regardless of the Home campus; the Sports tab is university-wide.
    private(set) var fixtures: [CampusEvent] = []
    var campus: HomeCampus = HomeCampus(rawValue: UserDefaults.standard.string(forKey: "homeCampus") ?? "") ?? .all {
        didSet {
            guard campus != oldValue else { return }
            UserDefaults.standard.set(campus.rawValue, forKey: "homeCampus")
            applyCampus()
        }
    }
    private(set) var index = EventIndex()
    /// Every campus's events; Discover browses all of Laurier whatever the home campus is.
    private(set) var allIndex = EventIndex()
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
    /// Xcode builds only: events at the developer's own location for trying check-ins.
    private(set) var testCheckInEvents: [CampusEvent] = []
    /// Game days posted by Laurier Athletics staff; overlaid on the athletics feed in `merged()`.
    private(set) var athleticsPosts: [AthleticsPost] = []
    /// Events published by campus organizations; they replace any local copy with the same ID in `merged()`.
    private(set) var organizerPosts: [OrganizerPost] = []
    @ObservationIgnored private var postsRefreshedAt: Date?
    private var remoteEvents: [CampusEvent] = []
    @ObservationIgnored private let bundled: [CampusEvent]
    @ObservationIgnored private let cache = EventCacheWriter()
    /// Laurier event pages by URL; the feed omits most posters and full write-ups.
    @ObservationIgnored private var laurierPages: [String: LaurierEventsFeed.PageDetails] = [:]
    @ObservationIgnored private var ticketPages: [String: UniversityTicketsFeed.Details] = [:]
    @ObservationIgnored private var ticketPageTasks: [String: Task<UniversityTicketsFeed.Details?, Never>] = [:]
    @ObservationIgnored private var isLoadingPages = false
    @ObservationIgnored private var isEnrichingUnion = false
    @ObservationIgnored private let notifications = EventNotifications()
    private(set) var toast: AppToast?
    private(set) var contentError: String?
    private var directoryProfiles: [OrganizerProfile] = [] { didSet { rebuildDirectory() } }
    private(set) var organizerProfiles: [String: RubricOrganizerPage] = [:] { didSet { rebuildDirectory() } }
    private(set) var loadingOrganizerIDs: Set<String> = []
    private(set) var organizerErrors: [String: String] = [:]
    @ObservationIgnored private let organizerCache = OrganizerCacheWriter()

    /// The directory includes organizers with no upcoming events. Profiles and event-derived fallbacks share stable IDs.
    /// Stored rather than computed: it walks every event host and sorts, and profile pages read it many times per frame.
    private(set) var organizerDirectory: [OrganizerProfile] = []
    /// The directory across every campus, for Discover and its branch pages.
    private(set) var allOrganizerDirectory: [OrganizerProfile] = []

    private func rebuildDirectory() {
        var profiles = Dictionary(directoryProfiles.map { ($0.id, $0) }, uniquingKeysWith: { _, newer in newer })
        for program in ResidenceProgramsDirectory.all where profiles[program.id] == nil {
            profiles[program.id] = program.organizerProfile
        }
        for page in organizerProfiles.values { profiles[page.profile.id] = page.profile }
        func addingHosts(of events: [CampusEvent], to profiles: [String: OrganizerProfile]) -> [OrganizerProfile] {
            var profiles = profiles
            for event in events {
                for host in event.hosts where profiles[host.id] == nil {
                    let source = RubricOrganizersFeed.societyID(host.id).flatMap { URL(string: "https://campus.hellorubric.com/?s=\($0)") }
                        ?? event.source?.url ?? event.ticketURL ?? RubricOrganizersFeed.officialDirectoryURL
                    profiles[host.id] = OrganizerProfile(organizer: host.organizer, logoURL: host.logoURL, sourceURL: source)
                }
            }
            return profiles.values.sorted { $0.organizer.name.localizedStandardCompare($1.organizer.name) == .orderedAscending }
        }
        allOrganizerDirectory = addingHosts(of: allEvents, to: profiles)
        organizerDirectory = campus == .all ? allOrganizerDirectory
            : addingHosts(of: events, to: profiles).filter { campus.includes($0.organizer) }
    }
    private(set) var savedIDs: Set<String>
    /// Last-known copy of each saved event, so past saves stay in the archive after they leave the live feed.
    private var savedSnapshots: [String: CampusEvent] = CreatedEventsStorage.read([String: CampusEvent].self, name: "saved-events.json") ?? [:]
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
        if let data = try? Data(contentsOf: Self.ticketPagesURL),
           let pages = try? JSONDecoder().decode([String: UniversityTicketsFeed.Details].self, from: data) {
            ticketPages = pages
        }
        directoryProfiles = RubricOrganizersFeed.officialDirectory()
        if let data = try? Data(contentsOf: Self.organizersURL), let snapshot = try? JSONDecoder().decode(OrganizerCacheSnapshot.self, from: data) {
            directoryProfiles = snapshot.directory
            organizerProfiles = snapshot.pages
        }
        createdDrafts = CreatedEventsStorage.read([EventDraft].self, name: "created-events.json") ?? []
        #if DEBUG
        testCheckInEvents = CreatedEventsStorage.read([CampusEvent].self, name: Self.testCheckInFile) ?? []
        #endif
        if let data = try? Data(contentsOf: Self.postsURL), let posts = try? AthleticsPostsService.decodePosts(data) {
            athleticsPosts = posts
        }
        if let data = try? Data(contentsOf: Self.organizerPostsURL), let posts = try? OrganizerPostsService.decodePosts(data) {
            organizerPosts = posts
        }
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

    private static var ticketPagesURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Hawkstop/ticket-pages.json")
    }

    private static var postsURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Hawkstop/athletics-posts.json")
    }
    private static var organizerPostsURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Hawkstop/organizer-posts.json")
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
        case laurier([CampusEvent]), union([CampusEvent]), athletics(month: Date, key: String, site: LaurierAthleticsFeed.Site, [CampusEvent])
        case organizers([OrganizerProfile])
        case posts([AthleticsPost])
        case organizerPosts([OrganizerPost])
        case failed(String)
        /// A source whose failure isn't worth a banner; its last copy stays on screen.
        case unavailable
    }

    /// Sources load in parallel and each one is shown as soon as it arrives; one unavailable source never clears another.
    func refresh(for date: Date = .now, force: Bool = false) async {
        guard !isRefreshing else { return }
        let calendar = Self.torontoCalendar
        let months = (-1..<3).map { calendar.date(byAdding: .month, value: $0, to: date)! }
        let loadGeneral = force || generalRefreshedAt.map { Date.now.timeIntervalSince($0) > 900 } != false
        let loadUnion = force || unionRefreshedAt.map { Date.now.timeIntervalSince($0) > 900 } != false
        // Screens call this on every appearance. When every source is fresh, return before touching
        // `isRefreshing`, which every loading state observes and would redraw them all for nothing.
        guard loadGeneral || loadUnion || postsAreStale(force: force) || !staleMonths(months, force: force).isEmpty else { return }
        isRefreshing = true
        defer { isRefreshing = false }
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

    private func staleMonths(_ months: [Date], force: Bool) -> [(Date, String)] {
        let calendar = Self.torontoCalendar
        return months.compactMap { month -> (Date, String)? in
            let key = "\(calendar.component(.year, from: month))-\(calendar.component(.month, from: month))"
            return force || refreshedMonths[key].map({ Date.now.timeIntervalSince($0) > 900 }) != false ? (month, key) : nil
        }
    }

    private func postsAreStale(force: Bool) -> Bool {
        force || postsRefreshedAt.map { Date.now.timeIntervalSince($0) > 300 } != false
    }

    private func load(general: Bool, union: Bool, months: [Date], force: Bool) async -> Set<String> {
        let calendar = Self.torontoCalendar
        let staleMonths = staleMonths(months, force: force)
        var errors = Set<String>()
        var refreshed = Set<CampusBranch>()
        let loadPosts = postsAreStale(force: force)
        await withTaskGroup(of: SourceResult.self) { group in
            if loadPosts {
                let appKey = PushRegistration.appKey
                group.addTask { (try? await SourceResult.posts(AthleticsPostsService.fetch(appKey: appKey))) ?? .unavailable }
                group.addTask { (try? await SourceResult.organizerPosts(OrganizerPostsService.fetch(appKey: appKey))) ?? .unavailable }
            }
            if general {
                group.addTask { (try? await SourceResult.laurier(LaurierEventsFeed.fetch())) ?? .failed("Laurier events") }
            }
            if union {
                group.addTask { (try? await SourceResult.union(RubricEventsFeed.fetch())) ?? .failed("Students’ Union events") }
                group.addTask { (try? await SourceResult.organizers(RubricOrganizersFeed.fetchDirectory())) ?? .failed("campus organizers") }
            }
            for (month, key) in staleMonths {
                for site in LaurierAthleticsFeed.Site.allCases {
                    group.addTask { (try? await SourceResult.athletics(month: month, key: key, site: site, LaurierAthleticsFeed.fetch(month: month, site: site))) ?? .failed("Athletics") }
                }
            }
            for await result in group {
                switch result {
                case .laurier(let incoming):
                    remoteEvents.removeAll { $0.calendarBranch == .laurier }
                    remoteEvents += incoming.map(withPage)
                    generalRefreshedAt = .now
                    refreshed.insert(.laurier)
                case .union(let incoming):
                    // Keep earlier detail (hosts, write-up, end time) until the background pass refreshes it.
                    let previous = Dictionary(remoteEvents.filter { $0.calendarBranch == .studentsUnion && Self.hasDetail($0) }.map { ($0.id, $0) },
                        uniquingKeysWith: { _, latest in latest })
                    remoteEvents.removeAll { $0.calendarBranch == .studentsUnion }
                    for event in incoming where Self.hasDetail(event) { detailedAt[event.id] = .now }
                    remoteEvents += incoming.map { Self.hasDetail($0) ? restoreKnownTags($0) : previous[$0.id] ?? restoreKnownTags($0) }
                    unionRefreshedAt = .now
                    refreshed.insert(.studentsUnion)
                    defaults.set(true, forKey: "hasLiveUnionFeed")
                case .athletics(let month, let key, let site, let incoming):
                    remoteEvents.removeAll { $0.calendarBranch == .athletics && $0.id.hasPrefix(site.idPrefix) && calendar.isDate($0.startDate, equalTo: month, toGranularity: .month) }
                    remoteEvents += incoming
                    refreshedMonths[key] = .now
                case .organizers(let incoming):
                    directoryProfiles = incoming
                    saveOrganizers()
                case .posts(let incoming):
                    postsRefreshedAt = .now
                    guard incoming != athleticsPosts else { continue }
                    athleticsPosts = incoming
                    savePosts()
                case .organizerPosts(let incoming):
                    guard incoming != organizerPosts else { continue }
                    organizerPosts = incoming
                    saveOrganizerPosts()
                case .failed(let source):
                    errors.insert(source)
                    continue
                case .unavailable:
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
            let changes = SavedEventChange.detect(previous: savedSnapshots.filter { savedIDs.contains($0.key) }, live: allEvents, refreshed: refreshed)
            snapshotSaved()
            let events = allEvents, saved = savedEvents, followed = followedEvents
            let isFollowed = isFollowedEvent, isProgram = isProgramEvent, followedIDs = followedIDs
            Task {
                // Once the notifier has this device it pushes new events from followed clubs, Laurier organizers and the two
                // calendars; local alerts cover the rest (program matches, residence listings) so nothing is announced twice.
                await notifications.announceNewEvents(in: events, isFollowed: { isFollowed($0) || isProgram($0) },
                    skip: { PushRegistration.shared.pushes($0, followed: followedIDs) && isFollowed($0) })
                await notifications.scheduleReminders(for: saved, followed: followed)
                await notifications.announceChanges(changes)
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
        await notifications.scheduleReminders(for: savedEvents, followed: followedEvents)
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
        let feed = Dictionary(remoteEvents.filter { $0.athletics != nil }.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        let posted = athleticsPosts.map { $0.event(enriching: $0.linkedEventID.flatMap { feed[$0] }) }
        let published = organizerPosts.map(\.event)
        let postedIDs = Set(posted.map(\.id)).union(published.map(\.id))
        return ((fallbackEvents(bundled, remote: remoteEvents).filter { !seen.contains($0.id) } + remoteEvents + createdDrafts.map { $0.event(posterURL: CreatedEventsStorage.posterURL($0.posterFilename)) } + testCheckInEvents)
            .filter { !postedIDs.contains($0.id) } + posted + published)
            .map(applyingResolvedTags)
            .map(withTicketPage)
            .sorted { $0.startDate < $1.startDate }
    }

    private func withTicketPage(_ event: CampusEvent) -> CampusEvent {
        guard let details = ticketDetails(for: event) else { return event }
        return UniversityTicketsFeed.applying(details, to: event)
    }

    func ticketDetails(for event: CampusEvent) -> UniversityTicketsFeed.Details? {
        guard event.calendarBranch == .athletics, event.authoredDetails == nil,
              let url = UniversityTicketsFeed.pageURL(event.ticketURL) else { return nil }
        return ticketPages[url.absoluteString] ?? UniversityTicketsFeed.fallback(for: event)
    }

    private func loadTicketPage(for event: CampusEvent, url: URL) async -> CampusEvent {
        let key = url.absoluteString
        if ticketPages[key]?.isStale != false {
            loadingDetailIDs.insert(event.id)
            defer { loadingDetailIDs.remove(event.id) }
            let task = ticketPageTasks[key] ?? Task { await TicketPageReader.fetch(url) }
            ticketPageTasks[key] = task
            if let details = await task.value {
                ticketPages[key] = details
                allEvents = merged()
                if let data = try? JSONEncoder().encode(ticketPages) {
                    try? FileManager.default.createDirectory(at: Self.ticketPagesURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try? data.write(to: Self.ticketPagesURL, options: .atomic)
                }
            }
            ticketPageTasks[key] = nil
        }
        return allEvents.first { $0.id == event.id } ?? withTicketPage(event)
    }

    func refreshAthleticsPosts() async {
        guard let posts = try? await AthleticsPostsService.fetch(appKey: PushRegistration.appKey) else { return }
        postsRefreshedAt = .now
        guard posts != athleticsPosts else { return }
        athleticsPosts = posts
        savePosts()
        allEvents = merged()
    }

    /// Shows a staff save at once; the next posts refresh confirms it.
    func applyAthleticsPost(_ post: AthleticsPost) {
        athleticsPosts = athleticsPosts.filter { $0.id != post.id } + [post]
        savePosts()
        allEvents = merged()
    }

    func removeAthleticsPost(id: String) {
        athleticsPosts.removeAll { $0.id == id }
        savePosts()
        allEvents = merged()
    }

    /// Shows a published or edited event at once; the next refresh confirms it. Publishing replaces the local copy.
    func applyOrganizerPost(_ post: OrganizerPost) {
        organizerPosts = organizerPosts.filter { $0.id != post.id } + [post]
        if createdDrafts.contains(where: { $0.id == post.draft.id }) { try? deleteCreatedEvent(post.eventID) }
        saveOrganizerPosts()
        allEvents = merged()
    }

    func refreshOrganizerPosts() async {
        guard let posts = try? await OrganizerPostsService.fetch(appKey: PushRegistration.appKey), posts != organizerPosts else { return }
        organizerPosts = posts
        saveOrganizerPosts()
        allEvents = merged()
    }

    func isPublished(_ event: CampusEvent) -> Bool { organizerPosts.contains { $0.eventID == event.id } }
    func organizerPost(for event: CampusEvent) -> OrganizerPost? { organizerPosts.first { $0.eventID == event.id } }

    func removeOrganizerPost(id: String) {
        organizerPosts.removeAll { $0.id == id }
        saveOrganizerPosts()
        allEvents = merged()
    }

    private func saveOrganizerPosts() {
        let posts = organizerPosts, url = Self.organizerPostsURL
        Task.detached {
            guard let data = try? OrganizerPostsService.encodePosts(posts) else { return }
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
        }
    }

    private func savePosts() {
        let posts = athleticsPosts, url = Self.postsURL
        Task.detached {
            guard let data = try? AthleticsPostsService.encodePosts(posts) else { return }
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
        }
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

    #if DEBUG
    private static let testCheckInFile = "test-checkin-events.json"

    @discardableResult
    func addTestCheckInEvent(latitude: Double, longitude: Double) throws -> CampusEvent {
        let event = CampusEvent.checkInTest(number: testCheckInEvents.count + 1, start: .now, latitude: latitude, longitude: longitude)
        let updated = testCheckInEvents + [event]
        try CreatedEventsStorage.write(updated, name: Self.testCheckInFile)
        testCheckInEvents = updated
        allEvents = merged()
        return event
    }

    func removeTestCheckInEvents() throws {
        try CreatedEventsStorage.write([CampusEvent](), name: Self.testCheckInFile)
        testCheckInEvents = []
        allEvents = merged()
    }
    #endif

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
        if event.calendarBranch == .athletics, event.authoredDetails == nil,
           let url = UniversityTicketsFeed.pageURL(event.ticketURL) {
            return await loadTicketPage(for: event, url: url)
        }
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

    private func applyCampus() {
        events = campus == .all ? allEvents : allEvents.filter { campus.includes($0) }
        index = EventIndex(events)
        allIndex = campus == .all ? index : EventIndex(allEvents)
        fixtures = allEvents.filter { $0.athletics != nil }
        rebuildDirectory()
    }

    var savedEvents: [CampusEvent] { events.filter { savedIDs.contains($0.id) } }

    /// Any loaded event on any campus, or the stored copy of a saved one.
    func event(id: String) -> CampusEvent? {
        allEvents.first { $0.id == id } ?? savedSnapshots[id]
    }

    /// Saved events that have ended, newest first, across every campus. Falls back to the stored copy
    /// once an event drops out of the live feed.
    var archivedSavedEvents: [CampusEvent] {
        let live = Dictionary(allEvents.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return savedIDs.compactMap { live[$0] ?? savedSnapshots[$0] }
            .filter { !$0.isUpcoming() }
            .sorted { $0.startDate > $1.startDate }
    }

    /// Refreshes stored copies from the live feed and drops copies of unsaved events.
    private func snapshotSaved() {
        var next = savedSnapshots.filter { savedIDs.contains($0.key) }
        for event in allEvents where savedIDs.contains(event.id) { next[event.id] = event }
        guard next != savedSnapshots else { return }
        savedSnapshots = next
        try? CreatedEventsStorage.write(next, name: "saved-events.json")
    }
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
    /// `announce: false` skips the toast, for saves made where the toast can't be seen, like onboarding.
    func toggleSave(_ event: CampusEvent, announce: Bool = true) {
        let saving = savedIDs.insert(event.id).inserted
        if !saving { savedIDs.remove(event.id) }
        defaults.set(Array(savedIDs).sorted(), forKey: "savedEventIDs")
        savedSnapshots[event.id] = saving ? event : nil
        snapshotSaved()
        saveCounts.record(event.id, saved: saving)
        if announce {
            toast = saving ? AppToast(message: "Event saved", symbol: "bookmark.fill") : AppToast(message: "Removed from Saved", symbol: "bookmark.slash")
        }
        updateReminders(askingPermission: saving)
    }

    func showToast(_ message: String, symbol: String) {
        toast = AppToast(message: message, symbol: symbol)
    }

    func dismissToast(_ shown: AppToast) {
        if toast == shown { toast = nil }
    }

    /// Onboarding asks for notifications itself, after explaining why, so saves and follows made there don't.
    @ObservationIgnored var holdsPermissionPrompt = false

    /// Schedules reminders for what's already saved, e.g. once notifications are first allowed.
    func rescheduleReminders() {
        updateReminders()
    }

    private func updateReminders(askingPermission: Bool = false) {
        let saved = savedEvents, followed = followedEvents
        let asking = askingPermission && !holdsPermissionPrompt
        Task {
            if asking { await notifications.requestPermission() }
            await notifications.scheduleReminders(for: saved, followed: followed)
        }
    }
    func toggleFollow(_ category: EventCategory) {
        if !followedCategoryIDs.insert(category.id).inserted { followedCategoryIDs.remove(category.id) }
        defaults.set(Array(followedCategoryIDs).sorted(), forKey: "followedCategoryIDs")
    }
    func clearSavedEvents() {
        savedIDs.removeAll()
        defaults.set([], forKey: "savedEventIDs")
        snapshotSaved()
        updateReminders()
    }
    func isFollowing(_ branch: CampusBranch) -> Bool {
        followedIDs.contains("campus-branch-" + branch.rawValue)
    }

    func toggleFollow(_ branch: CampusBranch) {
        let id = "campus-branch-" + branch.rawValue
        let following = followedIDs.insert(id).inserted
        if !following { followedIDs.remove(id) }
        defaults.set(Array(followedIDs).sorted(), forKey: "followedOrganizerIDs")
        updateReminders(askingPermission: following)
    }

    /// Hosted or co-hosted by a followed club or team, or listed by a followed campus calendar.
    func isFollowedEvent(_ event: CampusEvent) -> Bool {
        followedIDs.contains(event.organizer.id) || event.hosts.contains { followedIDs.contains($0.id) } 
            || CampusBranch.allCases.contains { isFollowing($0) && event.isListed(in: $0) }
    }

    var studentProgram: StudentProgram? {
        StudentProgram.find(defaults.string(forKey: StudentProfileKeys.studentProgram) ?? "")
    }

    /// Related to the student's Laurier program on their chosen campus.
    func isProgramEvent(_ event: CampusEvent) -> Bool {
        guard let program = studentProgram else { return false }
        return campus.includes(event) && program.matches(event)
    }

    /// Upcoming events from everything the student follows or that relate to their program.
    var followedEvents: [CampusEvent] {
        let now = Date.now
        return allEvents.filter { $0.isUpcoming(at: now) && (isFollowedEvent($0) || isProgramEvent($0)) }
    }

    func toggleFollow(_ organizer: Organizer) {
        let following = followedIDs.insert(organizer.id).inserted
        if !following { followedIDs.remove(organizer.id) }
        defaults.set(Array(followedIDs).sorted(), forKey: "followedOrganizerIDs")
        PushRegistration.shared.update(follows: followedIDs)
        updateReminders(askingPermission: following)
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
        BucketEventMatcher.shared.refresh { [weak self] in self?.allEvents ?? [] }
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
