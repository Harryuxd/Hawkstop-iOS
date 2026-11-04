import Foundation

/// Design fixtures inspired by the migration brief, not verified live listings.
public enum MockEventsStore {
    public static func events(relativeTo date: Date = .now, calendar: Calendar = .current) -> [CampusEvent] {
        let hawkTeam = Organizer(id: "hawk-team", name: "Hawk Team", abbreviation: "HT", department: "Students’ Union", campus: "Brantford")
        let lounge = Organizer(id: "level-one", name: "Level 1 Lounge", abbreviation: "L1", department: "Dean of Students", campus: "Brantford")
        let specs: [(String, String, EventCategory, String, Organizer, [String])] = [
            ("dj-night", "DJ Night", .music, "Grand River Hall", hawkTeam, ["Music", "Party / Dance"]),
            ("homecoming", "Homecoming Hype-up", .campus, "One Market", lounge, ["Food", "Free stuff", "Music"]),
            ("sports-trivia", "Sports Trivia Night", .athletics, "One Market", lounge, ["Sports", "Competitive", "Gaming"]),
            ("uno", "Uno Tournament", .hobbies, "Level 1 Lounge", hawkTeam, ["Gaming", "Food", "Free stuff"]),
            ("bingo", "Bingo Night", .social, "Hudson’s Public", hawkTeam, ["Free stuff", "Food"])
        ]
        let day = calendar.startOfDay(for: date)
        return specs.enumerated().map { index, item in
            let start = calendar.date(byAdding: .hour, value: 19 + index * 24, to: day) ?? date
            return CampusEvent(id: item.0, title: item.1, subtitle: "Good people. Great campus energy.",
                description: "Make room for a little campus life. Meet fellow Golden Hawks, bring your friends, and discover something new together. This is a demo event for the native Hawkstop redesign; dates, attendance, and admission are illustrative.",
                category: item.2, startDate: start, endDate: start.addingTimeInterval(7200),
                venue: item.0 == "dj-night" ? LaurierVenues.grandRiverHall : (item.0 == "bingo" ? LaurierVenues.hudsonPublic : LaurierVenues.oneMarket),
                buildingName: item.3, roomNumber: item.0 == "uno" ? "Level 1 Lounge" : nil, organizer: item.4,
                attendeeCount: [156, 92, 48, 32, 64][index], priceLabel: "Free", ticketURL: nil,
                tags: item.5, hawkPoints: 5)
        }
    }
}
