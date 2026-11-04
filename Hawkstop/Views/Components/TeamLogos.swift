import SwiftUI
import HawkstopKit

/// Bundled U SPORTS member and conference marks (from the U SPORTS media vaults), matched by name.
/// Schools without a bundled mark fall back to the athletics site's remote logo.
enum TeamLogoAsset {
    static let laurier = "team-laurier"

    /// Ordered so more specific names win ("Trinity Western" before "Western", "TMU" before "Toronto").
    private static let schools: [(keywords: [String], slug: String)] = [
        (["laurier", "golden hawks"], "laurier"),
        (["toronto metropolitan", "tmu", "ryerson"], "tmu"), (["ontario tech", "uoit", "ridgebacks"], "ontario-tech"),
        (["trinity western", "twu"], "trinity-western"), (["ubc okanagan", "ubc-okanagan", "ubco", "okanagan"], "ubc-okanagan"),
        (["fraser valley", "ufv"], "fraser-valley"), (["simon fraser", "sfu"], "sfu"),
        (["northern british columbia", "unbc"], "unbc"), (["new brunswick", "unb"], "new-brunswick"),
        (["uqam", "uqàm", "citadins"], "uqam"), (["uqtr", "trois-rivières", "trois-rivieres", "patriotes"], "uqtr"),
        (["mount royal", "mru"], "mount-royal"), (["mount allison", "mt allison"], "mount-allison"),
        (["saint mary's", "saint marys", "smu"], "saint-marys"), (["st thomas", "stu"], "st-thomas"),
        (["st francis xavier", "stfx", "st fx"], "stfx"), (["cape breton", "cbu"], "cape-breton"),
        (["prince edward island", "upei"], "upei"), (["royal military", "rmc"], "rmc"),
        (["algoma"], "algoma"), (["brock", "badgers"], "brock"), (["carleton", "ravens"], "carleton"),
        (["guelph", "gryphons"], "guelph"), (["lakehead"], "lakehead"), (["laurentian"], "laurentian"),
        (["mcmaster", "marauders"], "mcmaster"), (["nipissing"], "nipissing"), (["ottawa", "gee-gees"], "ottawa"),
        (["queen's", "queens"], "queens"), (["toronto", "varsity blues"], "toronto"), (["trent"], "trent"),
        (["waterloo"], "waterloo"), (["western", "mustangs"], "western"), (["windsor", "lancers"], "windsor"),
        (["york"], "york"),
        (["alberta"], "alberta"), (["brandon"], "brandon"), (["calgary", "dinos"], "calgary"),
        (["lethbridge"], "lethbridge"), (["macewan"], "macewan"), (["manitoba", "bisons"], "manitoba"),
        (["regina"], "regina"), (["saskatchewan"], "saskatchewan"), (["thompson rivers", "tru"], "thompson-rivers"),
        (["ubc", "british columbia", "thunderbirds"], "ubc"), (["victoria", "vikes"], "victoria"), (["winnipeg"], "winnipeg"),
        (["acadia"], "acadia"), (["dalhousie"], "dalhousie"), (["memorial"], "memorial"), (["moncton"], "moncton"),
        (["bishop's", "bishops"], "bishops"), (["concordia"], "concordia"), (["laval"], "laval"),
        (["mcgill"], "mcgill"), (["montréal", "montreal", "carabins"], "montreal"), (["sherbrooke"], "sherbrooke"),
    ]
    private static let conferences: [(keywords: [String], asset: String)] = [
        (["oua", "ontario university athletics"], "conf-oua"), (["canada west"], "conf-cw"),
        (["aus", "atlantic university sport"], "conf-aus"), (["rseq"], "conf-rseq"),
    ]

    /// Conference membership, taken from the U SPORTS logo vault's OUA / CW / AUS / RSEQ folders.
    private static let members: [String: Set<String>] = [
        "OUA": ["algoma", "brock", "carleton", "guelph", "lakehead", "laurentian", "laurier", "mcmaster", "nipissing", "ontario-tech",
                "ottawa", "queens", "rmc", "tmu", "toronto", "trent", "waterloo", "western", "windsor", "york"],
        "Canada West": ["alberta", "brandon", "calgary", "lethbridge", "macewan", "manitoba", "mount-royal", "regina", "saskatchewan",
                        "thompson-rivers", "trinity-western", "ubc-okanagan", "ubc", "fraser-valley", "unbc", "victoria", "winnipeg"],
        "AUS": ["acadia", "cape-breton", "dalhousie", "memorial", "moncton", "mount-allison", "saint-marys", "st-thomas", "stfx",
                "new-brunswick", "upei"],
        "RSEQ": ["bishops", "concordia", "laval", "mcgill", "montreal", "sherbrooke", "uqam", "uqtr"],
    ]

