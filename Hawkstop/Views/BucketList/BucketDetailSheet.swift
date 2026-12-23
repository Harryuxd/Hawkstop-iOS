import SwiftUI
import HawkstopKit

/// Shares the event sheet's presentation and scroll handoff, with experience-specific content.
struct BucketDetailSheet: View {
    let item: BucketItem
    var store: BucketListStore
    @Environment(\.eventSheet) private var sheet
    @Environment(\.dismiss) private var dismiss
    @Environment(EventStore.self) private var events
    @ScaledMetric(relativeTo: .headline) private var actionHeight = 56
    @State private var editingMemory = false
    @State private var givingFeedback = false
    @State private var feedbackSent = false
    @State private var openedEvent: CampusEvent?
    @State private var titleScrolledAway = false
    @State private var barBottom: CGFloat = 0
    private var completed: Bool { store.isCompleted(item) }
    private var campus: BucketCampus { store.selectedCampus ?? .waterloo }
    private var photo: BucketPhoto { item.photo(for: campus) }

    var body: some View {
        ScrollViewReader { proxy in
            content
                .overlay(alignment: .bottom) { completionAction(proxy) }
        }
        .sheet(isPresented: $editingMemory) { BucketCompletionSheet(item: item, store: store) }
        .sheet(isPresented: $givingFeedback) {
            BucketFeedbackSheet(item: item, campus: campus) { feedbackSent = true }
                .presentationDetents([.medium, .large])
        }
        .alert("Thanks!", isPresented: $feedbackSent) { Button("OK") {} } message: { Text("Your feedback went straight to the Hawkstop team.") }
        .eventDetailSheet(item: $openedEvent)
        .sensoryFeedback(.selection, trigger: completed)
        .sensoryFeedback(.selection, trigger: store.completedOptionIDs(for: item))
        .preferredColorScheme(.dark)
        .environment(\.colorScheme, .dark)
        .accessibilityAction(.escape) { close() }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                DetailHeroArtwork { Image(photo.assetName).resizable().scaledToFill() }
                    .accessibilityElement()
                    .accessibilityLabel(photo.caption)
                    .accessibilityAddTraits(.isImage)
                VStack(alignment: .leading, spacing: 26) {
                    heading
                    information
                    if item.isGrouped {
                        choices.id(Self.choicesID)
                    }
                    let upcoming = BucketEventMatcher.shared.events(for: item, in: events.index.upcoming)
                    if !completed && !upcoming.isEmpty {
                        upcomingEvents(Array(upcoming.prefix(5)))
                    }
                    if completed || store.reflection(for: item) != nil || store.proofImageURL(for: item) != nil {
                        memory
                    }
                    if let source = item.sourceURL {
                        Link(destination: source) {
                            HStack {
                                Label("Explore this experience", symbol: "arrow.up.right")
                                Spacer()
                                FASymbol("chevron.right").font(.appFont(.caption2)).foregroundStyle(.white.opacity(0.4))
                            }.font(.appFont(.subheadline, weight: .semibold)).frame(minHeight: 44)
                        }
                        .foregroundStyle(.white)
                    }
                    Button { givingFeedback = true } label: {
                        HStack {
                            Label("Give feedback on this experience", symbol: "flag")
                            Spacer()
                            FASymbol("chevron.right").font(.appFont(.caption2)).foregroundStyle(.white.opacity(0.4))
                        }.font(.appFont(.subheadline, weight: .semibold)).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.white)
                    VStack(alignment: .leading, spacing: 6) {
                        Label(photo.caption, symbol: "info.circle")
                        Link("Photo: \(photo.credit)", destination: photo.sourceURL)
                            .frame(minHeight: 44, alignment: .leading)
                    }
                    .font(.appFont(.caption)).foregroundStyle(.white.opacity(0.65)).tint(.white.opacity(0.65))
                }.padding(.horizontal, 24).padding(.bottom, 110)
            }
            .padding(.top, sheet.topInset)
            .eventSheetScroll()
        }
        .font(.appFont(.body))
        .coordinateSpace(name: "detail")
        .scrollIndicators(.hidden)
        .background { backdrop }
        .overlay(alignment: .top) {
            if titleScrolledAway {
                DetailBarBackdrop(barBottom: barBottom) { backdrop }
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .top) { toolbar }
    }

    private var backdrop: some View {
        PosterDetailBackdrop { Image(photo.assetName).resizable().scaledToFill() }
    }

    private var heading: some View {
        let titleThreshold = sheet.topInset + 36
        return VStack(alignment: .leading, spacing: 16) {
            Label(item.category.rawValue, systemImage: item.category.icon)
                .font(.appFont(.subheadline, weight: .semibold))
                .foregroundStyle(.white.opacity(0.68))
            Text(item.title).font(.appFont(.largeTitle, weight: .semibold))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .onGeometryChange(for: Bool.self) { $0.frame(in: .named("detail")).maxY < titleThreshold } action: { away in
                    withAnimation(.snappy(duration: 0.25)) { titleScrolledAway = away }
                }
            if let date = store.completedDate(for: item), completed {
                HStack(spacing: 12) {
                    Label("Experienced \(date.formatted(date: .abbreviated, time: .omitted))", symbol: "checkmark.circle.fill")
                        .font(.appFont(.subheadline, weight: .semibold))
                        .foregroundStyle(HawkstopColors.laurierGold)
                    Spacer(minLength: 0)
                    Button {
                        withAnimation(.snappy(duration: 0.25)) { store.toggleCompleted(item: item) }
                    } label: {
                        Text("Mark as to do").font(.appFont(.subheadline, weight: .semibold)).frame(minHeight: 30)
                    }
                    .buttonStyle(DetailFollowButtonStyle())
                    .accessibilityHint(item.isGrouped ? "Clears what you tried and removes \(item.points) points"
                                                      : "Removes \(item.points) points. Your memory is kept.")
                }
            }
            facts.padding(.top, 8)
        }
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: 18) {
            fact(item.campus == .all ? "Waterloo & Brantford" : item.campus.rawValue, subtitle: "Campus & community") {
                FASymbol("mappin.and.ellipse")
            }
            if let hours = item.hours {
                fact(hours, subtitle: "Posted hours · may change for holidays and exams") { FASymbol("clock") }
            }
            fact(item.year.shortTitle, subtitle: "Suggested year · go at your own pace") { FASymbol("graduationcap") }
            fact("\(item.points) points", subtitle: item.isGrouped ? "Earned once, however many you try" : "For your personal bucket list") {
                HawkCoin(size: 27)
            }
        }
    }

    /// Mirrors `EventDetailFacts` rows: a quiet 27pt icon column beside a bold line and a muted line.
    private func fact<Icon: View>(_ title: String, subtitle: String, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(alignment: .center, spacing: 14) {
            icon()
                .font(.appFont(size: 27, weight: .regular))
                .foregroundStyle(.white.opacity(0.42))
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.appFont(.subheadline, weight: .semibold))
                Text(subtitle).font(.appFont(.subheadline)).foregroundStyle(.white.opacity(0.68))
            }
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .combine)
    }

    private var information: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 16) {
                Text("About the Experience").font(.appFont(.headline)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
                Text(item.description).font(.appFont(.body)).lineSpacing(6).foregroundStyle(.white.opacity(0.88))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !item.tips.isEmpty {
                Divider().overlay(.white.opacity(0.12))
                VStack(alignment: .leading, spacing: 14) {
                    Text("Make It Happen").font(.appFont(.headline)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
                    Text(item.tips).font(.appFont(.subheadline)).lineSpacing(4).foregroundStyle(.white.opacity(0.88))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }.detailPanel()
    }

    private static let choicesID = "choices"

    private var choices: some View {
        let options = item.options(for: campus)
        let checked = store.completedOptionIDs(for: item)
        let done = options.filter { checked.contains($0.id) }.count
        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Choose one or more").font(.appFont(.headline)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
                Text(done == 0 ? "Check off each one you try. Your first one completes this experience."
                               : "\(done) of \(options.count) tried")
                    .font(.appFont(.subheadline)).foregroundStyle(.white.opacity(0.68))
                    .contentTransition(.numericText())
            }
            VStack(spacing: 0) {
                ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                    if index > 0 { Divider().overlay(.white.opacity(0.12)) }
                    choiceRow(option, isOn: checked.contains(option.id))
                }
            }
        }.detailPanel()
    }

    private func choiceRow(_ option: BucketOption, isOn: Bool) -> some View {
        HStack(spacing: 4) {
            Button {
                withAnimation(.snappy(duration: 0.25)) { store.toggleOption(option, of: item) }
            } label: {
                HStack(spacing: 14) {
                    FASymbol(isOn ? "checkmark.circle.fill" : "circle")
                        .font(.appFont(size: 22, weight: .regular))
                        .foregroundStyle(isOn ? HawkstopColors.laurierGold : .white.opacity(0.5))
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(option.title).font(.appFont(.subheadline, weight: .semibold)).foregroundStyle(.white)
                        if let detail = option.detail {
                            Text(detail).font(.appFont(.footnote)).foregroundStyle(.white.opacity(0.65))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
            .accessibilityValue(isOn ? "Tried" : "Not tried")
            if let url = option.sourceURL {
                Link(destination: url) {
                    FASymbol("arrow.up.right").font(.appFont(.footnote, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Open \(option.title) page")
            }
        }
    }

    private func upcomingEvents(_ upcoming: [CampusEvent]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Upcoming events that count").font(.appFont(.headline)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
                Text("Go to one of these to check this off.").font(.appFont(.subheadline)).foregroundStyle(.white.opacity(0.65))
            }
            VStack(spacing: 16) {
                ForEach(upcoming) { event in
                    OrganizerEventRow(event: event) { openedEvent = event }
                }
            }
        }
    }

    private var memory: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Your Memory").font(.appFont(.headline)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { editingMemory = true } label: {
                    Text("Edit").font(.appFont(.subheadline, weight: .semibold)).frame(minHeight: 30)
                }
                .buttonStyle(DetailFollowButtonStyle())
                .accessibilityLabel("Edit memory")
            }
            if let image = store.proofImage(for: item) {
                Image(uiImage: image).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .accessibilityLabel("Your photo of this experience")
            }
            if let reflection = store.reflection(for: item) {
                Text(reflection).font(.appFont(.body)).lineSpacing(6).foregroundStyle(.white.opacity(0.88))
            } else {
                Text("What made it memorable? Add a photo or a few words to keep this moment.")
                    .font(.appFont(.subheadline)).foregroundStyle(.white.opacity(0.65))
            }
        }
    }

    private var toolbar: some View {
        DetailSheetToolbar(title: item.title, showsTitle: titleScrolledAway, closeLabel: "Close experience", close: close) {
            ShareLink(item: "\(item.title) — My Laurier bucket list\n\(item.sourceURL?.absoluteString ?? "")") { DetailShareLabel() }
        }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("detail")).maxY } action: { barBottom = $0 }
    }

    private func completionAction(_ proxy: ScrollViewProxy) -> some View {
        let choosing = item.isGrouped && !completed
        return Button {
            if completed { editingMemory = true }
            else if choosing { withAnimation(.snappy) { proxy.scrollTo(Self.choicesID, anchor: .top) } }
            else { store.toggleCompleted(item: item) }
        } label: {
            HStack(spacing: 10) {
                FASymbol(completed ? "camera" : choosing ? "list.bullet" : "checkmark.circle.fill").font(.system(size: 18, weight: .semibold))
                Text(completed ? "Add a memory" : choosing ? "Choose what you tried" : "Mark as experienced")
            }
            .font(.appFont(.headline, weight: .bold))
            .padding(.horizontal, 30)
        }
        .buttonStyle(SizedGlassButtonStyle(height: actionHeight, cornerRadius: actionHeight / 2, tint: HawkstopColors.laurierGold, prominent: true))
        .shadow(color: HawkstopColors.laurierGold.opacity(0.22), radius: 24, y: 8)
        .padding(.horizontal, 24).padding(.bottom, 18 + sheet.bottomInset)
    }

    private func close() {
        if sheet.isPresented { sheet.close() } else { dismiss() }
    }
}
