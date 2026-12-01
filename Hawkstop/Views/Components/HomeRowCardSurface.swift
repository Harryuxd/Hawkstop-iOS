import SwiftUI
import HawkstopKit

/// The same surface, insets and shadow for Home events and bucket experiences.
enum HomeCardStyle {
    static let surface = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark ? UIColor(Color(hex: 0x1C1C22)) : .white
    })
    static let pageBackground = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark ? UIColor(Color(hex: 0x0A0A0C)) : UIColor(Color(hex: 0xF5F6F7))
    })
}

extension View {
    func homeRowCardSurface() -> some View {
        padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                // Shadowing the shape, not the composited row, keeps scrolling off the offscreen-render path.
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(HomeCardStyle.surface)
                    .shadow(color: Color(hex: 0x505588).opacity(0.06), radius: 15, y: 8)
            }
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// Shared Font Awesome location-dot glyph for Home and bucket card metadata.
struct HomeCardLocationPin: View {
    var color: Color? = nil
    @ScaledMetric(relativeTo: .footnote) private var side = 16
    var body: some View {
        FAIcon(.locationDot, size: 13, color: color)
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }
}
