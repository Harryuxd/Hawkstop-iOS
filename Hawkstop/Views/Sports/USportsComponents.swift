import SwiftUI
import HawkstopKit

/// A game screen to push: the U SPORTS listing, plus the Laurier fixture when it is one of ours.
struct GameRoute: Hashable {
    let game: USportsGame
    var fixture: SportsFixture?
}

extension USportsGame {
    var awayAsset: String? { TeamLogoAsset.name(for: away.name) }
    var homeAsset: String? { TeamLogoAsset.name(for: home.name) }
    var conference: String? { TeamLogoAsset.conference(for: home.name) ?? TeamLogoAsset.conference(for: away.name) }
    var involvesLaurier: Bool { awayAsset == TeamLogoAsset.laurier || homeAsset == TeamLogoAsset.laurier }
    var localTime: String { hasTime ? start.formatted(date: .omitted, time: .shortened).brandSpacing : "TBA" }

    /// Competition line in the style both reference apps use above a matchup.
    var competitionLine: String {
        var parts = [sport]
        if isPostseason { parts.append("Playoffs") } else if isConference, let conference { parts.append(conference) }
        if isExhibition { parts.append("Exhibition") }
        return parts.joined(separator: " · ")
    }

    /// The athletics calendar's round ("OUA Semifinal") is more specific than U SPORTS' conference or "Playoffs".
    func competitionLine(stage: String?) -> String {
        guard let stage else { return competitionLine }
        return [sport, stage, isExhibition && !stage.localizedCaseInsensitiveContains("exhibition") ? "Exhibition" : nil]
            .compactMap { $0 }.joined(separator: " · ")
    }

    static func periodName(_ period: Int, sport: String) -> String {
        let value = sport.lowercased()
        let regulation = value.contains("hockey") ? 3 : value.contains("soccer") || value.contains("rugby") ? 2 : 4
        if period > regulation { return period - regulation == 1 ? "OT" : "\(period - regulation)OT" }
        let ordinal = [1: "1st", 2: "2nd", 3: "3rd"][period] ?? "\(period)th"
        if value.contains("volleyball") { return "Set \(period)" }
        return value.contains("soccer") || value.contains("rugby") ? "\(ordinal) half" : ordinal
    }

    func liveLabel(_ state: USportsLiveState?) -> String {
        if let state, let period = state.period {
            let clock = state.clock.map { $0.hasPrefix("0") && $0.count > 4 ? String($0.dropFirst()) : $0 }
            return [Self.periodName(period, sport: sport), clock].compactMap { $0 }.joined(separator: " · ")
        }
        return status
    }
}

/// Live, final and scheduled scores in one place so rows and headers agree.
struct ScoreState {
    let game: USportsGame
    let live: USportsLiveState?

    var isLive: Bool { (live.map { $0.hasStarted && !$0.isComplete } ?? false) || game.phase == .live }
    var isFinal: Bool { game.phase == .final || live?.isComplete == true }
    var awayScore: Int? { live?.away?.score ?? game.away.score }
    var homeScore: Int? { live?.home?.score ?? game.home.score }
    var hasScores: Bool { (isLive || isFinal) && awayScore != nil && homeScore != nil }
    var awayLeads: Bool { (awayScore ?? 0) > (homeScore ?? 0) }
    var homeLeads: Bool { (homeScore ?? 0) > (awayScore ?? 0) }

    /// Laurier's score first, when this is a Laurier game with published or live scores.
    var laurierScores: (us: Int, them: Int)? {
        guard hasScores, let a = awayScore, let h = homeScore else { return nil }
        return game.homeAsset == TeamLogoAsset.laurier ? (h, a) : (a, h)
    }

    var shortStatus: String {
        if isFinal { return game.status.lowercased().contains("ot") ? "Final/OT" : "Final" }
        if isLive { return game.liveLabel(live) }
        switch game.phase {
        case .postponed: return "Postponed"
        case .canceled: return "Canceled"
        default: return game.localTime
        }
    }
}

/// Header score size: single digits stay large; longer scores shrink so both fit beside the team columns.
enum HeaderScore {
    static func size(_ scores: [String]) -> CGFloat {
        switch scores.map(\.count).max() ?? 1 {
        case ...1: 54
        case 2: 42
        default: 34
        }
    }
}

/// The game's venue above the competition line in sheet headers.
struct GameVenueLine: View {
    let venue: String
    var color: Color = .white.opacity(0.75)
    var body: some View {
        HStack(spacing: 6) {
            Image("icon-stadium").resizable().scaledToFit().frame(width: 15, height: 15)
            Text(venue).lineLimit(1).truncationMode(.tail)
        }
        .font(.brand(.caption, weight: .semibold)).foregroundStyle(color)
        .accessibilityElement(children: .combine).accessibilityLabel("Venue: \(venue)")
    }
}

struct LiveBadge: View {
    var compact = false
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(.red).frame(width: 6, height: 6).opacity(pulse ? 0.35 : 1)
            if !compact { Text("LIVE").font(.brand(.caption2, weight: .heavy)).foregroundStyle(.red) }
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever()) { pulse = true }
        }
        .accessibilityLabel("Live")
    }
}

extension USportsBroadcast.Platform {
    var asset: String {
        switch self {
        case .cbcGem: "broadcast-gem"
        case .cbcSports, .cbcYouTube: "broadcast-cbc-sports"
        case .iciTouTV: "broadcast-ici-toutv"
        case .cbcTV, .tva: "broadcast-cbc"
        }
    }
}

struct BroadcastLogo: View {
    let platform: USportsBroadcast.Platform
    var height: CGFloat = 24
    var body: some View {
        Image(platform.asset).resizable().scaledToFit().frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: height * 0.22))
            .accessibilityLabel(platform.title)
    }
}

