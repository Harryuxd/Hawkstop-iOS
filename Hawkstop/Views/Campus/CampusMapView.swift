import SwiftUI
import MapKit
import HawkstopKit

struct CampusMapView: View {
    @Environment(EventStore.self) private var events
    @Environment(VenueMapStore.self) private var maps
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    @State private var camera: MapCameraPosition = Self.raisedPosition(for: Self.initialRegion)
    @State private var clusterZoom = 14
    @State private var clusters: [MapEventCluster] = []
    @State private var clustersArePosters = false
    @State private var spanMeters: Double = 7000
    @State private var visibleRect: MKMapRect?
    @State private var lastRegion: MKCoordinateRegion?
    @State private var metrics = MapSheetMetrics()
    @State private var memo = MapEventsMemo()
    @State private var campusOpen = false
    @State private var focusedCluster: MapEventCluster?
    @State private var eventsOpen = true
    @State private var detent: PresentationDetent = Self.peekDetent
    @State private var campus = "All"
    @State private var range = EventDateRange.default
    @State private var datesOpen = false
    @State private var freeOnly = false
    @State private var category: EventCategory?
    @State private var detailEvent: CampusEvent?
    /// Set when a filter changes and cleared once the pins are rebuilt for it, so the sheet shows placeholders
    /// instead of a list that doesn't match the map yet.
    @State private var filtering = false
    /// Set when a date, price or category filter changes: once the matching pins are placed, the map frames them
    /// so the list never says "nothing here" while the results sit just off-screen.
    @State private var pendingFit = false
    /// One early fit while venues are still being looked up, so the map doesn't keep jumping as each one resolves.
    @State private var didInterimFit = false
    @State private var didSyncCampus = false

