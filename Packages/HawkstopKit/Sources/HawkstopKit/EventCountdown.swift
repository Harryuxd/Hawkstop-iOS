import Foundation

public enum EventCountdown {
    /// Only future starts in the next hour get a badge; round up to avoid showing zero minutes.
    public static func minutes(until start: Date, now: Date = .now) -> Int? {
        let remaining = start.timeIntervalSince(now)
        guard remaining > 0, remaining <= 3_600 else { return nil }
        return max(1, Int(ceil(remaining / 60)))
    }
}
