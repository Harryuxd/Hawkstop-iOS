import Foundation

public enum CampusBranch: String, CaseIterable, Identifiable, Sendable, Codable {
    case studentsUnion, laurier, residence, locus, athletics
    public var id: Self { self }
    public var title: String {
        switch self {
        case .studentsUnion: "Students’ Union Events"
        case .laurier: "Wilfrid Laurier"
        case .residence: "Residence Education"
        case .locus: "LOCUS / FYLP Events"
        case .athletics: "Athletics & Recreation"
        }
    }
    public var asset: String { "branch-" + rawValue }
    public var summary: String {
        switch self {
        case .studentsUnion: "Find events that fit your interests and passions, and a place to feel involved and accepted."
        case .laurier: "Find out what’s happening across Wilfrid Laurier University."
        case .residence: "Residence-wide programming that supports academic success and personal growth."
        case .locus: "Fun, engaging programming from LOCUS and the First Year Leadership Program’s campus councils."
        case .athletics: "Explore recreation, fitness, intramurals, and campus sport."
        }
    }
    public var website: URL {
        let address: String
        switch self {
        case .studentsUnion: address = "https://www.yourstudentsunion.ca/club-events"
        case .laurier: address = "https://events.wlu.ca/"
        case .residence: address = "https://students.wlu.ca/campus-services/residence-and-off-campus-housing/residence/residence-experience/first-year-leadership-program.html"
        case .locus: address = "https://students.wlu.ca/campus-services/residence-and-off-campus-housing/off-campus-initiatives/locus/index.html"
        case .athletics: address = "https://laurierathletics.com/calendar"
        }
        return URL(string: address)!
    }
}

public enum ProfileIdentity {
    public static func initials(for name: String) -> String {
        let words = name.split(whereSeparator: \.isWhitespace)
        guard let first = words.first else { return "?" }
        let firstInitial = String(first.prefix(1))
        guard words.count > 1, let last = words.last else { return firstInitial.uppercased() }
        return (firstInitial + last.prefix(1)).uppercased()
    }
}