/// U SPORTS games on a day other than Laurier's, grouped by sport and narrowed to a conference by default.
struct AroundSection: Identifiable {
    let sport: String
    let games: [USportsGame]
    var id: String { sport }

    static func build(_ games: [USportsGame], conference: String?) -> [AroundSection] {
        let others = games.filter { !$0.involvesLaurier && (conference == nil || $0.conference == conference) }
        return Dictionary(grouping: others, by: \.sport)
            .map { AroundSection(sport: $0.key, games: $0.value.sorted { $0.start < $1.start }) }
            .sorted { lhs, rhs in
                let l = lhs.games.contains { ScoreState(game: $0, live: nil).isLive }, r = rhs.games.contains { ScoreState(game: $0, live: nil).isLive }
                return l != r ? l : lhs.sport < rhs.sport
            }
    }
}

/// Apple Sports–style row for a league game: away top-left convention flattened into one line with big scores.
struct AroundScoreRow: View {
    let game: USportsGame
    /// Fits inside a padded card: no side inset and flexible team columns.
    var compact = false
    var body: some View {
        let score = ScoreState(game: game, live: nil)
        HStack(spacing: compact ? 6 : 10) {
            side(game.away, asset: game.awayAsset, dim: score.isFinal && !game.away.isWinner)
            Spacer(minLength: 4)
            if score.hasScores {
                Text("\(score.awayScore!)").font(.brand(size: compact ? 24 : 26, weight: .heavy, design: .rounded)).monospacedDigit()
                    .foregroundStyle(.white.opacity(score.isFinal && !game.away.isWinner ? 0.45 : 1))
                    .fixedSize().layoutPriority(1)
            }
            VStack(spacing: 2) {
                if score.isLive { LiveBadge() }
                Text(score.shortStatus).font(score.hasScores ? .brand(.caption, weight: .semibold) : .brand(.headline, weight: .bold))
                    .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            }.frame(minWidth: compact ? 44 : 56, maxWidth: 84)
            if score.hasScores {
                Text("\(score.homeScore!)").font(.brand(size: compact ? 24 : 26, weight: .heavy, design: .rounded)).monospacedDigit()
                    .foregroundStyle(.white.opacity(score.isFinal && !game.home.isWinner ? 0.45 : 1))
                    .fixedSize().layoutPriority(1)
            }
            Spacer(minLength: 4)
            side(game.home, asset: game.homeAsset, dim: score.isFinal && !game.home.isWinner)
        }
        .padding(.horizontal, compact ? 0 : 16).padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(GameAccessibility.label(game, score: score))
    }

    private func side(_ team: USportsTeamLine, asset: String?, dim: Bool) -> some View {
        VStack(spacing: 4) {
            TeamLogo(asset: asset, url: team.logoURL, size: 34)
            Text(team.name).font(.brand(.caption, weight: .semibold)).foregroundStyle(.white.opacity(dim ? 0.6 : 1)).lineLimit(1).minimumScaleFactor(0.7)
        }.frame(minWidth: compact ? 0 : 60, maxWidth: 76)
    }
}

/// FotMob-style row: home team first, score or kickoff time in the middle.
struct AroundMatchRow: View {
    let game: USportsGame
    var body: some View {
        let score = ScoreState(game: game, live: nil)
        HStack(spacing: 10) {
            Text(game.home.name).font(.brand(.subheadline).weight(game.home.isWinner ? .bold : .medium)).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .trailing)
            TeamLogo(asset: game.homeAsset, url: game.home.logoURL, size: 26)
            VStack(spacing: 1) {
                if score.hasScores {
                    Text("\(score.homeScore!) - \(score.awayScore!)").font(.brand(.headline)).monospacedDigit()
                        .foregroundStyle(score.isLive ? Color.red : Color.primary)
                    Text(score.isLive ? score.shortStatus : score.isFinal ? "FT" : "").font(.brand(.caption2, weight: .semibold))
                        .foregroundStyle(score.isLive ? Color.red : Color.secondary).lineLimit(1)
                } else {
                    Text(score.shortStatus).font(.brand(.subheadline, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                }
            }.frame(width: 70)
            TeamLogo(asset: game.awayAsset, url: game.away.logoURL, size: 26)
            Text(game.away.name).font(.brand(.subheadline).weight(game.away.isWinner ? .bold : .medium)).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14).padding(.vertical, 13)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(GameAccessibility.label(game, score: score))
    }
}

enum GameAccessibility {
    static func label(_ game: USportsGame, score: ScoreState) -> String {
        var text = "\(game.sport). \(game.away.name) at \(game.home.name)"
        if score.hasScores, let a = score.awayScore, let h = score.homeScore {
            text += score.isLive ? ", live, \(score.shortStatus), " : ", final, "
            text += "\(game.away.name) \(a), \(game.home.name) \(h)"
        } else {
            text += ", \(score.shortStatus)"
        }
        return text
    }
}

/// "OUA" / "All U SPORTS" switch shared by the two exploratory layouts.
struct ConferenceFilter: View {
    @Binding var conference: String?
    var dark = false
    var body: some View {
        HStack(spacing: 6) {
            chip("OUA", selected: conference == "OUA") { conference = "OUA" }
            chip("All U SPORTS", selected: conference == nil) { conference = nil }
        }
        .sensoryFeedback(.selection, trigger: conference)
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.brand(.caption, weight: .semibold))
                .padding(.horizontal, 12).frame(height: 30)
                .foregroundStyle(selected ? (dark ? Color.black : Color(.systemBackground)) : (dark ? Color.white : Color.primary))
                .background(selected ? (dark ? Color.white : Color.primary) : (dark ? Color.white.opacity(0.12) : Color(.tertiarySystemFill)), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
