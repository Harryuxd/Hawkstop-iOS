import SwiftUI

extension Font {
    /// Allo at a fixed point size that still scales with Dynamic Type relative to `style`.
    static func appFont(size: CGFloat, weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(BrandFont.name(for: weight), size: BrandFont.size(size), relativeTo: style)
    }
}

extension Font {
    /// Allo at a text style's size and default weight, mirroring `Font.brand(_:weight:)`.
    static func appFont(_ style: Font.TextStyle, weight: Font.Weight? = nil) -> Font {
        let metrics = BrandFont.metrics(style)
        return .appFont(size: metrics.size, weight: weight ?? metrics.weight, relativeTo: style)
    }
}
