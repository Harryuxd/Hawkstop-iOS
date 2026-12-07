import Foundation
import Observation

/// Today's Hawkle board and the player's stats, saved to `ApplicationSupport/Hawkstop/hawkle.json`.
@MainActor @Observable
final class HawkleStore {
    static let shared = HawkleStore()

    enum Status: String, Codable { case playing, won, lost }

    enum SubmitResult: Equatable {
        case tooShort, notInList, accepted(Status)
    }

    struct Stats: Codable, Equatable {
        var played = 0
        var wins = 0
        var currentStreak = 0
        var maxStreak = 0
        /// Wins by guess count; index 0 is a first-guess win.
        var distribution = Array(repeating: 0, count: HawkleGame.maxGuesses)
        var lastWonDay: Int?
        var winPercent: Int { played == 0 ? 0 : Int((Double(wins) / Double(played) * 100).rounded()) }
    }

    private struct Payload: Codable {
        var day: Int
        var guesses: [String]
        var status: Status
        var stats: Stats
        var awardedDay: Int?
    }

    private(set) var day: Int
    private(set) var guesses: [String] = []
    private(set) var status: Status = .playing
    private(set) var stats = Stats()
    private var awardedDay: Int?

    var answer: HawkleAnswer { HawkleWords.answer(forDay: day) }
    var puzzleNumber: Int { day + 1 }
    var isComplete: Bool { status != .playing }

    /// The streak as it stands today: it lapses once a day goes by without a win.
    var liveStreak: Int {
        guard let last = stats.lastWonDay, HawkleWords.dayIndex() - last <= 1 else { return 0 }
        return stats.currentStreak
    }

    private var storageURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Hawkstop").appendingPathComponent("hawkle.json")
    }

    init() {
        day = HawkleWords.dayIndex()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("HawkleReset") { try? FileManager.default.removeItem(at: storageURL) }
        #endif
        load()
        rollOverIfNeeded()
    }

    /// Starts a fresh board when the Toronto day has changed since the last save.
    func rollOverIfNeeded() {
        let today = HawkleWords.dayIndex()
        guard today != day else { return }
        day = today
        guesses = []
        status = .playing
        save()
    }

    func submit(_ guess: String) -> SubmitResult {
        rollOverIfNeeded()
        guard status == .playing else { return .accepted(status) }
        let word = guess.uppercased()
        guard word.count == HawkleGame.wordLength else { return .tooShort }
        guard HawkleWords.isValid(word) else { return .notInList }
        guesses.append(word)
        if word == answer.word {
            finish(won: true)
        } else if guesses.count >= HawkleGame.maxGuesses {
            finish(won: false)
        }
        save()
        if isComplete {
            // Drops today's "new Hawkle" alert if it hasn't fired yet. Permission is asked later, once the
            // results sheet closes, so the prompt never lands on top of the win.
            Task { await HawkleNotifications.reschedule() }
        }
        return .accepted(status)
    }

    private func finish(won: Bool) {
        status = won ? .won : .lost
        stats.played += 1
        if won {
            stats.wins += 1
            stats.distribution[guesses.count - 1] += 1
            stats.currentStreak = stats.lastWonDay == day - 1 ? stats.currentStreak + 1 : 1
            stats.maxStreak = max(stats.maxStreak, stats.currentStreak)
            stats.lastWonDay = day
        } else {
            stats.currentStreak = 0
        }
        guard awardedDay != day else { return }
        awardedDay = day
        if won {
            StreakStore.shared.addPoints(
                amount: HawkleGame.points(forGuessCount: guesses.count),
                title: "Hawkle #\(puzzleNumber) in \(guesses.count)",
                type: .dailyGame
            )
        }
    }

    // MARK: - Persistence

    private func save() {
        do {
            try FileManager.default.createDirectory(at: storageURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let payload = Payload(day: day, guesses: guesses, status: status, stats: stats, awardedDay: awardedDay)
            try JSONEncoder().encode(payload).write(to: storageURL, options: .atomic)
        } catch {
            print("Failed to save Hawkle data: \(error)")
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: storageURL),
              let payload = try? JSONDecoder().decode(Payload.self, from: data) else { return }
        day = payload.day
        guesses = payload.guesses
        status = payload.status
        stats = payload.stats
        awardedDay = payload.awardedDay
    }
}