    private static var initialRegion: MKCoordinateRegion {
        MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 43.473, longitude: -80.528), latitudinalMeters: initialSpan, longitudinalMeters: initialSpan)
    }

    /// Keep campus changes and result fitting tilted so buildings remain visible after recentering.
    private static func raisedPosition(for region: MKCoordinateRegion) -> MapCameraPosition {
        let height = region.span.latitudeDelta * 111_320
        let width = region.span.longitudeDelta * 111_320 * cos(region.center.latitude * .pi / 180)
        return .camera(MapCamera(centerCoordinate: region.center, distance: max(height, width) * 1.5,
                                 heading: 0, pitch: 45))
    }

    /// `-HawkstopMapSpan 2500` opens the map zoomed in to the poster pins for design review, since a pinch can't be scripted.
    private static var initialSpan: Double {
        #if DEBUG
        let span = UserDefaults.standard.double(forKey: "HawkstopMapSpan")
        return span > 0 ? span : 7000
        #else
        7000
        #endif
    }

    private var filterKey: MapEventsMemo.FilterKey {
        MapEventsMemo.FilterKey(source: events.index.upcoming, campus: campus, range: range, freeOnly: freeOnly, category: category)
    }
    private var campusEvents: [CampusEvent] { memo.filtered(filterKey).events }
    private var venues: [CampusVenue] { memo.filtered(filterKey).venues }
    private var clusterInput: MapClusterInput {
        MapClusterInput(events: campusEvents, locations: memo.locations(filterKey, maps: maps),
                        zoom: clusterZoom, posters: spanMeters < Self.posterSpan)
    }

    /// Zoomed out past this many metres across, pins are count badges and dots; closer in they become posters.
    private static let posterSpan: Double = 6000

    /// The events the bottom sheet lists: a tapped cluster's events, otherwise everything inside the visible map rect.
    private var sheetEvents: [CampusEvent] {
        if let focusedCluster { return focusedCluster.events }
        return memo.visible(filterKey, rect: visibleRect, maps: maps)
    }

    var body: some View {
        Map(position: $camera) {
            ForEach(clusters) { cluster in
                Annotation(cluster.events[0].title, coordinate: cluster.coordinate, anchor: clustersArePosters ? .bottom : .center) {
                    Button { tap(cluster) } label: {
                        if clustersArePosters { MapPosterAnnotation(cluster: cluster).equatable() }
                        else { MapCountBadge(count: cluster.events.count) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(cluster.events.count == 1 ? cluster.events[0].title : "\(cluster.events[0].title), \(cluster.events.count) events nearby")
                    .accessibilityHint(cluster.events.count == 1 ? "Opens event details" : "Lists events in this area")
                }.annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .realistic, pointsOfInterest: .excludingAll, showsTraffic: false))
        .mapControlVisibility(.hidden)
        .onMapCameraChange(frequency: .onEnd, cameraChanged)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { metrics.mapHeight = $0 }
        .ignoresSafeArea()
        .overlay(alignment: .top) { topChrome }
        .overlay(alignment: .topLeading) {
            MapControls(metrics: metrics, showAll: showAll)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: detent)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $eventsOpen) {
            eventsSheet
                // Presented from the events sheet: the map can't show a second sheet while this one is up.
                .sheet(isPresented: $datesOpen) { EventDatesSheet(range: $range) }
                .sheet(isPresented: $campusOpen) { MapCampusSheet(campus: $campus) }
                .eventDetailSheet(item: $detailEvent)
                .presentationDetents([Self.peekDetent, Self.midDetent, .large], selection: $detent)
                .presentationBackgroundInteraction(.enabled(upThrough: Self.midDetent))
                .presentationBackground(MapPalette.sheet)
                .presentationDragIndicator(.visible)
                .interactiveDismissDisabled()
        }
        .sensoryFeedback(.selection, trigger: focusedCluster?.id)
        .onAppear {
            eventsOpen = true
            // Open on the campus the rest of the app is set to, framed to its whole city.
            guard !didSyncCampus else { return }
            didSyncCampus = true
            let start = events.campus == .all ? "All" : events.campus.rawValue
            if start != campus { campus = start } else { camera = Self.raisedPosition(for: Self.cityRegion(for: campus)) }
        }
        .onDisappear { eventsOpen = false }
        .onChange(of: campus) { _, new in
            filterChanged()
            pendingFit = false
            move(to: Self.raisedPosition(for: Self.cityRegion(for: new)))
        }
        .onChange(of: range) { _, _ in filterChanged(); requestFit() }
        .onChange(of: freeOnly) { _, _ in filterChanged(); requestFit() }
        .onChange(of: category) { _, _ in filterChanged(); requestFit() }
        .task(id: filtering) {
            // A filter that leaves the pins unchanged never reruns the cluster task below.
            guard filtering else { return }
            do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
            filtering = false
        }
        .task(id: venues.map(\.id)) {
            guard !Task.isCancelled else { return }
            await maps.preload(venues)
        }
        .task(id: clusterInput) {
            let input = clusterInput
            // The first set of pins appears immediately. Later pans wait so zoom changes do not rebuild on every frame.
            if !clusters.isEmpty {
                do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            }
            let updated = input.makeClusters()
            guard !Task.isCancelled else { return }
            if clusters != updated { clusters = updated }
            clustersArePosters = input.posters
            filtering = false
            if pendingFit {
                if maps.loading.isEmpty {
                    pendingFit = false
                    fit(input.locations)
                } else if !didInterimFit, !input.locations.isEmpty {
                    didInterimFit = true
                    fit(input.locations)
                }
            }
        }
    }

    private var statusText: String? {
        if !maps.loading.isEmpty { return "Finding event locations…" }
        if campusEvents.isEmpty { return "No events match these filters." }
        if clusters.isEmpty { return "Event locations are unavailable. Retry from the filter menu." }
        return nil
    }

    /// Location header and filter pills on a frosted fade over the map. At full height the sheet covers the pills,
    /// so they move into the sheet's header instead.
    private var topChrome: some View {
        VStack(spacing: 0) {
            header
            if detent != .large {
                pills(includesFree: true)
                    .padding(.top, 10)
                    .transition(.opacity)
            }
        }
        .padding(.bottom, 18)
        .background {
            Rectangle().fill(.ultraThinMaterial)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.55), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button { campusOpen = true } label: {
                HStack(spacing: 12) {
                    MapLocationTile()
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(MapCampusSheet.title(for: campus)).font(.appFont(size: 19, weight: .semibold, relativeTo: .title3))
                            Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(MapPalette.meta)
                        }
                        .foregroundStyle(MapPalette.ink)
                        Text("Wilfrid Laurier University")
                            .font(.appFont(size: 14, weight: .medium, relativeTo: .subheadline))
                            .foregroundStyle(MapPalette.meta)
                    }
                    .lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Location, \(MapCampusSheet.title(for: campus))")
            Spacer(minLength: 0)
            Button(action: back) {
                Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(MapPalette.ink)
                    .frame(width: MapLocationTile.size, height: MapLocationTile.size)
                    .background(MapPalette.pill, in: RoundedRectangle(cornerRadius: MapLocationTile.radius, style: .continuous))
                    .shadow(color: .black.opacity(0.1), radius: 6, y: 2)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close map")
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
    }

    private func pills(includesFree: Bool) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7.5) {
                MapFilterMenu(freeOnly: $freeOnly, category: $category, canRetry: !maps.failures.isEmpty,
                              showAll: showAll, retry: retryFailedVenues)
                Button { datesOpen = true } label: {
                    HStack(spacing: 6) {
                        Text(range.label).font(.appFont(size: 15, weight: .semibold, relativeTo: .subheadline))
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
                    }
                    .foregroundStyle(MapPalette.ink)
                    .padding(.horizontal, 12.5)
                    .modifier(MapPillShape())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dates, \(range.label)")
                if includesFree {
                    MapFilterPill(title: countedTitle("Free", selected: freeOnly), isSelected: freeOnly) { freeOnly.toggle() }
                }
                ForEach(EventCategory.allCases) { item in
                    MapFilterPill(title: countedTitle(item.rawValue, selected: category == item), icon: item.faIcon, tint: item.tint, isSelected: category == item) {
                        category = category == item ? nil : item
                    }
                }
            }
            .shadow(color: .black.opacity(includesFree ? 0.08 : 0), radius: 6, y: 2)
            .padding(.horizontal, 20).padding(.vertical, 6)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }

    /// A selected filter shows how many events it leaves, e.g. "Shopping (4)".
    private func countedTitle(_ title: String, selected: Bool) -> String {
        selected ? "\(title) (\(campusEvents.count))" : title
    }

    /// The low resting height shows the handle and the first row.
    private static let peekDetent = PresentationDetent.height(122)
    private static let midDetent = PresentationDetent.fraction(0.44)

    private var eventsSheet: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16.2) {
                if filtering || (!maps.loading.isEmpty && sheetEvents.isEmpty) {
                    ForEach(0..<3, id: \.self) { _ in MapRowSkeleton() }
                } else if sheetEvents.isEmpty {
                    AppEmptyState(title: "Nothing On The Map",
                                  message: statusText ?? "No events in this part of the map. Zoom out or move the map to see more.",
                                  icon: .map, compact: true)
                } else {
                    ForEach(sheetEvents) { event in MapEventRow(event: event) { detailEvent = event } }
                    if !maps.loading.isEmpty { MapRowSkeleton() }
                }
            }
            .padding(.horizontal, 19.6).padding(.top, detent == .large ? 10 : 26).padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .top, spacing: 0) {
            if detent == .large {
                pills(includesFree: false).padding(.top, 18).background(MapPalette.sheet)
            }
        }
        // Written every frame of a sheet drag; only `MapControls` reads it, so the map itself isn't re-rendered.
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { metrics.top = $0 }
    }

    private func tap(_ cluster: MapEventCluster) {
        eventsOpen = true
        if cluster.events.count == 1 { detailEvent = cluster.events[0]; return }
        focusedCluster = cluster
        if detent == Self.peekDetent {
            if reduceMotion { detent = Self.midDetent } else { withAnimation(.snappy) { detent = Self.midDetent } }
        }
    }

    private func requestFit() {
        pendingFit = true
        didInterimFit = false
    }

    private func filterChanged() {
        focusedCluster = nil
        filtering = true
    }

    /// A user pan or zoom drops a tapped cluster's focus.
    private func cameraChanged(_ context: MapCameraUpdateContext) {
        if lastRegion != nil { focusedCluster = nil }
        lastRegion = context.region
        visibleRect = context.rect
        spanMeters = context.region.span.longitudeDelta * 111_320 * cos(context.region.center.latitude * .pi / 180)
        // A pan keeps the same grid and annotation identities. Regroup only at a new zoom level. Badges are small,
        // so zoomed out the grid is finer than for posters.
        let width = context.region.span.longitudeDelta / 360 * MKMapSize.world.width
        let columns: Double = spanMeters < Self.posterSpan ? 5 : 9
        clusterZoom = Int(log2(max(width / columns, 128)).rounded())
    }

    private func retryFailedVenues() {
        Task { for venue in venues where maps.failures.contains(venue.id) { await maps.load(venue) } }
    }

    private func move(to target: MapCameraPosition) {
        if reduceMotion { camera = target }
        else { withAnimation(.easeInOut(duration: 0.35)) { camera = target } }
    }

    /// The events sheet is presented over the navigation stack, so it has to close before the map pops.
    private func back() {
        eventsOpen = false
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            dismiss()
        }
    }

    private func showAll() {
        let points = venues.compactMap { maps.coordinate(for: $0) }.map { MKMapPoint($0) }
        let bounds = points.reduce(MKMapRect.null) { rect, point in
            rect.union(MKMapRect(x: point.x, y: point.y, width: 1, height: 1))
        }
        let target: MapCameraPosition
        if bounds.isNull { target = Self.raisedPosition(for: Self.initialRegion) }
        else {
            target = Self.raisedPosition(for: MKCoordinateRegion(bounds.insetBy(dx: -max(bounds.width * 0.2, 2000), dy: -max(bounds.height * 0.2, 2000))))
        }
        move(to: target)
    }

    /// Each campus framed to its whole city; "All" frames Waterloo, Brantford and Milton together.
    static func cityRegion(for campus: String) -> MKCoordinateRegion {
        switch campus {
        case "Waterloo": // Waterloo and Kitchener, which holds the downtown and music venues.
            MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 43.458, longitude: -80.507), latitudinalMeters: 13_000, longitudinalMeters: 13_000)
        case "Brantford":
            MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 43.145, longitude: -80.265), latitudinalMeters: 11_000, longitudinalMeters: 11_000)
        case "Milton":
            MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 43.513, longitude: -79.885), latitudinalMeters: 11_000, longitudinalMeters: 11_000)
        default:
            MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 43.33, longitude: -80.2), span: MKCoordinateSpan(latitudeDelta: 0.62, longitudeDelta: 0.9))
        }
    }

    /// Frames filtered results with some room around them, but only those in the selected campus's city:
    /// away games in Thunder Bay or Ottawa would otherwise zoom the map out across the province.
    /// Leaves the camera alone when nothing matches nearby.
    private func fit(_ locations: [MapVenueLocation]) {
        let city = Self.mapRect(for: Self.cityRegion(for: campus))
        let area = city.insetBy(dx: -city.width * 0.5, dy: -city.height * 0.5)
        let nearby = locations.filter {
            area.contains(MKMapPoint(CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)))
        }
        let bounds = nearby.reduce(MKMapRect.null) { rect, location in
            let point = MKMapPoint(CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude))
            return rect.union(MKMapRect(x: point.x, y: point.y, width: 1, height: 1))
        }
        guard !bounds.isNull else { return }
        let pad = max(max(bounds.width, bounds.height) * 0.25, 1_500 * MKMapPointsPerMeterAtLatitude(43.4))
        // Extra room at the bottom keeps pins clear of the events sheet.
        move(to: Self.raisedPosition(for: MKCoordinateRegion(MKMapRect(x: bounds.minX - pad, y: bounds.minY - pad,
                                 width: bounds.width + pad * 2, height: bounds.height + pad * 3))))
    }

    static func mapRect(for region: MKCoordinateRegion) -> MKMapRect {
        let corner1 = MKMapPoint(CLLocationCoordinate2D(latitude: region.center.latitude + region.span.latitudeDelta / 2,
                                                        longitude: region.center.longitude - region.span.longitudeDelta / 2))
        let corner2 = MKMapPoint(CLLocationCoordinate2D(latitude: region.center.latitude - region.span.latitudeDelta / 2,
                                                        longitude: region.center.longitude + region.span.longitudeDelta / 2))
        return MKMapRect(x: min(corner1.x, corner2.x), y: min(corner1.y, corner2.y),
                         width: abs(corner1.x - corner2.x), height: abs(corner1.y - corner2.y))
    }

    static func isFree(_ event: CampusEvent) -> Bool {
        let price = event.priceLabel.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return price.isEmpty || price.contains("free") || price == "$0" || price == "$0.00"
    }
}

