import SwiftUI
import HawkstopKit

struct BrowseHeader: View {
    let title: String
    var body: some View {
        HStack(spacing: 12) {
            Text(title).font(.brand(size: 28, weight: .bold))
            Spacer()
        }.foregroundStyle(HawkstopColors.textPrimary).padding(.vertical, 8)
    }
}

/// Day-grouped rows that reveal a week at a time; a skeleton footer loads the next batch as it scrolls in.
struct DatedEventList: View {
    @Environment(EventStore.self) private var store
    let sections: [EventDaySection]
    let open: (CampusEvent) -> Void
    private static let batch = 7
    @State private var visibleDays = DatedEventList.batch

    init(sections: [EventDaySection], open: @escaping (CampusEvent) -> Void) {
        self.sections = sections
        self.open = open
    }

    init(events: [CampusEvent], open: @escaping (CampusEvent) -> Void) {
        self.init(sections: EventDaySection.group(events), open: open)
    }

    var body: some View {
        if sections.isEmpty && store.isLoadingFirstFeed {
            EventListSkeleton(count: 4)
        } else if sections.isEmpty {
            AppEmptyState(title: "Nothing Here, Yet", message: "There are no events to show right now.", icon: .calendar)
        } else {
            ForEach(sections.prefix(visibleDays)) { section in
                DatedEventSection(section: section, open: open)
            }
            if sections.count > visibleDays {
                EventRowSkeleton()
                    .onAppear { visibleDays += Self.batch }
                    .accessibilityElement().accessibilityLabel("Loading more events")
            }
        }
    }
}

/// The day header is a row rather than a section header, so a plain list scrolls it away instead of pinning it.
private struct DatedEventSection: View {
    let section: EventDaySection
    let open: (CampusEvent) -> Void
    var body: some View {
        HStack(spacing: 8) {
            Text(Calendar.current.isDateInToday(section.day) ? "Today" : section.day.formatted(.dateTime.weekday(.wide))).font(.brand(.subheadline, weight: .bold))
            Text(Calendar.current.isDate(section.day, equalTo: .now, toGranularity: .year)
                 ? section.day.formatted(.dateTime.month(.abbreviated).day())
                 : section.day.formatted(.dateTime.month(.abbreviated).day().year())).font(.brand(.subheadline)).foregroundStyle(HawkstopColors.textSecondary)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
        .trackedDayHeader(section.day)
        .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 0, trailing: 20))
        .listRowSeparator(.hidden).listRowBackground(Color.clear)
        ForEach(section.events) { event in
            EventRow(event: event) { open(event) }
        }
    }
}

struct ClubStrip: View {
    @Environment(EventStore.self) private var store
    let open: (CampusEvent) -> Void
    private var clubs: [OrganizerProfile] { store.allOrganizerDirectory }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Campus Organizers").sectionTitleFont()
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 16) {
                    ForEach(clubs, id: \.organizer.id) { profile in
                        NavigationLink {
                            CategoryClubDetailView(type: .club(profile.organizer), open: open)
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                OrganizerMark(profile: profile, event: store.allIndex.organizers.first { $0.organizer.id == profile.organizer.id })
                                Text(profile.organizer.name).font(.brand(.caption, weight: .medium)).lineLimit(2)
                                    .multilineTextAlignment(.leading).frame(width: 92, alignment: .leading)
                            }
                        }.buttonStyle(.plain)
                    }
                }
            }
            .edgeToEdgeRow()
        }
    }
}

