import SwiftUI

/// A compact overview that expands in place when its text is tapped.
struct ExpandableOverviewText: View {
    let text: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded = false

    var body: some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { expanded.toggle() }
        } label: {
            Text(text)
                .font(.brand(.subheadline))
                .foregroundStyle(HawkstopColors.textSecondary)
                .multilineTextAlignment(.leading)
                .lineLimit(expanded ? nil : 4)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(text)
        .accessibilityValue(expanded ? "Expanded" : "Collapsed")
        .accessibilityHint(expanded ? "Double-tap to collapse overview" : "Double-tap to expand overview")
        .onChange(of: text) { _, _ in expanded = false }
    }
}
