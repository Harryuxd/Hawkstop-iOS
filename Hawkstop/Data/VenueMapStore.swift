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

    func load(_ venue: CampusVenue) async {
        let venue = LaurierPlaces.resolve(venue)
        guard items[venue.id] == nil, !loading.contains(venue.id) else { return }
        loading.insert(venue.id)
        failures.remove(venue.id)
        defer { loading.remove(venue.id) }
        if let latitude = venue.latitude, let longitude = venue.longitude {
            let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
            let item: MKMapItem
            if #available(iOS 26, *) {
                item = MKMapItem(location: CLLocation(latitude: latitude, longitude: longitude), address: nil)
            } else {
                item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
            }
            item.name = venue.name
            items[venue.id] = item
            return
        }
        let addressKey = venue.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let cached = resolvedAddresses[addressKey] {
            items[venue.id] = cached
            return
        }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = venue.searchQuery
        request.resultTypes = .address
        let search = SearchBox(search: MKLocalSearch(request: request))
        do {
            let response = try await withTaskCancellationHandler {
                try await search.search.start()
            } onCancel: {
                search.search.cancel()
            }
            try Task.checkCancellation()
            guard let item = response.mapItems.first else {
                failures.insert(venue.id)
                return
            }
            item.name = venue.name
            resolvedAddresses[addressKey] = item
            items[venue.id] = item
        } catch {
            if !Task.isCancelled { failures.insert(venue.id) }
        }
    }

    func coordinate(for venue: CampusVenue) -> CLLocationCoordinate2D? {
        let venue = LaurierPlaces.resolve(venue)
        guard let item = items[venue.id] else { return nil }
        if #available(iOS 26, *) { return item.location.coordinate }
        return item.placemark.coordinate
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
