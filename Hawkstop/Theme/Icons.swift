import SwiftUI
import UIKit
import HawkstopKit

/// A Font Awesome 6 Free glyph. Call sites keep using SF Symbol-style names; `symbol(_:)` maps them here.
struct FAGlyph: Hashable, Sendable {
    enum Style: Hashable, Sendable { case solid, regular, brands }

    let character: String
    let style: Style

    init(_ codepoint: UInt32, _ style: Style = .solid) {
        character = String(Character(Unicode.Scalar(codepoint)!))
        self.style = style
    }

    var fontName: String {
        switch style {
        case .solid: "FontAwesome6Free-Solid"
        case .regular: "FontAwesome6Free-Regular"
        case .brands: "FontAwesome6Brands-Regular"
        }
    }

    static func symbol(_ name: String) -> FAGlyph { table[name] ?? FAGlyph(0xf059) }

    private static let table: [String: FAGlyph] = [
        "arrow.up.right": FAGlyph(0xf08e),
        "chevron.right": FAGlyph(0xf054), "chevron.left": FAGlyph(0xf053),
        "chevron.up": FAGlyph(0xf077), "chevron.down": FAGlyph(0xf078),
        "xmark": FAGlyph(0xf00d),
        "square.and.arrow.up": FAGlyph(0xe09a),
        "mappin.and.ellipse": FAGlyph(0xf3c5), "mappin.circle.fill": FAGlyph(0xf3c5),
        "location.fill": FAGlyph(0xf124),
        "ellipsis": FAGlyph(0xf141),
        "figure.walk": FAGlyph(0xf554),
        "ticket": FAGlyph(0xf145), "ticket.fill": FAGlyph(0xf145),
        "star": FAGlyph(0xf005, .regular), "star.fill": FAGlyph(0xf005),
        "sparkles": FAGlyph(0xe2ca),
        "shield.fill": FAGlyph(0xf132),
        "info.circle": FAGlyph(0xf05a), "info.circle.fill": FAGlyph(0xf05a),
        "eye": FAGlyph(0xf06e, .regular),
        "calendar": FAGlyph(0xf133, .regular), "clock": FAGlyph(0xf017, .regular),
        "calendar.badge.plus": FAGlyph(0xf271, .regular),
        "calendar.badge.exclamationmark": FAGlyph(0xf273, .regular),
        "building.2": FAGlyph(0xf1ad), "building.columns": FAGlyph(0xf19c), "graduationcap": FAGlyph(0xf19d),
        "globe.americas.fill": FAGlyph(0xf57d),
        "bolt.fill": FAGlyph(0xf0e7),
        "arrow.up.left.and.arrow.down.right": FAGlyph(0xf424),
        "arrow.clockwise": FAGlyph(0xf01e),
        "checkmark": FAGlyph(0xf00c), "checkmark.circle.fill": FAGlyph(0xf058),
        "plus": FAGlyph(0xf067), "plus.circle": FAGlyph(0xf055),
        "bookmark": FAGlyph(0xf02e, .regular), "bookmark.fill": FAGlyph(0xf02e), "bookmark.slash": FAGlyph(0xf02e, .regular),
        "message.fill": FAGlyph(0xf27a), "phone.bubble.fill": FAGlyph(0xf232, .brands),
        "camera": FAGlyph(0xf030), "video.fill": FAGlyph(0xf03d), "link": FAGlyph(0xf0c1),
        "list.bullet": FAGlyph(0xf03a), "rectangle.3.group.fill": FAGlyph(0xf5fd), "scoreboard": FAGlyph(0xf009),
        "square.grid.2x2": FAGlyph(0xf00a), "photo.on.rectangle": FAGlyph(0xf302), "circle": FAGlyph(0xf111, .regular),
        "sportscourt": FAGlyph(0xf091), "sportscourt.fill": FAGlyph(0xf091),
        "basketball.fill": FAGlyph(0xf434), "volleyball.fill": FAGlyph(0xf45f), "baseball.fill": FAGlyph(0xf433),
        "hockey.puck.fill": FAGlyph(0xf453), "figure.hockey": FAGlyph(0xf453),
        "soccerball": FAGlyph(0xf1e3), "football.fill": FAGlyph(0xf44e), "figure.rugby": FAGlyph(0xf44e),
        "figure.pool.swim": FAGlyph(0xf5c4), "figure.golf": FAGlyph(0xf450), "figure.curling": FAGlyph(0xf7c5),
        "figure.run": FAGlyph(0xf70c), "figure.lacrosse": FAGlyph(0xf70c), "tennis.racket": FAGlyph(0xf45d),
        "magnifyingglass": FAGlyph(0xf002), "photo": FAGlyph(0xf03e), "paintbrush.fill": FAGlyph(0xf1fc),
        "tree.fill": FAGlyph(0xf1bb), "snowflake": FAGlyph(0xf2dc), "heart.fill": FAGlyph(0xf004),
        "leaf.fill": FAGlyph(0xf06c), "sun.max.fill": FAGlyph(0xf185), "moon.stars.fill": FAGlyph(0xf186),
        "music.note": FAGlyph(0xf001), "fork.knife": FAGlyph(0xf2e7), "gamecontroller.fill": FAGlyph(0xf11b),
        "paintpalette.fill": FAGlyph(0xf53f), "wand.and.stars": FAGlyph(0xf0d0), "person.3.fill": FAGlyph(0xf0c0),
        "bird.fill": FAGlyph(0xf520), "gift.fill": FAGlyph(0xf06b), "party.popper": FAGlyph(0xf79f),
        "lightbulb": FAGlyph(0xf0eb), "flag": FAGlyph(0xf024, .regular),
    ]

