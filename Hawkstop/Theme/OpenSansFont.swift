import SwiftUI

extension Font {
    /// Open Sans at a fixed point size that still scales with Dynamic Type relative to `style`.
    static func openSans(size: CGFloat, weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(BrandFont.name(for: weight), size: BrandFont.size(size), relativeTo: style)
    }
}

extension Font {
    /// Open Sans at a text style's size and default weight, mirroring `Font.brand(_:weight:)`.
    static func openSans(_ style: Font.TextStyle, weight: Font.Weight? = nil) -> Font {
        let metrics = BrandFont.metrics(style)
        return .openSans(size: metrics.size, weight: weight ?? metrics.weight, relativeTo: style)
    }
}
