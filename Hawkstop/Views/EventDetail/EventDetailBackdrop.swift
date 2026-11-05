import SwiftUI
import HawkstopKit

struct EventDetailBackdrop: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let event: CampusEvent

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                HawkstopColors.backgroundDark
                if !reduceTransparency, (event.source != nil || event.authoredDetails != nil) {
                    EventPoster(event: event)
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
