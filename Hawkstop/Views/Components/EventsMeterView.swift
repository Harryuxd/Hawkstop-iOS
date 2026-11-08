import SwiftUI
import HawkstopKit

public enum EventsMeterScope: String, CaseIterable, Identifiable {
    case today = "Today"
    case thisWeek = "This week"

    public var id: String { rawValue }
}

public struct EventsMeterView: View {
    @Environment(EventStore.self) private var store
    @State private var scope: EventsMeterScope = .thisWeek

    private static let toronto: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        return calendar
    }()

    public init(initialScope: EventsMeterScope = .thisWeek) {
        _scope = State(initialValue: initialScope)
    }

    // MARK: - Event Calculations

    private var calendar: Calendar {
        Self.toronto
    }

    /// Events starting in the scope, beside the campus's usual volume for the same span: the median of the six weeks
    /// before and three weeks after (the same weekday, for today). Feeds publish and prune at different rates, so a
    /// fixed threshold either always or never reads busy.
    private struct Reading {
        let count: Int
        let usual: Int

        var filledBars: Int {
            guard count > 0 else { return 0 }
            return min(max(Int((Double(count) / Double(max(usual, 1)) * 5).rounded()), 1), 10)
        }

        var status: String {
            guard count > 0 else { return "No events" }
            let ratio = Double(count) / Double(max(usual, 1))
            if ratio < 0.7 { return "Quieter than usual" }
            if ratio <= 1.3 { return "About usual" }
            if ratio <= 1.8 { return "Busier than usual" }
            return "Packed! 🔥"
        }
    }

    private var reading: Reading {
        let today = calendar.startOfDay(for: .now)
        var perDay: [Int: Int] = [:]
        for event in store.events {
            let offset = calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: event.startDate)).day ?? .min
            if (-42..<28).contains(offset) { perDay[offset, default: 0] += 1 }
        }
        let comparisonWeeks = [-6, -5, -4, -3, -2, -1, 1, 2, 3]
        switch scope {
        case .today:
            return Reading(count: perDay[0] ?? 0, usual: Self.median(comparisonWeeks.map { perDay[$0 * 7] ?? 0 }))
        case .thisWeek:
            let total = { (week: Int) in (0..<7).reduce(0) { $0 + (perDay[week * 7 + $1] ?? 0) } }
            return Reading(count: total(0), usual: Self.median(comparisonWeeks.map(total)))
        }
    }

    private static func median(_ values: [Int]) -> Int {
        let sorted = values.sorted()
        return sorted.isEmpty ? 0 : sorted[sorted.count / 2]
    }

    private var countSummary: String {
        let noun = reading.count == 1 ? "event" : "events"
        switch scope {
        case .today: return "\(reading.count) \(noun) today"
        case .thisWeek: return "\(reading.count) \(noun) in the next 7 days"
        }
    }

    public var body: some View {
        let reading = reading
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: "gauge.with.needle")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(HawkstopColors.accent)
                    .frame(width: 30, height: 30)
                    .background(HawkstopColors.accent.opacity(0.14), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(reading.status)
                        .font(.brand(.subheadline, weight: .semibold))
                        .foregroundStyle(HawkstopColors.textPrimary)
                        .lineLimit(1)
                    Text(countSummary)
                        .font(.brand(.caption))
                        .foregroundStyle(HawkstopColors.textSecondary)
                        .lineLimit(1)
                }
                .minimumScaleFactor(0.85)
                Spacer(minLength: 8)
                scopeSwitcher
            }

            HStack(spacing: 3) {
                ForEach(0..<10, id: \.self) { index in
                    Capsule()
                        .fill(index < reading.filledBars ? HawkstopColors.accent : Self.emptyBar)
                        .frame(maxWidth: .infinity)
                        .frame(height: 6)
                        .animation(.spring(response: 0.4, dampingFraction: 0.7).delay(Double(index) * 0.02), value: reading.filledBars)
                }
            }
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(HawkstopColors.cardBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(HawkstopColors.cardStroke, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Events Meter, \(scope.rawValue)")
        .accessibilityValue("\(reading.status), \(countSummary)")
    }

    // MARK: - Scope Switcher Pill

    private var scopeSwitcher: some View {
        HStack(spacing: 2) {
            ForEach(EventsMeterScope.allCases) { item in
                let isSelected = scope == item
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        scope = item
                    }
                } label: {
                    Text(item.rawValue)
                        .font(.brand(size: 11, weight: isSelected ? .bold : .medium))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(isSelected ? HawkstopColors.accent : Color.clear, in: Capsule())
                        .foregroundStyle(isSelected ? Self.onAccent : HawkstopColors.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Self.switcherTrack, in: Capsule())
    }

    private static let emptyBar = HawkstopColors.dynamic(light: UIColor(Color(hex: 0xE5E7EB)), dark: UIColor.white.withAlphaComponent(0.12))
    private static let switcherTrack = HawkstopColors.dynamic(light: UIColor(Color(hex: 0xEEF0F4)), dark: UIColor(Color(hex: 0x1E1E26)))
    /// White on purple; near-black on gold, which white can't be read against.
    private static let onAccent = HawkstopColors.dynamic(light: .white, dark: UIColor(Color(hex: 0x111116)))
}