/// The sheet's top edge and the map's height, kept out of `CampusMapView`'s own state.
@MainActor @Observable
private final class MapSheetMetrics {
    var top: CGFloat = 0
    var mapHeight: CGFloat = 0
}

/// Show-all rides just above the sheet's top edge, and fades out once the sheet rises past its low height.
private struct MapControls: View {
    let metrics: MapSheetMetrics
    let showAll: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shown = metrics.top > 0 && metrics.top > metrics.mapHeight - 230
        HStack {
            Spacer()
            button("location.fill", size: 16, label: "Show all event locations", enabled: true, action: showAll)
        }
        .padding(.horizontal, 16)
        .offset(y: metrics.top - 40 - 12)
        .opacity(shown ? 1 : 0)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: shown)
        .ignoresSafeArea()
    }

    private func button(_ symbol: String, size: CGFloat, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size, weight: .semibold))
                .foregroundStyle(enabled ? MapPalette.ink : MapPalette.muted)
                .frame(width: 40, height: 40)
                .background(MapPalette.pill, in: Circle())
                .shadow(color: .black.opacity(0.14), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// Caches the filtered feed, its venue coordinates and the sheet's list. Body passes that change none of their
/// inputs (most of them) then skip refiltering every upcoming event. Array comparisons are cheap here because an
/// unchanged feed shares storage with the cached copy.
@MainActor
private final class MapEventsMemo {
    struct FilterKey: Equatable {
        let source: [CampusEvent]
        let campus: String
        let range: EventDateRange
        let freeOnly: Bool
        let category: EventCategory?
    }

    private var key: FilterKey?
    private var generation = 0
    private var result: (events: [CampusEvent], venues: [CampusVenue]) = ([], [])
    private var locationsKey: (generation: Int, resolved: Int)?
    private var locationsResult: [MapVenueLocation] = []
    private var visibleKey: (generation: Int, resolved: Int, rect: [Double]?)?
    private var visibleResult: [CampusEvent] = []

    func filtered(_ key: FilterKey) -> (events: [CampusEvent], venues: [CampusVenue]) {
        guard key != self.key else { return result }
        self.key = key
        generation += 1
        let events = key.source.filter { event in
            event.venue.hasPhysicalLocation && event.placeholderCampus == nil
                && (HomeCampus(rawValue: key.campus) ?? .all).includes(event)
                && key.range.contains(event.startDate)
                && (!key.freeOnly || CampusMapView.isFree(event))
                && (key.category.map { event.categories.contains($0) } ?? true)
        }
        let venues = Dictionary(grouping: events.map(\.venue), by: \.id)
            .compactMap { $0.value.first }.sorted { $0.id < $1.id }
        result = (events, venues)
        return result
    }

    func locations(_ key: FilterKey, maps: VenueMapStore) -> [MapVenueLocation] {
        let venues = filtered(key).venues
        let resolved = maps.items.count
        if let locationsKey, locationsKey.generation == generation, locationsKey.resolved == resolved { return locationsResult }
        locationsKey = (generation, resolved)
        locationsResult = venues.compactMap { venue in
            guard let coordinate = maps.coordinate(for: venue) else { return nil }
            return MapVenueLocation(id: venue.id, latitude: coordinate.latitude, longitude: coordinate.longitude)
        }
        return locationsResult
    }

    /// Events inside the visible map rect, soonest first.
    func visible(_ key: FilterKey, rect: MKMapRect?, maps: VenueMapStore) -> [CampusEvent] {
        let events = filtered(key).events
        let resolved = maps.items.count
        let rectKey = rect.map { [$0.origin.x, $0.origin.y, $0.size.width, $0.size.height] }
        if let visibleKey, visibleKey.generation == generation, visibleKey.resolved == resolved, visibleKey.rect == rectKey {
            return visibleResult
        }
        visibleKey = (generation, resolved, rectKey)
        let ids = Set(locations(key, maps: maps).filter { location in
            guard let rect, !rect.isNull, rect.width > 0, rect.width < MKMapSize.world.width / 2 else { return true }
            return rect.contains(MKMapPoint(CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude)))
        }.map(\.id))
        visibleResult = events.filter { ids.contains($0.venue.id) }
            .sorted { $0.startDate == $1.startDate ? $0.id < $1.id : $0.startDate < $1.startDate }
        return visibleResult
    }
}

