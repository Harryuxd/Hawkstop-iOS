import SwiftUI
import HawkstopKit

/// A Laurier game with its scoreboard fields; built only from events the athletics feed published.
struct SportsFixture: Identifiable, Hashable {
    let event: CampusEvent
    let fixture: AthleticsFixture
    var id: String { event.id }
    var start: Date { event.startDate }
    var sport: String { fixture.sport }
    var result: AthleticsFixture.Result? { fixture.result }
    var opponent: String { fixture.opponent }
    var laurierLogo: URL? { event.remoteLogoURL }
    var opponentLogo: URL? { event.remoteOpponentLogoURL }
    var opponentAsset: String? { TeamLogoAsset.name(for: opponent) }
    var meetAsset: String { TeamLogoAsset.competition(for: opponent) }

    var timeLabel: String { event.isTimeTBA ? "TBA" : start.formatted(date: .omitted, time: .shortened).brandSpacing }
    var sideLabel: String {
        switch fixture.side {
        case .home: "Home"
        case .away: "Away"
        case .neutral: "Neutral site"
        }
    }
    /// The round or phase when the calendar names one ("OUA Semifinal", "Exhibition"), otherwise OUA for conference play.
    var competitionLabel: String? { fixture.stage ?? (fixture.isConference ? "OUA" : nil) }
    /// Short context line: competition and venue side, never an invented broadcast or odds.
    var context: String { [competitionLabel, sideLabel].compactMap { $0 }.joined(separator: " · ") }
    var dayLabel: String {
        if Calendar.current.isDateInToday(start) { return "Today" }
        if Calendar.current.isDateInYesterday(start) { return "Yesterday" }
        if Calendar.current.isDateInTomorrow(start) { return "Tomorrow" }
        return start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }
    var hasStarted: Bool { start <= .now }
    /// Played or from an earlier day; today's games stay current until a result is posted.
    var isPast: Bool { result != nil || start < Calendar.current.startOfDay(for: .now) }
    /// Laurier Athletics' "Facility, City" text, when it names one.
    var venueLine: String? {
        let value = event.buildingName.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty || value.localizedCaseInsensitiveContains("TBA") ? nil : value
    }
    var statusLabel: String {
        if result != nil { return "Final" }
        if hasStarted && !Calendar.current.isDateInToday(start) { return fixture.isMeet ? "Completed" : "No score posted" }
        if hasStarted { return "Started" }
        return timeLabel
    }
}

struct SportsRecord: Hashable {
    var wins = 0, losses = 0, ties = 0
    var text: String { ties > 0 ? "\(wins)-\(losses)-\(ties)" : "\(wins)-\(losses)" }
    var isEmpty: Bool { wins + losses + ties == 0 }
}

struct SportGroup: Identifiable, Hashable {
    let sport: String
    let organizer: Organizer
    let fixtures: [SportsFixture]
    var id: String { organizer.id }
    /// Both campuses field a Men's Basketball team, so Brantford's teams are named for their campus.
    var title: String { organizer.campus == "Brantford" ? "\(sport) · Brantford" : sport }
}

/// Day buckets, sport groups and season records shared by every Sports layout.
struct SportsBoard {
    let fixtures: [SportsFixture]
    let records: [String: SportsRecord]
    let gameDays: Set<Date>

    init(events: [CampusEvent]) {
        fixtures = events.compactMap { event in event.athletics.map { SportsFixture(event: event, fixture: $0) } }
            .sorted { $0.start < $1.start }
        // Season scope: the event cache keeps old months around, so only this season counts.
        // Same September boundary as EventStore.refreshAthleticsSeason.
        let calendar = Calendar.current
        let year = calendar.component(.year, from: .now) - (calendar.component(.month, from: .now) < 8 ? 1 : 0)
        let seasonStart = calendar.date(from: DateComponents(year: year, month: 9, day: 1)) ?? .distantPast
        var records: [String: SportsRecord] = [:]
        // Conference games only, as U SPORTS reports records; exhibitions would inflate them.
        for game in fixtures {
            guard let result = game.result, game.fixture.isConference, game.start >= seasonStart else { continue }
            switch result.outcome {
            case .win: records[game.event.organizer.id, default: SportsRecord()].wins += 1
            case .loss: records[game.event.organizer.id, default: SportsRecord()].losses += 1
            case .tie: records[game.event.organizer.id, default: SportsRecord()].ties += 1
            }
        }
        self.records = records
        gameDays = Set(fixtures.map { Calendar.current.startOfDay(for: $0.start) })
    }

    var isEmpty: Bool { fixtures.isEmpty }

    func record(for fixture: SportsFixture) -> SportsRecord? {
        records[fixture.event.organizer.id].flatMap { $0.isEmpty ? nil : $0 }
    }

    func on(_ day: Date) -> [SportsFixture] {
        fixtures.filter { Calendar.current.isDate($0.start, inSameDayAs: day) }
    }

    /// Most recent first, last two weeks.
    func results(now: Date = .now) -> [SportsFixture] {
        let today = Calendar.current.startOfDay(for: now)
        let from = Calendar.current.date(byAdding: .day, value: -14, to: today)!
        return fixtures.filter { $0.start >= from && $0.start < today }.reversed()
    }

