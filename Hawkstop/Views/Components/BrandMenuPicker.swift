import SwiftUI

/// A menu picker row whose current value is drawn in Allo. A plain menu-style `Picker` draws its value with the
/// system font, ignoring the environment font.
struct BrandMenuPicker<Value: Hashable, Label: View>: View {
    @Binding var selection: Value
    let options: [(value: Value, title: String)]
    /// An SF Symbol shown beside each option inside the menu.
    var symbol: ((Value) -> String)? = nil
    @ViewBuilder let label: () -> Label

    var body: some View {
        Menu {
            Picker(selection: $selection) {
                ForEach(options, id: \.value) { option in
                    if let symbol { SwiftUI.Label(option.title, systemImage: symbol(option.value)).tag(option.value) } else { Text(option.title).tag(option.value) }
                }
            } label: { EmptyView() }
        } label: {
            LabeledContent {
                HStack(spacing: 5) {
                    Text(options.first { $0.value == selection }?.title ?? "")
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(.secondary)
            } label: {
                label().foregroundStyle(HawkstopColors.textPrimary)
            }
        }
    }
}
