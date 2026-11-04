import Foundation
import HawkstopKit

/// One day of events. Views receive these slices instead of the whole catalog so SwiftUI
/// diffing compares only the rows each section owns.
struct EventDaySection: Identifiable, Equatable {
    let day: Date
    var events: [CampusEvent]
    var id: Date { day }

    static func group(_ events: [CampusEvent], calendar: Calendar = .current) -> [EventDaySection] {
        var sections: [EventDaySection] = []
        for event in events.sorted(by: { $0.startDate < $1.startDate }) {
            let day = calendar.startOfDay(for: event.startDate)
            if sections.last?.day == day { sections[sections.count - 1].events.append(event) }
            else { sections.append(EventDaySection(day: day, events: [event])) }
        }
        return sections
    }
}

/// Derived lookups rebuilt once per catalog change rather than on every view update.
struct EventIndex {
    private(set) var upcoming: [CampusEvent] = []
    private(set) var upcomingSections: [EventDaySection] = []
    private(set) var byDay: [Date: [CampusEvent]] = [:]
    private(set) var categoryCounts: [EventCategory: Int] = [:]
    /// The first upcoming (else latest) event for each organizer, for club strips.
    private(set) var organizers: [CampusEvent] = []
    private(set) var fixtures: [CampusEvent] = []

    init() {}

    init(_ events: [CampusEvent], now: Date = .now, calendar: Calendar = .current) {
        upcoming = events.filter { $0.isUpcoming(at: now) }
        upcomingSections = EventDaySection.group(upcoming, calendar: calendar)
        var seenOrganizers = Set<String>()
        for event in events {
            byDay[calendar.startOfDay(for: event.startDate), default: []].append(event)
            for category in event.categories { categoryCounts[category, default: 0] += 1 }
            if event.athletics != nil { fixtures.append(event) }
        }
        for event in upcoming + events where seenOrganizers.insert(event.organizer.id).inserted {
            organizers.append(event)
        }
    }

    func events(on day: Date) -> [CampusEvent] { byDay[day] ?? [] }
}
