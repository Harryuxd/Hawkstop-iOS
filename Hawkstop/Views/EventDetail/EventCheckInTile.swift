import SwiftUI
import UIKit
import HawkstopKit

/// "Check in" for points at the event: a first location reading, then a second after the minimum stay.
struct EventCheckInTile: View {
    let event: CampusEvent
    let width: CGFloat
    let height: CGFloat
    /// Called with the points once a check-in is confirmed, so the sheet can celebrate.
    let onConfirmed: (Int) -> Void

    /// Xcode builds also accept events made with Create Event, for testing check-ins anywhere.
    #if DEBUG
    static let allowsCreatedEvents = true
    #else
    static let allowsCreatedEvents = false
    #endif

    @Environment(EventStore.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var streak = StreakStore.shared
    @State private var working = false
    @State private var problem: CheckInProblem?
    @State private var router = NotificationRouter.shared

    /// On the event's day, or while a check-in for it is underway or done.
    static func isShown(for event: CampusEvent, streak: StreakStore, now: Date = .now) -> Bool {
        guard CheckInPolicy.isEligible(event, allowingCreated: allowsCreatedEvents) else { return false }
        if streak.checkIn(for: event.id) != nil { return true }
        switch CheckInPolicy.phase(for: event, now: now) {
        case .opensLater, .open: return true
        case .notToday, .closed: return false
        }
    }

    private enum Display: Equatable {
        case opensLater(Date), open, blocked(CheckInPolicy.Blocker), waiting(TimeInterval), ready, confirmed, expired, closed
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            let display = display(at: context.date)
            Button { tapped(display) } label: { label(display) }
                .buttonStyle(QuickTileStyle(height: height, fill: isFilled(display) ? HawkstopColors.olive : nil))
                .disabled(working || isInert(display))
                .accessibilityLabel(accessibilityLabel(display))
        }
        .task(id: router.confirmingCheckInEventID) {
            // Opened from the "Confirm your check-in" reminder: confirm straight away when it's time.
            guard router.confirmingCheckInEventID == event.id else { return }
            router.confirmingCheckInEventID = nil
            try? await Task.sleep(for: .milliseconds(600))
            switch display(at: .now) {
            case .ready: await run(confirming: true)
            case .waiting(let remaining): problem = .waiting(minutes: Self.minutes(remaining))
            default: break
            }
        }
        .alert(problem?.title ?? "", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } }), presenting: problem) { problem in
            if problem.offersSettings {
                Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                Button("Not Now", role: .cancel) {}
            } else {
                Button("OK", role: .cancel) {}
            }
        } message: { problem in
            Text(problem.message)
        }
    }

    // MARK: State

    private func display(at now: Date) -> Display {
        if let record = streak.checkIn(for: event.id) {
            switch CheckInPolicy.confirmState(for: record, now: now, uptime: ProcessInfo.processInfo.systemUptime) {
            case .confirmed: return .confirmed
            case .waiting(let remaining): return .waiting(remaining)
            case .ready: return .ready
            case .expired: return .expired
            }
        }
        switch CheckInPolicy.phase(for: event, now: now) {
        case .opensLater(let date): return .opensLater(date)
        case .notToday, .closed: return .closed
        case .open:
            if let blocker = CheckInPolicy.blocker(for: event, records: streak.checkIns, now: now) { return .blocked(blocker) }
            return .open
        }
    }

    private func isFilled(_ display: Display) -> Bool { display == .open || display == .ready }
    /// Blocked tiles stay tappable so the student can read why.
    private func isInert(_ display: Display) -> Bool {
        switch display {
        case .opensLater, .confirmed, .expired, .closed: true
        case .open, .ready, .blocked, .waiting: false
        }
    }

    // MARK: Label

    @ViewBuilder private func label(_ display: Display) -> some View {
        VStack(spacing: 7) {
            if working {
                ProgressView().tint(.white).frame(height: 24)
                caption("Locating…")
            } else {
                switch display {
                case .open:
                    pointsLine
                    caption("Check in")
                case .ready:
                    pointsLine
                    caption("Confirm")
                case .opensLater(let date):
                    FASymbol("clock").font(.openSans(.title3)).frame(height: 24)
                    caption("Opens \(date.formatted(date: .omitted, time: .shortened))")
                case .waiting(let remaining):
                    FASymbol("clock").font(.openSans(.title3)).frame(height: 24)
                    caption("Confirm in \(Self.minutes(remaining)) min")
                case .confirmed:
                    FASymbol("checkmark.circle.fill").font(.openSans(.title3)).frame(height: 24)
                    caption("Checked in")
                case .blocked(let blocker):
                    pointsLine
                    caption(blocker == .dailyLimit ? "Limit reached" : "2 at once")
                case .expired, .closed:
                    FASymbol("clock").font(.openSans(.title3)).frame(height: 24)
                    caption("Check-in closed")
                }
            }
        }
        .padding(.horizontal, 6)
        .frame(width: width)
    }

    private var pointsLine: some View {
        HStack(spacing: 4) {
            HawkCoin(size: 20, relativeTo: .title3)
            Text("\(CheckInPolicy.points)").font(.openSans(.title3, weight: .bold))
        }
        .frame(height: 24)
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.openSans(.footnote, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
    }

    private func accessibilityLabel(_ display: Display) -> String {
        switch display {
        case .open: "Check in for \(CheckInPolicy.points) Hawk Points"
        case .ready: "Confirm check-in for \(CheckInPolicy.points) Hawk Points"
        case .opensLater(let date): "Check-in opens at \(date.formatted(date: .omitted, time: .shortened))"
        case .waiting(let remaining): "Checked in. Confirm in \(Self.minutes(remaining)) minutes"
        case .confirmed: "Checked in, \(CheckInPolicy.points) Hawk Points earned"
        case .blocked(let blocker): blocker == .dailyLimit ? "Daily check-in limit reached" : "Already checked in to \(CheckInPolicy.maximumOverlapping) events at this time"
        case .expired, .closed: "Check-in closed"
        }
    }

    private static func minutes(_ interval: TimeInterval) -> Int { max(1, Int((interval / 60).rounded(.up))) }

    // MARK: Actions

    private func tapped(_ display: Display) {
        switch display {
        case .open: Task { await run(confirming: false) }
        case .ready: Task { await run(confirming: true) }
        case .blocked(let blocker): problem = blocker == .dailyLimit ? .dailyLimit : .tooManyAtOnce
        case .waiting(let remaining): problem = .waiting(minutes: Self.minutes(remaining))
        case .opensLater, .confirmed, .expired, .closed: break
        }
    }

    private func run(confirming: Bool) async {
        working = true
        defer { working = false }
        let reading: CheckInReading
        do {
            reading = try await EventCheckInService.shared.currentReading()
        } catch {
            switch error {
            case .denied: problem = .locationOff
            case .preciseLocationOff: problem = .preciseOff
            case .unavailable: problem = .weakSignal
            }
            return
        }
        switch CheckInPolicy.problem(with: reading, at: event, now: .now) {
        case .unverified: problem = .unverified; return
        case .imprecise, .stale: problem = .weakSignal; return
        case .tooFar(let meters): problem = .tooFar(meters: meters, place: event.shortPlace); return
        case nil: break
        }
        let now = await EventCheckInService.trustedNow()
        let uptime = ProcessInfo.processInfo.systemUptime
        let notifications = EventNotifications()
        if confirming {
            guard let record = streak.checkIn(for: event.id) else { return }
            switch CheckInPolicy.confirmState(for: record, now: now, uptime: uptime) {
            case .waiting(let remaining): problem = .waiting(minutes: Self.minutes(remaining)); return
            case .expired: problem = .expired; return
            case .confirmed: return
            case .ready: break
            }
            guard let points = streak.confirmCheckIn(eventID: event.id, at: now) else { return }
            notifications.cancelCheckInConfirmation(eventID: event.id)
            onConfirmed(points)
        } else {
            switch CheckInPolicy.phase(for: event, now: now) {
            case .open: break
            case .opensLater(let date): problem = .notOpen(date); return
            case .notToday, .closed: problem = .closed; return
            }
            if let blocker = CheckInPolicy.blocker(for: event, records: streak.checkIns, now: now) {
                problem = blocker == .dailyLimit ? .dailyLimit : .tooManyAtOnce
                return
            }
            streak.beginCheckIn(event: event, at: now, uptime: uptime)
            store.showToast("Checked in. Confirm in \(Int(CheckInPolicy.minimumStay / 60)) min", symbol: "clock")
            await notifications.scheduleCheckInConfirmation(eventID: event.id, title: event.title, after: CheckInPolicy.minimumStay)
        }
    }
}

