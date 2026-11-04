import SwiftUI
import MapKit
import HawkstopKit

struct CampusMapView: View {
    @Environment(EventStore.self) private var events
    @Environment(VenueMapStore.self) private var maps
    @State private var camera: MapCameraPosition = .automatic
    @State private var selectedID: String?
    @State private var campus = "All"
    let open: (CampusEvent) -> Void

    private var campusEvents: [CampusEvent] {
        events.events.filter { campus == "All" || $0.organizer.campus.localizedCaseInsensitiveContains(campus) }
    }
    private var venues: [CampusVenue] {
        Dictionary(grouping: campusEvents.map(\.venue).filter(\.hasPhysicalLocation), by: \.id)
            .compactMap { $0.value.first }.sorted { $0.name < $1.name }
    }
    var body: some View {
        Map(position: $camera, selection: $selectedID) {
            ForEach(venues) { venue in
                if let coordinate = maps.coordinate(for: venue) {
                    Marker(venue.name, coordinate: coordinate).tint(HawkstopColors.laurierGold).tag(venue.id)
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .mapControls { MapCompass(); MapScaleView() }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Campus").font(.brand(.title2, weight: .bold))
                    Spacer()
                    Button { camera = .automatic; selectedID = nil } label: { Label("Show all", symbol: "arrow.up.left.and.arrow.down.right") }
                        .font(.brand(.caption, weight: .semibold)).hawkstopGlassButton()
                }
                Picker("Campus", selection: $campus) {
                    ForEach(["All", "Waterloo", "Brantford", "Milton"], id: \.self) { Text($0) }
                }.pickerStyle(.segmented)
                if !maps.loading.isEmpty { ProgressView("Finding event venues").font(.brand(.caption)) }
            }.padding(16).background(.regularMaterial)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                Text("\(campusEvents.count) events · \(venues.count) venues").font(.brand(.caption, weight: .semibold))
                    .foregroundStyle(HawkstopColors.textSecondary).padding(.horizontal, 20)
                if venues.isEmpty {
                    Text("No events listed for this campus yet.").font(.brand(.subheadline)).padding(20)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(venues) { venue in venueCard(venue) }
                        }.padding(.horizontal, 20).padding(.bottom, 12)
                    }
                }
            }.padding(.top, 14).background(.regularMaterial)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: campus) { _, _ in camera = .automatic; selectedID = nil }
        .task(id: venues.map(\.id)) {
            for venue in venues {
                guard !Task.isCancelled else { return }
                await maps.load(venue)
            }
        }
    }
    private func venueCard(_ venue: CampusVenue) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                selectedID = venue.id
                if let coordinate = maps.coordinate(for: venue) {
                    camera = .region(MKCoordinateRegion(center: coordinate, latitudinalMeters: 600, longitudinalMeters: 600))
                }
            } label: {
                VStack(alignment: .leading, spacing: 5) {
                    Label(venue.name, symbol: "mappin.circle.fill").font(.brand(.subheadline, weight: .bold)).lineLimit(1)
                    Text("\(venue.streetAddress), \(venue.city)").font(.brand(.caption)).foregroundStyle(HawkstopColors.textSecondary).lineLimit(1)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.plain)
            HStack {
                if let event = campusEvents.first(where: { $0.venue.id == venue.id }) {
                    Button("View event") { open(event) }.font(.brand(.caption, weight: .semibold)).hawkstopGlassButton()
                }
                Spacer()
                Button { maps.openDirections(to: venue) } label: {
                    Label("Walk", symbol: "figure.walk").font(.brand(.caption, weight: .semibold))
                }.hawkstopGlassButton(tint: HawkstopColors.laurierGold)
            }
            if maps.failures.contains(venue.id) {
                Button("Retry map location") { Task { await maps.load(venue) } }.font(.brand(.caption))
            }
        }.padding(16).frame(width: 300).background(HawkstopColors.cardBackground, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(selectedID == venue.id ? HawkstopColors.laurierGold : HawkstopColors.cardStroke))
    }
}
