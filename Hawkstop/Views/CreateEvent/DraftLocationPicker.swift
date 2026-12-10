import CoreLocation
import MapKit
import SwiftUI
import HawkstopKit

/// A Laurier building the Create Event location list offers, with its map pin for looking up a street address.
struct CampusBuilding: Identifiable, Hashable {
    let id: String
    let name: String
    let code: String?
    let campus: String
    let latitude: Double?
    let longitude: Double?
    /// A street address written into the place data, when it has one.
    let knownAddress: String?

    /// Coded buildings first, then the other event-worthy Concept3D pins (residences, libraries, halls) for the same campus.
    static func list(for campus: String) -> [CampusBuilding] {
        var seen = Set<String>()
        var buildings: [CampusBuilding] = []
        for place in LaurierPlaces.all where place.campus == campus {
            guard seen.insert(place.name.lowercased()).inserted else { continue }
            let street = place.venue.streetAddress
            buildings.append(CampusBuilding(id: place.id, name: place.name, code: place.code, campus: campus,
                latitude: place.venue.latitude, longitude: place.venue.longitude,
                knownAddress: street.first?.isNumber == true ? street : (place.name.first?.isNumber == true ? place.name : nil)))
        }
        for pin in ConceptMapCatalog.pins where pin.campus == campus && venueCategories.contains(pin.category) {
            let name = pin.name.components(separatedBy: " (").first ?? pin.name
            guard seen.insert(name.lowercased()).inserted else { continue }
            buildings.append(CampusBuilding(id: "pin-\(pin.id)", name: name, code: nil, campus: campus,
                latitude: pin.latitude, longitude: pin.longitude, knownAddress: name.first?.isNumber == true ? name : nil))
        }
        return buildings.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static let venueCategories: Set<String> = [
        "Lecture Halls and Classrooms", "Lecture Halls & Classrooms", "Library", "Residences", "Athletics & Recreation",
        "Other Facilities", "Services", "Study Spaces", "Food on Campus", "Labs", "Research Facilities", "Bookstore",
    ]
}

/// Street addresses for campus buildings, looked up from each building's map pin as rows appear and kept between launches.
@MainActor @Observable
final class BuildingAddressBook {
    static let shared = BuildingAddressBook()
    private(set) var addresses: [String: String]
    @ObservationIgnored private var queue: [CampusBuilding] = []
    @ObservationIgnored private var queued = Set<String>()
    @ObservationIgnored private var running = false
    private static let storageKey = "campusBuildingAddresses.v1"

    private init() {
        addresses = UserDefaults.standard.dictionary(forKey: Self.storageKey) as? [String: String] ?? [:]
    }

    func address(for building: CampusBuilding) -> String? { building.knownAddress ?? addresses[building.id] }

    func request(_ building: CampusBuilding) {
        guard address(for: building) == nil, building.latitude != nil, queued.insert(building.id).inserted else { return }
        queue.append(building)
        pump()
    }

    private func pump() {
        guard !running else { return }
        running = true
        Task {
            while !queue.isEmpty {
                let building = queue.removeFirst()
                if let found = await Self.lookUp(building) {
                    addresses[building.id] = found
                    UserDefaults.standard.set(addresses, forKey: Self.storageKey)
                } else {
                    queued.remove(building.id) // try again next time the row shows
                }
                // Apple's geocoder throttles bursts, so space requests out.
                try? await Task.sleep(for: .milliseconds(350))
            }
            running = false
        }
    }

    private static func lookUp(_ building: CampusBuilding) async -> String? {
        guard let latitude = building.latitude, let longitude = building.longitude else { return nil }
        let location = CLLocation(latitude: latitude, longitude: longitude)
        if #available(iOS 26, *) {
            guard let request = MKReverseGeocodingRequest(location: location),
                  let item = try? await request.mapItems.first else { return nil }
            return item.address?.shortAddress.flatMap { $0.isEmpty ? nil : $0 }
        } else {
            guard let mark = try? await CLGeocoder().reverseGeocodeLocation(location).first else { return nil }
            let street = [mark.subThoroughfare, mark.thoroughfare].compactMap { $0 }.joined(separator: " ")
            return street.isEmpty ? nil : street
        }
    }
}

struct DraftLocationPicker: View {
    @Binding var draft: EventDraft
    @Environment(\.dismiss) private var dismiss
    @State private var search = PlaceSearch()
    @State private var resolving = false
    @State private var customName = ""
    @State private var customAddress = ""
    @State private var filter = ""
    @State private var reporting = false
    @State private var reportSent = false
    @FocusState private var nameFocused: Bool
    private let addressBook = BuildingAddressBook.shared

