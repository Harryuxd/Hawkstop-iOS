import MapKit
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
    @FocusState private var focusedField: String?
    let editing: Bool
    let onSaved: (CampusEvent) -> Void
    private enum Panel: String, Identifiable, Hashable { case cover, description, location, tags, audience, bring; var id: Self { self } }
    private let tagChoices = ["Food", "Gaming", "Free stuff", "Music", "Sports", "Competitive", "Party / Dance", "Arts & Crafts", "Social", "Learning", "Wellness", "Volunteering"]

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
                        DraftCover(draft: draft).frame(width: 250, height: 250).clipShape(RoundedRectangle(cornerRadius: 24))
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
                        chips(["Brantford", "Waterloo", "Milton"], selected: $draft.campuses)
                    }
                    section("Attendance") {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                ForEach(AttendanceMode.allCases, id: \.self) { mode in
                                    Button { toggle(mode, in: &draft.attendance) } label: {
                                        Text(mode.rawValue).padding(.horizontal, 16).padding(.vertical, 10)
                                            .background(draft.attendance.contains(mode) ? .white.opacity(0.28) : .white.opacity(0.08), in: Capsule())
                                    }.buttonStyle(.plain).accessibilityAddTraits(draft.attendance.contains(mode) ? .isSelected : [])
                                }
                            }
                            Toggle("RSVP required", isOn: $draft.requiresRSVP).tint(.white.opacity(0.5))
                        }
                    }
                    if draft.attendance.contains(.inPerson) {
                        actionRow("Location", value: draft.venueName.isEmpty ? "Choose Location" : draft.venueName, symbol: "mappin.and.ellipse") { panel = .location }
                        input("Event space / room", prompt: "e.g. MDC 201", text: $draft.room)
                    }
                    if draft.attendance.contains(.virtual) {
                        input("Virtual link", prompt: "https://…", text: $draft.virtualLink, url: true)
                    }
                    actionRow("Event Tags", value: draft.tags.isEmpty ? "Choose Tags" : draft.tags.joined(separator: " · "), symbol: "tag") { panel = .tags }
                    input("Registration link" + (draft.requiresRSVP ? "" : " (optional)"), prompt: "https://forms.gle/…", text: $draft.registrationLink, url: true)
                    actionRow("Target audience", value: draft.audience, symbol: "person.2") { panel = .audience }
                    section("Optional") {
                        VStack(spacing: 18) {
                            actionRow("What to bring", value: draft.whatToBring.isEmpty ? "Add Requirements" : RichMarkdown.plainText(draft.whatToBring), symbol: "bag") { panel = .bring }
                            input("Instagram post reference", prompt: "https://www.instagram.com/p/…", text: $draft.instagramLink, url: true)
                        }
                    }
                    Label("Saved on this iPhone. These events aren’t published to other students yet.", systemImage: "iphone")
                        .font(.brand(.caption)).foregroundStyle(.white.opacity(0.7))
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
                }.padding(20).padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.interactively)
            .background { EventCreationBackground(draft: draft) }
            .navigationTitle(editing ? "Edit Event" : "Create Event").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("Calendar", selection: $draft.branch) {
                            Text("Residence Education").tag(CampusBranch.residence)
                            Text("LOCUS / FYLP Events").tag(CampusBranch.locus)
                        }
                        Divider()
                        Button("Save Draft & Close", systemImage: "square.and.arrow.down") { closeWithDraft() }
                    } label: {
                        HStack(spacing: 4) {
                            Image(draft.branch.asset).resizable().scaledToFit().frame(width: 28, height: 28).clipShape(Circle())
                            Image(systemName: "chevron.down").font(.caption2)
                        }
                    }.accessibilityLabel("Event calendar and draft options")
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
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.caption).foregroundStyle(.white.opacity(0.6))
            Text(label).foregroundStyle(.white.opacity(0.7))
            Spacer(minLength: 8)
            DatePicker(label, selection: selection, displayedComponents: [.date, .hourAndMinute])
                .datePickerStyle(.compact)
                .labelsHidden()
                .environment(\.timeZone, TimeZone(identifier: "America/Toronto")!)
        }
        .font(.brand(.subheadline)).frame(maxWidth: .infinity, minHeight: 52).padding(.horizontal, 16).padding(.vertical, 4)
        .accessibilityElement(children: .contain)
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
    private func chips(_ choices: [String], selected: Binding<[String]>) -> some View {
        TagFlowLayout(spacing: 8) {
            ForEach(choices, id: \.self) { choice in
                Button { toggle(choice, in: &selected.wrappedValue) } label: {
                    Text(choice).padding(.horizontal, 16).padding(.vertical, 10)
                        .background(selected.wrappedValue.contains(choice) ? .white.opacity(0.28) : .white.opacity(0.08), in: Capsule())
                }.buttonStyle(.plain).accessibilityAddTraits(selected.wrappedValue.contains(choice) ? .isSelected : [])
            }
        }
    }
    private func toggle<T: Equatable>(_ value: T, in values: inout [T]) { if values.contains(value) { values.removeAll { $0 == value } } else { values.append(value) } }

    @ViewBuilder private func panelView(_ panel: Panel) -> some View {
        switch panel {
        case .cover: EventCoverPicker(draft: $draft)
        case .description: RichDescriptionEditor(title: "Event Description", text: $draft.description)
        case .bring: RichDescriptionEditor(title: "What to Bring", text: $draft.whatToBring)
        case .location: DraftLocationPicker(draft: $draft)
        case .tags:
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("Event Tags").font(.brand(.headline))
                    chips(tagChoices, selected: $draft.tags)
                    Text("Browse Categories").font(.brand(.headline))
                    ForEach(EventCategory.allCases) { category in
                        Button { toggle(category, in: &draft.categories) } label: {
                            HStack { Text(category.rawValue); Spacer(); if draft.categories.contains(category) { Image(systemName: "checkmark") } }.padding(.vertical, 8)
                        }.buttonStyle(.plain)
                    }
                }.padding(24)
            }.navigationTitle("Event Tags").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { self.panel = nil } } }
        case .audience:
            List(["All students", "Residence students", "First-year students", "Upper-year students", "Graduate students", "LOCUS / FYLP participants"], id: \.self) { value in
                Button { draft.audience = value; self.panel = nil } label: {
                    HStack { Text(value); Spacer(); if draft.audience == value { Image(systemName: "checkmark") } }
                }.listRowBackground(Color.white.opacity(0.08))
            }.scrollContentBackground(.hidden)
                .navigationTitle("Target Audience").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { self.panel = nil } } }
        }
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