private struct MapVenueLocation: Hashable {
    let id: String
    let latitude: Double
    let longitude: Double
}

private struct MapClusterInput: Hashable {
    let events: [CampusEvent]
    let locations: [MapVenueLocation]
    let zoom: Int
    let posters: Bool

    func makeClusters() -> [MapEventCluster] {
        let locationsByID = Dictionary(uniqueKeysWithValues: locations.map { ($0.id, $0) })
        let cellSize = pow(2, Double(zoom))
        let located = events.compactMap { event -> (CampusEvent, MKMapPoint)? in
            guard let location = locationsByID[event.venue.id] else { return nil }
            return (event, MKMapPoint(CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude)))
        }
        func centroid(_ items: [(CampusEvent, MKMapPoint)]) -> MKMapPoint {
            MKMapPoint(x: items.map { $0.1.x }.reduce(0, +) / Double(items.count),
                       y: items.map { $0.1.y }.reduce(0, +) / Double(items.count))
        }
        let cells = Dictionary(grouping: located) { _, point in
            "\(zoom):\(Int(floor(point.x / cellSize))):\(Int(floor(point.y / cellSize)))"
        }.sorted { $0.key < $1.key }
        // Pins in neighbouring cells can sit almost on top of each other, so those are merged too.
        // Poster labels are wider than a cell, so posters need more room than badges.
        let gap = cellSize * (posters ? 1.4 : 1)
        var groups: [(key: String, items: [(CampusEvent, MKMapPoint)], center: MKMapPoint)] = []
        for (key, items) in cells {
            let center = centroid(items)
            if let index = groups.firstIndex(where: { abs($0.center.x - center.x) < gap && abs($0.center.y - center.y) < gap }) {
                groups[index].items += items
                groups[index].center = centroid(groups[index].items)
            } else {
                groups.append((key, items, center))
            }
        }
        return groups.map { key, items, point in
            MapEventCluster(id: key, events: items.map { $0.0 }.sorted {
                $0.startDate == $1.startDate ? $0.id < $1.id : $0.startDate < $1.startDate
            }, coordinate: point.coordinate)
        }.sorted { $0.id < $1.id }
    }
}

