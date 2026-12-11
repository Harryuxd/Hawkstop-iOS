import SwiftUI
import HawkstopKit

struct CreateEventView: View {
    @Environment(EventStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft: EventDraft
    @State private var restoredDraft: EventDraft?
    @State private var panel: Panel?
    @State private var error: String?
    @State private var saving = false
    @State private var saved = false
    @State private var loadedDraft = false
    /// The cover we picked automatically; once the creator chooses their own, the IDs differ and we stop reshuffling.
    @State private var autoCoverID: String?
    @State private var autoCoverFailed = false
    @FocusState private var focusedField: String?
    @State private var access = OrganizerAccess.shared
    @State private var coHostQuery = ""
    let editing: Bool
    /// The published version being edited, so an unchanged poster isn't uploaded again.
    let publishedPost: OrganizerPost?
    let onSaved: (CampusEvent) -> Void
    private enum Panel: String, Identifiable, Hashable { case cover, description, location, category, tags, audience, bring, host, coHosts; var id: Self { self } }
    private let tagChoices = EventTag.allCases.map(\.rawValue)

    init(branch: CampusBranch = .residence, organizer: Organizer? = nil, editing draft: EventDraft? = nil, publishedPost: OrganizerPost? = nil,
         onSaved: @escaping (CampusEvent) -> Void) {
        var initial = publishedPost?.draft ?? draft ?? EventDraft()
        if draft == nil && publishedPost == nil {
            initial.branch = branch
            // Someone posting for a single organization never has to pick it.
            let access = OrganizerAccess.shared
            let inBranch = access.programs(in: branch)
            let host = organizer.flatMap { access.canPost(for: $0.id) ? ResidenceProgramsDirectory.program(id: $0.id) : nil }
                ?? (inBranch.count == 1 ? inBranch.first : nil)
                ?? (access.programs.count == 1 ? access.programs.first : nil)
            if let host {
                initial.organizerID = host.id
                initial.organizerName = host.name
                if !host.campusBranches.contains(initial.branch) { initial.branch = host.campusBranch }
                if let campus = host.campus, EventDraft.allCampuses.contains(campus) { initial.campuses = [campus] }
            }
        }
        _draft = State(initialValue: initial)
        editing = draft != nil || publishedPost != nil
        self.publishedPost = publishedPost
        self.onSaved = onSaved
    }

    private static let maxCoHosts = 5

    private var coHostSummary: String {
        guard let names = draft.coHosts?.map(\.name), !names.isEmpty else { return "Add Co-hosts" }
        return names.joined(separator: " · ")
    }

    /// Residence and LOCUS organizations by default; a search covers every organizer Hawkstop knows.
    private var coHostCandidates: [OrganizerProfile] {
        let excluded = Set((draft.coHosts ?? []).map(\.id) + [draft.organizerID ?? ""])
        let query = coHostQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let pool = query.isEmpty
            ? ResidenceProgramsDirectory.all.map(\.organizerProfile)
            : store.organizerDirectory.filter { EventBrowsing.organizerMatches($0, query: query) }
        return Array(pool.filter { !excluded.contains($0.organizer.id) }.prefix(40))
    }

    private func hostList(_ rows: [(id: String, name: String, profile: OrganizerProfile?)], selected: Bool) -> some View {
        let full = (draft.coHosts?.count ?? 0) >= Self.maxCoHosts
        return VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 { Divider().overlay(.white.opacity(0.15)).padding(.leading, 16) }
                Button {
                    var hosts = draft.coHosts ?? []
                    if selected { hosts.removeAll { $0.id == row.id } } else { hosts.append(EventDraftHost(id: row.id, name: row.name)) }
                    draft.coHosts = hosts.isEmpty ? nil : hosts
                } label: {
                    HStack(spacing: 12) {
                        OrganizerMark(profile: row.profile ?? ResidenceProgramsDirectory.program(id: row.id)?.organizerProfile, event: nil, size: 32)
                            .clipShape(Circle())
                        Text(row.name).lineLimit(2)
                        Spacer()
                        Image(systemName: selected ? "minus.circle.fill" : "plus.circle")
                            .foregroundStyle(selected ? .red : .white.opacity(full ? 0.3 : 0.9))
                    }
                    .padding(.horizontal, 16).frame(minHeight: 54).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!selected && full)
                .accessibilityLabel(selected ? "Remove \(row.name)" : "Add \(row.name) as co-host")
            }
        }
        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
    }

    /// Affinity groups first (they span campuses), then councils by campus; a branch page's own councils lead each group.
    private var hostGroups: [(title: String, programs: [ResidenceProgram])] {
        let all = access.programs
        let programs = all.filter { $0.campusBranches.contains(draft.branch) } + all.filter { !$0.campusBranches.contains(draft.branch) }
        let groups = [("Affinity Groups", programs.filter { $0.campus == nil })]
            + EventDraft.allCampuses.map { campus in (campus, programs.filter { $0.campus == campus }) }
        return groups.filter { !$0.1.isEmpty }.map { (title: $0.0, programs: $0.1) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let restoredDraft {
                        HStack {
                            Button { draft = restoredDraft; self.restoredDraft = nil } label: { Label("Restore Draft?", systemImage: "arrow.counterclockwise") }
                            Button { self.restoredDraft = nil; persistDraft() } label: { Image(systemName: "xmark.circle.fill") }.accessibilityLabel("Dismiss previous draft")
                        }.font(.brand(.subheadline, weight: .semibold)).padding(12).background(.white.opacity(0.12), in: Capsule()).frame(maxWidth: .infinity)
                    }
                    Button { panel = .cover } label: {
                        DraftCover(draft: draft).frame(width: 250, height: 250)
                            .overlay { if awaitingAutoCover { SkeletonBlock(cornerRadius: 0) } }
                            .clipShape(RoundedRectangle(cornerRadius: 24))
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "photo.badge.plus").font(.title2).padding(15).background(.regularMaterial, in: Circle()).padding(12)
                            }
                    }.buttonStyle(.plain).frame(maxWidth: .infinity).accessibilityLabel("Choose event cover")
                    if let credit = draft.pexelsPhoto {
                        Link("Photo by " + credit.photographer + " on Pexels", destination: credit.photoURL)
                            .font(.brand(.caption)).frame(maxWidth: .infinity)
                    }
                    TextField("Event Name", text: $draft.title)
                        .focused($focusedField, equals: "name")
                        .submitLabel(.done)
                        .onSubmit { focusedField = nil }
                        .font(.brand(.title3, weight: .semibold)).padding(.horizontal, 16).padding(.vertical, 13).background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
                        .contentShape(Rectangle())
                        .simultaneousGesture(TapGesture().onEnded { focusedField = "name" })
                    group {
                        dateRow("Start", selection: Binding(get: { draft.start }, set: { value in
                            let duration = max(900, draft.end.timeIntervalSince(draft.start))
                            draft.start = value
                            draft.end = value.addingTimeInterval(duration)
                        }), symbol: "circle.fill")
                        Divider().overlay(.white.opacity(0.15))
                        dateRow("End", selection: $draft.end, symbol: "circle")
                    }
                    Text(duration).font(.brand(.caption)).foregroundStyle(.white.opacity(0.7)).padding(.horizontal, 8)
                    actionRow("Hosted by", value: draft.organizerName ?? "Choose Host", symbol: "person.crop.circle") { panel = .host }
                    actionRow("Co-hosts", value: coHostSummary, symbol: "person.2.circle") { panel = .coHosts }
                    actionRow("Description", value: draft.description.isEmpty ? "Add Description" : RichMarkdown.plainText(draft.description), symbol: "text.alignleft") { panel = .description }
                    section("Campus") {
                        TagFlowLayout(spacing: 8) {
                            chip("All campuses", selected: draft.campuses.count == EventDraft.allCampuses.count) {
                                draft.campuses = draft.campuses.count == EventDraft.allCampuses.count ? [] : EventDraft.allCampuses
                            }
                            ForEach(EventDraft.allCampuses, id: \.self) { campus in
                                chip(campus, selected: draft.campuses.contains(campus)) { toggle(campus, in: &draft.campuses) }
                            }
                        }
                    }
                    section("Attendance") {
                        TagFlowLayout(spacing: 8) {
                            ForEach(AttendanceMode.allCases, id: \.self) { mode in
                                chip(mode.rawValue, selected: draft.attendance.contains(mode)) { toggle(mode, in: &draft.attendance) }
                            }
                        }
                    }
                    if draft.attendance.contains(.inPerson) {
                        locationRow
                        input("Event space / room", prompt: "e.g. MDC 201", text: $draft.room)
                    }
                    if draft.attendance.contains(.virtual) {
                        input("Virtual link", prompt: "https://…", text: $draft.virtualLink, url: true)
                    }
                    Toggle("RSVP required", isOn: $draft.requiresRSVP).tint(HawkstopColors.laurierGold)
                        .padding(.horizontal, 16).frame(minHeight: 52).background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
                    input("Registration link" + (draft.requiresRSVP ? "" : " (optional)"), prompt: "https://forms.gle/…", text: $draft.registrationLink, url: true)
                    section("Event category") {
                        actionRow("Event category", value: draft.categories.isEmpty ? "Choose Category" : draft.categories.map(\.rawValue).joined(separator: " · "), symbol: "square.grid.2x2") { panel = .category }
                    }
                    section("Event tags") {
                        actionRow("Event tags", value: draft.tags.isEmpty ? "Choose Tags" : draft.tags.joined(separator: " · "), symbol: "tag") { panel = .tags }
                    }
                    section("Target audience") {
                        actionRow("Target audience", value: draft.audience.isEmpty ? "Choose Audience" : draft.audience, symbol: "person.2") { panel = .audience }
                    }
                    section("Optional") {
                        VStack(alignment: .leading, spacing: 18) {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("What to bring").font(.brand(.subheadline)).foregroundStyle(.white.opacity(0.7))
                                TagFlowLayout(spacing: 8) {
                                    ForEach(EventDraft.bringPresets, id: \.self) { item in
                                        chip(item, selected: (draft.bringItems ?? []).contains(item)) {
                                            var items = draft.bringItems ?? []
                                            toggle(item, in: &items)
                                            draft.bringItems = items.isEmpty ? nil : EventDraft.bringPresets.filter(items.contains)
                                        }
                                    }
                                }
                                actionRow("Other items", value: draft.whatToBring.isEmpty ? "Add other items" : RichMarkdown.plainText(draft.whatToBring), symbol: "plus") { panel = .bring }
                            }
                            input("Instagram post reference", prompt: "https://www.instagram.com/p/…", text: $draft.instagramLink, url: true)
                        }
                    }
                    Label("Goes live for every student as soon as you publish. Followers of each host hear about new events.", systemImage: "globe")
                        .font(.brand(.caption)).foregroundStyle(.white.opacity(0.7))
                }.padding(20).padding(.bottom, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                // Out of the way while typing, so the keyboard doesn't push the buttons over the field.
                if focusedField == nil { floatingActions.transition(.move(edge: .bottom).combined(with: .opacity)) }
            }
            .animation(.snappy(duration: 0.25), value: focusedField == nil)
            .background { EventCreationBackground(draft: draft) }
            .navigationTitle(editing ? "Edit Event" : "Create Event").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { panel = .host } label: {
                        HStack(spacing: 4) {
                            if let id = draft.organizerID, let program = ResidenceProgramsDirectory.program(id: id) {
                                ResidenceProgramBadge(program: program, size: 28)
                            } else {
                                Image(systemName: "person.crop.circle.badge.plus").font(.title3)
                            }
                            Image(systemName: "chevron.down").font(.caption2)
                        }
                    }.accessibilityLabel(draft.organizerName.map { "Hosted by \($0)" } ?? "Choose host")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: save) { Image(systemName: "checkmark").fontWeight(.semibold) }.disabled(saving).accessibilityLabel("Save event")
                }
            }
            .toolbar { ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focusedField = nil }
            } }
            .navigationDestination(item: $panel) { panel in
                panelView(panel)
                    .background { EventCreationBackground(draft: draft) }
                    .toolbarBackground(.hidden, for: .navigationBar)
                    .font(.brand(.body))
                    .foregroundStyle(.white)
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .alert("Event", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
            .onAppear {
                guard !loadedDraft else { return }
                loadedDraft = true
                if editing {
                    if let previous = CreatedEventsStorage.read(EventDraft.self, name: "edit-event-draft.json"), previous.id == draft.id { restoredDraft = previous }
                } else { restoredDraft = CreatedEventsStorage.read(EventDraft.self, name: "event-draft.json") }
            }
            .onChange(of: draft) { _, _ in if restoredDraft == nil { persistDraft() } }
            .onDisappear { if !saved && restoredDraft == nil { persistDraft() } }
            .preferredColorScheme(.dark)
            .task { await EventCoverPicker.prefetch() }
            .task(id: draft.campuses) { await shuffleLaurierCover() }
            .font(.brand(.body))
            .foregroundStyle(.white)
        }
    }

    private var duration: String {
        guard draft.end > draft.start else { return "End must be after start" }
        let minutes = Int(draft.end.timeIntervalSince(draft.start) / 60)
        return "DURATION · \(minutes / 60)h \(minutes % 60)m · Toronto time"
    }
    private func dateRow(_ label: String, selection: Binding<Date>, symbol: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.caption).foregroundStyle(.white.opacity(0.6))
            Text(label).foregroundStyle(.white.opacity(0.7))
            Spacer(minLength: 8)
            datePill(label + " date", selection: selection, components: .date, style: Self.dayStyle)
            datePill(label + " time", selection: selection, components: .hourAndMinute, style: Self.timeStyle)
        }
        .font(.brand(.subheadline)).frame(maxWidth: .infinity, minHeight: 56).padding(.horizontal, 16).padding(.vertical, 4)
        .accessibilityElement(children: .contain)
    }
    private static let toronto = TimeZone(identifier: "America/Toronto")!
    private static let dayStyle: Date.FormatStyle = { var style = Date.FormatStyle.dateTime.month(.abbreviated).day().year(); style.timeZone = toronto; return style }()
    private static let timeStyle: Date.FormatStyle = { var style = Date.FormatStyle.dateTime.hour().minute(); style.timeZone = toronto; return style }()
    private func datePill(_ label: String, selection: Binding<Date>, components: DatePickerComponents, style: Date.FormatStyle) -> some View {
        DatePill(label: label, date: selection, components: components, style: style, timeZone: Self.toronto)
    }
    private func group<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0, content: content)
            .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
    }
    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) { Text(title).font(.brand(.subheadline, weight: .semibold)).foregroundStyle(.white.opacity(0.7)); content() }
    }
    private func actionRow(_ title: String, value: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol).frame(width: 24)
                Text(value).font(.brand(.body)).lineLimit(1).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption)
            }.padding(.horizontal, 16).padding(.vertical, 13).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
        }.buttonStyle(.plain).accessibilityLabel(title + ", " + value)
    }
    private func input(_ title: String, prompt: String, text: Binding<String>, url: Bool = false) -> some View {
        section(title) {
            TextField(prompt, text: text).focused($focusedField, equals: title).textInputAutocapitalization(url ? .never : .sentences).autocorrectionDisabled(url)
                .keyboardType(url ? .URL : .default).font(.brand(.body)).padding(.horizontal, 16).padding(.vertical, 13).background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
                .contentShape(Rectangle())
                .simultaneousGesture(TapGesture().onEnded { focusedField = title })
        }
    }
    /// Selected capsules fill white with a checkmark, matching across campus, attendance, tags and bring items.
    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if selected { Image(systemName: "checkmark").font(.caption.weight(.bold)).transition(.scale.combined(with: .opacity)) }
                Text(title)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .foregroundStyle(selected ? Color.black : .white)
            .background(selected ? Color.white : Color.white.opacity(0.08), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .animation(.snappy(duration: 0.2), value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
    private var locationRow: some View {
        HStack(spacing: 10) {
            Button { panel = .location } label: {
                HStack(spacing: 14) {
                    FAIcon(.locationDot, size: 18, color: .white).frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(draft.venueName.isEmpty ? "Choose Location" : draft.venueName).font(.brand(.body)).lineLimit(1)
                        if !draft.venueName.isEmpty, !draft.address.isEmpty {
                            Text(draft.address).font(.brand(.caption)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    if draft.venueName.isEmpty { Image(systemName: "chevron.right").font(.caption) }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(draft.venueName.isEmpty ? "Location, Choose Location" : "Location, \(draft.venueName), \(draft.address)")
            if !draft.venueName.isEmpty {
                Button {
                    draft.venueName = ""
                    draft.address = ""
                } label: {
                    Image(systemName: "xmark").font(.caption.weight(.bold)).frame(width: 28, height: 28).background(.white.opacity(0.14), in: Circle())
                }.buttonStyle(.plain).accessibilityLabel("Clear location")
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 11).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
    }
    private var floatingActions: some View {
        HStack(spacing: 12) {
            Button(action: closeWithDraft) {
                Label("Save Draft", systemImage: "square.and.arrow.down")
                    .font(.appFont(.headline, weight: .semibold)).padding(.horizontal, 20)
            }
            .buttonStyle(SizedGlassButtonStyle(height: 56, cornerRadius: 28, tint: .white, neutral: true))
            .accessibilityHint("Saves this event as a draft and closes the form")
            Button(action: save) {
                HStack(spacing: 10) {
                    if saving { ProgressView().tint(.black) } else { FAIcon(editing ? .calendar : .calendarPlus, size: 18) }
                    Text(editing ? "Save Changes" : "Create Event")
                }
                .font(.appFont(.headline, weight: .bold))
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(SizedGlassButtonStyle(height: 56, cornerRadius: 28, tint: HawkstopColors.laurierGold, prominent: true))
            .shadow(color: HawkstopColors.laurierGold.opacity(0.22), radius: 24, y: 8)
            .disabled(saving)
        }
        .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 6)
        .background(alignment: .bottom) {
            LinearGradient(colors: [.black.opacity(0), .black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea().allowsHitTesting(false)
        }
    }
    private func dividedList<Item: Hashable, Label: View>(_ items: [Item], selected: @escaping (Item) -> Bool, toggle: @escaping (Item) -> Void, @ViewBuilder label: @escaping (Item) -> Label) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element) { index, item in
                if index > 0 { Divider().overlay(.white.opacity(0.15)).padding(.leading, 16) }
                Button { toggle(item) } label: {
                    HStack {
                        label(item)
                        Spacer()
                        if selected(item) { Image(systemName: "checkmark").fontWeight(.semibold) }
                    }
                    .padding(.horizontal, 16).frame(minHeight: 50).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected(item) ? .isSelected : [])
            }
        }
        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
    }
    private func toggle<T: Equatable>(_ value: T, in values: inout [T]) { if values.contains(value) { values.removeAll { $0 == value } } else { values.append(value) } }

    @ViewBuilder private func panelView(_ panel: Panel) -> some View {
        switch panel {
        case .cover:
            // The create flow is forced dark; the picker follows the system appearance instead.
            EventCoverPicker(draft: $draft)
                .environment(\.colorScheme, EventCoverPicker.systemColorScheme)
        case .description: RichDescriptionEditor(title: "Event Description", text: $draft.description)
        case .bring: RichDescriptionEditor(title: "Other Items to Bring", text: $draft.whatToBring)
        case .location: DraftLocationPicker(draft: $draft)
        case .category:
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Where students browse for this event. The first one you pick is its main category.")
                        .font(.brand(.footnote)).foregroundStyle(.white.opacity(0.7))
                    dividedList(EventCategory.allCases, selected: { draft.categories.contains($0) }, toggle: { toggle($0, in: &draft.categories) }) { category in
                        Label(category.rawValue, systemImage: category.symbol)
                    }
                }.padding(20)
            }.navigationTitle("Event Category").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { self.panel = nil } } }
        case .tags:
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Short labels shown on the event, like Free Food or Networking.")
                        .font(.brand(.footnote)).foregroundStyle(.white.opacity(0.7))
                    TagFlowLayout(spacing: 8) {
                        ForEach(tagChoices, id: \.self) { tag in
                            chip(tag, selected: draft.tags.contains(tag)) { toggle(tag, in: &draft.tags) }
                        }
                    }
                }.padding(20)
            }.navigationTitle("Event Tags").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { self.panel = nil } } }
        case .audience:
            ScrollView {
                dividedList([EventDraft.allStudents] + EventDraft.audienceGroups, selected: { value in
                    value == EventDraft.allStudents ? draft.audience == EventDraft.allStudents : draft.audiences.contains(value)
                }, toggle: { value in
                    if value == EventDraft.allStudents {
                        draft.audiences = draft.audience == EventDraft.allStudents ? [] : EventDraft.audienceGroups
                    } else {
                        var chosen = draft.audiences
                        toggle(value, in: &chosen)
                        draft.audiences = chosen
                    }
                }) { Text($0) }
                .padding(20)
            }.navigationTitle("Target Audience").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { self.panel = nil } } }
        case .host:
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(hostGroups.isEmpty
                         ? "Add your organization’s posting code in Settings → Organization Posting to publish events for it."
                         : "Choose the organization hosting this event. You can post for the organizations you’ve added in Settings.")
                        .font(.brand(.footnote)).foregroundStyle(.white.opacity(0.7))
                    ForEach(hostGroups, id: \.title) { group in
                    Text(group.title).font(.brand(.subheadline, weight: .semibold)).padding(.top, 8)
                    VStack(spacing: 0) {
                        ForEach(Array(group.programs.enumerated()), id: \.element.id) { index, program in
                            if index > 0 { Divider().overlay(.white.opacity(0.15)).padding(.leading, 16) }
                            Button {
                                draft.organizerID = program.id
                                draft.organizerName = program.name
                                draft.coHosts = draft.coHosts?.filter { $0.id != program.id }
                                if !program.campusBranches.contains(draft.branch) { draft.branch = program.campusBranch }
                                if let campus = program.campus, EventDraft.allCampuses.contains(campus) {
                                    draft.campuses = [campus]
                                }
                                self.panel = nil
                            } label: {
                                HStack(spacing: 12) {
                                    ResidenceProgramBadge(program: program, size: 32)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(program.name)
                                        if let campus = program.campus {
                                            Text(campus).font(.brand(.caption)).foregroundStyle(.white.opacity(0.6))
                                        }
                                    }
                                    Spacer()
                                    if draft.organizerID == program.id { Image(systemName: "checkmark").fontWeight(.semibold) }
                                }
                                .padding(.horizontal, 16).frame(minHeight: 54).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
                    }
                }.padding(20)
            }.navigationTitle("Hosted By").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { self.panel = nil } } }
        case .coHosts:
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Co-hosts show this event on their page and to their followers. Either organization can remove a co-host later.")
                        .font(.brand(.footnote)).foregroundStyle(.white.opacity(0.7))
                    TextField("Search clubs, councils and offices", text: $coHostQuery)
                        .autocorrectionDisabled()
                        .padding(.horizontal, 16).padding(.vertical, 13).background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
                    if let chosen = draft.coHosts, !chosen.isEmpty {
                        Text("Co-hosting").font(.brand(.subheadline, weight: .semibold)).padding(.top, 8)
                        hostList(chosen.map { host in (host.id, host.name, store.organizerDirectory.first { $0.organizer.id == host.id }) }, selected: true)
                    }
                    Text(coHostQuery.isEmpty ? "Residence & LOCUS" : "Results").font(.brand(.subheadline, weight: .semibold)).padding(.top, 8)
                    let candidates = coHostCandidates
                    if candidates.isEmpty {
                        Text("No organizations match “\(coHostQuery)”.").font(.brand(.footnote)).foregroundStyle(.white.opacity(0.7))
                    } else {
                        hostList(candidates.map { ($0.organizer.id, $0.organizer.name, $0) }, selected: false)
                    }
                }.padding(20)
            }.navigationTitle("Co-hosts").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { self.panel = nil } } }
        }
    }
    private var hasDefaultCover: Bool { draft.posterFilename == nil && draft.templateID == EventDraft().templateID }
    /// True from the first frame, so the generic invite never flashes before the Laurier photo arrives.
    private var awaitingAutoCover: Bool { !editing && hasDefaultCover && !autoCoverFailed }

    private func shuffleLaurierCover() async {
        guard !editing, hasDefaultCover || (autoCoverID != nil && draft.templateID == autoCoverID) else { return }
        guard let cover = await EventCoverPicker.randomLaurierCover(campuses: draft.campuses) else {
            if !Task.isCancelled { autoCoverFailed = true }
            return
        }
        guard !Task.isCancelled else { return }
        draft.posterFilename = cover.filename
        draft.templateID = cover.templateID
        draft.pexelsPhoto = nil
        autoCoverID = cover.templateID
    }

    private func persistDraft() {
        guard !saved else { return }
        do { try CreatedEventsStorage.write(draft, name: editing ? "edit-event-draft.json" : "event-draft.json") }
        catch { self.error = "Couldn’t save your draft. Keep this form open and try again." }
    }
    private func closeWithDraft() {
        do {
            if restoredDraft == nil { try CreatedEventsStorage.write(draft, name: editing ? "edit-event-draft.json" : "event-draft.json") }
            dismiss()
        } catch { self.error = "Couldn’t save your draft. Please try again." }
    }
    @MainActor private func save() {
        guard !saving else { return }
        guard draft.validationErrors.isEmpty else { error = draft.validationErrors.joined(separator: "\n"); return }
        guard let hostID = draft.organizerID, access.canPost(for: hostID) else {
            error = "You can only publish for organizations you’ve added in Settings → Organization Posting."
            return
        }
        saving = true
        Task {
            defer { saving = false }
            do {
                if draft.posterFilename == nil {
                    let renderer = ImageRenderer(content: CoverArtwork(template: .find(draft.templateID)).frame(width: 1000, height: 1000))
                    renderer.scale = 1
                    guard let data = renderer.uiImage?.jpegData(compressionQuality: 0.9) else { throw CocoaError(.fileWriteUnknown) }
                    draft.posterFilename = try CreatedEventsStorage.savePoster(data)
                }
                let posterURL = try await uploadedPosterURL(as: hostID)
                let branches = ResidenceProgramsDirectory.program(id: hostID)?.campusBranches ?? [draft.branch]
                let post = OrganizerPost(draft: draft, branches: branches, posterURL: posterURL)
                let isNew = publishedPost == nil
                let published = try await access.authorized(as: hostID) {
                    try await OrganizerPostsService.save(post, notify: isNew, credentials: $0, appKey: PushRegistration.appKey)
                }
                store.applyOrganizerPost(published)
                saved = true
                try? CreatedEventsStorage.removeDraft(name: editing ? "edit-event-draft.json" : "event-draft.json")
                onSaved(published.event)
                dismiss()
            } catch {
                self.error = error.localizedDescription + " Your draft is still here."
            }
        }
    }

    /// An unchanged poster keeps its published URL; a new one is uploaded, shrunk first if it's over the worker's limit.
    private func uploadedPosterURL(as hostID: String) async throws -> URL? {
        if let publishedPost, publishedPost.draft.posterFilename == draft.posterFilename, let url = publishedPost.posterURL { return url }
        guard let file = CreatedEventsStorage.posterURL(draft.posterFilename), var data = try? Data(contentsOf: file) else { return publishedPost?.posterURL }
        var type = file.pathExtension.lowercased() == "gif" ? "image/gif" : file.pathExtension.lowercased() == "png" ? "image/png" : "image/jpeg"
        if data.count > 3_500_000, let image = UIImage(data: data) {
            let scale = min(1, 1600 / max(image.size.width, image.size.height))
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            if let smaller = UIGraphicsImageRenderer(size: size).image(actions: { _ in image.draw(in: CGRect(origin: .zero, size: size)) }).jpegData(compressionQuality: 0.8) {
                data = smaller
                type = "image/jpeg"
            }
        }
        let upload = data, contentType = type
        return try await access.authorized(as: hostID) {
            try await OrganizerPostsService.uploadPoster(upload, contentType: contentType, credentials: $0, appKey: PushRegistration.appKey)
        }
    }
}

/// A soft capsule showing the date or time; tapping it opens the system picker in a popover.
private struct DatePill: View {
    let label: String
    @Binding var date: Date
    let components: DatePickerComponents
    let style: Date.FormatStyle
    let timeZone: TimeZone
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            Text(date.formatted(style))
                .font(.brand(.body)).monospacedDigit().lineLimit(1)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(.white.opacity(open ? 0.16 : 0.07), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(date.formatted(style))
        .popover(isPresented: $open) {
            Group {
                if components == .date {
                    DatePicker(label, selection: $date, displayedComponents: components).datePickerStyle(.graphical)
                } else {
                    DatePicker(label, selection: $date, displayedComponents: components).datePickerStyle(.wheel)
                }
            }
            .labelsHidden()
            .environment(\.timeZone, timeZone)
            .tint(HawkstopColors.laurierGold)
            .padding(12)
            .frame(minWidth: 320)
            .presentationCompactAdaptation(.popover)
        }
    }
}
