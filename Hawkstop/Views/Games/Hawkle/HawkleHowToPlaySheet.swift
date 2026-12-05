import SwiftUI

/// Shown the first time someone opens Hawkle, and from the `?` button after that.
struct HawkleHowToPlaySheet: View {
    let close: () -> Void

    var body: some View {
        ScrollView {
            HawkleSheetCloseButton(action: close)
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("How To Play").font(.brand(size: 30, weight: .heavy))
                    Text("Guess the Hawkle in 6 tries.").font(.brand(size: 19, weight: .regular))
                }
                VStack(alignment: .leading, spacing: 8) {
                    bullet("Each guess must be a valid 5-letter word.")
                    bullet("The colour of the tiles will change to show how close your guess was to the word.")
                    bullet("Most answers have a Laurier twist.")
                }
                Text("Examples").font(.brand(size: 16, weight: .bold)).padding(.top, 4)
                example("HAWKS", highlight: 0, state: .correct, caption: "is in the word and in the correct spot.", row: 0)
                example("GEESE", highlight: 3, state: .present, caption: "is in the word but in the wrong spot.", row: 1)
                example("MUSIC", highlight: 1, state: .absent, caption: "is not in the word in any spot.", row: 2)
                Divider().overlay(HawkstopColors.sheetStroke).padding(.vertical, 4)
                Label {
                    Text("Win to earn up to 30 Hawkstop points and keep your Hawkle streak alive.")
                } icon: {
                    Image(systemName: "star.circle.fill").foregroundStyle(HawkstopColors.laurierGold)
                }
                .font(.brand(size: 15))
                Text("A new Hawkle drops every day at midnight.").font(.brand(size: 15))
            }
            .foregroundStyle(HawkstopColors.sheetInk)
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(HawkstopColors.sheet)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("•")
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.brand(size: 16))
    }

    private func example(_ word: String, highlight: Int, state: HawkleLetterState, caption: String, row: Int) -> some View {
        let letters = Array(word)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                ForEach(letters.indices, id: \.self) { i in
                    HawkleExampleTile(
                        letter: letters[i],
                        state: i == highlight ? state : .empty,
                        // Rows start one after another, tiles flip left to right within a row.
                        startDelay: 0.4 + Double(row) * 0.6 + Double(i) * 0.12
                    )
                }
            }
            .accessibilityHidden(true)
            (Text(String(letters[highlight])).bold() + Text(" " + caption)).font(.brand(size: 15))
        }
    }
}

/// An example tile that keeps flipping: over to show its colour, a pause, then back to blank, on a fixed
/// period so every tile on the sheet stays in step. With Reduce Motion it just shows its colour.
private struct HawkleExampleTile: View {
    let letter: Character
    let state: HawkleLetterState
    let startDelay: Double

    @State private var revealed = false
    @State private var angle = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let half = 0.22
    private static let period = 4.4

    private var shown: HawkleLetterState { reduceMotion || revealed ? state : .empty }

    var body: some View {
        Text(String(letter))
            .font(.brand(size: 22, weight: .bold))
            .foregroundStyle(HawklePalette.ink(shown))
            .frame(width: 40, height: 40)
            .background(HawklePalette.fill(shown), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay {
                if shown == .empty {
                    RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(HawklePalette.filledBorder, lineWidth: 2)
                }
            }
            .rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0), perspective: 0.4)
            .task(id: reduceMotion) {
                guard !reduceMotion else { return }
                try? await Task.sleep(for: .seconds(startDelay))
                while !Task.isCancelled {
                    await flip(to: true)
                    try? await Task.sleep(for: .seconds(Self.period / 2 - Self.half * 2))
                    await flip(to: false)
                    try? await Task.sleep(for: .seconds(Self.period / 2 - Self.half * 2))
                }
            }
    }

    private func flip(to reveal: Bool) async {
        withAnimation(.easeIn(duration: Self.half)) { angle = -90 }
        try? await Task.sleep(for: .seconds(Self.half))
        revealed = reveal
        withAnimation(.easeOut(duration: Self.half)) { angle = 0 }
        try? await Task.sleep(for: .seconds(Self.half))
    }
}

/// Top-trailing close button shared by the Hawkle sheets.
struct HawkleSheetCloseButton: View {
    let action: () -> Void
    var body: some View {
        HStack {
            Spacer()
            Button(action: action) {
                Image(systemName: "xmark").font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(HawkstopColors.sheetInk).frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .padding(.top, 16)
        .padding(.horizontal, 12)
    }
}