private struct MapEventCluster: Identifiable, Equatable {
    let id: String
    let events: [CampusEvent]
    let coordinate: CLLocationCoordinate2D

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.events == rhs.events
            && lhs.coordinate.latitude == rhs.coordinate.latitude && lhs.coordinate.longitude == rhs.coordinate.longitude
    }
}

/// A venue's posters with the first event's title under them. Extra events peek out from behind the front poster.
private struct MapPosterAnnotation: View, Equatable {
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.cluster == rhs.cluster }
    let cluster: MapEventCluster
    @ScaledMetric(relativeTo: .caption) private var posterSize = 38.0
    private var stacked: Bool { cluster.events.count > 1 }

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                ForEach(Array(cluster.events.prefix(3).enumerated()), id: \.element.id) { index, event in
                    EventPoster(event: event, maxPixelSize: 160)
                        .frame(width: posterSize, height: posterSize)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .padding(2.5).background(.white, in: RoundedRectangle(cornerRadius: 11.5, style: .continuous))
                        .rotationEffect(.degrees(index == 1 ? 8 : index == 2 ? -8 : 0))
                        .offset(x: index == 1 ? 8 : index == 2 ? -8 : 0, y: index == 0 ? 0 : -4)
                        .shadow(color: .black.opacity(0.16), radius: 4, y: 2)
                        .zIndex(Double(-index))
                }
            }.frame(width: posterSize + (stacked ? 24 : 5), height: posterSize + (stacked ? 10 : 5))
            VStack(spacing: 1) {
                Text(cluster.events[0].title).font(.appFont(size: 12.5, weight: .semibold, relativeTo: .caption)).lineLimit(2)
                if stacked {
                    Text("+\(cluster.events.count - 1) more").font(.appFont(size: 11.5, weight: .medium, relativeTo: .caption2))
                }
            }
            .foregroundStyle(MapPalette.ink)
            .multilineTextAlignment(.center)
            .shadow(color: MapPalette.inkInverse, radius: 1)
            .shadow(color: MapPalette.inkInverse, radius: 2)
            .frame(width: 112)
        }
        .accessibilityElement(children: .ignore)
    }
}

