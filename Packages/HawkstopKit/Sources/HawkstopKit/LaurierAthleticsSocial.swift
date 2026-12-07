import Foundation

/// Team accounts from Laurier Athletics' Team Social Media Directory (Waterloo varsity teams):
/// https://laurierathletics.com/sports/2021/11/9/team-social-media-directory.aspx
public enum LaurierAthleticsSocial {
    private enum Gender { case men, women }

    private struct Team {
        let gender: Gender?
        let sports: [String]
        let instagram: String?
        var x: String? = nil
        var facebook: String? = nil
    }

    private static let teams: [Team] = [
        Team(gender: .men, sports: ["baseball"], instagram: "wlubaseball", x: "WLUBaseball", facebook: "Laurier-Baseball-257736284110"),
        Team(gender: .men, sports: ["basketball"], instagram: "wlu_mbball", x: "WLU_Mbball"),
        Team(gender: .women, sports: ["basketball"], instagram: "laurierwbb", x: "laurierwbb"),
        Team(gender: nil, sports: ["cheer"], instagram: "wlucheerleading"),
        Team(gender: nil, sports: ["cross country", "track"], instagram: "laurierxctrack"),
        Team(gender: nil, sports: ["curling"], instagram: "lauriercurling"),
        Team(gender: nil, sports: ["football"], instagram: "laurierfootball", x: "LaurierFootball", facebook: "LaurierFootball"),
        Team(gender: nil, sports: ["golf"], instagram: "lauriergolf"),
        Team(gender: .men, sports: ["hockey"], instagram: "lauriermhockey", x: "LaurierHockey"),
        Team(gender: .women, sports: ["hockey"], instagram: "laurierwhockey"),
        Team(gender: .women, sports: ["lacrosse"], instagram: "laurier_wlax", x: "LaurierLax"),
        Team(gender: .men, sports: ["rugby"], instagram: "lauriermensrugby", facebook: "LaurierMensRugbyTeam"),
        Team(gender: .women, sports: ["rugby"], instagram: "laurierwomensrugby"),
        Team(gender: .men, sports: ["soccer"], instagram: "lauriermsoc"),
        Team(gender: .women, sports: ["soccer"], instagram: "laurierwomenssoccer"),
        Team(gender: nil, sports: ["swim"], instagram: "laurierswimming", x: "LaurierSwimming"),
    ]

    /// Links for a Waterloo varsity team organizer ("Laurier Women's Ice Hockey"); empty for Brantford and unlisted teams.
    public static func links(for organizer: Organizer) -> [OrganizerLink] {
        guard organizer.id.hasPrefix("laurier-athletics-") else { return [] }
        return links(forTeamNamed: organizer.name)
    }

    static func links(forTeamNamed name: String) -> [OrganizerLink] {
        let lower = name.lowercased().replacingOccurrences(of: "’", with: "'")
        let gender: Gender? = lower.contains("women") ? .women : (lower.range(of: #"\bmen"#, options: .regularExpression) != nil ? .men : nil)
        let candidates = teams.filter { team in team.sports.contains { lower.contains($0) } }
        let team = candidates.first { $0.gender == nil || $0.gender == gender } ?? (candidates.count == 1 && gender == nil ? candidates.first : nil)
        guard let team else { return [] }
        var links: [OrganizerLink] = []
        if let handle = team.instagram, let url = URL(string: "https://www.instagram.com/\(handle)/") {
            links.append(OrganizerLink(id: "instagram", title: "Instagram @\(handle)", url: url))
        }
        if let handle = team.x, let url = URL(string: "https://x.com/\(handle)") {
            links.append(OrganizerLink(id: "x", title: "X @\(handle)", url: url))
        }
        if let page = team.facebook, let url = URL(string: "https://www.facebook.com/\(page)") {
            links.append(OrganizerLink(id: "facebook", title: "Facebook", url: url))
        }
        return links
    }
}
