import SwiftUI

/// Hawkle: guess the day's Laurier five-letter word in six tries.
struct HawkleView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("hawkleIntroSeen") private var introSeen = false
    @State private var store = HawkleStore.shared

    @State private var current = ""
    /// Rows whose tiles show their colours. A new row flips the moment it's added here.
    @State private var revealedRows = HawkleStore.shared.guesses.count
    /// Rows the keyboard has taken colours from; this trails `revealedRows` until the flip finishes.
    @State private var keyboardRows = HawkleStore.shared.guesses.count
    @State private var locked = false
    @State private var shakeTrigger = 0
    @State private var bounceRow: Int?
    @State private var toast: String?
    @State private var showHowTo = false
    @State private var showResults = false
    /// Set when the results sheet opens straight after a win, so it plays confetti that one time.
    @State private var celebrateWin = false

    @State private var keyFeedback = 0
    @State private var errorFeedback = 0
    @State private var successFeedback = 0

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(HawkstopColors.sheetStroke)
            board
                .frame(maxHeight: .infinity)
                .overlay(alignment: .top) { toastView }
            HawkleKeyboard(states: keyboardStates, onLetter: type, onEnter: enter, onDelete: delete)
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
        }
        .background(HawkstopColors.sheet.ignoresSafeArea())
        .sensoryFeedback(.selection, trigger: keyFeedback)
        .sensoryFeedback(.error, trigger: errorFeedback)
        .sensoryFeedback(.success, trigger: successFeedback)
        .sheet(isPresented: $showHowTo, onDismiss: { introSeen = true }) {
            HawkleHowToPlaySheet { showHowTo = false }
        }
        .sheet(isPresented: $showResults, onDismiss: {
            celebrateWin = false
            // After a finished game is when "tell me when the next one's out" makes sense; iOS only asks once.
            if store.isComplete { Task { await HawkleNotifications.requestPermissionAndReschedule() } }
        }) {
            HawkleResultsSheet(store: store, close: { showResults = false }, celebrate: $celebrateWin)
        }
        .task {
            if !introSeen {
                showHowTo = true
            } else if store.isComplete {
                try? await Task.sleep(for: .seconds(0.4))
                showResults = true
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.rollOverIfNeeded() }
        }
        .onChange(of: store.day) { _, _ in
            current = ""
            revealedRows = store.guesses.count
            keyboardRows = store.guesses.count
            bounceRow = nil
        }
    }

    // MARK: - Header

    private var header: some View {
        // The title sits in its own layer so it stays centred even though the two sides hold different
        // numbers of buttons.
        ZStack {
            VStack(spacing: 0) {
                Text("Hawkle").font(.brand(size: 24, weight: .heavy)).foregroundStyle(HawkstopColors.sheetInk)
                Text("#\(store.puzzleNumber)").font(.brand(size: 12, weight: .semibold)).foregroundStyle(HawkstopColors.sheetMeta)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            HStack(spacing: 4) {
                iconButton("xmark", label: "Close") { dismiss() }
                Spacer()
                iconButton("questionmark.circle", label: "How to play") { showHowTo = true }
                iconButton("chart.bar.xaxis", label: "Statistics") { showResults = true }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    private func iconButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(HawkstopColors.sheetInk)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: - Board

    private var board: some View {
        VStack(spacing: 6) {
            ForEach(0..<HawkleGame.maxGuesses, id: \.self) { row in
                let content = rowContent(row)
                HawkleRow(
                    letters: content.letters,
                    states: content.states,
                    revealed: row < revealedRows,
                    bouncing: bounceRow == row,
                    shakeTrigger: row == store.guesses.count ? shakeTrigger : 0
                )
            }
        }
        .frame(maxWidth: 330)
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
    }

    private func rowContent(_ row: Int) -> (letters: [Character], states: [HawkleLetterState]) {
        if row < store.guesses.count {
            let guess = store.guesses[row]
            return (Array(guess), HawkleGame.evaluate(guess: guess, answer: store.answer.word))
        }
        if row == store.guesses.count, !store.isComplete {
            return (Array(current), [])
        }
        return ([], [])
    }

    private var keyboardStates: [Character: HawkleLetterState] {
        HawkleGame.keyboardStates(guesses: Array(store.guesses.prefix(keyboardRows)), answer: store.answer.word)
    }

    @ViewBuilder private var toastView: some View {
        if let toast {
            Text(toast)
                .font(.brand(size: 15, weight: .bold))
                .foregroundStyle(HawkstopColors.sheetInkInverse)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(HawkstopColors.sheetInk, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .padding(.top, 4)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
                .accessibilityAddTraits(.updatesFrequently)
        }
    }

    // MARK: - Input

    private var acceptingInput: Bool { !locked && store.status == .playing }

    private func type(_ letter: Character) {
        guard acceptingInput, current.count < HawkleGame.wordLength else { return }
        current.append(letter)
        keyFeedback += 1
    }

    private func delete() {
        guard acceptingInput, !current.isEmpty else { return }
        current.removeLast()
        keyFeedback += 1
    }

    private func enter() {
        guard acceptingInput else { return }
        switch store.submit(current) {
        case .tooShort: reject("Not enough letters")
        case .notInList: reject("Not in word list")
        case .accepted(let status): reveal(status)
        }
    }

    private func reject(_ message: String) {
        shakeTrigger += 1
        errorFeedback += 1
        showToast(message)
    }

    private func reveal(_ status: HawkleStore.Status) {
        let row = store.guesses.count - 1
        current = ""
        locked = true
        revealedRows = store.guesses.count
        Task {
            try? await Task.sleep(for: .seconds(HawklePalette.rowRevealDuration(reduceMotion: reduceMotion)))
            keyboardRows = store.guesses.count
            locked = false
            switch status {
            case .won:
                bounceRow = row
                successFeedback += 1
                showToast(HawkleGame.praise(forGuessCount: store.guesses.count), for: 1.8)
                try? await Task.sleep(for: .seconds(1.9))
                celebrateWin = true
                showResults = true
            case .lost:
                errorFeedback += 1
                showToast(store.answer.word, for: 2.4)
                try? await Task.sleep(for: .seconds(2.2))
                showResults = true
            case .playing:
                break
            }
        }
    }

    private func showToast(_ message: String, for seconds: Double = 1.3) {
        withAnimation(.easeOut(duration: 0.15)) { toast = message }
        UIAccessibility.post(notification: .announcement, argument: message)
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            if toast == message { withAnimation(.easeIn(duration: 0.25)) { toast = nil } }
        }
    }
}