/// Zoomed out: a black count disc for a cluster, a small dot for a single event.
private struct MapCountBadge: View {
    let count: Int

    var body: some View {
        Group {
            if count == 1 {
                Circle().fill(MapPalette.ink).frame(width: 9, height: 9)
                    .overlay(Circle().stroke(MapPalette.inkInverse, lineWidth: 1.5))
            } else {
                Text("\(count)").font(.appFont(size: 13.5, weight: .semibold, relativeTo: .caption)).monospacedDigit()
                    .foregroundStyle(MapPalette.inkInverse)
                    .padding(.horizontal, 6).frame(minWidth: 26, minHeight: 26)
                    .background(Capsule().fill(MapPalette.ink))
                    .overlay(Capsule().stroke(MapPalette.inkInverse, lineWidth: 1.2))
            }
        }
        .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
        .frame(minWidth: 36, minHeight: 36)
        .contentShape(Rectangle())
    }
}

private enum MapPalette {
    static let sheet = HawkstopColors.sheet
    static let ink = HawkstopColors.sheetInk
    static let inkInverse = HawkstopColors.sheetInkInverse
    static let meta = HawkstopColors.sheetMeta
    static let muted = HawkstopColors.dynamic(light: UIColor(Color(hex: 0xC7C7CC)), dark: UIColor(Color(hex: 0x5A5A5E)))
    static let pillStroke = HawkstopColors.sheetStroke
    static let pill = HawkstopColors.dynamic(light: .white, dark: UIColor(Color(hex: 0x2A2A2A)))
    static let skeleton = HawkstopColors.dynamic(light: UIColor(Color(hex: 0xEFEFEF)), dark: UIColor(Color(hex: 0x2C2C2C)))
}

