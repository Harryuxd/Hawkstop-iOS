import Foundation
import SwiftUI
import HawkstopKit

/// A Residence or LOCUS group from students.wlu.ca: affinity collectives, First Year Leadership Program councils and
/// LOCUS House Councils. Bundled in `ResidencePrograms.json`. FYLP councils take residence and off-campus students, so
/// they list both branches and appear on both branch pages.
struct ResidenceProgram: Decodable, Identifiable, Hashable {
    struct Section: Decodable, Hashable {
        let title: String
        let items: [String]
    }

    enum Kind: String, Decodable {
        case affinityGroup, learningCommunity, learningCluster, themedEnvironment, council, certificate

        var label: String {
            switch self {
            case .affinityGroup: "Affinity Group"
            case .learningCommunity: "Residence Learning Community"
            case .learningCluster: "Learning Cluster"
            case .themedEnvironment: "Themed Environment"
            case .council: "Council"
            case .certificate: "FYLP Certificate"
            }
        }
    }

    let id: String
    let name: String
    let group: String
    let branches: [String]
    let kind: Kind
    let campus: String?
    let isNew: Bool
    let questions: [String]
    let summary: String
    let sections: [Section]
    let url: URL
}

struct ResidenceProgramGroup: Identifiable {
    let title: String
    let intro: String
    let programs: [ResidenceProgram]
    var id: String { title }
}

enum ResidenceProgramsDirectory {
    private struct Payload: Decodable {
        let groupIntros: [String: [String: String]]
        let programs: [ResidenceProgram]
    }

    private static let payload: Payload? = {
        guard let url = Bundle.main.url(forResource: "ResidencePrograms", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Payload.self, from: data)
    }()

    static let affinityJoinURL = URL(string: "https://www.instagram.com/laurierresidence/")!
    static let locusInstagramURL = URL(string: "https://www.instagram.com/locuslaurier/")!

    static var all: [ResidenceProgram] { payload?.programs ?? [] }

    private static let byID: [String: ResidenceProgram] = {
        Dictionary(uniqueKeysWithValues: (payload?.programs ?? []).map { ($0.id, $0) })
    }()

    static func program(id: String) -> ResidenceProgram? { byID[id] }

    /// Councils and collectives to suggest in onboarding, the student's own house council first, and the councils meant
    /// for another year. FYLP councils take every first year, on or off campus; LOCUS House Councils only off-campus ones.
    static func onboardingMatches(for types: Set<StudentType>) -> (ids: [String], excluded: Set<String>) {
        let councils = all.filter { $0.kind == .council }
        let upperYear = councils.filter { $0.id.hasPrefix("upper-year-") }
        let firstYear = councils.filter { !$0.id.hasPrefix("upper-year-") }
        let residence = types.contains(.residence), offCampus = types.contains(.commuter)
        var ids: [String] = []
        var excluded = Set<String>()
        if types.contains(.firstYear) {
            if residence { ids += firstYear.filter { $0.branches == ["residence"] }.map(\.id) }
            if offCampus { ids += firstYear.filter { $0.branches == ["locus"] }.map(\.id) }
            ids += firstYear.filter { $0.branches.count > 1 }.map(\.id)
            excluded = Set(upperYear.map(\.id))
        } else if types.contains(.upperYear) {
            if residence { ids += upperYear.map(\.id) }
            excluded = Set(firstYear.map(\.id))
        } else if types.contains(.graduate) {
            excluded = Set(councils.map(\.id))
        }
        if residence && !types.contains(.graduate) { ids += all.filter { $0.kind == .affinityGroup }.map(\.id) }
        return (ids, excluded)
    }

    static func programs(for branch: CampusBranch) -> [ResidenceProgram] {
        all.filter { $0.campusBranches.contains(branch) }
    }

    /// Groups keep the order Laurier lists them in.
    static func groups(for branch: CampusBranch) -> [ResidenceProgramGroup] {
        guard let payload else { return [] }
        let programs = payload.programs.filter { $0.campusBranches.contains(branch) }
        var order: [String] = []
        for program in programs where !order.contains(program.group) { order.append(program.group) }
        return order.map { title in
            ResidenceProgramGroup(title: title, intro: payload.groupIntros[branch.rawValue]?[title] ?? "",
                                  programs: programs.filter { $0.group == title })
        }
    }
}

extension ResidenceProgram {
    var campusBranches: [CampusBranch] {
        let branches = branches.compactMap(CampusBranch.init(rawValue:))
        return branches.isEmpty ? [.residence] : branches
    }
    /// The branch the organizer page is themed with and new events default to.
    var campusBranch: CampusBranch { campusBranches[0] }
    var isFYLP: Bool { (kind == .council || kind == .certificate) && campusBranch == .residence }

