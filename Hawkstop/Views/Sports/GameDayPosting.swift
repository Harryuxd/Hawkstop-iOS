import SwiftUI
import HawkstopKit

/// Shown in the Sports headers only to signed-in Athletics staff: post a game day, or edit what's been posted.
struct GameDayStaffButton: View {
    var tint: Color = .white
    @State private var staff = AthleticsStaff.shared
    @State private var sheet: Sheet?

    private enum Sheet: String, Identifiable { case new, posts; var id: Self { self } }

    var body: some View {
        if staff.isSignedIn {
            Menu {
                Button { sheet = .new } label: { Label("Post game day", menuSymbol: "plus") }
                Button { sheet = .posts } label: { Label("Posted game days", menuSymbol: "list.bullet") }
            } label: {
                FASymbol("plus").font(.brand(.subheadline, weight: .bold)).foregroundStyle(tint).frame(width: 34, height: 34)
            }
            .menuOrder(.fixed)
            .hawkstopGlassButton(tint: tint, shape: .circle)
            .accessibilityLabel("Athletics staff")
            .accessibilityHint("Post a game day or edit posted game days")
            .sheet(item: $sheet) { sheet in
                switch sheet {
                case .new: NavigationStack { GameDayPostForm(post: nil) }
                case .posts: GameDayPostsView()
                }
            }
        }
    }
}

/// Every staff post, upcoming first; each opens the form to add results, edit or delete.
struct GameDayPostsView: View {
    @Environment(EventStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var isRefreshing = false

    var body: some View {
        let today = Calendar.current.startOfDay(for: .now)
        let posts = store.athleticsPosts.sorted { $0.startsAt < $1.startsAt }
        let upcoming = posts.filter { ($0.endsAt ?? $0.startsAt) >= today }
        let past = posts.filter { ($0.endsAt ?? $0.startsAt) < today }.reversed()
        NavigationStack {
            List {
                Section {
                    NavigationLink { GameDayPostForm(post: nil) } label: { Label("Post game day", systemImage: "plus.circle.fill") }
                }
                if posts.isEmpty {
                    Section {
                        Text(isRefreshing ? "Loading posts…" : "No game days posted yet. Posts appear here so you can add scores afterwards.")
                            .font(.brand(.subheadline)).foregroundStyle(.secondary)
                    }
                }
                if !upcoming.isEmpty { Section("Upcoming") { ForEach(upcoming) { row($0) } } }
                if !past.isEmpty { Section("Past · add results") { ForEach(Array(past)) { row($0) } } }
            }
            .navigationTitle("Posted Game Days").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .refreshable { await store.refreshAthleticsPosts() }
            .task {
                isRefreshing = true
                await store.refreshAthleticsPosts()
                isRefreshing = false
            }
        }
    }

    private func row(_ post: AthleticsPost) -> some View {
        let scored = post.games.filter { $0.result != nil }.count
        return NavigationLink { GameDayPostForm(post: post) } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(post.title).font(.brand(.headline))
                Text(post.campus == "Brantford" ? "\(post.sport) · Brantford" : post.sport)
                    .font(.brand(.subheadline)).foregroundStyle(.secondary)
                Text([post.startsAt.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()),
                      post.games.isEmpty ? nil : "\(scored) of \(post.games.count) scores in"].compactMap { $0 }.joined(separator: " · "))
                    .font(.brand(.caption)).foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
        }
    }
}

/// Creates or edits one staff game day. Saving pushes to the team's followers only when "Notify followers" is on.
struct GameDayPostForm: View {
    let post: AthleticsPost?
    @Environment(EventStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var staff = AthleticsStaff.shared
    @State private var teamID: String
    @State private var linkedEventID: String?
    @State private var title: String
    @State private var day: Date
    @State private var startTime: Date
    @State private var hasEnd: Bool
    @State private var endTime: Date
    @State private var venue: String
    @State private var city: String
    @State private var notes: String
    @State private var games: [GameRow]
    @State private var notify: Bool
    @State private var isSaving = false
    @State private var problem: String?
    @State private var confirmDelete = false

    struct GameRow: Identifiable, Equatable {
        let id = UUID()
        var time: Date
        var opponent = ""
        var location = ""
        var teamScore = ""
        var opponentScore = ""
    }

    init(post: AthleticsPost?) {
        self.post = post
        let start = post?.startsAt ?? Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: .now) ?? .now
        _teamID = State(initialValue: post?.teamID ?? "")
        _linkedEventID = State(initialValue: post?.linkedEventID)
        _title = State(initialValue: post?.title ?? "")
        _day = State(initialValue: start)
        _startTime = State(initialValue: start)
        _hasEnd = State(initialValue: post?.endsAt != nil)
        _endTime = State(initialValue: post?.endsAt ?? start.addingTimeInterval(4 * 3600))
        _venue = State(initialValue: post?.venue ?? "")
        _city = State(initialValue: post?.city ?? "")
        _notes = State(initialValue: post?.notes ?? "")
        _games = State(initialValue: post?.games.map {
            GameRow(time: $0.startsAt, opponent: $0.opponent, location: $0.location ?? "", teamScore: $0.teamScore ?? "", opponentScore: $0.opponentScore ?? "")
        } ?? [])
        _notify = State(initialValue: post == nil)
    }