    /// The glyph as a template image, for menus, pickers and swipe actions, which only draw an `Image`.
    @MainActor func image(pointSize: CGFloat = 17) -> UIImage {
        FontAwesomeFontRegistration.registerFonts()
        guard let font = UIFont(name: fontName, size: pointSize) else { return UIImage() }
        let glyph = NSAttributedString(string: character, attributes: [.font: font, .foregroundColor: UIColor.black])
        let bounds = glyph.boundingRect(with: CGSize(width: 200, height: 200), options: [.usesLineFragmentOrigin], context: nil)
        let canvas = CGSize(width: ceil(max(bounds.width, pointSize)), height: ceil(max(bounds.height, pointSize)))
        return UIGraphicsImageRenderer(size: canvas).image { _ in
            glyph.draw(at: CGPoint(x: (canvas.width - bounds.width) / 2, y: (canvas.height - bounds.height) / 2))
        }
        .withRenderingMode(.alwaysTemplate)
    }
}

/// Drop-in for `Image(systemName:)`: draws the Font Awesome glyph at the surrounding font's size, like an SF Symbol.
struct FASymbol: View {
    let glyph: FAGlyph
    @Environment(\.font) private var font
    @Environment(\.fontResolutionContext) private var fontContext
    @ScaledMetric(relativeTo: .body) private var fallbackSize: CGFloat = 17

    init(_ symbol: String) { glyph = .symbol(symbol) }

    /// Drawn as an image through `UIFont`: on device, SwiftUI `Text` didn't pick up the registered Font Awesome faces.
    var body: some View {
        Image(uiImage: Self.image(glyph, size: (pointSize * 0.88).rounded()))
            .renderingMode(.template)
            .accessibilityHidden(true)
    }

    private struct Key: Hashable { let glyph: FAGlyph; let size: CGFloat }
    @MainActor private static var cache: [Key: UIImage] = [:]

    @MainActor private static func image(_ glyph: FAGlyph, size: CGFloat) -> UIImage {
        let key = Key(glyph: glyph, size: size)
        if let cached = cache[key] { return cached }
        let image = glyph.image(pointSize: size)
        cache[key] = image
        return image
    }

    private var pointSize: CGFloat {
        if #available(iOS 26, *) { return (font ?? .body).resolve(in: fontContext).pointSize }
        return fallbackSize
    }
}

extension Image {
    /// A Font Awesome glyph as an `Image`, for UIKit-drawn menus and swipe actions.
    @MainActor init(faSymbol: String, pointSize: CGFloat = 17) {
        self.init(uiImage: FAGlyph.symbol(faSymbol).image(pointSize: pointSize))
    }
}

extension Label where Title == Text, Icon == FASymbol {
    @MainActor init(_ title: LocalizedStringKey, symbol: String) {
        self.init { Text(title) } icon: { FASymbol(symbol) }
    }

    @_disfavoredOverload
    @MainActor init<S: StringProtocol>(_ title: S, symbol: String) {
        self.init { Text(title) } icon: { FASymbol(symbol) }
    }
}

extension Label where Title == Text, Icon == Image {
    /// For menus, pickers and swipe actions, which only draw an `Image` icon.
    @MainActor init(_ title: LocalizedStringKey, menuSymbol: String) {
        self.init { Text(title) } icon: { Image(faSymbol: menuSymbol) }
    }

    @_disfavoredOverload
    @MainActor init<S: StringProtocol>(_ title: S, menuSymbol: String) {
        self.init { Text(title) } icon: { Image(faSymbol: menuSymbol) }
    }
}
