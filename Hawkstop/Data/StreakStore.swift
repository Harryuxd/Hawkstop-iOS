import Foundation
import SwiftUI
import Observation
import HawkstopKit

public enum PointSourceType: String, Codable, Sendable {
    case dailyStreak = "Daily Streak"
    case bucketList = "Bucket List Challenge"
    case eventCheckin = "Event Check-in"
    case eventView = "Event View"
    case welcomeBonus = "Welcome Bonus"
    case dailyGame = "Hawkle"
    case eventShare = "Event Share"

    public var icon: String {
        switch self {
        case .dailyStreak: "flame.fill"
        case .bucketList: "trophy.fill"
        case .eventCheckin: "ticket.fill"
        case .eventView: "eye.fill"
        case .welcomeBonus: "sparkles"
        case .dailyGame: "square.grid.3x3.fill"
        case .eventShare: "square.and.arrow.up"
        }
    }

    public var color: Color {
        switch self {
        case .dailyStreak: Color(hex: 0xFF5722)
        case .bucketList: Color(hex: 0xF2A900)
        case .eventCheckin: Color(hex: 0x330072)
        case .eventView: Color(hex: 0xE87722)
        case .welcomeBonus: Color(hex: 0x10B981)
        case .dailyGame: Color(hex: 0x4B1B9C)
        case .eventShare: Color(hex: 0x00A3E0)
        }
    }
}

/// The outcome of tapping "Claim points" on an event.
public enum EventClaimResult: Sendable, Equatable {
    case claimed(Int)
    case alreadyClaimed
    case dailyLimitReached
}

public struct PointTransaction: Identifiable, Codable, Sendable {
    public let id: UUID
    public let date: Date
    public let amount: Int
    public let title: String
    public let sourceType: PointSourceType
    public let streakDay: Int?

    public init(
        id: UUID = UUID(),
        date: Date = Date(),
        amount: Int,
        title: String,
        sourceType: PointSourceType,
        streakDay: Int? = nil
    ) {
        self.id = id
        self.date = date
        self.amount = amount
        self.title = title
        self.sourceType = sourceType
        self.streakDay = streakDay
    }
}

public struct StreakDataPayload: Codable {
    public var currentStreak: Int
    public var longestStreak: Int
    public var totalPoints: Int
    public var lastLoginDate: Date?
    public var history: [PointTransaction]
    /// Optional so streak files saved before event claims existed still decode.
    public var claimedEventIDs: [String]?
    /// Bucket experience ID → points paid into the total. Optional for older files.
    public var bucketAwards: [Int: Int]?
    /// Optional so streak files saved before share awards existed still decode.
    public var sharedEventIDs: [String]?
    /// Optional so streak files saved before event check-ins existed still decode.
    public var checkIns: [CheckInRecord]?
}

@MainActor @Observable
public final class StreakStore {
    public static let shared = StreakStore()

    public private(set) var currentStreak: Int = 1
    public private(set) var longestStreak: Int = 1
    public private(set) var totalPoints: Int = 100
    public private(set) var lastLoginDate: Date? = nil
    public private(set) var history: [PointTransaction] = []
    public private(set) var claimedEventIDs: Set<String> = []
    /// Points paid into `totalPoints` for each completed bucket experience, so totals stay in sync with the Bucket tab.
    public private(set) var bucketAwards: [Int: Int] = [:]
    public private(set) var sharedEventIDs: Set<String> = []
    public private(set) var checkIns: [CheckInRecord] = []

    /// 30 points per event, at most 5 events a day (150 points).
    public static let eventClaimPoints = 30
    public static let dailyEventClaimLimit = 5
    /// 30 points per event shared, once per event, at most 5 events a day.
    public static let eventSharePoints = 30
    public static let dailyEventShareLimit = 5

    /// Transient state to trigger the Duolingo-style celebration sheet
    public var pendingCelebration: (points: Int, streak: Int)? = nil

