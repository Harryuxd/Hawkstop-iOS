import SwiftUI
import UIKit
import HawkstopKit

public enum HawkstopColors {
    // Official Wilfrid Laurier University brand colors
    public static let laurierPurple = Color(hex: 0x330072)
    /// Lighter Laurier purple, the one used for the team mark. Accents use this; the home header stays the primary purple.
    public static let laurierPurpleLight = Color(hex: 0x4B1B9C)
    public static let laurierGold = Color(hex: 0xF2A900)
    public static let laurierRed = Color(hex: 0xEE2737)

    // Secondary university accent colors
    public static let violet = Color(hex: 0xA05EB5)
    public static let orange = Color(hex: 0xE87722)
    public static let skyBlue = Color(hex: 0x00A3E0)
    public static let olive = Color(hex: 0x8F993E)

    /// Students’ Union brand blue, used for its follow controls and posterless events.
    public static let studentsUnion = Color(hex: 0x25358D)

    // Mode-specific constants
    public static let backgroundDark = Color(hex: 0x0A0A0C)
    public static let backgroundLight = Color(hex: 0xFFFFFF)

    /// A light/dark pair. Build trait-resolved colours here rather than inside a view: SwiftUI resolves them off the
    /// main thread while animating, and a provider closure inheriting a view's main-actor isolation traps there.
    public static func dynamic(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }

    // Dynamic semantic colors adapting to Light and Dark mode
    public static var background: Color {
        Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(Color(hex: 0x0A0A0C))
                : UIColor(Color(hex: 0xFFFFFF))
        })
    }

    public static var cardBackground: Color {
        Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(Color(hex: 0x14141A))
                : UIColor(Color(hex: 0xF8F9FC))
        })
    }

    public static var cardStroke: Color {
        Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor.white.withAlphaComponent(0.10)
                : UIColor.black.withAlphaComponent(0.08)
        })
    }

    public static var textPrimary: Color {
        Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor.white
                : UIColor(Color(hex: 0x111116))
        })
    }

    public static var textSecondary: Color {
        Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor.white.withAlphaComponent(0.65)
                : UIColor(Color(hex: 0x6E6E7A))
        })
    }

    /// Laurier purple disappears on dark surfaces, so controls and icons switch to gold in dark mode.
    public static var accent: Color {
        Color(uiColor: UIColor { trait in
            UIColor(trait.userInterfaceStyle == .dark ? laurierGold : laurierPurpleLight)
        })
    }

    public static var pillBackground: Color {
        Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor.white.withAlphaComponent(0.08)
                : UIColor.black.withAlphaComponent(0.05)
        })
    }

    public static var divider: Color {
        Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor.white.withAlphaComponent(0.12)
                : UIColor.black.withAlphaComponent(0.08)
        })
    }
}

extension Color {
    public init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255,
                  green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, opacity: 1)
    }
}

extension EventCategory {
    public var tint: Color {
        switch self {
        case .academic, .campus: HawkstopColors.laurierGold
        case .arts, .music: HawkstopColors.violet
        case .athletics, .social: HawkstopColors.laurierRed
        case .workshops, .hobbies: HawkstopColors.orange
        case .technology: HawkstopColors.skyBlue
        case .wellness: HawkstopColors.olive
        }
    }

    public var faIcon: FontAwesomeIcon {
        switch self {
        case .academic: .graduationCap
        case .arts: .palette
        case .athletics: .personRunning
        case .social: .users
        case .workshops: .briefcase
        case .hobbies: .gamepad
        case .campus: .building
        case .music: .music
        case .technology: .laptopCode
        case .wellness: .heartPulse
        }
    }
}
