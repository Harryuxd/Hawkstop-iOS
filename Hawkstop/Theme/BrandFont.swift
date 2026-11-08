import SwiftUI
import UIKit

/// Open Sans, the app's typeface, bundled from Google Fonts under the SIL OFL (see `OpenSans-OFL.txt`). Weights resolve
/// to a face by PostScript name; only Regular, Medium, SemiBold and Bold ship, so lighter weights and italics use Regular.
enum BrandFont {
    /// Open Sans sets wider and with a taller x-height than KoHo, which the app's sizes were tuned for; this keeps
    /// every requested size at KoHo's footprint.
    static let opticalScale: CGFloat = 0.92

    static func size(_ points: CGFloat) -> CGFloat { (points * opticalScale * 2).rounded() / 2 }

    @MainActor private static let didConfigure: Bool = {
        if let title = UIFont(name: name(for: .semibold), size: size(17)), let large = UIFont(name: name(for: .bold), size: size(34)) {
            let bar = UINavigationBar.appearance()
            bar.titleTextAttributes = [.font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: title)]
            bar.largeTitleTextAttributes = [.font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: large)]
        }
        // SwiftUI's environment font never reaches these UIKit-backed controls. Menus and alerts can't be restyled.
        if let tab = UIFont(name: name(for: .semibold), size: size(10)) {
            let appearance = UITabBarAppearance()
            appearance.configureWithDefaultBackground()
            for layout in [appearance.stackedLayoutAppearance, appearance.inlineLayoutAppearance, appearance.compactInlineLayoutAppearance] {
                layout.normal.titleTextAttributes[.font] = tab
                layout.selected.titleTextAttributes[.font] = tab
            }
            UITabBar.appearance().standardAppearance = appearance
            UITabBar.appearance().scrollEdgeAppearance = appearance
        }
        if let segment = UIFont(name: name(for: .medium), size: size(13)), let selected = UIFont(name: name(for: .semibold), size: size(13)) {
            UISegmentedControl.appearance().setTitleTextAttributes([.font: UIFontMetrics(forTextStyle: .footnote).scaledFont(for: segment)], for: .normal)
            UISegmentedControl.appearance().setTitleTextAttributes([.font: UIFontMetrics(forTextStyle: .footnote).scaledFont(for: selected)], for: .selected)
        }
        if let search = UIFont(name: name(for: .regular), size: size(17)) {
            UISearchTextField.appearance().font = UIFontMetrics(forTextStyle: .body).scaledFont(for: search)
        }
        if let button = UIFont(name: name(for: .regular), size: size(17)) {
            let attributes: [NSAttributedString.Key: Any] = [.font: UIFontMetrics(forTextStyle: .body).scaledFont(for: button)]
            UIBarButtonItem.appearance().setTitleTextAttributes(attributes, for: .normal)
            UIBarButtonItem.appearance().setTitleTextAttributes(attributes, for: .highlighted)
        }
        return true
    }()

    @MainActor static func register() { _ = didConfigure }

    static func name(for weight: Font.Weight, italic: Bool = false) -> String {
        switch weight {
        case .medium: "OpenSans-Medium"
        case .semibold: "OpenSans-SemiBold"
        case .bold, .heavy, .black: "OpenSans-Bold"
        default: "OpenSans-Regular"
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
    /// Open Sans at a text style's size, scaling with Dynamic Type. `design` is accepted to mirror `Font.system`.
    static func brand(_ style: Font.TextStyle, design: Font.Design? = nil, weight: Font.Weight? = nil) -> Font {
        let metrics = BrandFont.metrics(style)
        return .custom(BrandFont.name(for: weight ?? metrics.weight), size: BrandFont.size(metrics.size), relativeTo: style)
    }

    /// Open Sans at a fixed size, mirroring `Font.system(size:weight:design:)`.
    static func brand(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design? = nil) -> Font {
        .custom(BrandFont.name(for: weight), fixedSize: BrandFont.size(size))
    }
}
