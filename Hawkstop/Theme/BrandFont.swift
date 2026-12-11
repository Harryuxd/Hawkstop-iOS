import SwiftUI
import UIKit

/// Allo, the app's typeface, by Josh Puckett under the SIL OFL (see `Allo-OFL.txt`). The bundled faces are static
/// instances of Allo Variable at Text optical size and Friendly roundness, with stylistic sets 3 (straight 4, 6, 9) and
/// 4 (through-stroke $ and ¢) built in. Weights resolve to a face by PostScript name; only Regular, Medium, SemiBold and
/// Bold ship, so lighter weights and italics use Regular.
enum BrandFont {
    /// Sizes were first tuned for a larger-reading face, so larger styles stay slightly scaled down; small
    /// caption/footnote labels use full (or near-full) points so they stay legible on device.
    static func opticalScale(for points: CGFloat) -> CGFloat {
        switch points {
        case ..<14: 1.0
        case ..<18: 0.96
        default: 0.93
        }
    }

    static func size(_ points: CGFloat) -> CGFloat {
        let scale = opticalScale(for: points)
        return (points * scale * 2).rounded() / 2
    }

    @MainActor private static let didConfigure: Bool = {
        if let title = UIFont(name: name(for: .semibold), size: size(17)), let large = UIFont(name: name(for: .bold), size: size(34)) {
            let bar = UINavigationBar.appearance()
            bar.titleTextAttributes = [.font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: title)]
            bar.largeTitleTextAttributes = [.font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: large)]
        }
        // SwiftUI's environment font never reaches these UIKit-backed controls. Menus and alerts can't be restyled.
        if let tab = UIFont(name: name(for: .semibold), size: size(11)) {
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
        case .medium: "Allo-Medium"
        case .semibold: "Allo-SemiBold"
        case .bold, .heavy, .black: "Allo-Bold"
        default: "Allo-Regular"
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
        case .footnote: (14, .regular)
        case .caption: (13, .regular)
        case .caption2: (12, .regular)
        default: (17, .regular)
        }
    }
}

extension String {
    /// Custom faces draw the narrow no-break space iOS puts before AM/PM with no width ("4:07PM").
    var brandSpacing: String { replacingOccurrences(of: "\u{202F}", with: " ") }
}

extension Font {
    /// Allo at a text style's size, scaling with Dynamic Type. `design` is accepted to mirror `Font.system`.
    static func brand(_ style: Font.TextStyle, design: Font.Design? = nil, weight: Font.Weight? = nil) -> Font {
        let metrics = BrandFont.metrics(style)
        return .custom(BrandFont.name(for: weight ?? metrics.weight), size: BrandFont.size(metrics.size), relativeTo: style)
    }

    /// Section headings, set the way the Calendar tab sets its day title: SemiBold, a touch under 20 pt.
    static let sectionTitle = Font.appFont(size: 19.5, weight: .semibold, relativeTo: .title3)

    /// Allo at a fixed size, mirroring `Font.system(size:weight:design:)`.
    static func brand(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design? = nil) -> Font {
        .custom(BrandFont.name(for: weight), fixedSize: BrandFont.size(size))
    }
}

extension View {
    /// The Calendar-style section heading: `Font.sectionTitle` with its slightly tightened tracking.
    func sectionTitleFont() -> some View {
        font(.sectionTitle).tracking(-0.32)
    }
}
