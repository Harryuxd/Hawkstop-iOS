import SwiftUI
import HawkstopKit

/// A big tappable answer card with a one-line description, Brilliant style.
struct OnboardingChoiceCard: View {
    let title: String
    let detail: String
    var icon: FontAwesomeIcon? = nil
    let isSelected: Bool
    let action: () -> Void

    private var ink: Color { isSelected ? HawkstopColors.laurierPurple : .white }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                if let icon {
                    FAIcon(icon, size: 18, color: isSelected ? HawkstopColors.laurierPurple : HawkstopColors.laurierGold)
                        .frame(width: 44, height: 44)
                        .background(isSelected ? HawkstopColors.laurierGold : .white.opacity(0.1), in: Circle())
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.appFont(size: 17, weight: .bold, relativeTo: .headline))
                    Text(detail).font(.appFont(size: 14, weight: .medium, relativeTo: .subheadline))
                        .foregroundStyle(ink.opacity(0.72))
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(isSelected ? HawkstopColors.laurierPurple : .white.opacity(0.35))
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 16).padding(.vertical, 14)
            .background(isSelected ? .white : .white.opacity(0.07),
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(.white.opacity(isSelected ? 1 : 0.12), lineWidth: 1)
            }
            .animation(.easeOut(duration: 0.15), value: isSelected)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(OnboardingPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title). \(detail)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// A rounded chip for interests.
struct OnboardingChip: View {
    let title: String
    var icon: FontAwesomeIcon? = nil
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if isSelected || icon != nil {
                    FAIcon(isSelected ? .check : icon!, size: 13)
                } else {
                    Text("+").font(.appFont(size: 15, weight: .bold, relativeTo: .subheadline))
                }
                Text(title).font(.appFont(size: 15, weight: .semibold, relativeTo: .subheadline)).lineLimit(1)
            }
            .foregroundStyle(isSelected ? HawkstopColors.laurierPurple : .white)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(isSelected ? HawkstopColors.laurierGold : .white.opacity(0.08), in: Capsule())
            .overlay { Capsule().strokeBorder(isSelected ? .clear : .white.opacity(0.18), lineWidth: 1) }
            .contentShape(Capsule())
        }
        .buttonStyle(OnboardingPressStyle())
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// An organizer to follow: its logo, then its name. Selected organizers turn gold with a check on the logo.
struct OnboardingOrganizerChip: View {
    let profile: OrganizerProfile
    let event: CampusEvent?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                OrganizerMark(profile: profile, event: event, size: 30)
                    .overlay(alignment: .bottomTrailing) {
                        if isSelected {
                            FAIcon(.check, size: 8, color: .white)
                                .frame(width: 15, height: 15)
                                .background(HawkstopColors.laurierPurple, in: Circle())
                                .overlay { Circle().strokeBorder(HawkstopColors.laurierGold, lineWidth: 1.5) }
                                .offset(x: 3, y: 3)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                Text(profile.organizer.name)
                    .font(.appFont(size: 15, weight: .semibold, relativeTo: .subheadline))
                    .lineLimit(1)
                    .frame(maxWidth: 220, alignment: .leading)
                    .fixedSize()
            }
            .foregroundStyle(isSelected ? HawkstopColors.laurierPurple : .white)
            .padding(.leading, 5).padding(.trailing, 14).padding(.vertical, 5)
            .background(isSelected ? HawkstopColors.laurierGold : .white.opacity(0.08), in: Capsule())
            .overlay { Capsule().strokeBorder(isSelected ? .clear : .white.opacity(0.18), lineWidth: 1) }
            .animation(.easeOut(duration: 0.15), value: isSelected)
            .contentShape(Capsule())
        }
        .buttonStyle(OnboardingPressStyle())
        .accessibilityLabel(profile.organizer.name)
        .accessibilityHint(isSelected ? "Following" : "Double-tap to follow")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// Chips dealt across up to four rows that scroll sideways together, so a long list stays a few rows tall.
struct OnboardingChipCloud<Item: Identifiable, Chip: View>: View {
    let items: [Item]
    @ViewBuilder let chip: (Item) -> Chip

    var body: some View {
        ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(OrganizerSuggestions.rows(items).enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 8) { ForEach(row) { chip($0) } }
                }
            }
            .padding(.horizontal, 24)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }
}

struct OnboardingPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

/// The gold call to action pinned under each step.
struct OnboardingPrimaryButton: View {
    let title: String
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.brand(size: 17, weight: .heavy)).frame(maxWidth: .infinity)
                .foregroundStyle(HawkstopColors.laurierPurple)
        }
        .buttonStyle(SizedGlassButtonStyle(height: 56, cornerRadius: 28, tint: HawkstopColors.laurierGold, prominent: true))
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
    }
}

struct OnboardingSecondaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.appFont(size: 16, weight: .bold, relativeTo: .headline))
                .foregroundStyle(.white.opacity(0.85))
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Step title and subtitle, left-aligned like Brilliant's question screens.
struct OnboardingHeading: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.brand(size: 28, weight: .heavy))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle).font(.appFont(size: 16, weight: .medium, relativeTo: .body))
                    .foregroundStyle(.white.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct OnboardingProgressBar: View {
    let progress: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.15))
                Capsule().fill(HawkstopColors.laurierGold)
                    .frame(width: max(10, geometry.size.width * progress))
            }
        }
        .frame(height: 8)
        .animation(.spring(duration: 0.4), value: progress)
        .accessibilityElement()
        .accessibilityLabel("Setup progress")
        .accessibilityValue("\(Int((progress * 100).rounded())) percent")
    }
}