private struct MapPillShape: ViewModifier {
    var isSelected = false
    func body(content: Content) -> some View {
        content
            .frame(height: 38)
            .background(isSelected ? MapPalette.ink : MapPalette.pill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(isSelected ? MapPalette.ink : MapPalette.pillStroke.opacity(0.6), lineWidth: 0.5))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// The header's location tile: a pin on a small street-map sketch.
private struct MapLocationTile: View {
    static let size: CGFloat = 50
    static let radius: CGFloat = 16

    var body: some View {
        ZStack {
            HawkstopColors.sheetPill
            Canvas { context, size in
                var roads = Path()
                roads.move(to: CGPoint(x: size.width * 0.62, y: 0))
                roads.addLine(to: CGPoint(x: size.width * 0.7, y: size.height))
                roads.move(to: CGPoint(x: 0, y: size.height * 0.68))
                roads.addLine(to: CGPoint(x: size.width, y: size.height * 0.6))
                roads.move(to: CGPoint(x: size.width * 0.1, y: 0))
                roads.addQuadCurve(to: CGPoint(x: size.width * 0.3, y: size.height), control: CGPoint(x: size.width * 0.32, y: size.height * 0.45))
                context.stroke(roads, with: .color(MapPalette.pill), lineWidth: 5)
            }
            FAIcon(.locationDot, size: 20, color: MapPalette.ink)
        }
        .frame(width: Self.size, height: Self.size)
        .clipShape(RoundedRectangle(cornerRadius: Self.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Self.radius, style: .continuous).stroke(MapPalette.pill, lineWidth: 2))
        .shadow(color: .black.opacity(0.1), radius: 6, y: 2)
        .accessibilityHidden(true)
    }
}

private struct MapFilterPill: View {
    let title: String
    var icon: FontAwesomeIcon?
    var tint: Color = MapPalette.ink
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { FAIcon(icon, size: 15, color: isSelected ? MapPalette.inkInverse : tint).frame(width: 16, height: 16) }
                Text(title).font(.appFont(size: 15, weight: .semibold, relativeTo: .subheadline))
                    .foregroundStyle(isSelected ? MapPalette.inkInverse : MapPalette.ink)
                    .lineLimit(1)
            }
            .padding(.horizontal, 11)
            .modifier(MapPillShape(isSelected: isSelected))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}

/// The sliders pill: price and category filters, plus map actions.
private struct MapFilterMenu: View {
    @Binding var freeOnly: Bool
    @Binding var category: EventCategory?
    let canRetry: Bool
    let showAll: () -> Void
    let retry: () -> Void
    private var isFiltering: Bool { freeOnly || category != nil }

