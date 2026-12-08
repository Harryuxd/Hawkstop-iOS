import SwiftUI

/// "December 9 / Wednesday", or Today / Tomorrow for those days.
struct DayHeaderLabel: View {
    let day: Date
    var size: CGFloat = 17

    var body: some View {
        let calendar = Calendar.current
        let date = calendar.isDateInToday(day) ? "Today"
            : calendar.isDateInTomorrow(day) ? "Tomorrow"
            : day.formatted(calendar.isDate(day, equalTo: .now, toGranularity: .year)
                            ? .dateTime.day().month(.wide) : .dateTime.day().month(.wide).year())
        HStack(spacing: 0) {
            Text(date).foregroundStyle(HawkstopColors.textPrimary)
            Text(" / " + day.formatted(.dateTime.weekday(.wide))).foregroundStyle(HawkstopColors.textSecondary)
        }
        .font(.openSans(size: size, weight: .semibold, relativeTo: size < 17 ? .footnote : .headline))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

extension View {
    /// On a scroll view or list whose day headers use `trackedDayHeader(_:)`: the headers scroll with the content,
    /// and once one passes under the navigation bar the bar shows `title` over that day. `days` is in display order.
    func dayTitleBar(_ title: String, days: [Date]) -> some View {
        modifier(DayTitleBar(title: title, days: days))
    }

    /// Reports when this day header scrolls up under the bar of the enclosing `dayTitleBar`.
    func trackedDayHeader(_ day: Date) -> some View {
        modifier(TrackedDayHeader(day: day))
    }
}

@Observable private final class DayHeaderTracker {
    var barBottom: CGFloat = 0
    var passed: Set<Date> = []
}

private struct DayTitleBar: ViewModifier {
    let title: String
    let days: [Date]
    @State private var tracker = DayHeaderTracker()

    func body(content: Content) -> some View {
        let day = days.last { tracker.passed.contains($0) }
        content
            .environment(tracker)
            // Scroll views run under the bar, so their top safe area inset is where the bar ends in `.scrollView` space.
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { tracker.barBottom = $0 }
            .onChange(of: days) { tracker.passed.formIntersection(days) }
            .toolbar {
                if let day {
                    ToolbarItem(placement: .principal) {
                        VStack(spacing: 1) {
                            Text(title).font(.openSans(.headline, weight: .semibold)).foregroundStyle(HawkstopColors.textPrimary).lineLimit(1)
                            DayHeaderLabel(day: day, size: 13)
                        }
                        .animation(nil, value: day)
                    }
                }
            }
    }
}

private struct TrackedDayHeader: ViewModifier {
    @Environment(DayHeaderTracker.self) private var tracker: DayHeaderTracker?
    let day: Date

    func body(content: Content) -> some View {
        let barBottom = tracker?.barBottom ?? 0
        content.onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).midY < barBottom } action: { passed in
            if passed { tracker?.passed.insert(day) } else { tracker?.passed.remove(day) }
        }
    }
}
