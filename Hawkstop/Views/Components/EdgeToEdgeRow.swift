import SwiftUI

extension View {
    /// For a horizontal scroll row inside a container padded by `inset`: the row runs out to the screen edges and
    /// scrolls off them, while its first and last items still line up with the page margin at rest.
    func edgeToEdgeRow(inset: CGFloat = 20) -> some View {
        contentMargins(.horizontal, inset, for: .scrollContent)
            .padding(.horizontal, -inset)
    }
}
