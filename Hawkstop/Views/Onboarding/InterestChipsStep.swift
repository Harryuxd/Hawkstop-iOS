import SwiftUI
import HawkstopKit

/// Interests as grouped chips (variant A).
struct InterestChipsStep: View {
    @Binding var interests: Set<EventCategory>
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
                            OnboardingChip(title: category.rawValue, icon: category.faIcon, isSelected: interests.contains(category)) {
                                if interests.remove(category) == nil { interests.insert(category) }
                                onPick()
                            }
                        }
                    }
                }
            }
        }
    }
}