    /// First-class `Organizer` identity so councils, collectives, and RLCs have full organizer pages and host events.
    var organizer: Organizer {
        let words = name.split(whereSeparator: { !$0.isLetter })
        let initials = words.compactMap(\.first).map(String.init).joined().uppercased()
        let fallbackAbbr: String = switch campusBranch {
        case .locus: "LO"
        default: "RE"
        }
        let abbr = initials.count >= 2 ? String(initials.prefix(3)) : fallbackAbbr
        return Organizer(
            id: id,
            name: name,
            abbreviation: abbr,
            department: isFYLP ? "First Year Leadership Program" : campusBranch.title,
            campus: campus ?? "Waterloo, Brantford"
        )
    }

    var organizerProfile: OrganizerProfile {
        var links = [OrganizerLink(id: "website", title: "View on Laurier’s site", url: url)]
        if kind == .affinityGroup {
            links.insert(OrganizerLink(id: "instagram", title: "Instagram @laurierresidence", url: ResidenceProgramsDirectory.affinityJoinURL), at: 0)
        } else if campusBranch == .locus {
            links.insert(OrganizerLink(id: "instagram", title: "Instagram @locuslaurier", url: ResidenceProgramsDirectory.locusInstagramURL), at: 0)
        }
        return OrganizerProfile(
            organizer: organizer,
            overview: summary,
            logoURL: nil,
            links: links,
            sourceURL: url
        )
    }

    /// Badge captions sit under a Residence section header already, so the prefix is dropped.
    var shortName: String {
        name.hasPrefix("Residence ") && kind == .affinityGroup ? String(name.dropFirst("Residence ".count)) : name
    }

    /// Published badge artwork for affinity collectives and FYLP councils; everything else gets a Font Awesome badge.
    var logoAsset: String? {
        switch id {
        case "residence-black-student-collective": "collective-black-student"
        case "residence-students-of-colour-collective": "collective-students-of-colour"
        case "residence-rainbow-collective": "collective-rainbow"
        case "sustainability-council-waterloo": "council-sustainability"
        case "sustainability-and-social-change-council-brantford": "council-sustainability-brantford"
        case "diversity-equity-council-waterloo": "council-diversity-equity"
        case "diversity-and-equity-council-brantford": "council-diversity-equity-brantford"
        case "community-outreach-council-waterloo": "council-community-outreach"
        case "brantford-residence-council-brantford": "council-brantford-residence"
        case "athletic-wellness-council-waterloo", "athletic-and-wellness-council-brantford": "council-athletic-wellness"
        case "arts-council-waterloo", "art-hawks-brantford": "council-arts"
        default: nil
        }
    }

    var icon: FontAwesomeIcon {
        let key = name.lowercased()
        let table: [(String, FontAwesomeIcon)] = [
            ("business", .briefcase), ("communications", .comments), ("computer", .laptopCode), ("music", .music),
            ("science", .flask), ("film", .film), ("healthcare", .kitMedical), ("history", .chalkboardUser),
            ("recreation", .personRunning), ("criminology", .scaleBalanced), ("design", .palette), ("law", .graduationCap),
            ("social work", .handHoldingHeart), ("quiet", .moon), ("substance", .ban), ("house", .house),
            ("art", .palette), ("athletic", .personRunning), ("outreach", .handHoldingHeart), ("diversity", .users),
            ("sustainability", .seedling), ("residence council", .building), ("upper year", .graduationCap),
            ("certificate", .certificate), ("leadership", .users),
        ]
        return table.first { key.contains($0.0) }?.1 ?? .users
    }

    var tint: Color {
        switch kind {
        case .affinityGroup: HawkstopColors.laurierPurple
        case .learningCommunity: Color(hex: 0x5B3FD6)
        case .learningCluster: Color(hex: 0x0E8A7E)
        case .themedEnvironment: Color(hex: 0x2563EB)
        case .council: Color(hex: 0xD97706)
        case .certificate: HawkstopColors.laurierGold
        }
    }
}

extension CampusEvent {
    /// Branch pages, calendars and follows include events posted by any council that belongs to the branch,
    /// so a shared FYLP council's event shows under both Residence Experience and LOCUS.
    func isListed(in branch: CampusBranch) -> Bool {
        if calendarBranch == branch { return true }
        return hosts.contains { ResidenceProgramsDirectory.program(id: $0.id)?.campusBranches.contains(branch) == true }
    }
}
