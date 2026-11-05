import SwiftUI

extension Font {
    /// KoHo at a fixed point size that still scales with Dynamic Type relative to `style`.
    static func koho(size: CGFloat, weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        let face = switch weight {
        case .medium: "KoHo-Medium"
        case .semibold: "KoHo-SemiBold"
        case .bold, .heavy, .black: "KoHo-Bold"
        default: "KoHo-Regular"
        }
        return .custom(face, size: size, relativeTo: style)
    }
}

extension Font {
    /// KoHo at a text style's size and default weight, mirroring `Font.brand(_:weight:)`.
    static func koho(_ style: Font.TextStyle, weight: Font.Weight? = nil) -> Font {
        let metrics = BrandFont.metrics(style)
        return .koho(size: metrics.size, weight: weight ?? metrics.weight, relativeTo: style)
    }
}
