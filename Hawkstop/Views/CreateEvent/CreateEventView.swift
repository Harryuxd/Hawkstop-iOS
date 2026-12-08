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
    @State private var pickingCover = false
    @FocusState private var focusedField: String?
    let editing: Bool
    let onSaved: (CampusEvent) -> Void
    private enum Panel: String, Identifiable, Hashable { case cover, description, location, category, tags, audience, bring; var id: Self { self } }
    private let tagChoices = EventTag.allCases.map(\.rawValue)

    init(branch: CampusBranch = .residence, editing draft: EventDraft? = nil, onSaved: @escaping (CampusEvent) -> Void) {
        var initial = draft ?? EventDraft()
        if draft == nil { initial.branch = branch }
        _draft = State(initialValue: initial)
        editing = draft != nil
        self.onSaved = onSaved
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
                            .overlay { if pickingCover && autoCoverID == nil { SkeletonBlock(cornerRadius: 0) } }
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
                    Label("Saved on this iPhone. These events aren’t published to other students yet.", systemImage: "iphone")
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
                    Menu {
                        Picker("Calendar", selection: $draft.branch) {
                            Text("Residence Education").tag(CampusBranch.residence)
                            Text("LOCUS / FYLP Events").tag(CampusBranch.locus)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(draft.branch.asset).resizable().scaledToFit().frame(width: 28, height: 28).clipShape(Circle())
                            Image(systemName: "chevron.down").font(.caption2)
                        }
                    }.accessibilityLabel("Event calendar")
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
                    .font(.openSans(.headline, weight: .semibold)).padding(.horizontal, 20)
            }
            .buttonStyle(SizedGlassButtonStyle(height: 56, cornerRadius: 28, tint: .white, neutral: true))
            .accessibilityHint("Saves this event as a draft and closes the form")
            Button(action: save) {
                HStack(spacing: 10) {
                    if saving { ProgressView().tint(.black) } else { FAIcon(editing ? .calendar : .calendarPlus, size: 18) }
                    Text(editing ? "Save Changes" : "Create Event")
                }
                .font(.openSans(.headline, weight: .bold))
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
        }
    }
    private func shuffleLaurierCover() async {
        let untouched = draft.posterFilename == nil && draft.templateID == EventDraft().templateID
        guard !editing, untouched || (autoCoverID != nil && draft.templateID == autoCoverID) else { return }
        pickingCover = true
        defer { pickingCover = false }
        guard let cover = await EventCoverPicker.randomLaurierCover(campuses: draft.campuses), !Task.isCancelled else { return }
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
        saving = true
        do {
            if draft.posterFilename == nil {
                let renderer = ImageRenderer(content: CoverArtwork(template: .find(draft.templateID)).frame(width: 1000, height: 1000))
                renderer.scale = 1
                guard let data = renderer.uiImage?.jpegData(compressionQuality: 0.9) else { throw CocoaError(.fileWriteUnknown) }
                draft.posterFilename = try CreatedEventsStorage.savePoster(data)
            }
            let event = try store.saveCreatedEvent(draft)
            saved = true
            try? CreatedEventsStorage.removeDraft(name: editing ? "edit-event-draft.json" : "event-draft.json")
            onSaved(event)
            dismiss()
        } catch { self.error = "Couldn’t save the event. Your draft is still here. Please try again." }
        saving = false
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
