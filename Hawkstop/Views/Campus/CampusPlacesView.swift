import SwiftUI
import MapKit
import HawkstopKit

/// Test tab for the Concept3D Laurier map. Campus stays the event map.
struct CampusPlacesView: View {
    @Environment(VenueMapStore.self) private var maps
    @State private var camera: MapCameraPosition = .region(Self.region(for: "Brantford"))
    @State private var selected: ConceptMapPin?
    @State private var campus = "Brantford"
    @State private var category = "Lecture Halls and Classrooms"
    @State private var mode: Mode = .concept3D

    enum Mode: String, CaseIterable, Identifiable {
        case concept3D = "Concept3D", pins = "Pins"
        var id: Self { self }
    }

    private static func region(for campus: String) -> MKCoordinateRegion {
        if campus == "Waterloo" {
            return MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 43.4738, longitude: -80.5274), latitudinalMeters: 2200, longitudinalMeters: 2200)
        }
        return MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 43.1404, longitude: -80.2634), latitudinalMeters: 1600, longitudinalMeters: 1600)
    }

    private var campuses: [String] {
        Array(Set(ConceptMapCatalog.pins.map(\.campus))).sorted()
    }

    private var categories: [String] {
        Array(Set(ConceptMapCatalog.pins.filter { $0.campus == campus }.map(\.category))).sorted()
    }

    private var pins: [ConceptMapPin] {
        ConceptMapCatalog.pins.filter { $0.campus == campus && $0.category == category }
    }

    var body: some View {
        Group {
            switch mode {
            case .concept3D: ConceptMapWebView(campus: campus)
            case .pins: pinMap
            }
        }
        .safeAreaInset(edge: .top) { controls }
        .navigationTitle("Places")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: category) { _, _ in selected = nil }
        .onChange(of: campus) { _, campus in
            selected = nil
            if !categories.contains(category) {
                category = categories.first { $0.localizedCaseInsensitiveContains("lecture") } ?? categories.first ?? category
            }
            camera = .region(Self.region(for: campus))
        }
    }

    private var controls: some View {
        VStack(spacing: 8) {
            Picker("Map", selection: $mode) {
                ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)

            HStack(spacing: 8) {
                Picker("Campus", selection: $campus) {
                    ForEach(campuses, id: \.self) { Text($0).tag($0) }
                }
                if mode == .pins {
                    Picker("Category", selection: $category) {
                        ForEach(categories, id: \.self) { Text($0).tag($0) }
                    }
                }
            }
            .pickerStyle(.menu)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
        }
        .padding(.vertical, 8)
    }

    private var pinMap: some View {
        Map(position: $camera, selection: $selected) {
            ForEach(pins) { pin in
                Marker(pin.name, coordinate: CLLocationCoordinate2D(latitude: pin.latitude, longitude: pin.longitude))
                    .tint(HawkstopColors.laurierGold)
                    .tag(pin)
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll, showsTraffic: false))
        .ignoresSafeArea(edges: .bottom)
        .safeAreaInset(edge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                Text(selected?.name ?? category)
                    .font(.brand(.headline))
                Text(selected.map { "\($0.campus) · \($0.category)" } ?? "Pins from the Laurier Concept3D map. Event abbreviations such as OM and MDC use these buildings.")
                    .font(.brand(.caption))
                    .foregroundStyle(.secondary)
                if let selected {
                    Button("Directions") {
                        Task {
                            await maps.load(selected.venue)
                            maps.openDirections(to: selected.venue)
                        }
                    }
                    .font(.brand(.subheadline, weight: .semibold))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
    }
}
