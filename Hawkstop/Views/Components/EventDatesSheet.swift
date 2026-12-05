import SwiftUI

/// A span of whole days that events are filtered to, either a named preset or a custom pick.
struct EventDateRange: Equatable {
    enum Preset: String, CaseIterable, Identifiable {
        case today = "Today", tomorrow = "Tomorrow", week = "This week"
        case weekend = "This weekend", nextWeekend = "Next weekend", month = "This month"
        var id: Self { self }
    }

    /// Start of the first and last day, both included.
    var start: Date
    var end: Date
    var preset: Preset?

    static let `default` = preset(.week)

    static func preset(_ preset: Preset, now: Date = .now, calendar: Calendar = .current) -> Self {
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today) ?? today }
        // Weekends run Saturday to Sunday; on a Sunday, "this weekend" is just today.
        let weekday = calendar.component(.weekday, from: today)
        let toSaturday = (7 - weekday + 7) % 7
        let weekendStart = weekday == 1 ? today : day(toSaturday)
        let weekendEnd = weekday == 1 ? today : day(toSaturday + 1)
        switch preset {
        case .today: return Self(start: today, end: today, preset: preset)
        case .tomorrow: return Self(start: day(1), end: day(1), preset: preset)
        case .week: return Self(start: today, end: day(6), preset: preset)
        case .weekend: return Self(start: weekendStart, end: weekendEnd, preset: preset)
        case .nextWeekend:
            let start = weekday == 1 ? day(6) : day(toSaturday + 7)
            return Self(start: start, end: calendar.date(byAdding: .day, value: 1, to: start) ?? start, preset: preset)
        case .month:
            let last = calendar.dateInterval(of: .month, for: today).flatMap { calendar.date(byAdding: .day, value: -1, to: $0.end) } ?? today
            return Self(start: today, end: last, preset: preset)
        }
    }

    func contains(_ date: Date, calendar: Calendar = .current) -> Bool {
        guard let after = calendar.date(byAdding: .day, value: 1, to: end) else { return false }
        return date >= start && date < after
    }

    func includes(day: Date, calendar: Calendar = .current) -> Bool {
        let day = calendar.startOfDay(for: day)
        return day >= start && day <= end
    }

    var label: String {
        if let preset { return preset.rawValue }
        let first = start.formatted(.dateTime.month(.abbreviated).day())
        return Calendar.current.isDate(start, inSameDayAs: end) ? first : first + " – " + end.formatted(.dateTime.month(.abbreviated).day())
    }
}

/// The Dates picker (after IRL): preset chips over a month grid, applied with Show events. Closing or swiping
/// the sheet away keeps the previous dates.
struct EventDatesSheet: View {
    @Binding var range: EventDateRange
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var draft: EventDateRange
    @State private var pickingEnd = false
    @State private var month: Date
    @State private var height: CGFloat = 600

    private static let calendar = Calendar.current
    private static let ink = HawkstopColors.sheetInk
    private static let inkInverse = HawkstopColors.sheetInkInverse
    private static let outline = HawkstopColors.sheetStroke
    private static let muted = HawkstopColors.dynamic(light: UIColor(Color(hex: 0xC7C7CC)), dark: UIColor(Color(hex: 0x5A5A5E)))
    private static let weekdayInk = Color(hex: 0x8E8E93)
    private static let rowHeight: CGFloat = 49

    init(range: Binding<EventDateRange>) {
        _range = range
        _draft = State(initialValue: range.wrappedValue)
        _month = State(initialValue: Self.monthStart(range.wrappedValue.start))
    }

