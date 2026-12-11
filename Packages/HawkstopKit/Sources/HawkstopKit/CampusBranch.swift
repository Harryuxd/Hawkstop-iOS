import Foundation

public enum CampusBranch: String, CaseIterable, Identifiable, Sendable, Codable {
    case studentsUnion, laurier, residence, locus, athletics
    public var id: Self { self }

    /// Events created before FYLP councils were shared between Residence and LOCUS were saved as "fylp".
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        guard let branch = CampusBranch(rawValue: raw == "fylp" ? "residence" : raw) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unknown branch \(raw)"))
        }
        self = branch
    }

    public var title: String {
        switch self {
        case .studentsUnion: "Students’ Union Events"
        case .laurier: "Wilfrid Laurier"
        case .residence: "Residence Experience"
        case .locus: "LOCUS"
        case .athletics: "Athletics & Recreation"
        }
    }
    public var asset: String { "branch-" + rawValue }
    public var summary: String {
        switch self {
        case .studentsUnion: "Find events that fit your interests and passions, and a place to feel involved and accepted."
        case .laurier: "Find out what’s happening across Wilfrid Laurier University."
        case .residence: "Residence-wide programming that supports academic success and personal growth."
        case .locus: "Events, mentorship, and campus community for off-campus students across Waterloo, Brantford, and Milton."
        case .athletics: "Explore recreation, fitness, intramurals, and campus sport."
        }
    }
    public var website: URL {
        let address: String
        switch self {
        case .studentsUnion: address = "https://www.yourstudentsunion.ca/club-events"
        case .laurier: address = "https://events.wlu.ca/"
        case .residence: address = "https://students.wlu.ca/campus-services/residence-and-off-campus-housing/residence/residence-experience/index.html"
        case .locus: address = "https://students.wlu.ca/campus-services/residence-and-off-campus-housing/off-campus-initiatives/locus/index.html"
        case .athletics: address = "https://laurierathletics.com/calendar"
        }
        return URL(string: address)!
    }
    public var supportsManualCreation: Bool {
        self == .residence || self == .locus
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