private struct DraftLocationPicker: View {
    @Binding var draft: EventDraft
    @Environment(\.dismiss) private var dismiss
    @State private var search = PlaceSearch()
    @State private var resolving = false
    @FocusState private var nameFocused: Bool

    private var query: String { draft.venueName.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var laurierMatches: [LaurierPlace] {
        LaurierPlaces.all.filter { place in
            draft.campuses.contains(place.campus) && (query.isEmpty || (place.name + (place.code ?? "")).localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        List {
            Section("Custom Location") {
                TextField("Building or venue name", text: $draft.venueName)
                    .focused($nameFocused)
                    .submitLabel(.done)
                    .onSubmit { nameFocused = false }
                TextField("Street address", text: $draft.address)
            }.listRowBackground(Color.white.opacity(0.08))
            if nameFocused, !query.isEmpty, !search.results.isEmpty {
                Section("Apple Maps") {
                    ForEach(search.results, id: \.self) { result in
                        Button { choose(result) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "mappin.circle.fill").font(.title3).foregroundStyle(.red)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(result.title)
                                    if !result.subtitle.isEmpty {
                                        Text(result.subtitle).font(.brand(.caption)).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                            }
                        }.disabled(resolving)
                    }
                }.listRowBackground(Color.white.opacity(0.08))
            }
            if !laurierMatches.isEmpty {
                Section("Laurier Buildings") {
                    ForEach(laurierMatches) { place in
                        Button {
                            draft.venueName = place.name
                            draft.address = place.venue.streetAddress
                            dismiss()
                        } label: { VStack(alignment: .leading) { Text(place.name); Text(place.campus + (place.code.map { " · " + $0 } ?? "")).font(.brand(.caption)).foregroundStyle(.secondary) } }
                    }
                }.listRowBackground(Color.white.opacity(0.08))
            }
        }
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Choose Location").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        .onChange(of: draft.venueName, initial: true) { _, _ in
            guard nameFocused || draft.venueName.isEmpty else { return }
            search.update(query: query, near: draft.campuses.first)
        }
        .onChange(of: nameFocused) { _, focused in
            if focused { search.update(query: query, near: draft.campuses.first) }
        }
    }

    private func choose(_ result: MKLocalSearchCompletion) {
        resolving = true
        Task {
            let place = await search.resolve(result)
            draft.venueName = place.name
            draft.address = place.address
            resolving = false
            dismiss()
        }
    }
}

@MainActor @Observable
private final class PlaceSearch: NSObject, MKLocalSearchCompleterDelegate {
    private(set) var results: [MKLocalSearchCompletion] = []
    @ObservationIgnored private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.pointOfInterest, .address]
    }

    func update(query: String, near campus: String?) {
        guard !query.isEmpty else { results = []; completer.cancel(); return }
        let center = switch campus {
        case "Brantford": CLLocationCoordinate2D(latitude: 43.1394, longitude: -80.2644)
        case "Milton": CLLocationCoordinate2D(latitude: 43.5183, longitude: -79.8774)
        default: CLLocationCoordinate2D(latitude: 43.4738, longitude: -80.5275)
        }
        completer.region = MKCoordinateRegion(center: center, latitudinalMeters: 25_000, longitudinalMeters: 25_000)
        completer.queryFragment = query
    }

    func resolve(_ completion: MKLocalSearchCompletion) async -> (name: String, address: String) {
        let fallback = (completion.title, completion.subtitle)
        guard let item = try? await MKLocalSearch(request: MKLocalSearch.Request(completion: completion)).start().mapItems.first else { return fallback }
        let name = item.name ?? completion.title
        let address: String?
        if #available(iOS 26, *) {
            address = item.address?.shortAddress ?? item.address?.fullAddress
        } else {
            address = item.placemark.title
        }
        return (name, address.flatMap { $0.isEmpty ? nil : $0 } ?? completion.subtitle)
    }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        MainActor.assumeIsolated { results = Array(self.completer.results.prefix(6)) }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        MainActor.assumeIsolated { results = [] }
    }
}
