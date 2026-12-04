import SwiftUI

/// One day in a `WeekCalendar` page.
struct WeekCalendarDay: Identifiable {
    let date: Date
    let value: Int
    let weekdaySymbol: String
    var id: Date { date }
}

/// Seven days starting on the locale's first weekday.
struct CalendarWeek: Identifiable {
    let id = UUID()
    let days: [WeekCalendarDay]

    static func load(from date: Date, offset: Int, calendar: Calendar = .current) -> CalendarWeek {
        let shifted = calendar.date(byAdding: .weekOfYear, value: offset, to: date) ?? date
        guard let start = calendar.dateInterval(of: .weekOfYear, for: shifted)?.start else { return CalendarWeek(days: []) }
        let symbols = calendar.shortWeekdaySymbols
        let days = (0..<7).compactMap { index -> WeekCalendarDay? in
            guard let day = calendar.date(byAdding: .day, value: index, to: start) else { return nil }
            return WeekCalendarDay(date: day, value: calendar.component(.day, from: day), weekdaySymbol: symbols[calendar.component(.weekday, from: day) - 1])
        }
        return CalendarWeek(days: days)
    }

    func contains(_ date: Date, calendar: Calendar = .current) -> Bool {
        days.contains { calendar.isDate($0.date, inSameDayAs: date) }
    }
}

/// An endlessly paging week strip, after Balaji Venkatesh's HorizontalCalendar: three weeks are kept loaded and
/// two more are swapped in whenever the user pages past either end. Paging keeps the selected weekday.
@available(iOS 18, *)
struct WeekCalendar<Label: View>: View {
    @Binding var date: Date
    var updatesDateOnScroll = true
    @ViewBuilder var label: (WeekCalendarDay) -> Label

    @State private var weeks: [CalendarWeek] = []
    @State private var scrollPosition = ScrollPosition()
    @State private var containerWidth: CGFloat = 0
    @State private var isLocked = false
    @State private var lockedID: UUID?
    @State private var weekIndex = 1
    private let calendar = Calendar.current

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(weeks) { week in
                    HStack(spacing: 0) {
                        ForEach(week.days) { day in label(day).frame(maxWidth: .infinity) }
                    }
                    .containerRelativeFrame(.horizontal)
                    .visualEffect { [isLocked, lockedID] content, proxy in
                        let minX = proxy.frame(in: .scrollView(axis: .horizontal)).minX
                        return content
                            .opacity(isLocked ? (lockedID == week.id ? 1 : 0) : 1)
                            .offset(x: isLocked ? -minX : 0)
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .vertical)
        .scrollTargetBehavior(.paging)
        .scrollPosition($scrollPosition)
        .defaultScrollAnchor(.center, for: .initialOffset)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { containerWidth = $0 }
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x + $0.contentInsets.leading } action: { _, offset in
            page(to: offset)
        }
        .onAppear { if weeks.isEmpty { reload(around: date) } }
        .onChange(of: weekIndex) { _, index in
            guard updatesDateOnScroll, weeks.indices.contains(index), !weeks[index].contains(date) else { return }
            let weekday = calendar.component(.weekday, from: date)
            if let day = weeks[index].days.first(where: { calendar.component(.weekday, from: $0.date) == weekday }) { date = day.date }
        }
        .onChange(of: date) { _, value in
            guard weeks.indices.contains(weekIndex), !weeks[weekIndex].contains(value) else { return }
            if let neighbour = [weekIndex - 1, weekIndex + 1].first(where: { weeks.indices.contains($0) && weeks[$0].contains(value) }) {
                withAnimation(.smooth(duration: 0.3)) { scrollPosition.scrollTo(id: weeks[neighbour].id) }
            } else {
                reload(around: value)
            }
        }
        // Re-centre once a page settles on an end week, so the next step either way can slide too.
        .onScrollPhaseChange { _, phase in
            guard phase == .idle, !isLocked, weekIndex != 1, weeks.indices.contains(weekIndex) else { return }
            reload(around: weeks[weekIndex].days.first?.date ?? date)
        }
    }

    private func reload(around date: Date) {
        weeks = (-1...1).map { CalendarWeek.load(from: date, offset: $0) }
        weekIndex = 1
        scrollPosition.scrollTo(id: weeks[1].id)
    }

    private func page(to offset: CGFloat) {
        guard containerWidth > 0, weeks.count == 3 else { return }
        weekIndex = Int((offset / containerWidth).rounded())
        let addPrevious = offset < 0
        let addNext = offset > containerWidth * 2
        if (addPrevious || addNext) && !isLocked {
            guard let first = weeks.first?.days.first?.date, let last = weeks.last?.days.first?.date else { return }
            lockedID = addPrevious ? weeks.first?.id : weeks.last?.id
            isLocked = true
            if addPrevious {
                weeks.insert(contentsOf: [.load(from: first, offset: -2), .load(from: first, offset: -1)], at: 0)
                weeks.removeLast(2)
            } else {
                weeks.append(contentsOf: [.load(from: last, offset: 1), .load(from: last, offset: 2)])
                weeks.removeFirst(2)
            }
        } else if isLocked {
            var transaction = Transaction()
            transaction.scrollPositionUpdatePreservesVelocity = true
            withTransaction(transaction) { scrollPosition.scrollTo(x: addPrevious ? containerWidth * 2 : -containerWidth * 2) }
            DispatchQueue.main.async { isLocked = false; lockedID = nil }
        }
    }
}

