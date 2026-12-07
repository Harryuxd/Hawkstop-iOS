import SwiftUI
import MapKit
import HawkstopKit

struct VenueMapPreview: View {
    @Environment(VenueMapStore.self) private var maps
    let venue: CampusVenue
    var height: CGFloat = 80
    /// Event details let people pan and zoom; list previews stay static so rows still scroll and tap through.
    var interactive = false
    private var located: CampusVenue { LaurierPlaces.resolve(venue) }
    var body: some View {
        Group {
            if let coordinate = maps.coordinate(for: located) {
                Map(initialPosition: .camera(MapCamera(centerCoordinate: coordinate, distance: 675, heading: 0, pitch: 45)),
                    interactionModes: interactive ? [.pan, .zoom, .rotate, .pitch] : []) {
                    Marker(located.name, coordinate: coordinate).tint(HawkstopColors.laurierGold)
                }
                .mapStyle(.standard(elevation: .realistic, pointsOfInterest: .excludingAll))
                .allowsHitTesting(interactive)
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
