import Foundation

/// How a guessed letter compares with the answer. Ordered so a higher value is better news, which the keyboard uses
/// to keep the best state it has seen for each letter.
enum HawkleLetterState: Int, Codable, Comparable, Sendable {
    case empty = 0, absent, present, correct
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

enum HawkleGame {
    static let wordLength = 5
    static let maxGuesses = 6

    /// Scores a guess in two passes so repeated letters are coloured like the answer actually has them:
    /// exact matches claim their letter first, then the remaining letters are "present" only while the answer
    /// still has an unclaimed copy.
    static func evaluate(guess: String, answer: String) -> [HawkleLetterState] {
        let g = Array(guess.uppercased()), a = Array(answer.uppercased())
        guard g.count == a.count else { return Array(repeating: .absent, count: g.count) }
        var result = Array(repeating: HawkleLetterState.absent, count: g.count)
        var remaining: [Character: Int] = [:]
        for i in a.indices {
            if g[i] == a[i] { result[i] = .correct } else { remaining[a[i], default: 0] += 1 }
        }
        for i in g.indices where result[i] != .correct {
            if let left = remaining[g[i]], left > 0 {
                result[i] = .present
                remaining[g[i]] = left - 1
            }
        }
        return result
    }

    /// The best state seen for each letter across the scored guesses.
    static func keyboardStates(guesses: [String], answer: String) -> [Character: HawkleLetterState] {
        var states: [Character: HawkleLetterState] = [:]
        for guess in guesses {
            for (letter, state) in zip(Array(guess.uppercased()), evaluate(guess: guess, answer: answer)) {
                states[letter] = max(states[letter] ?? .empty, state)
            }
        }
        return states
    }

    /// Points for a win on the given guess (1...6): 30, 25, 20, 15, 10, 5.
    static func points(forGuessCount count: Int) -> Int {
        guard (1...maxGuesses).contains(count) else { return 0 }
        return 35 - count * 5
    }

    /// The toast shown after a win, by guess count.
    static func praise(forGuessCount count: Int) -> String {
        switch count {
        case 1: "Legendary!"
        case 2: "Soaring!"
        case 3: "Talons out!"
        case 4: "Golden!"
        case 5: "Nice swoop"
        default: "Phew!"
        }
    }

    /// The emoji grid for sharing: green for correct, yellow for present, black for absent.
    static func shareGrid(guesses: [String], answer: String) -> String {
        guesses.map { guess in
            evaluate(guess: guess, answer: answer).map { state -> String in
                switch state {
                case .correct: "🟩"
                case .present: "🟨"
                default: "⬛"
                }
            }.joined()
        }.joined(separator: "\n")
    }
}