    private var query: String { customName.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var campuses: [String] { EventDraft.allCampuses.filter(draft.campuses.contains) }
    private var buildingsByCampus: [(campus: String, buildings: [CampusBuilding])] {
        campuses.map { campus in
            let all = CampusBuilding.list(for: campus)
            let needle = filter.trimmingCharacters(in: .whitespacesAndNewlines)
            return (campus, needle.isEmpty ? all : all.filter { ($0.name + " " + ($0.code ?? "")).localizedCaseInsensitiveContains(needle) })
        }
    }

    var body: some View {
        List {
            Section {
                TextField("Building or venue name", text: $customName)
                    .focused($nameFocused)
                    .submitLabel(.done)
                    .onSubmit { nameFocused = false }
                TextField("Street address", text: $customAddress)
                Button {
                    draft.venueName = query
                    draft.address = customAddress.trimmingCharacters(in: .whitespacesAndNewlines)
                    draft.latitude = nil
                    draft.longitude = nil
                    dismiss()
                } label: { Label("Use Custom Location", systemImage: "checkmark.circle") }
                    .disabled(query.isEmpty)
                #if DEBUG
                Button { useCurrentLocation() } label: {
                    Label(resolving ? "Finding You…" : "Use My Current Location", systemImage: "location.fill")
                }
                .disabled(resolving)
                #endif
            } header: { Text("Custom Location") }
                .listRowBackground(Color.white.opacity(0.08))
            if nameFocused, !query.isEmpty, !search.results.isEmpty {
                Section("Apple Maps") {
                    ForEach(search.results, id: \.self) { result in
                        Button { choose(result) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "mappin.circle.fill").font(.title3).foregroundStyle(.red)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(result.title)
                                    if !result.subtitle.isEmpty {
                                        Text(result.subtitle).font(.brand(.caption)).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                            }
                        }.disabled(resolving)
                    }
                }.listRowBackground(Color.white.opacity(0.08))
            }
            ForEach(buildingsByCampus, id: \.campus) { group in
                Section(group.campus + " Buildings") {
                    if group.buildings.isEmpty {
                        Text(filter.isEmpty ? "No \(group.campus) buildings listed yet." : "No matching buildings.")
                            .font(.brand(.subheadline)).foregroundStyle(.secondary)
                    }
                    ForEach(group.buildings) { building in buildingRow(building) }
                }.listRowBackground(Color.white.opacity(0.08))
            }
            Section {
                Button { reporting = true } label: {
                    Label("Report Missing Location", systemImage: "exclamationmark.bubble")
                }
            } footer: {
                Text("Can’t find a building or room? Tell us and we’ll add it.")
            }.listRowBackground(Color.white.opacity(0.08))
        }
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .searchable(text: $filter, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Search buildings")
        .navigationTitle("Choose Location").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        .sheet(isPresented: $reporting) {
            MissingLocationSheet(campuses: campuses, suggestedName: query) { reportSent = true }
                .presentationDetents([.medium, .large])
        }
        .alert("Thanks!", isPresented: $reportSent) { Button("OK") {} } message: { Text("We got your report and will add the location soon.") }
        .onAppear {
            // Only a location typed by hand fills the custom fields; a picked building stays out of them.
            let isBuilding = campuses.contains { campus in CampusBuilding.list(for: campus).contains { $0.name == draft.venueName } }
            if !isBuilding { customName = draft.venueName; customAddress = draft.address }
        }
        .onChange(of: customName) { _, _ in
            guard nameFocused else { return }
            search.update(query: query, near: campuses.first)
        }
        .onChange(of: nameFocused) { _, focused in
            if focused { search.update(query: query, near: campuses.first) }
        }
    }

    private func buildingRow(_ building: CampusBuilding) -> some View {
        let address = addressBook.address(for: building)
        let selected = draft.venueName == building.name
        return Button {
            draft.venueName = building.name
            draft.address = address ?? building.campus + " campus"
            draft.latitude = building.latitude
            draft.longitude = building.longitude
            dismiss()
        } label: {
            HStack(spacing: 12) {
                FAIcon(.locationDot, size: 16, color: .white.opacity(0.7)).frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(building.name).foregroundStyle(.white)
                        if let code = building.code {
                            Text(code).font(.brand(.caption2, weight: .bold)).padding(.horizontal, 6).padding(.vertical, 2)
                                .background(.white.opacity(0.14), in: Capsule()).foregroundStyle(.white.opacity(0.8))
                        }
                    }
                    Text(address ?? "\(building.campus) campus")
                        .font(.brand(.caption)).foregroundStyle(.secondary).lineLimit(1)
                        .redacted(reason: address == nil && building.latitude != nil ? .placeholder : [])
                }
                Spacer(minLength: 0)
                if selected { Image(systemName: "checkmark").fontWeight(.semibold) }
            }
        }
        .accessibilityLabel(building.name + ", " + (address ?? building.campus + " campus"))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .onAppear { addressBook.request(building) }
    }

    #if DEBUG
    /// Xcode builds only: pins the event where the developer is standing, for testing check-ins off campus.
    private func useCurrentLocation() {
        resolving = true
        Task {
            defer { resolving = false }
            guard let reading = try? await EventCheckInService.shared.currentReading() else { return }
            let location = CLLocation(latitude: reading.latitude, longitude: reading.longitude)
            var street: String?
            if #available(iOS 26, *) {
                street = try? await MKReverseGeocodingRequest(location: location)?.mapItems.first?.address?.shortAddress
            } else if let mark = try? await CLGeocoder().reverseGeocodeLocation(location).first {
                street = [mark.subThoroughfare, mark.thoroughfare].compactMap { $0 }.joined(separator: " ")
            }
            draft.venueName = query.isEmpty ? "Current location" : query
            draft.address = street.flatMap { $0.isEmpty ? nil : $0 }
                ?? String(format: "%.5f, %.5f", reading.latitude, reading.longitude)
            draft.latitude = reading.latitude
            draft.longitude = reading.longitude
            dismiss()
        }
    }
    #endif

    private func choose(_ result: MKLocalSearchCompletion) {
        resolving = true
        Task {
            let place = await search.resolve(result)
            draft.venueName = place.name
            draft.address = place.address
            draft.latitude = place.coordinate?.latitude
            draft.longitude = place.coordinate?.longitude
            resolving = false
            dismiss()
        }
    }
}

