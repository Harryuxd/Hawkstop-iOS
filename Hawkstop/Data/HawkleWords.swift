import Foundation

struct HawkleAnswer: Sendable {
    let word: String
    /// One line shown on the results sheet tying the word back to Laurier.
    let blurb: String?
}

/// Today's Hawkle word and the list of guesses the game accepts.
enum HawkleWords {
    /// Day 1 of Hawkle. Puzzle numbers count from here.
    static let launchDay = DateComponents(calendar: torontoCalendar, year: 2026, month: 12, day: 5).date!

    static let torontoCalendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/Toronto")!
        return cal
    }()

    private static func a(_ word: String, _ blurb: String? = nil) -> HawkleAnswer { HawkleAnswer(word: word, blurb: blurb) }

    /// Laurier answers: every word should mean something to a Laurier student, with a one-line reason why.
    /// Names checked against wlu.ca and yourstudentsunion.ca. Add more here; the cycle repeats once it runs out.
    static let answers: [HawkleAnswer] = [
        // Golden Hawks
        a("HAWKS", "Go Golden Hawks!"),
        a("TALON", "Every Golden Hawk's best accessory."),
        a("YATES", "The Yates Cup crowns Ontario's university football champion."),
        a("RIVAL", "Laurier and Waterloo: neighbours, and rivals, along University Avenue."),
        // Waterloo campus
        a("WILFS", "Wilf's, the Students' Union restaurant in the Fred Nichols Campus Centre."),
        a("EULER", "Euler Residence, one of the smaller residences on the Waterloo campus."),
        a("WOODS", "The Dr. Alvin Woods Building, home to a lot of first-year lectures."),
        a("GEESE", "Laurier's most confident residents. Give them space."),
        a("HAZEL", "Hazel Street, a student-housing staple near campus."),
        a("ALVIN", "Dr. Alvin Woods, as in DAWB, the Dr. Alvin Woods Building."),
        a("CLARA", "Clara Conrad Hall, a Waterloo campus residence."),
        a("GOOSE", "Every Laurier student has a goose story."),
        a("BERRY", "The Lazaridis School is named for Mike Lazaridis, who created the BlackBerry."),
        // Brantford campus
        a("BRANT", "Laurier Brantford, downtown on the Grand River."),
        a("GRAND", "Grand River Hall, on the Brantford campus."),
        a("ODEON", "The Odeon, one of Laurier's buildings in downtown Brantford."),
        a("MARCO", "Lucy Marco Place, on the Brantford campus."),
        a("PHONE", "Brantford, home of Laurier Brantford, is known as the Telephone City."),
        // Student life
        a("LORIS", "Where you register for courses, and keep refreshing during add/drop."),
        a("LOCUS", "LOCUS: Laurier Off-Campus University Students."),
        a("UNION", "The Students' Union runs Wilf's, the Terrace Food Court and the Food Bank."),
        a("WLUSU", "The Wilfrid Laurier University Students' Union, as it was long known."),
        a("RADIO", "Radio Laurier, the online campus and community station."),
        a("WLUSP", "Wilfrid Laurier University Student Publications, home of The Cord and your grad photos."),
        a("SHINE", "Shinerama, the orientation fundraiser for cystic fibrosis, started at Laurier."),
        a("BOARS", "The Boar's Head Dinner, a Laurier tradition alumni still talk about."),
        // History & academics
        a("TRUTH", "Laurier's motto: Veritas omnium mater, truth is the mother of all."),
        a("PRIME", "Sir Wilfrid Laurier was Canada's seventh prime minister."),
        a("MUSIC", "Laurier's Faculty of Music."),
        a("OPERA", "Faculty of Music students take the stage with Laurier Opera."),
    ]

    /// The answers in a fixed shuffled order, so neighbouring days aren't from the same theme. Uses our own
    /// Fisher–Yates rather than `shuffled(using:)`, whose algorithm the standard library may change between releases.
    private static let shuffled: [HawkleAnswer] = {
        var rng = SeededGenerator(seed: 0x4A57_4B4C_4531)
        var items = answers
        for i in stride(from: items.count - 1, to: 0, by: -1) {
            items.swapAt(i, Int(rng.next() % UInt64(i + 1)))
        }
        return items
    }()

    /// Days since launch in Toronto time; day 0 is launch day.
    static func dayIndex(for date: Date = Date()) -> Int {
        let start = torontoCalendar.startOfDay(for: launchDay)
        let today = torontoCalendar.startOfDay(for: date)
        return max(0, torontoCalendar.dateComponents([.day], from: start, to: today).day ?? 0)
    }

    static func answer(forDay day: Int) -> HawkleAnswer {
        #if DEBUG
        if let forced = UserDefaults.standard.string(forKey: "HawkleForceWord"), forced.count == HawkleGame.wordLength {
            let word = forced.uppercased()
            return answers.first { $0.word == word } ?? HawkleAnswer(word: word, blurb: nil)
        }
        #endif
        return shuffled[day % shuffled.count]
    }

    /// The next Toronto midnight, when a new word drops.
    static func nextReset(after date: Date = Date()) -> Date {
        let start = torontoCalendar.startOfDay(for: date)
        return torontoCalendar.date(byAdding: .day, value: 1, to: start) ?? date.addingTimeInterval(86_400)
    }

    private static let allowed: Set<String> = {
        var words = Set(answers.map(\.word))
        if let url = Bundle.main.url(forResource: "hawkle-allowed", withExtension: "txt"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            for line in text.split(whereSeparator: \.isNewline) where line.count == HawkleGame.wordLength {
                words.insert(line.uppercased())
            }
        }
        return words
    }()

    static func isValid(_ word: String) -> Bool {
        let upper = word.uppercased()
        #if DEBUG
        if upper == answer(forDay: dayIndex()).word { return true }
        #endif
        return allowed.contains(upper)
    }
}

/// SplitMix64, so the daily order is identical on every device and every launch.
private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
