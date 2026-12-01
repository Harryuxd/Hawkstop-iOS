import Foundation
import SwiftUI
import HawkstopKit

/// A Residence or FYLP group from students.wlu.ca: affinity collectives, learning communities and clusters, themed
/// floors, and First-Year Leadership Program councils. Bundled in `ResidencePrograms.json`, scraped from the
/// Residence Experience, Living Learning Program, Themed Environments and First-Year Leadership Program pages.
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
            case .council: "FYLP Council"
            case .certificate: "FYLP Certificate"
            }
        }
    }

    let id: String
    let name: String
    let group: String
    let branch: String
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

    /// Groups keep the order Laurier lists them in.
    static func groups(for branch: CampusBranch) -> [ResidenceProgramGroup] {
        guard let payload else { return [] }
        let programs = payload.programs.filter { $0.branch == branch.rawValue }
        var order: [String] = []
        for program in programs where !order.contains(program.group) { order.append(program.group) }
        return order.map { title in
            ResidenceProgramGroup(title: title, intro: payload.groupIntros[branch.rawValue]?[title] ?? "",
                                  programs: programs.filter { $0.group == title })
        }
    }
}

extension ResidenceProgram {
    /// Badge captions sit under a Residence section header already, so the prefix is dropped.
    var shortName: String {
        name.hasPrefix("Residence ") && kind == .affinityGroup ? String(name.dropFirst("Residence ".count)) : name
    }

    /// Laurier publishes logos for the affinity collectives only; everything else gets a Font Awesome badge.
    var logoAsset: String? {
        if name.contains("Black Student") { return "collective-black-student" }
        if name.contains("Students of Colour") { return "collective-students-of-colour" }
        if name.contains("Rainbow") { return "collective-rainbow" }
        return nil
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
