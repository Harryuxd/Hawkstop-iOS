import SwiftUI
import UIKit

/// Hawkle colours: green for the right spot, yellow for the wrong spot, gray for not in the word.
enum HawklePalette {
    static let correct = HawkstopColors.dynamic(light: UIColor(Color(hex: 0x6AAA64)), dark: UIColor(Color(hex: 0x538D4E)))
    static let present = HawkstopColors.dynamic(light: UIColor(Color(hex: 0xC9B458)), dark: UIColor(Color(hex: 0xB59F3B)))
    static let absent = HawkstopColors.dynamic(light: UIColor(Color(hex: 0x787C84)), dark: UIColor(Color(hex: 0x3A3A3C)))
    static let emptyBorder = HawkstopColors.dynamic(light: UIColor(Color(hex: 0xD8D8DC)), dark: UIColor(Color(hex: 0x3A3A3C)))
    static let filledBorder = HawkstopColors.dynamic(light: UIColor(Color(hex: 0x8C8C94)), dark: UIColor(Color(hex: 0x6A6A70)))
    static let key = HawkstopColors.dynamic(light: UIColor(Color(hex: 0xDEDDE3)), dark: UIColor(Color(hex: 0x7C7C82)))

    static func fill(_ state: HawkleLetterState) -> Color {
        switch state {
        case .correct: correct
        case .present: present
        case .absent: absent
        case .empty: .clear
        }
    }

    static func ink(_ state: HawkleLetterState) -> Color {
        switch state {
        case .correct, .present, .absent: .white
        case .empty: HawkstopColors.sheetInk
        }
    }

    /// Seconds between one tile's flip starting and the next.
    static let flipStagger = 0.3
    static let flipHalf = 0.25
    /// How long a full row takes to reveal.
    static func rowRevealDuration(reduceMotion: Bool) -> Double {
        flipStagger * Double(HawkleGame.wordLength - 1) + (reduceMotion ? flipHalf : flipHalf * 2)
    }
}

struct HawkleRow: View {
    let letters: [Character]
    let states: [HawkleLetterState]
    let revealed: Bool
    let bouncing: Bool
    let shakeTrigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<HawkleGame.wordLength, id: \.self) { i in
                HawkleTile(
                    letter: i < letters.count ? letters[i] : nil,
                    state: i < states.count ? states[i] : .empty,
                    revealed: revealed,
                    bouncing: bouncing,
                    index: i
                )
            }
        }
        .keyframeAnimator(initialValue: 0.0, trigger: shakeTrigger) { [reduceMotion] content, x in
            content.offset(x: reduceMotion ? 0 : x)
        } keyframes: { _ in
            KeyframeTrack {
                for x in [-9.0, 9, -7, 7, -4, 4, 0] { LinearKeyframe(x, duration: 0.055) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        guard !letters.isEmpty else { return "Empty row" }
        guard revealed else { return String(letters) }
        return zip(letters, states).map { letter, state in
            let s = switch state {
            case .correct: "correct"
            case .present: "in the word, wrong spot"
            case .absent: "not in the word"
            case .empty: ""
            }
            return "\(letter) \(s)"
        }.joined(separator: ", ")
    }
}

struct HawkleTile: View {
    let letter: Character?
    let state: HawkleLetterState
    let revealed: Bool
    let bouncing: Bool
    let index: Int

    @State private var showsColor: Bool
    @State private var angle = 0.0
    @State private var scale = 1.0
    @State private var lift = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(letter: Character?, state: HawkleLetterState, revealed: Bool, bouncing: Bool, index: Int) {
        self.letter = letter
        self.state = state
        self.revealed = revealed
        self.bouncing = bouncing
        self.index = index
        // A board restored on open shows its colours straight away; only a newly submitted row flips.
        _showsColor = State(initialValue: revealed)
    }

    private var shownState: HawkleLetterState { showsColor ? state : .empty }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(HawklePalette.fill(shownState))
            if shownState == .empty {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(letter == nil ? HawklePalette.emptyBorder : HawklePalette.filledBorder, lineWidth: 2)
            }
            if let letter {
                Text(String(letter))
                    .font(.brand(size: 30, weight: .bold))
                    .foregroundStyle(HawklePalette.ink(shownState))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .scaleEffect(scale)
        .rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0), perspective: 0.4)
        .offset(y: lift)
        .onChange(of: letter) { old, new in
            guard old == nil, new != nil, !reduceMotion else { return }
            withAnimation(.easeOut(duration: 0.05)) { scale = 1.12 } completion: {
                withAnimation(.easeIn(duration: 0.08)) { scale = 1 }
            }
        }
        .onChange(of: revealed) { _, isRevealed in
            guard isRevealed else { showsColor = false; return }
            Task { await flip() }
        }
        .onChange(of: bouncing) { _, isBouncing in
            guard isBouncing, !reduceMotion else { return }
            Task { await bounce() }
        }
    }

    private func flip() async {
        try? await Task.sleep(for: .seconds(HawklePalette.flipStagger * Double(index)))
        if reduceMotion {
            withAnimation(.easeInOut(duration: HawklePalette.flipHalf)) { showsColor = true }
            return
        }
        withAnimation(.easeIn(duration: HawklePalette.flipHalf)) { angle = -90 }
        try? await Task.sleep(for: .seconds(HawklePalette.flipHalf))
        showsColor = true
        withAnimation(.easeOut(duration: HawklePalette.flipHalf)) { angle = 0 }
    }

    private func bounce() async {
        try? await Task.sleep(for: .seconds(0.1 * Double(index)))
        withAnimation(.easeOut(duration: 0.14)) { lift = -26 }
        try? await Task.sleep(for: .seconds(0.14))
        withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) { lift = 0 }
    }
}
