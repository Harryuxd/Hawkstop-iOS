import Foundation
import CoreText
import SwiftUI

public enum FontAwesomeFontRegistration: Sendable {
    private static let didRegister: Bool = {
        for name in ["fa-solid-900", "fa-regular-400", "fa-brands-400"] {
            guard let url = Bundle.module.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")
                ?? Bundle.module.url(forResource: name, withExtension: "ttf") else {
                continue
            }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        return true
    }()

    public static func registerFonts() {
        _ = didRegister
    }
}

public enum FontAwesomeIcon: String, Sendable, CaseIterable {
    case wallet = "\u{f555}"
    case shield = "\u{f3ed}"
    case envelope = "\u{f0e0}"
    case house = "\u{f015}"
    case compass = "\u{f14e}"
    case bookmark = "\u{f02e}"
    case map = "\u{f279}"
    case mapLocation = "\u{f5a0}"
    case magnifyingGlass = "\u{f002}"
    case clock = "\u{f017}"
    case calendar = "\u{f133}"
    case calendarPlus = "\u{f271}"
    case laptopCode = "\u{f5fc}"
    case book = "\u{f02d}"
    case utensils = "\u{f2e7}"
    case users = "\u{f0c0}"
    case gamepad = "\u{f11b}"
    case robot = "\u{f544}"
    case personRunning = "\u{f70c}"
    case graduationCap = "\u{f19d}"
    case palette = "\u{f53f}"
    case heartPulse = "\u{f21e}"
    case briefcase = "\u{f0b1}"
    case chevronRight = "\u{f054}"
    case locationDot = "\u{f3c5}"
    case video = "\u{f03d}"
    case user = "\u{f007}"
    case music = "\u{f001}"
    case building = "\u{f1ad}"
    case ticket = "\u{f3ff}"
    case icons = "\u{f86d}"
    case shareNodes = "\u{f1e0}"
    case comments = "\u{f086}"
    case star = "\u{f005}"
    case bell = "\u{f0f3}"
    case sparkles = "\u{e2ca}"
    case champagneGlasses = "\u{f79f}"
    case listCheck = "\u{f0ae}"
    case trophy = "\u{f091}"
    case phone = "\u{f095}"
    case personWalking = "\u{f554}"
    case lifeRing = "\u{f1cd}"
    case triangleExclamation = "\u{f071}"
    case bullhorn = "\u{f0a1}"
    case handHoldingHeart = "\u{f4be}"
    case circleExclamation = "\u{f06a}"
    case fire = "\u{f06d}"
    case kitMedical = "\u{f479}"
    case lock = "\u{f023}"
    case doorClosed = "\u{f52a}"
    case flask = "\u{f0c3}"
    case commentSms = "\u{f7cd}"
    case film = "\u{f008}"
    case scaleBalanced = "\u{f24e}"
    case seedling = "\u{f4d8}"
    case moon = "\u{f186}"
    case ban = "\u{f05e}"
    case certificate = "\u{f0a3}"
    case chalkboardUser = "\u{f51c}"
    case bed = "\u{f236}"
    case city = "\u{f64f}"
    case laptop = "\u{f109}"
    case buildingColumns = "\u{f19c}"
    case check = "\u{f00c}"
    case hand = "\u{f256}"

    public var fontName: String {
        self == .clock ? "FontAwesome6Free-Regular" : "FontAwesome6Free-Solid"
    }

