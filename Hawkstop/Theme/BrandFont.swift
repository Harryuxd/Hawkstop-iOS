import SwiftUI
import UIKit

/// KoHo, the app's typeface, bundled from Google Fonts under the SIL OFL (see `KoHo-OFL.txt`). Weights resolve to a
/// face by PostScript name; only Regular, Medium, SemiBold and Bold ship, so lighter weights and italics use Regular.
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
        case .medium: "KoHo-Medium"
        case .semibold: "KoHo-SemiBold"
        case .bold, .heavy, .black: "KoHo-Bold"
        default: "KoHo-Regular"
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
    /// Custom faces draw the narrow no-break space iOS puts before AM/PM with no width ("4:07PM").
    var brandSpacing: String { replacingOccurrences(of: "\u{202F}", with: " ") }
}

extension Font {
    /// KoHo at a text style's size, scaling with Dynamic Type. `design` is accepted to mirror `Font.system`.
    static func brand(_ style: Font.TextStyle, design: Font.Design? = nil, weight: Font.Weight? = nil) -> Font {
        let metrics = BrandFont.metrics(style)
        return .custom(BrandFont.name(for: weight ?? metrics.weight), size: metrics.size, relativeTo: style)
    }

    /// KoHo at a fixed size, mirroring `Font.system(size:weight:design:)`.
    static func brand(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design? = nil) -> Font {
        .custom(BrandFont.name(for: weight), fixedSize: size)
    }
}
