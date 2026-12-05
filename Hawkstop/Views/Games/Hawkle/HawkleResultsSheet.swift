import SwiftUI

/// Stats, today's answer once the game is over, and a countdown to the next word.
struct HawkleResultsSheet: View {
    let store: HawkleStore
    let close: () -> Void
    /// True when the sheet opens straight after a win, so confetti plays once rather than every time stats are opened.
    /// A binding so the sheet reads the live value; a plain Bool gets captured stale by the sheet's content closure.
    var celebrate: Binding<Bool> = .constant(false)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var stats: HawkleStore.Stats { store.stats }

    var body: some View {
        ScrollView {
            HawkleSheetCloseButton(action: close)
            VStack(spacing: 24) {
                if store.isComplete { outcome }
                statsRow
                distribution
                if store.isComplete { footer }
            }
            .foregroundStyle(HawkstopColors.sheetInk)
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .overlay {
            if celebrate.wrappedValue, store.status == .won, !reduceMotion {
                HawkleConfetti().ignoresSafeArea()
            }
        }
        .background(HawkstopColors.sheet)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }

    // MARK: - Sections

    private var outcome: some View {
        VStack(spacing: 12) {
            if store.status == .won {
                // Same coin, number and "pts" as the Rewards sheet.
                let earned = HawkleGame.points(forGuessCount: store.guesses.count)
                HStack(alignment: .center, spacing: 6) {
                    HawkCoin(size: 22, relativeTo: .title3)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("+\(earned)")
                            .font(.brand(size: 22, weight: .heavy))
                            .monospacedDigit()
                        Text("pts")
                            .font(.openSans(size: 13, weight: .bold, relativeTo: .callout))
                            .foregroundStyle(HawkstopColors.sheetMeta)
                    }
                }
                .foregroundStyle(HawkstopColors.sheetInk)
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(HawkstopColors.sheetPill, in: Capsule())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Earned \(earned) Hawk Points")
            }
            Text(store.status == .won ? HawkleGame.praise(forGuessCount: store.guesses.count) : "Next time!")
                .font(.brand(size: 30, weight: .heavy))
            HStack(spacing: 4) {
                ForEach(Array(store.answer.word.enumerated()), id: \.offset) { _, letter in
                    Text(String(letter))
                        .font(.brand(size: 22, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(store.status == .won ? HawklePalette.correct : HawklePalette.absent,
                                    in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("The word was \(store.answer.word)")
            if let blurb = store.answer.blurb {
                Text(blurb).font(.brand(size: 15)).foregroundStyle(HawkstopColors.sheetMeta).multilineTextAlignment(.center)
            }
        }
    }

    private var statsRow: some View {
        VStack(spacing: 12) {
            Text("Statistics").font(.brand(size: 16, weight: .bold)).frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .top, spacing: 0) {
                stat("\(stats.played)", "Played")
                stat("\(stats.winPercent)", "Win %")
                stat("\(store.liveStreak)", "Current\nStreak")
                stat("\(stats.maxStreak)", "Max\nStreak")
            }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.brand(size: 32, weight: .regular)).monospacedDigit()
            Text(label).font(.brand(size: 12)).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var distribution: some View {
        let peak = max(stats.distribution.max() ?? 0, 1)
        let todays = store.status == .won ? store.guesses.count - 1 : nil
        return VStack(alignment: .leading, spacing: 6) {
            Text("Guess Distribution").font(.brand(size: 16, weight: .bold)).padding(.bottom, 4)
            ForEach(0..<HawkleGame.maxGuesses, id: \.self) { i in
                let count = stats.distribution[i]
                HStack(spacing: 6) {
                    Text("\(i + 1)").font(.brand(size: 14, weight: .semibold)).frame(width: 12)
                    GeometryReader { proxy in
                        let width = max(24, proxy.size.width * CGFloat(count) / CGFloat(peak))
                        Text("\(count)")
                            .font(.brand(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.trailing, 8)
                            .frame(width: width, height: 22, alignment: .trailing)
                            .background(i == todays ? HawklePalette.correct : HawklePalette.absent)
                    }
                    .frame(height: 22)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(i + 1) guesses: \(count) \(count == 1 ? "win" : "wins")")
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 20) {
            VStack(spacing: 2) {
                Text("Next Hawkle").font(.brand(size: 13, weight: .bold))
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(countdown(from: context.date))
                        .font(.brand(size: 22, weight: .semibold)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .frame(maxWidth: .infinity)
            // Same size and glass style as "Share My Streak" on the streak celebration.
            ShareLink(item: shareText) {
                Label("Share", systemImage: "square.and.arrow.up")
                    .font(.brand(size: 17, weight: .bold)).frame(maxWidth: .infinity)
                    .foregroundStyle(.white)
            }
            .buttonStyle(SizedGlassButtonStyle(height: 56, cornerRadius: 28, tint: HawklePalette.correct, prominent: true))
        }
    }

    private var shareText: String {
        let score = store.status == .won ? "\(store.guesses.count)" : "X"
        let grid = HawkleGame.shareGrid(guesses: store.guesses, answer: store.answer.word)
        return "Hawkle #\(store.puzzleNumber) \(score)/\(HawkleGame.maxGuesses) 🦅\n\n\(grid)"
    }

    private func countdown(from now: Date) -> String {
        let remaining = max(0, Int(HawkleWords.nextReset(after: now).timeIntervalSince(now)))
        let hours = remaining / 3600, minutes = remaining % 3600 / 60, seconds = remaining % 60
        return hours > 0 ? "\(hours)h \(minutes)min \(seconds)s" : "\(minutes)min \(seconds)s"
    }
}
