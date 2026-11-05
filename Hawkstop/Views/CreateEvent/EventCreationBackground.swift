import SwiftUI
import HawkstopKit

/// One cover-derived surface for every screen in the composer, including its nested editors.
struct EventCreationBackground: View {
    let draft: EventDraft
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black
                if !reduceTransparency {
                    DraftCover(draft: draft)
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .blur(radius: 80, opaque: true)
                        .overlay(.black.opacity(0.62))
                }
            }.clipped()
        }
        .ignoresSafeArea()
        .ignoresSafeArea(.keyboard)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