private enum CheckInProblem: Identifiable {
    case locationOff, preciseOff, weakSignal, unverified
    case tooFar(meters: Int, place: String)
    case notOpen(Date), closed, expired
    case tooManyAtOnce, dailyLimit
    case waiting(minutes: Int)

    var id: String { title }

    var offersSettings: Bool {
        switch self {
        case .locationOff, .preciseOff: true
        default: false
        }
    }

    var title: String {
        switch self {
        case .locationOff: "Location is off for Hawkstop"
        case .preciseOff: "Precise Location is off"
        case .weakSignal: "Can't get a precise location"
        case .unverified: "We couldn't verify your location"
        case .tooFar: "You're not at the event yet"
        case .notOpen: "Check-in isn't open yet"
        case .closed: "Check-in has closed"
        case .expired: "Check-in closed"
        case .tooManyAtOnce: "Already checked in to \(CheckInPolicy.maximumOverlapping) events at this time"
        case .dailyLimit: "Daily check-in limit reached"
        case .waiting: "Stay a little longer"
        }
    }

    var message: String {
        switch self {
        case .locationOff:
            "Turn on location in Settings to check in. Hawkstop only checks it when you tap Check in."
        case .preciseOff:
            "Turn on Precise Location for Hawkstop in Settings so we can confirm you're at the event."
        case .weakSignal:
            "Move closer to a window or step outside, then try again."
        case .unverified:
            "Turn off any app or accessory that changes your location, then try again."
        case .tooFar(let meters, let place):
            "You're about \(Self.distance(meters)) away. Check in when you're at \(place)."
        case .notOpen(let date):
            "Check-in opens at \(date.formatted(date: .omitted, time: .shortened)), \(Int(CheckInPolicy.opensBeforeStart / 60)) minutes before the event starts."
        case .closed:
            "New check-ins close \(Int(CheckInPolicy.minimumStay / 60)) minutes before the event ends."
        case .expired:
            "This check-in wasn't confirmed in time, so no points were added."
        case .tooManyAtOnce:
            "You can check in to at most \(CheckInPolicy.maximumOverlapping) events happening at the same time."
        case .dailyLimit:
            "You can check in to \(CheckInPolicy.dailyLimit) events a day. Come back tomorrow."
        case .waiting(let minutes):
            "Stay at the event and confirm in about \(minutes) min. We'll send a reminder."
        }
    }

    private static func distance(_ meters: Int) -> String {
        meters >= 1000
            ? Measurement(value: Double(meters) / 1000, unit: UnitLength.kilometers).formatted(.measurement(width: .abbreviated, numberFormatStyle: .number.precision(.fractionLength(1))))
            : "\(Int((Double(meters) / 10).rounded()) * 10) m"
    }
}