    private var baseDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Hawkstop")
    }

    private var storageURL: URL {
        baseDirectory.appendingPathComponent("streak-data.json")
    }

    private static let torontoCalendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/Toronto")!
        return cal
    }()

    public init() {
        loadData()
    }

    // MARK: - 7-Day Cycle Schedule

    /// Returns points for a given day in the 7-day cycle (1..7)
    /// Day 1: 10, Day 2: 15, Day 3: 20, Day 4: 40, Day 5: 50, Day 6: 75, Day 7: 100
    /// Resets on day 8 back to 10 (Day 1 of next cycle), Day 9 to 15, etc.
    public static func points(forDayInCycle day: Int) -> Int {
        let normalizedDay = ((day - 1) % 7) + 1
        switch normalizedDay {
        case 1: return 10
        case 2: return 15
        case 3: return 20
        case 4: return 40
        case 5: return 50
        case 6: return 75
        case 7: return 100
        default: return 10
        }
    }

    /// Current day in the repeating 7-day cycle (1...7)
    public var currentCycleDay: Int {
        guard currentStreak > 0 else { return 1 }
        return ((currentStreak - 1) % 7) + 1
    }

    /// Points to be earned today (or that was earned today)
    public var todayPointsReward: Int {
        Self.points(forDayInCycle: currentCycleDay)
    }

    /// Points to be earned tomorrow if streak is continued
    public var tomorrowPointsReward: Int {
        Self.points(forDayInCycle: currentCycleDay + 1)
    }

    /// Whether today's daily streak login reward has already been claimed
    public var isClaimedToday: Bool {
        guard let last = lastLoginDate else { return false }
        return Self.torontoCalendar.isDateInToday(last)
    }

    // MARK: - Daily Check-in Logic

    @discardableResult
    public func checkDailyLogin() -> (awarded: Bool, points: Int, streak: Int) {
        let cal = Self.torontoCalendar
        let now = Date()

        if let last = lastLoginDate {
            if cal.isDateInToday(last) {
                // Already checked in today
                return (false, 0, currentStreak)
            } else if cal.isDateInYesterday(last) {
                // Streak continued consecutively!
                currentStreak += 1
            } else {
                // Missed a day or more: streak resets to 1
                currentStreak = 1
            }
        } else {
            // Very first login
            currentStreak = 1
        }

        longestStreak = max(longestStreak, currentStreak)
        lastLoginDate = now

        let pts = todayPointsReward
        totalPoints += pts

        let transaction = PointTransaction(
            date: now,
            amount: pts,
            title: "Day \(currentStreak) Streak Bonus",
            sourceType: .dailyStreak,
            streakDay: currentStreak
        )
        history.insert(transaction, at: 0)

        saveData()

        pendingCelebration = (points: pts, streak: currentStreak)
        return (true, pts, currentStreak)
    }

    // MARK: - Event Point Claims

    /// Number of events claimed today, in Toronto time.
    public var eventClaimsToday: Int {
        let cal = Self.torontoCalendar
        return history.filter { $0.sourceType == .eventView && cal.isDateInToday($0.date) }.count
    }

    public func hasClaimed(eventID: String) -> Bool { claimedEventIDs.contains(eventID) }

    @discardableResult
    public func claimEventPoints(eventID: String, title: String) -> EventClaimResult {
        guard !claimedEventIDs.contains(eventID) else { return .alreadyClaimed }
        guard eventClaimsToday < Self.dailyEventClaimLimit else { return .dailyLimitReached }

        let points = Self.eventClaimPoints
        totalPoints += points
        let transaction = PointTransaction(
            date: Date(),
            amount: points,
            title: title,
            sourceType: .eventView
        )
        history.insert(transaction, at: 0)
        claimedEventIDs.insert(eventID)
        saveData()
        return .claimed(points)
    }

    // MARK: - Event Shares

    /// Number of events whose share paid points today, in Toronto time.
    public var eventSharesToday: Int {
        let cal = Self.torontoCalendar
        return history.filter { $0.sourceType == .eventShare && cal.isDateInToday($0.date) }.count
    }

    public func hasShareAward(eventID: String) -> Bool { sharedEventIDs.contains(eventID) }

    @discardableResult
    public func awardEventShare(eventID: String, title: String) -> EventClaimResult {
        guard !sharedEventIDs.contains(eventID) else { return .alreadyClaimed }
        guard eventSharesToday < Self.dailyEventShareLimit else { return .dailyLimitReached }

        let points = Self.eventSharePoints
        totalPoints += points
        history.insert(PointTransaction(date: Date(), amount: points, title: "Shared: \(title)", sourceType: .eventShare), at: 0)
        sharedEventIDs.insert(eventID)
        saveData()
        return .claimed(points)
    }

    // MARK: - Event Check-ins

    public func checkIn(for eventID: String) -> CheckInRecord? { checkIns.first { $0.eventID == eventID } }

    /// Check-ins started today that are confirmed or still pending, the ones that count toward the daily limit.
    public var checkInsToday: Int {
        let now = Date()
        return checkIns.filter { $0.isActive(at: now) && CheckInPolicy.torontoCalendar.isDate($0.startedAt, inSameDayAs: now) }.count
    }

    /// The first of the two location readings. Points wait for `confirmCheckIn`.
    public func beginCheckIn(event: CampusEvent, at now: Date, uptime: TimeInterval) {
        guard checkIn(for: event.id) == nil else { return }
        checkIns.append(CheckInRecord(eventID: event.id, title: event.title, eventStart: event.startDate, eventEnd: event.endDate,
                                      startedAt: now, startedUptime: uptime))
        saveData()
    }

    @discardableResult
    public func confirmCheckIn(eventID: String, at now: Date) -> Int? {
        guard let index = checkIns.firstIndex(where: { $0.eventID == eventID }), !checkIns[index].isConfirmed else { return nil }
        checkIns[index].confirmedAt = now
        let points = CheckInPolicy.points
        totalPoints += points
        history.insert(PointTransaction(date: now, amount: points, title: "Checked in: \(checkIns[index].title)", sourceType: .eventCheckin), at: 0)
        saveData()
        return points
    }

    #if DEBUG
    /// Clears check-in records for retesting; points already earned stay.
    public func resetCheckIns() {
        checkIns = []
        saveData()
    }
    #endif

    // MARK: - Bucket List

    /// Pays in points for newly completed experiences and takes back points for un-completed ones,
    /// so the one points total always includes exactly the bucket experiences marked done.
    public func syncBucketCompletions(_ completed: [BucketItem]) {
        let current = Dictionary(completed.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var changed = false
        for item in current.values where bucketAwards[item.id] == nil {
            bucketAwards[item.id] = item.points
            totalPoints += item.points
            history.insert(PointTransaction(date: Date(), amount: item.points, title: item.title, sourceType: .bucketList), at: 0)
            changed = true
        }
        for (id, points) in bucketAwards where current[id] == nil {
            bucketAwards[id] = nil
            totalPoints = max(0, totalPoints - points)
            let title = BucketListCatalog.allItems.first { $0.id == id }?.title ?? "Bucket experience"
            history.insert(PointTransaction(date: Date(), amount: -points, title: "Unmarked: \(title)", sourceType: .bucketList), at: 0)
            changed = true
        }
        if changed { saveData() }
    }

    public func addPoints(amount: Int, title: String, type: PointSourceType) {
        totalPoints += amount
        let transaction = PointTransaction(
            date: Date(),
            amount: amount,
            title: title,
            sourceType: type
        )
        history.insert(transaction, at: 0)
        saveData()
    }

    // MARK: - Persistence

    private func saveData() {
        do {
            try FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
            let payload = StreakDataPayload(
                currentStreak: currentStreak,
                longestStreak: longestStreak,
                totalPoints: totalPoints,
                lastLoginDate: lastLoginDate,
                history: history,
                claimedEventIDs: Array(claimedEventIDs),
                bucketAwards: bucketAwards,
                sharedEventIDs: Array(sharedEventIDs),
                checkIns: checkIns
            )
            let data = try JSONEncoder().encode(payload)
            try data.write(to: storageURL, options: .atomic)
        } catch {
            print("Failed to save streak data: \(error)")
        }
    }

    private func loadData() {
        guard FileManager.default.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL),
              let payload = try? JSONDecoder().decode(StreakDataPayload.self, from: data) else {
            seedInitialDemoData()
            return
        }

        self.currentStreak = payload.currentStreak
        self.longestStreak = payload.longestStreak
        self.totalPoints = payload.totalPoints
        self.lastLoginDate = payload.lastLoginDate
        self.history = payload.history
        self.claimedEventIDs = Set(payload.claimedEventIDs ?? [])
        self.bucketAwards = payload.bucketAwards ?? [:]
        self.sharedEventIDs = Set(payload.sharedEventIDs ?? [])
        self.checkIns = payload.checkIns ?? []
    }

    /// Seeds realistic starter streak and history so the user immediately sees a functional ledger
    private func seedInitialDemoData() {
        let cal = Self.torontoCalendar
        let now = Date()

        // Seed as 3-day active streak (e.g. Day 1: 10 pts, Day 2: 15 pts, Day 3: 20 pts)
        let day1Date = cal.date(byAdding: .day, value: -2, to: now) ?? now
        let day2Date = cal.date(byAdding: .day, value: -1, to: now) ?? now

        let txWelcome = PointTransaction(
            date: cal.date(byAdding: .day, value: -3, to: now) ?? now,
            amount: 50,
            title: "Hawkstop Welcome Bonus",
            sourceType: .welcomeBonus
        )
        let tx1 = PointTransaction(
            date: day1Date,
            amount: 10,
            title: "Day 1 Streak Bonus",
            sourceType: .dailyStreak,
            streakDay: 1
        )
        let tx2 = PointTransaction(
            date: day2Date,
            amount: 15,
            title: "Day 2 Streak Bonus",
            sourceType: .dailyStreak,
            streakDay: 2
        )
        let tx3 = PointTransaction(
            date: now,
            amount: 20,
            title: "Day 3 Streak Bonus",
            sourceType: .dailyStreak,
            streakDay: 3
        )

        self.currentStreak = 3
        self.longestStreak = 5
        self.totalPoints = 50 + 10 + 15 + 20 // 95 points
        self.lastLoginDate = now
        self.history = [tx3, tx2, tx1, txWelcome]

        saveData()
    }
}
