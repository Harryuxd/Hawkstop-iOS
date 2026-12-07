import SwiftUI
import Observation
import HawkstopKit

/// Interprets searches the app could not read on its own, once per phrase per session, through the worker.
@MainActor @Observable
final class RelatedSearch {
    static let shared = RelatedSearch()

    private var interpretations: [String: SearchInterpretation] = [:]
    private var failed: Set<String> = []

    func interpretation(for phrase: String) -> SearchInterpretation? { interpretations[phrase] }
    func hasFailed(_ phrase: String) -> Bool { failed.contains(phrase) }

    /// Waits for typing to settle first, so each keystroke of a word does not become a request.
    func resolve(_ phrase: String?) async {
        guard let phrase, interpretations[phrase] == nil, !failed.contains(phrase) else { return }
        try? await Task.sleep(for: .milliseconds(650))
        guard !Task.isCancelled else { return }
        if let interpretation = try? await EventSearchService.interpret(phrase, appKey: PushRegistration.appKey) {
            interpretations[phrase] = interpretation
        } else {
            failed.insert(phrase)
        }
    }
}

/// One search's results: exact matches, or related events when nothing matched and the query had words the
/// app could not read.
struct SearchOutcome {
    let query: EventSearchQuery
    let matches: [CampusEvent]
    let related: [CampusEvent]
    /// The phrase to send for interpretation, or nil when the fallback has nothing to add.
    let pendingPhrase: String?
    let isFindingRelated: Bool

    var shown: [CampusEvent] { matches.isEmpty ? related : matches }
    var isRelated: Bool { matches.isEmpty && !related.isEmpty }

    @MainActor init(events: [CampusEvent], text: String, category: EventCategory?, allowsRelated: Bool = true,
                    fallback: RelatedSearch = .shared) {
        query = EventSearchQuery.parse(text)
        matches = EventBrowsing.search(events, query: query, category: category)
        let phrase = query.phrase
        guard matches.isEmpty, allowsRelated, !query.unrecognized.isEmpty, phrase.count >= 3 else {
            related = []; pendingPhrase = nil; isFindingRelated = false
            return
        }
        if let interpretation = fallback.interpretation(for: phrase) {
            related = EventBrowsing.related(events, query: query, interpretation: interpretation, category: category)
            pendingPhrase = nil
            isFindingRelated = false
        } else {
            related = []
            pendingPhrase = fallback.hasFailed(phrase) ? nil : phrase
            isFindingRelated = pendingPhrase != nil
        }
    }
}

/// How the search was read, as chips: "Before exams · until Dec 11", "Brantford", "Free Food".
struct SearchUnderstoodRow: View {
    let query: EventSearchQuery
    var inset: CGFloat = 16

    private var chips: [(icon: FontAwesomeIcon, label: String)] {
        var chips: [(FontAwesomeIcon, String)] = []
        if let label = query.dateLabel { chips.append((.calendar, label)) }
        if let campus = query.campus { chips.append((.locationDot, campus)) }
        for concept in query.concepts where concept.isRecognized {
            guard let label = concept.label, !chips.contains(where: { $0.1 == label }) else { continue }
            let icon = EventTag(rawValue: label)?.faIcon ?? EventCategory(rawValue: label)?.faIcon ?? EventTag.freeStuffMerch.faIcon
            chips.append((icon, label))
        }
        return chips
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(chips, id: \.label) { chip in
                    HStack(spacing: 5) {
                        FAIcon(chip.icon, size: 11, color: HawkstopColors.violet)
                        Text(chip.label).font(.openSans(.caption, weight: .semibold)).foregroundStyle(HawkstopColors.textPrimary).lineLimit(1)
                    }
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(HawkstopColors.cardStroke))
                }
            }
        }
        .edgeToEdgeRow(inset: inset)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Searching for " + chips.map(\.label).joined(separator: ", "))
    }
}

struct RelatedSearchProgress: View {
    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text("Looking for related events…").font(.openSans(.subheadline, weight: .medium)).foregroundStyle(HawkstopColors.textSecondary)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 32)
        .accessibilityElement(children: .combine)
    }
}
