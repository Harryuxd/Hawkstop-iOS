import SwiftUI
import UIKit

/// Helvetica Neue, the app's typeface. It ships with iOS, so nothing is bundled; weights are resolved
/// to a face by PostScript name because iOS has no Semibold/Heavy/Black cut for `Font.weight(_:)` to find.
enum BrandFont {
    @MainActor private static let didConfigure: Bool = {
        if let title = UIFont(name: name(for: .semibold), size: 17), let large = UIFont(name: name(for: .bold), size: 34) {
            let bar = UINavigationBar.appearance()
            bar.titleTextAttributes = [.font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: title)]
            bar.largeTitleTextAttributes = [.font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: large)]
        }
        return true
    }()

    @MainActor static func register() { _ = didConfigure }

    static func name(for weight: Font.Weight, italic: Bool = false) -> String {
        switch weight {
        case .ultraLight: italic ? "HelveticaNeue-UltraLightItalic" : "HelveticaNeue-UltraLight"
        case .thin: italic ? "HelveticaNeue-ThinItalic" : "HelveticaNeue-Thin"
        case .light: italic ? "HelveticaNeue-LightItalic" : "HelveticaNeue-Light"
        case .medium, .semibold: italic ? "HelveticaNeue-MediumItalic" : "HelveticaNeue-Medium"
        case .bold, .heavy, .black: italic ? "HelveticaNeue-BoldItalic" : "HelveticaNeue-Bold"
        default: italic ? "HelveticaNeue-Italic" : "HelveticaNeue"
        }
    }

    /// Default point sizes and weights of the system text styles at the standard Dynamic Type size.
    static func metrics(_ style: Font.TextStyle) -> (size: CGFloat, weight: Font.Weight) {
        switch style {
        case .largeTitle: (34, .regular)
        case .title: (28, .regular)
        case .title2: (22, .regular)
        case .title3: (20, .regular)
        case .headline: (17, .semibold)
        case .subheadline: (15, .regular)
        case .callout: (16, .regular)
        case .footnote: (13, .regular)
        case .caption: (12, .regular)
        case .caption2: (11, .regular)
        default: (17, .regular)
        }
    }
}

extension String {
    /// Helvetica Neue draws the narrow no-break space iOS puts before AM/PM with no width ("4:07PM").
    var brandSpacing: String { replacingOccurrences(of: "\u{202F}", with: " ") }
}

extension Font {
    /// Helvetica Neue at a text style's size, scaling with Dynamic Type. `design` is accepted to mirror `Font.system`.
    static func brand(_ style: Font.TextStyle, design: Font.Design? = nil, weight: Font.Weight? = nil) -> Font {
        let metrics = BrandFont.metrics(style)
        return .custom(BrandFont.name(for: weight ?? metrics.weight), size: metrics.size, relativeTo: style)
    }

    /// Helvetica Neue at a fixed size, mirroring `Font.system(size:weight:design:)`.
    static func brand(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design? = nil) -> Font {
        .custom(BrandFont.name(for: weight), fixedSize: size)
    }
}
