import Foundation

/// One student's check-in to one event. Pending until a second location reading confirms they stayed.
public struct CheckInRecord: Codable, Hashable, Sendable, Identifiable {
    public let eventID: String
    public let title: String
    public let eventStart: Date
    public let eventEnd: Date
    public let startedAt: Date
    /// `ProcessInfo.systemUptime` at the first reading. Unlike the wall clock, it can't be moved forward in Settings.
    public let startedUptime: TimeInterval
    public var confirmedAt: Date?

    public var id: String { eventID }
    public var isConfirmed: Bool { confirmedAt != nil }

    public init(eventID: String, title: String, eventStart: Date, eventEnd: Date, startedAt: Date, startedUptime: TimeInterval, confirmedAt: Date? = nil) {
        self.eventID = eventID
        self.title = title
        self.eventStart = eventStart
        self.eventEnd = eventEnd
        self.startedAt = startedAt
        self.startedUptime = startedUptime
        self.confirmedAt = confirmedAt
    }

    /// Confirmed, or still pending inside its confirm window. Expired pending check-ins free their slot.
    public func isActive(at now: Date) -> Bool {
        isConfirmed || now <= CheckInPolicy.confirmClosesAt(eventEnd: eventEnd)
    }
}

/// A location fix, reduced to what the rules need so the policy stays free of CoreLocation.
public struct CheckInReading: Hashable, Sendable {
    public let latitude: Double
    public let longitude: Double
    public let horizontalAccuracy: Double
    public let timestamp: Date
    public let isSimulated: Bool
    public let isFromAccessory: Bool

    public init(latitude: Double, longitude: Double, horizontalAccuracy: Double, timestamp: Date, isSimulated: Bool = false, isFromAccessory: Bool = false) {
        self.latitude = latitude
        self.longitude = longitude
        self.horizontalAccuracy = horizontalAccuracy
        self.timestamp = timestamp
        self.isSimulated = isSimulated
        self.isFromAccessory = isFromAccessory
    }
}

public extension CampusEvent {
    /// An official-style listing at a given spot, for trying check-ins away from campus. Only Xcode builds create these.
    static func checkInTest(number: Int, start: Date, latitude: Double, longitude: Double) -> CampusEvent {
        CampusEvent(
            id: "test-checkin-\(UUID().uuidString)", title: "Check-in test \(number)", subtitle: "Hawkstop Test",
            description: "A test event for trying event check-ins. It only exists in builds installed from Xcode.",
            category: .campus, startDate: start, endDate: start.addingTimeInterval(2 * 3600),
            venue: CampusVenue(id: "test-checkin-venue", name: "Test location", streetAddress: "Test location", city: "Waterloo",
                               latitude: latitude, longitude: longitude),
            buildingName: "Test location", roomNumber: nil,
            organizer: Organizer(id: "hawkstop-test", name: "Hawkstop Test", abbreviation: "HT", department: "Hawkstop", campus: "Waterloo"),
            attendeeCount: 0, priceLabel: "Free", ticketURL: nil, tags: [], hawkPoints: 0)
    }
}

/// Every rule for earning points by attending an event. Change a limit here and the app and the Points Rules page follow.
public enum CheckInPolicy {
    public static let points = 150
    public static let opensBeforeStart: TimeInterval = 15 * 60
    public static let minimumStay: TimeInterval = 10 * 60
    public static let confirmGraceAfterEnd: TimeInterval = 15 * 60
    public static let radiusMeters: Double = 100
    public static let maximumAccuracyMeters: Double = 50
    public static let maximumReadingAge: TimeInterval = 15
    public static let maximumOverlapping = 2
    public static let dailyLimit = 3