    var body: some View {
        Menu {
            Toggle("Free only", isOn: $freeOnly)
            Picker("Category", selection: $category) {
                Text("All categories").tag(EventCategory?.none)
                ForEach(EventCategory.allCases) { Text($0.rawValue).tag(Optional($0)) }
            }
            Button("Show all events on map", systemImage: "arrow.up.left.and.arrow.down.right", action: showAll)
            if canRetry { Button("Retry unavailable locations", systemImage: "arrow.clockwise", action: retry) }
            if isFiltering {
                Button("Clear filters", role: .destructive) { freeOnly = false; category = nil }
            }
        } label: {
            Image(systemName: "slider.horizontal.3").font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isFiltering ? MapPalette.inkInverse : MapPalette.ink)
                .frame(width: 46)
                .modifier(MapPillShape(isSelected: isFiltering))
        }
        .accessibilityLabel(isFiltering ? "Filters, active" : "Filters")
    }
}

/// Poster, title, then a time · attendance · place line (the calendar row without its host line).
private struct MapEventRow: View {
    let event: CampusEvent
    let open: () -> Void

    private var timeText: String {
        if let started = event.startedLabel() { return started }
        if event.isAllDay { return "All day" }
        if event.isTimeTBA { return "Time TBA" }
        let time = event.startDate.formatted(date: .omitted, time: .shortened).brandSpacing
        if Calendar.current.isDateInToday(event.startDate) { return "Today, " + time }
        if Calendar.current.isDateInTomorrow(event.startDate) { return "Tomorrow, " + time }
        return event.startDate.formatted(.dateTime.weekday(.abbreviated)) + ", " + time
    }

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                EventPoster(event: event)
                    .frame(width: 71, height: 71)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(event.title)
                        .font(.appFont(size: 15.5, weight: .semibold, relativeTo: .subheadline))
                        .foregroundStyle(MapPalette.ink)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    metaLine
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var metaLine: some View {
        HStack(spacing: 3.5) {
            FAIcon(.calendar, size: 11, color: MapPalette.meta).frame(width: 12, height: 12)
            Text(timeText).layoutPriority(1)
            TrendingSavesMeta(eventID: event.id)
            if !event.shortPlace.isEmpty {
                Text("·")
                EventPlaceIcon(event: event, color: MapPalette.meta)
                Text(event.shortPlace)
            }
        }
        .font(.appFont(size: 12.85, weight: .medium, relativeTo: .caption))
        .foregroundStyle(MapPalette.meta)
        .lineLimit(1)
    }
}

private struct MapRowSkeleton: View {
    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 24, style: .continuous).fill(MapPalette.skeleton).frame(width: 71, height: 71)
            VStack(alignment: .leading, spacing: 9) {
                Capsule().fill(MapPalette.skeleton).frame(height: 13).frame(maxWidth: 230)
                Capsule().fill(MapPalette.skeleton).frame(width: 130, height: 11)
            }
        }
        .shimmering()
        .accessibilityElement().accessibilityLabel("Loading events")
    }
}

/// The Location picker (after IRL): a radio list of campuses that applies on tap.
private struct MapCampusSheet: View {
    @Binding var campus: String
    @Environment(\.dismiss) private var dismiss
    @State private var height: CGFloat = 320

    static let options = ["All", "Waterloo", "Brantford", "Milton"]
    static func title(for campus: String) -> String { campus == "All" ? "All campuses" : campus }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Location").font(.appFont(size: 17, weight: .semibold, relativeTo: .headline)).foregroundStyle(MapPalette.ink)
                    .accessibilityAddTraits(.isHeader)
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(MapPalette.ink)
                            .frame(width: 38, height: 38)
                            .overlay(Circle().stroke(MapPalette.pillStroke, lineWidth: 1))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                    Spacer()
                }
            }
            .padding(.bottom, 12)
            ForEach(Self.options, id: \.self) { option in
                let selected = campus == option
                Button {
                    campus = option
                    dismiss()
                } label: {
                    HStack(spacing: 14) {
                        FAOutlinePin(size: 17, color: MapPalette.ink).frame(width: 22)
                        Text(Self.title(for: option)).font(.appFont(size: 15, weight: .medium, relativeTo: .body))
                        Spacer()
                        Circle().stroke(selected ? MapPalette.ink : MapPalette.muted, lineWidth: 1.5)
                            .frame(width: 20, height: 20)
                            .overlay { if selected { Circle().fill(MapPalette.ink).frame(width: 10, height: 10) } }
                    }
                    .foregroundStyle(MapPalette.ink)
                    .frame(height: 49)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 18).padding(.top, 22).padding(.bottom, 12)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .presentationBackground(MapPalette.sheet)
        .sensoryFeedback(.selection, trigger: campus)
    }
}
