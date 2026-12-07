import SwiftUI
import MapKit
import Observation
import HawkstopKit

/// One resolver for campus and event maps; no device location permission is needed.
@MainActor @Observable
final class VenueMapStore {
    private(set) var items: [String: MKMapItem] = [:]
    private(set) var loading: Set<String> = []
    private(set) var failures: Set<String> = []
    var launchFailed = false
    @ObservationIgnored private var resolvedAddresses: [String: MKMapItem] = [:]
    @ObservationIgnored private var storedCoordinates: [String: StoredCoordinate] = [:]
    private let cacheURL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appending(path: "hawkstop-venue-coordinates.json")

    init() {
        guard let data = try? Data(contentsOf: cacheURL),
              let saved = try? JSONDecoder().decode([String: StoredCoordinate].self, from: data) else { return }
        storedCoordinates = saved
    }

    /// Resolves event venues as soon as the feed is available, four lookups at a time, and reuses the on-disk cache.
    func preload(_ venues: [CampusVenue]) async {
        var seen = Set<String>()
        var pending = ArraySlice(venues.filter { seen.insert($0.id).inserted })
        await withTaskGroup(of: Void.self) { group in
            var running = 0
            while running < 4, let venue = pending.popFirst() {
                group.addTask { await self.load(venue) }
                running += 1
            }
            for await _ in group {
                if let venue = pending.popFirst() { group.addTask { await self.load(venue) } }
            }
        }
    }

    func load(_ venue: CampusVenue) async {
        let venue = LaurierPlaces.resolve(venue)
        while loading.contains(venue.id) {
            try? await Task.sleep(for: .milliseconds(40))
        }
        guard items[venue.id] == nil else { return }
        loading.insert(venue.id)
        failures.remove(venue.id)
        defer { loading.remove(venue.id) }
        if let latitude = venue.latitude, let longitude = venue.longitude {
            items[venue.id] = mapItem(name: venue.name, latitude: latitude, longitude: longitude)
            return
        }
        let addressKey = venue.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let cached = resolvedAddresses[addressKey] {
            items[venue.id] = cached
            return
        }
        if let saved = storedCoordinates[addressKey] {
            let item = mapItem(name: venue.name, latitude: saved.latitude, longitude: saved.longitude)
            resolvedAddresses[addressKey] = item
            items[venue.id] = item
            return
        }
        // Arenas and halls are often listed by name ("Waterloo Memorial Recreation Complex") rather than street,
        // so a failed address lookup tries again as a place search.
        var found = await search(venue.searchQuery, types: .address)
        if found == nil, !Task.isCancelled {
            let placeQuery = [venue.name, venue.streetAddress, venue.city, "Ontario"]
                .filter { !$0.isEmpty }.joined(separator: ", ")
            found = await search(placeQuery, types: [.pointOfInterest, .address])
        }
        guard !Task.isCancelled else { return }
        guard let item = found else {
            failures.insert(venue.id)
            return
        }
        item.name = venue.name
        resolvedAddresses[addressKey] = item
        items[venue.id] = item
        let coordinate = Self.coordinate(of: item)
        storedCoordinates[addressKey] = StoredCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)
        if let data = try? JSONEncoder().encode(storedCoordinates) {
            try? data.write(to: cacheURL, options: .atomic)
        }
    }

    private func search(_ query: String, types: MKLocalSearch.ResultType) async -> MKMapItem? {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.resultTypes = types
        let search = SearchBox(search: MKLocalSearch(request: request))
        let response = try? await withTaskCancellationHandler {
            try await search.search.start()
        } onCancel: {
            search.search.cancel()
        }
        return response?.mapItems.first
    }

    func coordinate(for venue: CampusVenue) -> CLLocationCoordinate2D? {
        let venue = LaurierPlaces.resolve(venue)
        guard let item = items[venue.id] else { return nil }
        return Self.coordinate(of: item)
    }

    private func mapItem(name: String, latitude: Double, longitude: Double) -> MKMapItem {
        let item: MKMapItem
        if #available(iOS 26, *) {
            item = MKMapItem(location: CLLocation(latitude: latitude, longitude: longitude), address: nil)
        } else {
            item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude)))
        }
        item.name = name
        return item
    }

    private static func coordinate(of item: MKMapItem) -> CLLocationCoordinate2D {
        if #available(iOS 26, *) { return item.location.coordinate }
        return item.placemark.coordinate
    }

    private struct StoredCoordinate: Codable {
        let latitude: Double
        let longitude: Double
    }

    func openDirections(to venue: CampusVenue) {
        let venue = LaurierPlaces.resolve(venue)
        if let item = items[venue.id], item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking]) {
            return
        }
        // Address routing still works when the in-app lookup was unavailable.
        var url = URLComponents(string: "https://maps.apple.com/")!
        url.queryItems = [URLQueryItem(name: "daddr", value: venue.searchQuery), URLQueryItem(name: "dirflg", value: "w")]
        guard let destination = url.url else { launchFailed = true; return }
        UIApplication.shared.open(destination) { [weak self] success in
            if !success { self?.launchFailed = true }
        }
    }
}

/// Older SDKs don't mark `MKLocalSearch` Sendable; `cancel()` is safe to call from the cancellation handler.
private struct SearchBox: @unchecked Sendable {
    let search: MKLocalSearch
}