    public static let torontoCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        return calendar
    }()

    // MARK: Eligibility and timing

    /// Official, in-person listings with a real start, end and room (a campus-only listing's pin is the middle of campus). Events made in the app don't count, so nobody can host themselves daily.
    /// `allowingCreated` lets them through for developer testing.
    public static func isEligible(_ event: CampusEvent, allowingCreated: Bool = false) -> Bool {
        (event.authoredDetails == nil || allowingCreated)
            && event.calendarBranch != .athletics
            && !event.isAllDay && !event.isTimeTBA
            && event.endDate > event.startDate
            && event.venue.latitude != nil && event.venue.longitude != nil
            && event.venue.hasPhysicalLocation
            && event.placeholderCampus == nil
            && !event.prefersMeetingLink
    }

    public static func opensAt(_ event: CampusEvent) -> Date { event.startDate.addingTimeInterval(-opensBeforeStart) }
    /// The first reading has to leave time to stay the minimum before the event ends.
    public static func lastStartAt(_ event: CampusEvent) -> Date { event.endDate.addingTimeInterval(-minimumStay) }
    public static func confirmClosesAt(eventEnd: Date) -> Date { eventEnd.addingTimeInterval(confirmGraceAfterEnd) }

    public enum Phase: Equatable, Sendable {
        case notToday
        case opensLater(Date)
        case open
        case closed
    }

    /// Whether a new check-in can start now.
    public static func phase(for event: CampusEvent, now: Date) -> Phase {
        if now < opensAt(event) {
            return torontoCalendar.isDate(event.startDate, inSameDayAs: now) ? .opensLater(opensAt(event)) : .notToday
        }
        return now <= lastStartAt(event) ? .open : .closed
    }

    // MARK: Limits

    public enum Blocker: Equatable, Sendable {
        case alreadyCheckedIn
        case tooManyAtOnce
        case dailyLimit
    }

    public static func blocker(for event: CampusEvent, records: [CheckInRecord], now: Date) -> Blocker? {
        if records.contains(where: { $0.eventID == event.id }) { return .alreadyCheckedIn }
        let active = records.filter { $0.isActive(at: now) }
        let overlapping = active.filter { $0.eventStart < event.endDate && event.startDate < $0.eventEnd }
        if overlapping.count >= maximumOverlapping { return .tooManyAtOnce }
        let today = active.filter { torontoCalendar.isDate($0.startedAt, inSameDayAs: now) }
        if today.count >= dailyLimit { return .dailyLimit }
        return nil
    }

    // MARK: Location

    public enum ReadingProblem: Equatable, Sendable {
        case unverified
        case imprecise
        case stale
        case tooFar(meters: Int)
    }

    public static func problem(with reading: CheckInReading, at event: CampusEvent, now: Date) -> ReadingProblem? {
        if reading.isSimulated || reading.isFromAccessory { return .unverified }
        if reading.horizontalAccuracy < 0 || reading.horizontalAccuracy > maximumAccuracyMeters { return .imprecise }
        if abs(now.timeIntervalSince(reading.timestamp)) > maximumReadingAge { return .stale }
        guard let latitude = event.venue.latitude, let longitude = event.venue.longitude else { return .tooFar(meters: .max) }
        let meters = distance(fromLatitude: reading.latitude, longitude: reading.longitude, toLatitude: latitude, longitude: longitude)
        return meters <= radiusMeters ? nil : .tooFar(meters: Int(meters.rounded()))
    }

    /// Great-circle distance in metres.
    public static func distance(fromLatitude lat1: Double, longitude lon1: Double, toLatitude lat2: Double, longitude lon2: Double) -> Double {
        let radians = Double.pi / 180
        let dLat = (lat2 - lat1) * radians
        let dLon = (lon2 - lon1) * radians
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(lat1 * radians) * cos(lat2 * radians) * sin(dLon / 2) * sin(dLon / 2)
        return 6_371_000 * 2 * atan2(sqrt(a), sqrt(1 - a))
    }

    // MARK: Confirming

    public enum ConfirmState: Equatable, Sendable {
        case confirmed
        case waiting(remaining: TimeInterval)
        case ready
        case expired
    }

    /// Both clocks must agree the minimum stay has passed: moving the wall clock forward doesn't move uptime.
    /// Uptime restarts after a reboot, so then only the wall clock is available.
    public static func confirmState(for record: CheckInRecord, now: Date, uptime: TimeInterval) -> ConfirmState {
        if record.isConfirmed { return .confirmed }
        if now > confirmClosesAt(eventEnd: record.eventEnd) { return .expired }
        let wallElapsed = now.timeIntervalSince(record.startedAt)
        let elapsed = uptime >= record.startedUptime ? min(wallElapsed, uptime - record.startedUptime) : wallElapsed
        return elapsed >= minimumStay ? .ready : .waiting(remaining: minimumStay - elapsed)
    }
}
