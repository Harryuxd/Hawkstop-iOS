import SwiftUI
import HawkstopKit

/// One scrolling column of months, each with the stacked-logo day grid. Tapping a day lists its events.
struct EventCalendarView: View {
    @Environment(EventStore.self) private var store
    @State private var visibleMonth = EventCalendarMonth(containing: .now).start
    @State private var todayRequest = 0
    @State private var dayItem: CalendarDay?
    @State private var pendingEvent: CampusEvent?
    let open: (CampusEvent) -> Void

    var body: some View {
        Group {
            if #available(iOS 18, *) {
                InfiniteMonthList(visibleMonth: $visibleMonth, todayRequest: todayRequest, select: selectDay)
            } else {
                FixedMonthList(visibleMonth: $visibleMonth, todayRequest: todayRequest, select: selectDay)
            }
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .top, spacing: 0) { CalendarWeekdayHeader() }
        .background { CampusBackground() }
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Today") { todayRequest += 1 }.font(.brand(.subheadline, weight: .semibold))
            }
        }
        .task(id: visibleMonth) { await store.refresh(for: visibleMonth) }
        .sheet(item: $dayItem, onDismiss: {
            guard let event = pendingEvent else { return }
            pendingEvent = nil
            open(event)
        }) { day in
            CalendarDaySheet(date: day.date) { event in
                pendingEvent = event
                dayItem = nil
            }
            .appToast(bottomPadding: 24)
        }
    }

    private func selectDay(_ date: Date) { dayItem = CalendarDay(date: date) }
}

@MainActor
private enum CalendarMonths {
    /// Fixed so inserting or removing months above can shift the offset by an exact amount.
    static let height: CGFloat = 478
    static var calendar: Calendar { var result = Calendar.current; result.firstWeekday = 2; return result }
    static var current: Date { EventCalendarMonth(containing: .now, calendar: calendar).start }

    static func month(offset: Int, from date: Date) -> Date {
        EventCalendarMonth(containing: calendar.date(byAdding: .month, value: offset, to: date)!, calendar: calendar).start
    }

    static func section(_ month: Date, select: @escaping (Date) -> Void) -> some View {
        CalendarMonthSection(month: month, calendar: calendar, select: select).frame(height: height).id(month)
    }
}

/// Months load ten at a time at either end; only a 30-month window is kept in memory.
@available(iOS 18, *)
private struct InfiniteMonthList: View {
    @Binding var visibleMonth: Date
    let todayRequest: Int
    let select: (Date) -> Void
    @State private var months: [Date] = []
    @State private var scrollPosition = ScrollPosition(idType: Date.self)
    @State private var isLoadingTop = false
    @State private var isLoadingBottom = false
    @State private var isResetting = false
    private static let batch = 10
    private static let windowLimit = 30

    var body: some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 0) {
                ForEach(months, id: \.self) { CalendarMonths.section($0, select: select) }
            }
            .scrollTargetLayout()
        }
        .scrollPosition($scrollPosition)
        .onScrollGeometryChange(for: CalendarScrollInfo.self) {
            CalendarScrollInfo(offsetY: $0.contentOffset.y + $0.contentInsets.top, contentHeight: $0.contentSize.height, containerHeight: $0.containerSize.height)
        } action: { _, info in
            updateVisibleMonth(info)
            guard months.count >= Self.batch, !isResetting else { return }
            let threshold: CGFloat = 100
            if info.offsetY > info.contentHeight - info.containerHeight - threshold, !isLoadingBottom { loadFutureMonths(info) }
            if info.offsetY < threshold, !isLoadingTop { loadPastMonths(info) }
        }
        .onAppear { if months.isEmpty { showToday() } }
        .onChange(of: todayRequest) { _, _ in showToday() }
    }

    private func showToday() {
        isResetting = true
        let current = CalendarMonths.current
        let newMonths = (-5..<5).map { CalendarMonths.month(offset: $0, from: current) }
        months = newMonths
        visibleMonth = current
        // Every month reserves the same fixed height, so jump by offset: id-based scrolling drops
        // the request here because the LazyVStack hasn't laid out the replacement months yet, which
        // landed the list on the wrong section and repeated taps walked between sections.
        let y = CGFloat(newMonths.firstIndex(of: current) ?? 0) * CalendarMonths.height
        DispatchQueue.main.async { scrollPosition.scrollTo(y: y) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [visibleMonth] in
            if visibleMonth != current { scrollPosition.scrollTo(y: y) }
        }
        DispatchQueue.main.async { isResetting = false }
    }

    private func updateVisibleMonth(_ info: CalendarScrollInfo) {
        guard !months.isEmpty else { return }
        let index = Int((info.offsetY + CalendarMonths.height / 2) / CalendarMonths.height)
        let month = months[min(max(index, 0), months.count - 1)]
        if month != visibleMonth { visibleMonth = month }
    }

    private func loadFutureMonths(_ info: CalendarScrollInfo) {
        guard let last = months.last else { return }
        isLoadingBottom = true
        months.append(contentsOf: (1...Self.batch).map { CalendarMonths.month(offset: $0, from: last) })
        if months.count > Self.windowLimit { shiftOffset(removingTop: true, info) }
        DispatchQueue.main.async { isLoadingBottom = false }
    }

    private func loadPastMonths(_ info: CalendarScrollInfo) {
        guard let first = months.first else { return }
        isLoadingTop = true
        months.insert(contentsOf: (1...Self.batch).reversed().map { CalendarMonths.month(offset: -$0, from: first) }, at: 0)
        shiftOffset(removingTop: false, info)
        DispatchQueue.main.async { isLoadingTop = false }
    }

    /// Keeps the same month under the finger after months are added above or dropped from either end.
    private func shiftOffset(removingTop: Bool, _ info: CalendarScrollInfo) {
        let adjustment = CalendarMonths.height * CGFloat(Self.batch)
        if removingTop {
            months.removeFirst(Self.batch)
        } else if months.count > Self.windowLimit {
            months.removeLast(Self.batch)
        }
        var transaction = Transaction()
        transaction.scrollPositionUpdatePreservesVelocity = true
        withTransaction(transaction) {
            scrollPosition.scrollTo(y: info.offsetY + (removingTop ? -adjustment : adjustment))
        }
    }
}