/// Sends a missing building or room to the Hawkstop notifier, which posts it to the locations Discord channel.
/// The webhook lives only on the worker, so it can't be pulled out of the app binary.
@MainActor
enum LocationReporter {
    private static let endpoint = URL(string: "https://api.wluhawkstop.ca/v1/location-reports")!

    static func send(name: String, campus: String, address: String, details: String) async throws {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(PushRegistration.appKey, forHTTPHeaderField: "X-Hawkstop-App")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["name": name, "campus": campus, "address": address, "details": details])
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
    }
}

private struct MissingLocationSheet: View {
    let campuses: [String]
    let suggestedName: String
    let onSent: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var campus = "Waterloo"
    @State private var address = ""
    @State private var details = ""
    @State private var sending = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Location") {
                    TextField("Building or room name", text: $name)
                    Picker("Campus", selection: $campus) {
                        ForEach(EventDraft.allCampuses + ["Other"], id: \.self) { Text($0) }
                    }
                    TextField("Street address (optional)", text: $address)
                }
                Section("Details") {
                    TextField("Anything that helps us find it", text: $details, axis: .vertical).lineLimit(3...6)
                }
            }
            .navigationTitle("Report Missing Location").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if sending { ProgressView() } else {
                        Button("Send", action: send).disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .alert("Couldn’t send report", isPresented: $failed) { Button("OK") {} } message: { Text("Check your connection and try again.") }
            .onAppear {
                name = suggestedName
                campus = campuses.first ?? "Waterloo"
            }
        }
    }

    private func send() {
        sending = true
        Task {
            do {
                try await LocationReporter.send(name: name.trimmingCharacters(in: .whitespacesAndNewlines), campus: campus,
                    address: address.trimmingCharacters(in: .whitespacesAndNewlines), details: details.trimmingCharacters(in: .whitespacesAndNewlines))
                sending = false
                dismiss()
                onSent()
            } catch {
                sending = false
                failed = true
            }
        }
    }
}

@MainActor @Observable
private final class PlaceSearch: NSObject, MKLocalSearchCompleterDelegate {
    private(set) var results: [MKLocalSearchCompletion] = []
    @ObservationIgnored private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.pointOfInterest, .address]
    }

    func update(query: String, near campus: String?) {
        guard !query.isEmpty else { results = []; completer.cancel(); return }
        var center = switch campus {
        case "Brantford": CLLocationCoordinate2D(latitude: 43.1394, longitude: -80.2644)
        case "Milton": CLLocationCoordinate2D(latitude: 43.5183, longitude: -79.8774)
        default: CLLocationCoordinate2D(latitude: 43.4738, longitude: -80.5275)
        }
        #if DEBUG
        // Off-campus check-in testing searches around wherever the developer is.
        if let here = CLLocationManager().location?.coordinate { center = here }
        #endif
        completer.region = MKCoordinateRegion(center: center, latitudinalMeters: 25_000, longitudinalMeters: 25_000)
        completer.queryFragment = query
    }

    func resolve(_ completion: MKLocalSearchCompletion) async -> (name: String, address: String, coordinate: CLLocationCoordinate2D?) {
        let fallback = (completion.title, completion.subtitle, CLLocationCoordinate2D?.none)
        guard let item = try? await MKLocalSearch(request: MKLocalSearch.Request(completion: completion)).start().mapItems.first else { return fallback }
        let name = item.name ?? completion.title
        let address: String?
        let coordinate: CLLocationCoordinate2D
        if #available(iOS 26, *) {
            address = item.address?.shortAddress ?? item.address?.fullAddress
            coordinate = item.location.coordinate
        } else {
            address = item.placemark.title
            coordinate = item.placemark.coordinate
        }
        return (name, address.flatMap { $0.isEmpty ? nil : $0 } ?? completion.subtitle, coordinate)
    }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        MainActor.assumeIsolated { results = Array(self.completer.results.prefix(6)) }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        MainActor.assumeIsolated { results = [] }
    }
}