/// The Sports day picker: weekday over a date circle, a gold dot on days with Golden Hawks games.
struct SportsWeekCalendar: View {
    @Binding var selection: Date
    let gameDays: Set<Date>

    var body: some View {
        if #available(iOS 18, *) {
            VStack(alignment: .leading, spacing: 6) {
                Text(selection.formatted(.dateTime.month(.wide).year()))
                    .font(.brand(.subheadline, weight: .semibold)).foregroundStyle(.secondary)
                    .padding(.horizontal, 20)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: selection)
                WeekCalendar(date: $selection) { day in
                    SportsCalendarLabel(day: day, selection: $selection, hasGames: gameDays.contains(Calendar.current.startOfDay(for: day.date)))
                }
                .padding(.horizontal, 8)
            }
            .padding(.top, 6).padding(.bottom, 10)
            .sensoryFeedback(.selection, trigger: selection)
        } else {
            SportsDayStrip(selection: $selection, gameDays: gameDays, showsDots: true)
        }
    }
}

private struct SportsCalendarLabel: View {
    let day: WeekCalendarDay
    @Binding var selection: Date
    let hasGames: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let calendar = Calendar.current
        let selected = calendar.isDate(selection, inSameDayAs: day.date)
        let today = calendar.isDateInToday(day.date)
        Button { selection = calendar.startOfDay(for: day.date) } label: {
            VStack(spacing: 6) {
                Text(day.weekdaySymbol).font(.brand(.caption, weight: .medium)).foregroundStyle(.secondary)
                Text("\(day.value)")
                    .font(.brand(.body, weight: selected || today ? .bold : .medium)).monospacedDigit()
                    .foregroundStyle(selected ? (colorScheme == .dark ? Color.black : .white) : today ? HawkstopColors.laurierPurple : .primary)
                    .frame(width: 36, height: 36)
                    .background {
                        if selected { Circle().fill(Color.primary).transition(.scale(scale: 0.5).combined(with: .opacity)) }
                    }
                Circle().fill(hasGames ? HawkstopColors.laurierGold : .clear).frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.smooth(duration: 0.3, extraBounce: 0), value: selection)
        .accessibilityLabel(day.date.formatted(date: .complete, time: .omitted) + (hasGames ? ", games scheduled" : ""))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