    func upcoming(now: Date = .now, days: Int = 21) -> [SportsFixture] {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))!
        let until = Calendar.current.date(byAdding: .day, value: days, to: tomorrow)!
        return fixtures.filter { $0.start >= tomorrow && $0.start < until }
    }

    func nextUp(now: Date = .now) -> SportsFixture? {
        fixtures.first { $0.result == nil && ($0.start >= now || ($0.event.isTimeTBA && Calendar.current.isDateInToday($0.start))) }
    }

    func nextGameDay(after day: Date) -> Date? {
        gameDays.filter { $0 > day }.min()
    }

    /// Today when Laurier plays today, otherwise the next scheduled game day.
    /// Debug builds accept `-HawkstopSportsDaysAgo 3` to open on an earlier day for screenshots.
    var defaultDay: Date {
        let today = Calendar.current.startOfDay(for: .now)
        #if DEBUG
        if let daysAgo = UserDefaults.standard.string(forKey: "HawkstopSportsDaysAgo").flatMap(Int.init) {
            return Calendar.current.date(byAdding: .day, value: -daysAgo, to: today)!
        }
        #endif
        return gameDays.contains(today) ? today : nextGameDay(after: today) ?? today
    }

    static func relativeDay(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Today" }
        if Calendar.current.isDateInTomorrow(day) { return "Tomorrow" }
        return day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }

    /// Followed teams first, then alphabetical, matching how both reference apps lead with "My Teams".
    static func groups(_ fixtures: [SportsFixture], followed: Set<String>) -> [SportGroup] {
        var order: [String] = []
        var bySport: [String: [SportsFixture]] = [:]
        for game in fixtures {
            let id = game.event.organizer.id
            if bySport[id] == nil { order.append(id) }
            bySport[id, default: []].append(game)
        }
        return order.compactMap { id in
            bySport[id].flatMap { games in games.first.map { SportGroup(sport: $0.sport, organizer: $0.event.organizer, fixtures: games) } }
        }
        .sorted { lhs, rhs in
            let l = followed.contains(lhs.id), r = followed.contains(rhs.id)
            return l != r ? l : lhs.title < rhs.title
        }
    }
}

enum SportSymbol {
    static func name(for sport: String) -> String {
        let value = sport.lowercased()
        let table: [(String, String)] = [
            ("basketball", "basketball.fill"), ("ringette", "figure.hockey"), ("hockey", "hockey.puck.fill"),
            ("soccer", "soccerball"), ("football", "football.fill"), ("rugby", "figure.rugby"),
            ("softball", "baseball.fill"), ("baseball", "baseball.fill"), ("lacrosse", "figure.lacrosse"),
            ("swim", "figure.pool.swim"), ("golf", "figure.golf"), ("cross country", "figure.run"),
            ("track", "figure.run"), ("volleyball", "volleyball.fill"), ("curling", "figure.curling"),
            ("tennis", "tennis.racket"),
        ]
        return table.first { value.contains($0.0) }?.1 ?? "sportscourt.fill"
    }
}

/// Skeleton for one fixture row, shaped like the scoreboard rows.
struct FixtureRowSkeleton: View {
    var body: some View {
        HStack {
            VStack(spacing: 6) { SkeletonBlock(cornerRadius: 22).frame(width: 44, height: 44); SkeletonLine(width: 56, height: 9) }
            Spacer()
            VStack(spacing: 6) { SkeletonLine(width: 70, height: 16); SkeletonLine(width: 46, height: 9) }
            Spacer()
            VStack(spacing: 6) { SkeletonBlock(cornerRadius: 22).frame(width: 44, height: 44); SkeletonLine(width: 56, height: 9) }
        }
        .padding(.vertical, 12)
        .accessibilityHidden(true)
    }
}

/// Horizontal day picker from the match-list layout; dots mark days with Laurier games.
struct SportsDayStrip: View {
    @Binding var selection: Date
    let gameDays: Set<Date>
    var showsDots = false
    var tint: Color = .primary
    private var days: [Date] {
        let today = Calendar.current.startOfDay(for: .now)
        return (-45...75).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }
    }
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 22) {
                    ForEach(days, id: \.self) { day in
                        let selected = Calendar.current.isDate(day, inSameDayAs: selection)
                        Button { selection = day } label: {
                            VStack(spacing: 5) {
                                Text(label(for: day)).font(.brand(.headline).weight(selected ? .bold : .semibold))
                                    .foregroundStyle(selected ? tint : tint.opacity(0.45))
                                Circle().fill(gameDays.contains(day) && showsDots ? HawkstopColors.laurierGold : .clear).frame(width: 5, height: 5)
                            }
                        }
                        .buttonStyle(.plain).id(day)
                        .accessibilityLabel(day.formatted(date: .complete, time: .omitted) + (gameDays.contains(day) ? ", games scheduled" : ""))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }.padding(.horizontal, 20).padding(.vertical, 10)
            }
            .fixedSize(horizontal: false, vertical: true)
            .onAppear { proxy.scrollTo(Calendar.current.startOfDay(for: selection), anchor: .center) }
            .onChange(of: selection) { _, day in
                withAnimation { proxy.scrollTo(Calendar.current.startOfDay(for: day), anchor: .center) }
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
    private func label(for day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Today" }
        if Calendar.current.isDateInYesterday(day) { return "Yesterday" }
        if Calendar.current.isDateInTomorrow(day) { return "Tomorrow" }
        return day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }
}
