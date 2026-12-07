import SwiftUI

struct HawkleKeyboard: View {
    let states: [Character: HawkleLetterState]
    let onLetter: (Character) -> Void
    let onEnter: () -> Void
    let onDelete: () -> Void

    private static let rows: [[Character]] = [Array("QWERTYUIOP"), Array("ASDFGHJKL"), Array("ZXCVBNM")]
    private let spacing: CGFloat = 6

    var body: some View {
        GeometryReader { proxy in
            let keyWidth = (proxy.size.width - spacing * 9) / 10
            VStack(spacing: 8) {
                row(Self.rows[0], keyWidth: keyWidth)
                row(Self.rows[1], keyWidth: keyWidth)
                HStack(spacing: spacing) {
                    actionKey(width: keyWidth * 1.5 + spacing / 2, label: "ENTER", accessibility: "Enter", action: onEnter)
                    ForEach(Self.rows[2], id: \.self) { letterKey($0, width: keyWidth) }
                    actionKey(width: keyWidth * 1.5 + spacing / 2, systemImage: "delete.left", accessibility: "Delete", action: onDelete)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .frame(height: 56 * 3 + 16)
    }

    private func row(_ letters: [Character], keyWidth: CGFloat) -> some View {
        HStack(spacing: spacing) {
            ForEach(letters, id: \.self) { letterKey($0, width: keyWidth) }
        }
    }

    private func letterKey(_ letter: Character, width: CGFloat) -> some View {
        let state = states[letter] ?? .empty
        return Button { onLetter(letter) } label: {
            Text(String(letter))
                .font(.brand(size: 19, weight: .bold))
                .foregroundStyle(state == .empty ? HawkstopColors.sheetInk : HawklePalette.ink(state))
                .frame(width: width, height: 56)
                .background(state == .empty ? HawklePalette.key : HawklePalette.fill(state),
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .animation(.easeInOut(duration: 0.2), value: state)
        }
        .buttonStyle(HawkleKeyStyle())
        .accessibilityLabel(accessibilityLabel(letter, state))
    }

    private func actionKey(width: CGFloat, label: String? = nil, systemImage: String? = nil, accessibility: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let label { Text(label).font(.brand(size: 13, weight: .bold)) }
                if let systemImage { Image(systemName: systemImage).font(.system(size: 20, weight: .medium)) }
            }
            .foregroundStyle(HawkstopColors.sheetInk)
            .frame(width: width, height: 56)
            .background(HawklePalette.key, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(HawkleKeyStyle())
        .accessibilityLabel(accessibility)
    }

    private func accessibilityLabel(_ letter: Character, _ state: HawkleLetterState) -> String {
        switch state {
        case .correct: "\(letter), correct"
        case .present: "\(letter), in the word"
        case .absent: "\(letter), not in the word"
        case .empty: String(letter)
        }
    }
}

private struct HawkleKeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}