    /// Where each school plays its home games, for listings that name no venue.
    private static let homeCities: [String: String] = [
        "algoma": "Sault Ste. Marie, ON", "brock": "St. Catharines, ON", "carleton": "Ottawa, ON", "guelph": "Guelph, ON",
        "lakehead": "Thunder Bay, ON", "laurentian": "Sudbury, ON", "laurier": "Waterloo, ON", "mcmaster": "Hamilton, ON",
        "nipissing": "North Bay, ON", "ontario-tech": "Oshawa, ON", "ottawa": "Ottawa, ON", "queens": "Kingston, ON",
        "rmc": "Kingston, ON", "tmu": "Toronto, ON", "toronto": "Toronto, ON", "trent": "Peterborough, ON",
        "waterloo": "Waterloo, ON", "western": "London, ON", "windsor": "Windsor, ON", "york": "Toronto, ON",
        "alberta": "Edmonton, AB", "brandon": "Brandon, MB", "calgary": "Calgary, AB", "lethbridge": "Lethbridge, AB",
        "macewan": "Edmonton, AB", "manitoba": "Winnipeg, MB", "mount-royal": "Calgary, AB", "regina": "Regina, SK",
        "saskatchewan": "Saskatoon, SK", "thompson-rivers": "Kamloops, BC", "trinity-western": "Langley, BC",
        "ubc-okanagan": "Kelowna, BC", "ubc": "Vancouver, BC", "fraser-valley": "Abbotsford, BC", "unbc": "Prince George, BC",
        "victoria": "Victoria, BC", "winnipeg": "Winnipeg, MB", "sfu": "Burnaby, BC",
        "acadia": "Wolfville, NS", "cape-breton": "Sydney, NS", "dalhousie": "Halifax, NS", "memorial": "St. John's, NL",
        "moncton": "Moncton, NB", "mount-allison": "Sackville, NB", "saint-marys": "Halifax, NS", "st-thomas": "Fredericton, NB",
        "stfx": "Antigonish, NS", "new-brunswick": "Fredericton, NB", "upei": "Charlottetown, PE",
        "bishops": "Sherbrooke, QC", "concordia": "Montréal, QC", "laval": "Québec City, QC", "mcgill": "Montréal, QC",
        "montreal": "Montréal, QC", "sherbrooke": "Sherbrooke, QC", "uqam": "Montréal, QC", "uqtr": "Trois-Rivières, QC",
    ]

    static func homeCity(for school: String) -> String? {
        schools.first { matches(school, $0.keywords) }.flatMap { homeCities[$0.slug] }
    }

    static func conference(for school: String) -> String? {
        guard let slug = schools.first(where: { matches(school, $0.keywords) })?.slug else { return nil }
        return members.first { $0.value.contains(slug) }?.key
    }

    static func conferenceAsset(_ conference: String) -> String? {
        ["OUA": "conf-oua", "Canada West": "conf-cw", "AUS": "conf-aus", "RSEQ": "conf-rseq"][conference]
    }

    /// Meets carry the competition's mark when it's a conference event, otherwise Laurier's.
    static func competition(for name: String) -> String {
        conferences.first { matches(name, $0.keywords) }?.asset ?? laurier
    }

    /// Memoized: scoreboard rows resolve every game's team names on each render. Empty string caches "no match".
    nonisolated(unsafe) private static let nameCache = NSCache<NSString, NSString>()

    static func name(for school: String) -> String? {
        if let cached = nameCache.object(forKey: school as NSString) { return cached.length == 0 ? nil : cached as String }
        let name = schools.first { matches(school, $0.keywords) }.map { "team-\($0.slug)" }
        nameCache.setObject((name ?? "") as NSString, forKey: school as NSString)
        return name
    }

    /// Whole-word match, so "UNB" doesn't claim "UNBC" and "TRU" doesn't claim "Trent".
    private static func matches(_ name: String, _ keywords: [String]) -> Bool {
        let cleaned = name.lowercased().replacingOccurrences(of: "’", with: "'")
            .map { $0.isLetter || $0.isNumber || $0 == "'" || $0 == "-" ? $0 : " " }
        let value = " " + String(cleaned) + " "
        return keywords.contains { value.contains(" \($0) ") }
    }
}

/// The competition by name ("OUA", "OUA Semifinal", "Exhibition") and the venue side.
struct FixtureContext: View {
    let fixture: SportsFixture
    var font: Font = .brand(.caption)
    var showsSide = true
    var body: some View {
        Text([fixture.competitionLabel, showsSide ? fixture.sideLabel : nil].compactMap { $0 }.joined(separator: " · "))
            .font(font).lineLimit(1)
    }
}

/// A team mark: bundled logos draw bare (they have light/dark variants); remote logos sit on a white disc
/// because their artwork isn't guaranteed to read on dark backgrounds.
struct TeamLogo: View {
    var asset: String? = nil
    let url: URL?
    var size: CGFloat = 44
    var body: some View {
        Group {
            if let asset {
                Image(asset).resizable().scaledToFit().frame(width: size, height: size)
            } else {
                RemoteImage(url: url, maxPixelSize: 160, contentMode: .fit) {
                    FASymbol("shield.fill").font(.brand(size: size * 0.62)).frame(maxWidth: .infinity, maxHeight: .infinity).foregroundStyle(.gray.opacity(0.5)).padding(size * 0.12)
                }
                .padding(size * 0.12)
                .frame(width: size, height: size)
                .background(.white, in: Circle())
                .clipShape(Circle())
            }
        }
        .accessibilityHidden(true)
    }
}