/// iOS 17 lacks scroll-offset control, so it scrolls a fixed two years either side of today.
private struct FixedMonthList: View {
    @Binding var visibleMonth: Date
    let todayRequest: Int
    let select: (Date) -> Void
    private let months = (-24...24).map { CalendarMonths.month(offset: $0, from: CalendarMonths.current) }
    @State private var scrolledMonth: Date?

    var body: some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 0) {
                ForEach(months, id: \.self) { CalendarMonths.section($0, select: select) }
            }
            .scrollTargetLayout()
        }
        .scrollPosition(id: $scrolledMonth, anchor: .top)
        .onAppear { if scrolledMonth == nil { scrolledMonth = CalendarMonths.current } }
        .onChange(of: todayRequest) { _, _ in scrolledMonth = CalendarMonths.current }
        .onChange(of: scrolledMonth) { _, month in if let month { visibleMonth = month } }
    }
}

private struct CalendarScrollInfo: Equatable {
    var offsetY: CGFloat
    var contentHeight: CGFloat
    var containerHeight: CGFloat
}

private struct CalendarDay: Identifiable {
    let date: Date
    var id: Date { date }
}

/// Every month reserves six week rows so all sections share one height.
private struct CalendarMonthSection: View {
    @Environment(EventStore.self) private var store
    let month: Date
    let calendar: Calendar
    let select: (Date) -> Void

    var body: some View {
        let cells = EventCalendarMonth(containing: month, calendar: calendar).cells
        let weeks = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<min($0 + 7, cells.count)]) }
        VStack(alignment: .leading, spacing: 6) {
            Text(month.formatted(.dateTime.month(.wide).year()))
                .font(.brand(.title3, weight: .bold))
                .frame(height: 46, alignment: .bottom)
                .accessibilityAddTraits(.isHeader)
            ForEach(weeks.indices, id: \.self) { row in
                HStack(spacing: 5) {
                    ForEach(weeks[row].indices, id: \.self) { column in
                        if let date = weeks[row][column] {
                            CalendarDayCell(date: date, matches: store.index.events(on: date), select: select)
                        } else {
                            Color.clear.frame(maxWidth: .infinity).frame(height: 62).accessibilityHidden(true)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
    }
}

private struct CalendarWeekdayHeader: View {
    var body: some View {
        HStack(spacing: 5) {
            ForEach(Array(["M", "T", "W", "T", "F", "S", "S"].enumerated()), id: \.offset) { _, name in
                Text(name).font(.brand(.caption, weight: .bold)).foregroundStyle(HawkstopColors.textSecondary).frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) { Divider().overlay(HawkstopColors.divider) }
        .accessibilityHidden(true)
    }
}

private struct CalendarDayCell: View {
    let date: Date
    let matches: [CampusEvent]
    let select: (Date) -> Void
    var body: some View {
        let isToday = Calendar.current.isDateInToday(date)
        Button { select(date) } label: {
            VStack(spacing: 5) {
                HStack(spacing: -10) {
                    ForEach(Array(matches.lazy.filter { $0.source != nil }.prefix(4))) { event in
                        EventOrganizerLogo(event: event).frame(width: 18, height: 18)
                            .background(.white, in: Circle()).clipShape(Circle())
                    }
                }.frame(height: 20)
                Text("\(Calendar.current.component(.day, from: date))").font(.brand(.caption, weight: .semibold))
            }
            .frame(maxWidth: .infinity).frame(height: 62)
            .background(isToday ? HawkstopColors.laurierGold : HawkstopColors.pillBackground, in: RoundedRectangle(cornerRadius: 13))
            .foregroundStyle(isToday ? .black : HawkstopColors.textPrimary)
        }.buttonStyle(.plain)
            .accessibilityLabel("\(isToday ? "Today, " : "")\(date.formatted(date: .complete, time: .omitted)), \(matches.count) events")
    }
}

private struct CalendarDaySheet: View {
    @Environment(EventStore.self) private var store
    let date: Date
    let open: (CampusEvent) -> Void
    private var events: [CampusEvent] { store.index.events(on: date) }

    var body: some View {
        NavigationStack {
            List {
                if store.isLoadingFirstFeed && events.isEmpty {
                    EventListSkeleton(count: 3)
                } else if events.isEmpty {
                    AppEmptyState(title: "A Little Space in Your Day", message: "There are no events listed for this date.", icon: .calendar, compact: true)
                        .listRowSeparator(.hidden).listRowBackground(Color.clear)
                } else {
                    ForEach(events) { event in EventRow(event: event) { open(event) } }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color(.systemBackground))
            .navigationTitle(date.formatted(.dateTime.weekday(.wide).month(.wide).day()))
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Color(.systemBackground))
    }
}