    private var isEditing: Bool { post != nil }

    /// Both campuses' teams with a game this season, plus the edited post's team if its games have aged out.
    private var teams: [SportGroup] {
        let groups = SportsBoard.groups(SportsBoard(events: store.fixtures).fixtures, followed: []).sorted { $0.title < $1.title }
        guard let post, !groups.contains(where: { $0.id == post.teamID }) else { return groups }
        return groups + [SportGroup(sport: post.sport, organizer: post.organizer, fixtures: [])]
    }

    private var team: SportGroup? { teams.first { $0.id == teamID } }

    /// The team's upcoming calendar entries that no other post has claimed.
    private var calendarEntries: [CampusEvent] {
        let today = Calendar.current.startOfDay(for: .now)
        let claimed = Set(store.athleticsPosts.filter { $0.id != post?.id }.compactMap(\.linkedEventID))
        return store.fixtures.filter { event in
            event.organizer.id == teamID && !claimed.contains(event.id) && !event.id.hasPrefix(AthleticsPost.idPrefix)
                && (event.startDate >= today || event.id == post?.linkedEventID)
        }
    }

    private var startsAt: Date { Self.combine(day, startTime) }
    private var endsAt: Date? { hasEnd ? Self.combine(day, endTime) : nil }
    private var showsScores: Bool { isEditing || startsAt <= .now }

    private var validationMessage: String? {
        if team == nil { return "Choose a team." }
        if title.trimmed.isEmpty { return "Add a title." }
        if venue.trimmed.isEmpty { return "Add a venue." }
        if let endsAt, endsAt < startsAt { return "The end time is before the start time." }
        if games.contains(where: { $0.opponent.trimmed.isEmpty }) { return "Every game needs an opponent." }
        for game in games {
            let us = game.teamScore.trimmed, them = game.opponentScore.trimmed
            if us.isEmpty != them.isEmpty { return "Add both scores for the game against \(game.opponent.trimmed)." }
            if !us.isEmpty && (Int(us) == nil || Int(them) == nil || us.count > 3 || them.count > 3) { return "Scores must be whole numbers." }
        }
        return nil
    }

