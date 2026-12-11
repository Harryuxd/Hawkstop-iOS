import SwiftUI
import HawkstopKit

/// Interests as grouped chips (variant A), plus groups to follow suggested from the student's answers.
struct InterestChipsStep: View {
    @Binding var interests: Set<EventCategory>
    @Binding var follows: Set<String>
    let suggestions: [OrganizerProfile]
    let onPick: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            ForEach(InterestGroup.all) { group in
                VStack(alignment: .leading, spacing: 10) {
                    Text(group.title).font(.appFont(size: 15, weight: .bold, relativeTo: .subheadline))
                        .foregroundStyle(HawkstopColors.laurierGold)
                        .accessibilityAddTraits(.isHeader)
                    TagFlowLayout(spacing: 8) {
                        ForEach(group.categories) { category in
                            OnboardingChip(title: category.rawValue, symbol: category.symbol, isSelected: interests.contains(category)) {
                                if interests.remove(category) == nil { interests.insert(category) }
                                onPick()
                            }
                        }
                    }
                }
            }
            if !suggestions.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Groups for you").font(.appFont(size: 15, weight: .bold, relativeTo: .subheadline))
                        .foregroundStyle(HawkstopColors.laurierGold)
                        .accessibilityAddTraits(.isHeader)
                    Text("Follow to see their events first.").font(.appFont(size: 14, weight: .medium, relativeTo: .subheadline))
                        .foregroundStyle(.white.opacity(0.7))
                    TagFlowLayout(spacing: 8) {
                        ForEach(suggestions) { profile in
                            OnboardingChip(title: profile.organizer.name, isSelected: follows.contains(profile.id)) {
                                if follows.remove(profile.id) == nil { follows.insert(profile.id) }
                                onPick()
                            }
                        }
                    }
                }
            }
        }
    }
}
