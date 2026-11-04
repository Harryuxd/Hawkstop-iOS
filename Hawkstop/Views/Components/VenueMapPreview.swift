import SwiftUI
import MapKit
import HawkstopKit

struct VenueMapPreview: View {
    @Environment(VenueMapStore.self) private var maps
    let venue: CampusVenue
    var height: CGFloat = 80
    private var located: CampusVenue { LaurierPlaces.resolve(venue) }
    var body: some View {
        Group {
            if let coordinate = maps.coordinate(for: located) {
                Map(initialPosition: .region(MKCoordinateRegion(center: coordinate, latitudinalMeters: 450, longitudinalMeters: 450)), interactionModes: []) {
                    Marker(located.name, coordinate: coordinate).tint(HawkstopColors.laurierGold)
                }
                .mapStyle(.standard(pointsOfInterest: .excludingAll))
                .allowsHitTesting(false)
            } else if maps.failures.contains(located.id) {
                Button { Task { await maps.load(located) } } label: {
                    Label("Retry map", symbol: "arrow.clockwise").font(.brand(.caption))
                }.hawkstopGlassButton(tint: HawkstopColors.skyBlue)
            } else {
                ProgressView("Loading map").font(.brand(.caption))
            }
        }
        .frame(maxWidth: .infinity).frame(height: height)
        .background(HawkstopColors.skyBlue.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .task(id: located.id) { await maps.load(located) }
        .accessibilityLabel("Map of \(located.name), \(located.streetAddress)")
    }
}
