import SwiftUI
import HawkstopKit

/// One artwork treatment for event and bucket experience sheets.
struct PosterDetailBackdrop<Artwork: View>: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var showsArtwork = true
    @ViewBuilder let artwork: () -> Artwork

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                HawkstopColors.backgroundDark
                if !reduceTransparency, showsArtwork {
                    artwork()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .blur(radius: 70, opaque: true)
                        .overlay(.black.opacity(0.56))
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct EventDetailBackdrop: View {
    let event: CampusEvent
    var body: some View {
        PosterDetailBackdrop(showsArtwork: event.source != nil || event.authoredDetails != nil) {
            EventPoster(event: event)
        }
    }
}
