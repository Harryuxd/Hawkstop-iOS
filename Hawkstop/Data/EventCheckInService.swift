import Foundation
import CoreLocation
import HawkstopKit

/// Reads one fresh location fix when a student taps Check in. Never tracks in the background.
@MainActor
final class EventCheckInService: NSObject {
    static let shared = EventCheckInService()

    enum LocationError: Error {
        case denied
        case preciseLocationOff
        case unavailable
    }

    private let manager = CLLocationManager()
    private var authorizationWaiters: [CheckedContinuation<Void, Never>] = []
    private var locationWaiter: CheckedContinuation<CLLocation?, Never>?
    private var request = 0
    private var bestFix: CLLocation?

    private override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func currentReading() async throws(LocationError) -> CheckInReading {
        if manager.authorizationStatus == .notDetermined {
            await withCheckedContinuation { continuation in
                authorizationWaiters.append(continuation)
                manager.requestWhenInUseAuthorization()
            }
        }
        guard [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) else { throw .denied }
        if manager.accuracyAuthorization == .reducedAccuracy {
            _ = try? await manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "EventCheckIn")
            guard manager.accuracyAuthorization == .fullAccuracy else { throw .preciseLocationOff }
        }
        guard let fix = await freshFix() else { throw .unavailable }
        return CheckInReading(
            latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude,
            horizontalAccuracy: fix.horizontalAccuracy, timestamp: fix.timestamp,
            isSimulated: fix.sourceInformation?.isSimulatedBySoftware ?? false,
            isFromAccessory: fix.sourceInformation?.isProducedByAccessory ?? false
        )
    }

    /// The most accurate fix within 15 seconds, returned early once one is good enough to judge.
    private func freshFix() async -> CLLocation? {
        finish()
        request += 1
        let current = request
        bestFix = nil
        return await withCheckedContinuation { continuation in
            locationWaiter = continuation
            manager.startUpdatingLocation()
            Task {
                try? await Task.sleep(for: .seconds(15))
                if self.request == current { self.finish() }
            }
        }
    }

    private func finish() {
        guard let waiter = locationWaiter else { return }
        locationWaiter = nil
        manager.stopUpdatingLocation()
        waiter.resume(returning: bestFix)
    }

    private func receive(_ locations: [CLLocation]) {
        for fix in locations where fix.horizontalAccuracy >= 0 && abs(fix.timestamp.timeIntervalSinceNow) <= CheckInPolicy.maximumReadingAge {
            if bestFix.map({ fix.horizontalAccuracy < $0.horizontalAccuracy }) ?? true { bestFix = fix }
        }
        if let bestFix, bestFix.horizontalAccuracy <= CheckInPolicy.maximumAccuracyMeters / 2 { finish() }
    }

    private func authorizationChanged() {
        guard manager.authorizationStatus != .notDetermined else { return }
        let waiters = authorizationWaiters
        authorizationWaiters = []
        waiters.forEach { $0.resume() }
    }

    /// The time from a server's `Date` header, so a phone clock set to an event's hours doesn't open its check-in.
    /// Offline, the phone clock is all there is.
    static func trustedNow() async -> Date {
        var request = URLRequest(url: URL(string: "https://www.apple.com")!, timeoutInterval: 3)
        request.httpMethod = "HEAD"
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let header = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Date"),
              let date = httpDateFormatter.date(from: header) else { return .now }
        return date
    }

    private static let httpDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter
    }()
}

extension EventCheckInService: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in self.receive(locations) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard (error as? CLError)?.code == .denied else { return }
        Task { @MainActor in self.finish() }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.authorizationChanged() }
    }
}