    private static func monthStart(_ date: Date) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? date
    }

    private var currentMonth: Date { Self.monthStart(.now) }
    private var canGoBack: Bool { month > currentMonth }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            presets.padding(.top, 15)
            monthBar.padding(.top, 25)
            grid.padding(.top, 14)
            Button {
                range = draft
                dismiss()
            } label: {
                Text("Show events").font(.openSans(size: 16, weight: .semibold, relativeTo: .body))
                    .foregroundStyle(Self.inkInverse)
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(Self.ink, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 20)
        }
        .padding(.horizontal, 18).padding(.top, 22).padding(.bottom, 12)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .presentationBackground(HawkstopColors.sheet)
        .sensoryFeedback(.selection, trigger: draft)
    }

    private var header: some View {
        ZStack {
            Text("Dates").font(.openSans(size: 17, weight: .semibold, relativeTo: .headline)).foregroundStyle(Self.ink)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(Self.ink)
                        .frame(width: 38, height: 38)
                        .overlay(Circle().stroke(Self.outline, lineWidth: 1))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
                Spacer()
                Button { select(.default) } label: {
                    Text("Reset").font(.openSans(size: 14, weight: .semibold, relativeTo: .subheadline)).foregroundStyle(Self.ink)
                        .padding(.horizontal, 16).frame(height: 38)
                        .overlay(Capsule().stroke(Self.outline, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Back to this week")
            }
        }
    }

    private var presets: some View {
        TagFlowLayout(spacing: 7.5) {
            ForEach(EventDateRange.Preset.allCases) { preset in
                let selected = draft.preset == preset
                Button { select(.preset(preset)) } label: {
                    Text(preset.rawValue).font(.openSans(size: 14, weight: .medium, relativeTo: .subheadline))
                        .foregroundStyle(selected ? Self.inkInverse : Self.ink)
                        .padding(.horizontal, 12).frame(height: 32)
                        .background(selected ? Self.ink : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(selected ? Self.ink : Self.outline, lineWidth: 1))
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var monthBar: some View {
        HStack(spacing: 0) {
            Menu {
                ForEach(0..<12, id: \.self) { offset in
                    let option = Self.calendar.date(byAdding: .month, value: offset, to: currentMonth) ?? currentMonth
                    Button(option.formatted(.dateTime.month(.wide).year())) { show(option) }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(month.formatted(.dateTime.month(.wide).year()))
                        .font(.openSans(size: 17, weight: .bold, relativeTo: .headline))
                        .contentTransition(.numericText())
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold))
                }
                .foregroundStyle(Self.ink)
            }
            .accessibilityLabel("Month, \(month.formatted(.dateTime.month(.wide).year()))")
            Spacer()
            monthArrow("chevron.left", step: -1, enabled: canGoBack, label: "Previous month")
            monthArrow("chevron.right", step: 1, enabled: true, label: "Next month")
        }
    }

    private func monthArrow(_ symbol: String, step: Int, enabled: Bool, label: String) -> some View {
        Button { shift(step) } label: {
            Image(systemName: symbol).font(.system(size: 18, weight: .semibold))
                .foregroundStyle(enabled ? Self.ink : Self.muted)
                .frame(width: 42, height: 38).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    /// Weekday initials over the month's days; always six rows tall so paging doesn't resize the sheet.
    private var grid: some View {
        let symbols = Self.calendar.shortWeekdaySymbols
        let weekdays = (0..<7).map { symbols[($0 + Self.calendar.firstWeekday - 1) % 7].uppercased() }
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(weekdays, id: \.self) { symbol in
                    Text(symbol).font(.openSans(size: 12, weight: .medium, relativeTo: .caption))
                        .foregroundStyle(Self.weekdayInk).frame(maxWidth: .infinity)
                }
            }
            .frame(height: 16)
            .padding(.bottom, 4)
            .accessibilityHidden(true)
            VStack(spacing: 0) {
                ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                    HStack(spacing: 0) {
                        ForEach(Array(week.enumerated()), id: \.offset) { _, date in
                            dayCell(date).frame(maxWidth: .infinity).frame(height: Self.rowHeight)
                        }
                    }
                }
            }
            .frame(height: Self.rowHeight * 6, alignment: .top)
            .id(month)
            .transition(.opacity)
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 20).onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                if value.translation.width < -40 { shift(1) } else if value.translation.width > 40, canGoBack { shift(-1) }
            }
        )
    }

    /// Days of the shown month in weekday columns; other months' days are left blank.
    private var weeks: [[Date?]] {
        let calendar = Self.calendar
        guard let days = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let lead = (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7
        var cells: [Date?] = Array(repeating: nil, count: lead)
        cells += days.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: month) }
        cells += Array(repeating: nil, count: (7 - cells.count % 7) % 7)
        return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
    }

    @ViewBuilder private func dayCell(_ date: Date?) -> some View {
        if let date {
            let past = date < Self.calendar.startOfDay(for: .now)
            let selected = draft.includes(day: date)
            Button { pick(date) } label: {
                Text("\(Self.calendar.component(.day, from: date))")
                    .font(.openSans(size: 18, weight: selected ? .semibold : .regular, relativeTo: .body)).monospacedDigit()
                    .foregroundStyle(selected ? Self.inkInverse : past ? Self.muted : Self.ink)
                    .frame(width: 42, height: 42)
                    .background { if selected { Circle().fill(Self.ink) } }
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(past)
            .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
            .accessibilityAddTraits(selected ? .isSelected : [])
        } else {
            Color.clear
        }
    }

    /// First tap picks a single day; a second tap on a later day stretches it into a range.
    private func pick(_ date: Date) {
        if pickingEnd, date >= draft.start {
            draft = EventDateRange(start: draft.start, end: date, preset: nil)
            pickingEnd = false
        } else {
            draft = EventDateRange(start: date, end: date, preset: nil)
            pickingEnd = true
        }
    }

    private func select(_ value: EventDateRange) {
        draft = value
        pickingEnd = false
        show(Self.monthStart(value.start))
    }

    private func shift(_ step: Int) {
        guard let next = Self.calendar.date(byAdding: .month, value: step, to: month) else { return }
        show(next)
    }

    private func show(_ value: Date) {
        guard value != month else { return }
        if reduceMotion { month = value } else { withAnimation(.easeInOut(duration: 0.2)) { month = value } }
    }
}