    /// Matching SF Symbol fallback
    public var sfFallback: String {
        switch self {
        case .wallet: "wallet.pass.fill"
        case .shield: "checkmark.shield.fill"
        case .envelope: "envelope.fill"
        case .house: "house.fill"
        case .compass: "safari.fill"
        case .bookmark: "bookmark.fill"
        case .map: "map.fill"
        case .mapLocation: "map"
        case .magnifyingGlass: "magnifyingglass"
        case .clock: "clock"
        case .calendar: "calendar"
        case .film: "film"
        case .scaleBalanced: "scalemass"
        case .seedling: "leaf"
        case .moon: "moon.fill"
        case .ban: "nosign"
        case .certificate: "rosette"
        case .chalkboardUser: "person.crop.rectangle"
        case .calendarPlus: "calendar.badge.plus"
        case .laptopCode: "laptopcomputer"
        case .book: "book.fill"
        case .utensils: "fork.knife"
        case .users: "person.2.fill"
        case .gamepad: "gamecontroller.fill"
        case .robot: "cpu"
        case .personRunning: "figure.run"
        case .graduationCap: "graduationcap.fill"
        case .palette: "paintpalette.fill"
        case .heartPulse: "heart.fill"
        case .briefcase: "briefcase.fill"
        case .chevronRight: "chevron.right"
        case .locationDot: "mappin.and.ellipse"
        case .video: "video.fill"
        case .user: "person.fill"
        case .music: "music.note"
        case .building: "building.2.fill"
        case .ticket: "ticket.fill"
        case .icons: "square.grid.2x2"
        case .shareNodes: "square.and.arrow.up"
        case .comments: "bubble.left.and.bubble.right.fill"
        case .star: "star.fill"
        case .bell: "bell.fill"
        case .sparkles: "sparkles"
        case .champagneGlasses: "party.popper.fill"
        case .listCheck: "checklist"
        case .trophy: "trophy.fill"
        case .phone: "phone.fill"
        case .personWalking: "figure.walk"
        case .lifeRing: "lifepreserver.fill"
        case .triangleExclamation: "exclamationmark.triangle.fill"
        case .bullhorn: "megaphone.fill"
        case .handHoldingHeart: "hand.raised.fill"
        case .circleExclamation: "exclamationmark.circle.fill"
        case .fire: "flame.fill"
        case .kitMedical: "cross.case.fill"
        case .lock: "lock.fill"
        case .doorClosed: "door.left.hand.closed"
        case .flask: "flask.fill"
        case .commentSms: "message.fill"
        case .bed: "bed.double.fill"
        case .city: "building.2.crop.circle.fill"
        case .laptop: "laptopcomputer"
        case .buildingColumns: "building.columns.fill"
        case .check: "checkmark"
        case .hand: "hand.raised.fill"
        }
    }
}

public struct FAIcon: View {
    public let icon: FontAwesomeIcon
    public var size: CGFloat = 16
    public var color: Color? = nil

    public init(_ icon: FontAwesomeIcon, size: CGFloat = 16, color: Color? = nil) {
        self.icon = icon
        self.size = size
        self.color = color
        FontAwesomeFontRegistration.registerFonts()
    }

    public var body: some View {
        if let color {
            Text(icon.rawValue)
                .font(.custom(icon.fontName, size: size))
                .fontDesign(nil)
                .foregroundStyle(color)
                .accessibilityHidden(true)
        } else {
            Text(icon.rawValue)
                .font(.custom(icon.fontName, size: size))
                .fontDesign(nil)
                .accessibilityHidden(true)
        }
    }
}

#if canImport(UIKit)
import UIKit

extension FontAwesomeIcon {
    /// The glyph as a template image, for places that only accept an `Image`, like the system tab bar.
    @MainActor public func templateImage(pointSize: CGFloat = 21) -> UIImage {
        FontAwesomeFontRegistration.registerFonts()
        guard let font = UIFont(name: fontName, size: pointSize) else {
            return UIImage(systemName: sfFallback) ?? UIImage()
        }
        let glyph = NSAttributedString(string: rawValue, attributes: [.font: font, .foregroundColor: UIColor.black])
        let bounds = glyph.boundingRect(with: CGSize(width: 200, height: 200), options: [.usesLineFragmentOrigin], context: nil)
        let canvas = CGSize(width: ceil(max(bounds.width, pointSize)), height: ceil(max(bounds.height, pointSize)))
        let image = UIGraphicsImageRenderer(size: canvas).image { _ in
            glyph.draw(at: CGPoint(x: (canvas.width - bounds.width) / 2, y: (canvas.height - bounds.height) / 2))
        }
        return image.withRenderingMode(.alwaysTemplate)
    }
}
#endif

/// Strokes the bundled Font Awesome pin's glyph contours rather than filling them.
public struct FAOutlinePin: View {
    public var size: CGFloat
    public var color: Color
    public init(size: CGFloat = 13, color: Color = .secondary) { self.size = size; self.color = color }
    public var body: some View {
        OutlineGlyph(glyph: PinGlyph.path.map { Path($0) } ?? Path())
            .stroke(color, style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size).accessibilityHidden(true)
    }
}

@MainActor private enum PinGlyph {
    static let path: CGPath? = {
        FontAwesomeFontRegistration.registerFonts()
        let font = CTFontCreateWithName("FontAwesome6Free-Solid" as CFString, 100, nil)
        var character: UniChar = 0xf3c5
        var glyph: CGGlyph = 0
        guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1) else { return nil }
        return CTFontCreatePathForGlyph(font, glyph, nil)
    }()
}

private struct OutlineGlyph: Shape {
    let glyph: Path
    func path(in rect: CGRect) -> Path {
        let bounds = glyph.boundingRect
        guard bounds.width > 0, bounds.height > 0 else { return Path() }
        let scale = min((rect.width - 2) / bounds.width, (rect.height - 2) / bounds.height)
        let transform = CGAffineTransform(a: scale, b: 0, c: 0, d: -scale,
            tx: rect.midX - bounds.midX * scale, ty: rect.midY + bounds.midY * scale)
        return glyph.applying(transform)
    }
}