    var body: some View {
        Form {
            Section {
                Picker("Team", selection: $teamID) {
                    if team == nil { Text("Choose a team").tag("") }
                    ForEach(teams) { Text($0.title).tag($0.id) }
                }
                .accessibilityHint("The Golden Hawks team playing this game day")
                if team != nil {
                    Picker("Calendar entry", selection: $linkedEventID) {
                        Text("None, new game day").tag(String?.none)
                        ForEach(calendarEntries) { event in
                            Text(event.startDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) + " · " + (event.athletics?.opponent ?? event.title))
                                .tag(Optional(event.id))
                        }
                    }
                    .accessibilityHint("Adds details to a game day already on the athletics calendar instead of creating a new one")
                }
            } header: { Text("Team") } footer: {
                Text(team == nil ? "" : calendarEntries.isEmpty ? "This team has no upcoming calendar entries, so this posts a new game day."
                    : "Pick a calendar entry to add your schedule and notes to it rather than listing the day twice.")
            }

            Section("Game Day") {
                TextField("Title, e.g. OCAA Tournament at Humber", text: $title)
                DatePicker("Date", selection: $day, displayedComponents: .date)
                DatePicker("Starts", selection: $startTime, displayedComponents: .hourAndMinute)
                Toggle("Add end time", isOn: $hasEnd.animation())
                if hasEnd { DatePicker("Ends", selection: $endTime, displayedComponents: .hourAndMinute) }
                TextField("Venue", text: $venue).textContentType(.location)
                TextField("City (optional)", text: $city).textContentType(.addressCity)
            }

            Section {
                ForEach($games) { $game in gameEditor($game) }
                    .onDelete { games.remove(atOffsets: $0) }
                Button {
                    let last = games.last.map { Self.combine(day, $0.time).addingTimeInterval(2 * 3600) } ?? startsAt
                    withAnimation { games.append(GameRow(time: last)) }
                } label: { Label("Add game", systemImage: "plus.circle.fill") }
                .disabled(games.count >= 24)
            } header: { Text("Schedule") } footer: {
                Text(showsScores ? "Add Laurier’s score and the opponent’s after each game. Swipe a game to remove it."
                    : "Add each game with its time, opponent and court or rink. Scores can be added after the games.")
            }

            Section {
                TextField("Parking, admission, what to bring", text: $notes, axis: .vertical).lineLimit(3...8)
            } header: { Text("Notes for Fans") }

            Section {
                Toggle("Notify followers", isOn: $notify)
                    .accessibilityHint("Sends a notification to students who follow this team")
            } footer: {
                Text(notify ? "Students who follow \(team?.title ?? "this team") get a notification when you \(isEditing ? "save" : "post")."
                    : "Saves quietly. Students see it next time they open Sports.")
            }

            if let problem {
                Section {
                    Label { Text(problem) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                        .font(.brand(.subheadline))
                }
            }

            if isEditing {
                Section {
                    Button("Delete Post", role: .destructive) { confirmDelete = true }.disabled(isSaving)
                }
            }
        }
        .navigationTitle(isEditing ? "Edit Game Day" : "Post Game Day").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !isEditing {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(isSaving) }
            }
            ToolbarItem(placement: .confirmationAction) {
                if isSaving {
                    ProgressView().accessibilityLabel(isEditing ? "Saving" : "Posting")
                } else {
                    Button(isEditing ? "Save" : "Post", action: save).fontWeight(.semibold)
                        .disabled(validationMessage != nil)
                        .accessibilityHint(validationMessage ?? "")
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let message = validationMessage, team != nil || isEditing {
                Text(message).font(.brand(.footnote)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).padding(.vertical, 10).background(.bar)
            }
        }
        .interactiveDismissDisabled(isSaving)
        .onChange(of: teamID) { _, _ in if !calendarEntries.contains(where: { $0.id == linkedEventID }) { linkedEventID = nil } }
        .onChange(of: linkedEventID) { _, id in prefill(from: id) }
        .confirmationDialog("Delete this game day?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Post", role: .destructive, action: delete)
        } message: { Text("Students will no longer see it. A calendar entry it added details to stays on the calendar.") }
    }

    private func gameEditor(_ game: Binding<GameRow>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            DatePicker("Time", selection: game.time, displayedComponents: .hourAndMinute)
            TextField("Opponent", text: game.opponent)
            TextField("Court, rink or field (optional)", text: game.location)
            if showsScores {
                HStack(spacing: 12) {
                    TextField("Laurier", text: game.teamScore).keyboardType(.numberPad)
                        .accessibilityLabel("Laurier score")
                    Text("–").foregroundStyle(.secondary).accessibilityHidden(true)
                    TextField(game.wrappedValue.opponent.trimmed.isEmpty ? "Opponent" : game.wrappedValue.opponent.trimmed, text: game.opponentScore)
                        .keyboardType(.numberPad)
                        .accessibilityLabel("\(game.wrappedValue.opponent.trimmed.isEmpty ? "Opponent" : game.wrappedValue.opponent.trimmed) score")
                }
                .multilineTextAlignment(.center)
                .font(.brand(.headline))
            }
        }
        .padding(.vertical, 4)
    }

    /// A chosen calendar entry fills the day, title and venue; staff can still change them.
    private func prefill(from id: String?) {
        guard let id, id != post?.linkedEventID, let event = store.fixtures.first(where: { $0.id == id }) else { return }
        title = event.athletics?.opponent ?? title
        day = event.startDate
        if !event.isTimeTBA { startTime = event.startDate }
        let location = event.venue.name.localizedCaseInsensitiveContains("TBA") ? "" : event.venue.name
        venue = location.split(separator: ",").first.map { String($0).trimmed } ?? venue
        city = event.venue.city
    }

    private func save() {
        guard let team, validationMessage == nil, !isSaving else { return }
        let draft = AthleticsPost(
            id: post?.id ?? "", teamID: team.id, teamName: team.organizer.name, sport: team.sport, campus: team.organizer.campus,
            title: title.trimmed, startsAt: startsAt, endsAt: endsAt, venue: venue.trimmed, city: city.trimmed.nilIfEmpty,
            notes: notes.trimmed.nilIfEmpty,
            games: games.map { game in
                AthleticsPost.Game(startsAt: Self.combine(day, game.time), opponent: game.opponent.trimmed, location: game.location.trimmed.nilIfEmpty,
                                   teamScore: game.teamScore.trimmed.nilIfEmpty, opponentScore: game.opponentScore.trimmed.nilIfEmpty)
            },
            linkedEventID: linkedEventID)
        let notify = notify
        isSaving = true
        problem = nil
        Task {
            defer { isSaving = false }
            do {
                let (saved, notified) = try await staff.save(draft, notify: notify)
                store.applyAthleticsPost(saved)
                let verb = isEditing ? "Game day updated" : "Game day posted"
                store.showToast(notify && notified > 0 ? "\(verb) · \(notified) notified" : verb, symbol: "checkmark.circle.fill")
                dismiss()
                await store.refreshAthleticsPosts()
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    private func delete() {
        guard let post, !isSaving else { return }
        isSaving = true
        problem = nil
        Task {
            defer { isSaving = false }
            do {
                try await staff.delete(post)
            } catch {
                problem = error.localizedDescription
                return
            }
            store.removeAthleticsPost(id: post.id)
            store.showToast("Game day deleted", symbol: "trash")
            dismiss()
        }
    }

    static func combine(_ day: Date, _ time: Date) -> Date {
        let calendar = Calendar.current
        let clock = calendar.dateComponents([.hour, .minute], from: time)
        return calendar.date(bySettingHour: clock.hour ?? 0, minute: clock.minute ?? 0, second: 0, of: day) ?? day
    }
}

/// The posted schedule with results, and fan notes, styled like the game card's information panel.
struct GameDayScheduleSection: View {
    let fixture: AthleticsFixture

    var body: some View {
        if let schedule = fixture.schedule, !schedule.isEmpty {
            panel(title: "Schedule") {
                ForEach(Array(schedule.enumerated()), id: \.offset) { index, game in
                    if index > 0 { Divider().overlay(.white.opacity(0.1)) }
                    row(game)
                }
            }
        }
        if let notes = fixture.fanNotes {
            panel(title: "Fan Notes") {
                Text(notes).font(.brand(.subheadline)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func row(_ game: AthleticsFixture.GameSlot) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(game.startsAt.formatted(date: .omitted, time: .shortened).brandSpacing)
                .font(.brand(.subheadline, weight: .semibold)).foregroundStyle(.white.opacity(0.7)).monospacedDigit()
            VStack(alignment: .leading, spacing: 2) {
                Text("vs. " + game.opponent).font(.brand(.subheadline, weight: .semibold)).foregroundStyle(.white)
                if let location = game.location { Text(location).font(.brand(.caption)).foregroundStyle(.white.opacity(0.6)) }
            }
            Spacer(minLength: 8)
            if let result = game.result {
                Text("\(result.outcome.rawValue) \(result.teamScore)–\(result.opponentScore)")
                    .font(.brand(.subheadline, weight: .bold)).monospacedDigit()
                    .foregroundStyle(result.outcome == .win ? HawkstopColors.laurierGold : .white.opacity(0.75))
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(game))
    }

    private func accessibilityText(_ game: AthleticsFixture.GameSlot) -> String {
        var text = "\(game.startsAt.formatted(date: .omitted, time: .shortened)), versus \(game.opponent)"
        if let location = game.location { text += ", \(location)" }
        if let result = game.result {
            let outcome = result.outcome == .win ? "Laurier won" : result.outcome == .loss ? "Laurier lost" : "Tied"
            text += ". \(outcome) \(result.teamScore) to \(result.opponentScore)"
        }
        return text
    }

    private func panel(title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.brand(.headline)).foregroundStyle(.white).frame(maxWidth: .infinity).accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(16)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.08)))
    }
}

/// Lets signed-in staff open a posted game day from its game card to add scores.
struct GameDayEditButton: View {
    let postID: String?
    @Environment(EventStore.self) private var store
    @State private var staff = AthleticsStaff.shared
    @State private var editing: AthleticsPost?

    var body: some View {
        if staff.isSignedIn, let post = store.athleticsPosts.first(where: { $0.id == postID }) {
            Button { editing = post } label: {
                Label("Edit post", systemImage: "square.and.pencil").font(.brand(.subheadline, weight: .semibold)).padding(.horizontal, 6)
            }
            .hawkstopGlassButton()
            .accessibilityHint("Edit this game day or add scores")
            .sheet(item: $editing) { post in NavigationStack { GameDayPostForm(post: post) } }
        }
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
