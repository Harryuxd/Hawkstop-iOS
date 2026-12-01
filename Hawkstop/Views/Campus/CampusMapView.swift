import SwiftUI
import MapKit
import HawkstopKit

struct CampusMapView: View {
    @Environment(EventStore.self) private var events
    @Environment(VenueMapStore.self) private var maps
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var camera: MapCameraPosition = .region(Self.initialRegion)
    @State private var clusterZoom = 14
    @State private var clusters: [MapEventCluster] = []
    @State private var selectedCluster: MapEventCluster?
    @State private var pendingEvent: CampusEvent?
    @State private var campus = "All"
    let open: (CampusEvent) -> Void

    private static var initialRegion: MKCoordinateRegion {
        MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 43.473, longitude: -80.528), latitudinalMeters: 7000, longitudinalMeters: 7000)
    }

    private var campusEvents: [CampusEvent] {
        events.index.upcoming.filter {
            $0.venue.hasPhysicalLocation && (campus == "All" || $0.organizer.campus.localizedCaseInsensitiveContains(campus))
        }
    }
    private var venues: [CampusVenue] {
        Dictionary(grouping: campusEvents.map(\.venue), by: \.id)
            .compactMap { $0.value.first }.sorted { $0.id < $1.id }
    }
    private var clusterInput: MapClusterInput {
        MapClusterInput(events: campusEvents, locations: venues.compactMap { venue in
            guard let coordinate = maps.coordinate(for: venue) else { return nil }
            return MapVenueLocation(id: venue.id, latitude: coordinate.latitude, longitude: coordinate.longitude)
        }, zoom: clusterZoom)
    }

    var body: some View {
        Map(position: $camera) {
            ForEach(clusters) { cluster in
                Annotation(cluster.events[0].title, coordinate: cluster.coordinate, anchor: .bottom) {
                    Button {
                        if cluster.events.count == 1 { open(cluster.events[0]) }
                        else { selectedCluster = cluster }
                    } label: {
                        MapPosterAnnotation(cluster: cluster).equatable()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(cluster.events.count == 1 ? cluster.events[0].title : "\(cluster.events[0].title), \(cluster.events.count) events nearby")
                    .accessibilityHint(cluster.events.count == 1 ? "Opens event details" : "Shows events in this area")
                }.annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll, showsTraffic: false))
        .mapControlVisibility(.hidden)
        .onMapCameraChange(frequency: .onEnd) { context in
            // A pan keeps the same grid and annotation identities. Regroup only at a new zoom level.
            let width = context.region.span.longitudeDelta / 360 * MKMapSize.world.width
            clusterZoom = Int(log2(max(width / 5, 128)).rounded())
        }
        .ignoresSafeArea()
        .overlay(alignment: .top) { topControls }
        .overlay(alignment: .bottomTrailing) {
            Button(action: showAll) {
                Image(systemName: "location.fill").font(.system(size: 22, weight: .semibold))
                    .frame(width: 38, height: 38)
            }
            .hawkstopGlassButton(shape: .circle)
            .accessibilityLabel("Show all event locations")
            .padding(.trailing, 20).padding(.bottom, 20)
        }
        .overlay(alignment: .bottomLeading) { mapStatus.padding(.leading, 20).padding(.bottom, 24).padding(.trailing, 90) }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: campus) { _, _ in showAll() }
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
        }
        .sheet(item: $selectedCluster, onDismiss: {
            if let event = pendingEvent {
                pendingEvent = nil
                open(event)
            }
        }) { cluster in
            NavigationStack {
                List {
                    ForEach(cluster.events) { event in
                        EventRow(event: event) {
                            pendingEvent = event
                            selectedCluster = nil
                        }
                    }
                }
                .listStyle(.plain)
                .navigationTitle("Events nearby").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { selectedCluster = nil } }
                }
            }
            .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        }
    }

    private var topControls: some View {
        HStack(alignment: .top) {
            Text(campus == "All" ? "Campus events" : campus)
                .font(.brand(.subheadline, weight: .semibold))
                .padding(.horizontal, 18).padding(.vertical, 14)
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.5), lineWidth: 1))
            Spacer()
            Menu {
                Picker("Campus", selection: $campus) {
                    ForEach(["All", "Waterloo", "Brantford", "Milton"], id: \.self) { name in
                        Text(name == "All" ? "All campuses" : name).tag(name)
                    }
                }
                Button("Show all events on map", systemImage: "arrow.up.left.and.arrow.down.right", action: showAll)
                if !maps.failures.isEmpty {
                    Button("Retry unavailable locations", systemImage: "arrow.clockwise") {
                        Task {
                            for venue in venues where maps.failures.contains(venue.id) { await maps.load(venue) }
                        }
                    }
                }
            } label: {
                Image(systemName: "line.3.horizontal.decrease").font(.system(size: 22, weight: .medium))
                    .frame(width: 38, height: 38)
            }
            .hawkstopGlassButton(shape: .circle)
            .accessibilityLabel("Filter map, \(campus == "All" ? "all campuses" : campus)")
        }.padding(.horizontal, 20).padding(.top, 10)
    }

    @ViewBuilder private var mapStatus: some View {
        if !maps.loading.isEmpty {
            HStack(spacing: 8) {
                ProgressView()
                Text("Finding event locations").font(.brand(.caption))
            }.padding(12).background(.regularMaterial, in: Capsule())
        } else if campusEvents.isEmpty || clusters.isEmpty {
            Text(campusEvents.isEmpty ? "No upcoming events for this campus." : "Event locations are unavailable. Retry from the filter menu.")
                .font(.brand(.caption)).padding(12).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private func showAll() {
        let points = venues.compactMap { maps.coordinate(for: $0) }.map { MKMapPoint($0) }
        let bounds = points.reduce(MKMapRect.null) { rect, point in
            rect.union(MKMapRect(x: point.x, y: point.y, width: 1, height: 1))
        }
        let target: MapCameraPosition
        if bounds.isNull { target = .region(Self.initialRegion) }
        else {
            target = .rect(bounds.insetBy(dx: -max(bounds.width * 0.2, 2000), dy: -max(bounds.height * 0.2, 2000)))
        }
        if reduceMotion { camera = target }
        else { withAnimation(.easeInOut(duration: 0.35)) { camera = target } }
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

    func makeClusters() -> [MapEventCluster] {
        let locationsByID = Dictionary(uniqueKeysWithValues: locations.map { ($0.id, $0) })
        let cellSize = pow(2, Double(zoom))
        let located = events.compactMap { event -> (CampusEvent, MKMapPoint)? in
            guard let location = locationsByID[event.venue.id] else { return nil }
            return (event, MKMapPoint(CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude)))
        }
        return Dictionary(grouping: located) { _, point in
            "\(zoom):\(Int(floor(point.x / cellSize))):\(Int(floor(point.y / cellSize)))"
        }.map { key, items in
            let point = MKMapPoint(x: items.map { $0.1.x }.reduce(0, +) / Double(items.count),
                                   y: items.map { $0.1.y }.reduce(0, +) / Double(items.count))
            return MapEventCluster(id: key, events: items.map { $0.0 }.sorted {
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

private struct MapPosterAnnotation: View, Equatable {
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.cluster == rhs.cluster }
    let cluster: MapEventCluster
    @ScaledMetric(relativeTo: .caption) private var posterSize = 44.0
    private var stacked: Bool { cluster.events.count > 1 }

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                ForEach(Array(cluster.events.prefix(3).enumerated()), id: \.element.id) { index, event in
                    EventPoster(event: event, maxPixelSize: 160)
                        .frame(width: posterSize, height: posterSize)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                        .padding(2.5).background(.white, in: RoundedRectangle(cornerRadius: 11))
                        .rotationEffect(.degrees(rotation(index)))
                        .offset(x: horizontalOffset(index), y: stacked && index == 0 ? -10 : 0)
                        .shadow(color: .black.opacity(0.18), radius: 5, y: 3)
                        .zIndex(Double(index))
                }
            }.frame(width: stacked ? posterSize + 34 : posterSize + 5, height: stacked ? posterSize + 18 : posterSize + 5)
            VStack(spacing: 1) {
                Text(cluster.events[0].title).lineLimit(2)
                if stacked {
                    Text("+\(cluster.events.count - 1) more")
                } else {
                    Text(cluster.events[0].startDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))
                        .lineLimit(1)
                }
            }
            .font(.brand(.caption2, weight: .semibold))
            .foregroundStyle(.primary)
            .multilineTextAlignment(.center)
            .shadow(color: Color(uiColor: .systemBackground), radius: 1)
            .shadow(color: Color(uiColor: .systemBackground), radius: 2)
            .frame(width: 125)
        }
        .accessibilityElement(children: .ignore)
    }

    private func rotation(_ index: Int) -> Double {
        guard stacked else { return 0 }
        return index == 0 ? -3 : index == 1 ? -10 : 9
    }
    private func horizontalOffset(_ index: Int) -> CGFloat {
        guard stacked else { return 0 }
        return index == 0 ? 0 : index == 1 ? -15 : 15
    }
}
