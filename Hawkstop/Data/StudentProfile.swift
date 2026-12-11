import Foundation
import Observation
import HawkstopKit

/// `@AppStorage` keys for onboarding and the student's self-description. Nothing here leaves the device.
enum StudentProfileKeys {
    static let studentTypes = "studentTypes"
    static let studentProgram = "studentProgram"
    static let studentCampus = "studentCampus"
    static let onboardingCompleted = "onboardingCompleted"
    /// Set once on the first launch with onboarding: true for new installs, false for students who were already here.
    static let onboardingEligible = "onboardingEligible"
    static let onboardingVariant = "onboardingVariant"
    static let personalizeCardDismissed = "personalizeCardDismissed"

    /// Must run before the points explainer can be dismissed, so students from before onboarding keep their Home as is.
    static func recordEligibility(_ defaults: UserDefaults = .standard) {
        guard defaults.object(forKey: onboardingEligible) == nil else { return }
        defaults.set(!defaults.bool(forKey: "pointsIntroSeen"), forKey: onboardingEligible)
    }
}

/// The two ways of picking interests. Release builds always use chips until one is chosen.
enum InterestVariant: String, CaseIterable, Identifiable {
    case chips = "Chips", swipe = "Swipe"
    var id: Self { self }

    static var current: InterestVariant {
        #if DEBUG
        InterestVariant(rawValue: UserDefaults.standard.string(forKey: StudentProfileKeys.onboardingVariant) ?? "") ?? .chips
        #else
        .chips
        #endif
    }
}

/// Whether onboarding is on screen. Settings and the Home card ask for it here; `RootTabView` presents it.
@MainActor @Observable
final class OnboardingRouter {
    static let shared = OnboardingRouter()
    var isPresented = false
}
