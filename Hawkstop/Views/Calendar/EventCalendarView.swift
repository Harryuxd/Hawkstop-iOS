import SwiftUI
import HawkstopKit

struct EventCalendarView: View {
    @Environment(EventStore.self) private var store
    @State private var monthAnchor = EventCalendarMonth(containing: .now).start
    @State private var monthIndex = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedDay = Calendar.current.startOfDay(for: .now)
    @State private var plansOnly = false
    @State private var branch: CampusBranch?
    @State private var weekAnchor = EventCalendarWeek(containing: .now).start
    @State private var weekIndex = 0
    @State private var mode = CalendarMode.month
    private enum CalendarMode: String, CaseIterable { case month = "Month", week = "Week" }
    let open: (CampusEvent) -> Void
    init(initialBranch: CampusBranch? = nil, open: @escaping (CampusEvent) -> Void) {
        _branch = State(initialValue: initialBranch)
        self.open = open
    }
    private var calendar: Calendar { var result = Calendar.current; result.firstWeekday = 2; return result }
    private var month: Date { calendar.date(byAdding: .month, value: monthIndex, to: monthAnchor)! }
    private var week: Date { calendar.date(byAdding: .weekOfYear, value: weekIndex, to: weekAnchor)! }
    private var scopeTitle: String { plansOnly ? "My plans" : branch?.title ?? "All campus events" }
    private var scope: CalendarScope { CalendarScope(branch: branch, plansOnly: plansOnly) }
    private var dayEvents: [CampusEvent] { store.calendarEvents(on: selectedDay, scope: scope) }

    var body: some View {
        List {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Calendar").font(.brand(.largeTitle, weight: .bold)).accessibilityAddTraits(.isHeader)
                    Menu {
                        Button { branch = nil; plansOnly = false } label: { Label("All campus events", menuSymbol: !plansOnly && branch == nil ? "checkmark" : "calendar") }
                        Button { branch = nil; plansOnly = true } label: { Label("My plans", menuSymbol: plansOnly ? "checkmark" : "bookmark") }
                        Divider()
                        ForEach(CampusBranch.allCases) { item in
                            Button { branch = item; plansOnly = false } label: {
                                Label(item.title, menuSymbol: branch == item ? "checkmark" : "calendar")
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(scopeTitle).font(.brand(.subheadline, weight: .medium))
                            FASymbol("chevron.down").font(.brand(.caption2, weight: .semibold))
                        }.foregroundStyle(HawkstopColors.textSecondary).padding(.vertical, 6).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("Calendar type, " + scopeTitle)
                }
                Picker("Calendar view", selection: $mode) {
                    ForEach(CalendarMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
                HStack {
                    Text(mode == .month ? month.formatted(.dateTime.month(.wide).year()) : weekTitle).font(.brand(.title3, weight: .bold))
                    Spacer(minLength: 4)
                    Button("Today", action: showToday).font(.brand(.caption)).hawkstopGlassButton()
                    Button { movePage(-1) } label: { FASymbol("chevron.left").frame(width: 16, height: 24) }
                        .hawkstopGlassButton(shape: .circle).accessibilityLabel(mode == .month ? "Previous month" : "Previous week")
                    Button { movePage(1) } label: { FASymbol("chevron.right").frame(width: 16, height: 24) }
                        .hawkstopGlassButton(shape: .circle).accessibilityLabel(mode == .month ? "Next month" : "Next week")
                }
                if mode == .month {
                    TabView(selection: $monthIndex) {
                        ForEach(-120...120, id: \.self) { index in
                            let pageMonth = calendar.date(byAdding: .month, value: index, to: monthAnchor)!
                            CalendarMonthPage(month: pageMonth, calendar: calendar, scope: scope, selectedDay: selectedDay) { selectedDay = $0 }.tag(index)
                        }
                    }.tabViewStyle(.page(indexDisplayMode: .never)).frame(height: 440)
                        .accessibilityIdentifier("calendar-month-pager")
                } else {
                    TabView(selection: $weekIndex) {
                        ForEach(-520...520, id: \.self) { index in
                            let pageWeek = calendar.date(byAdding: .weekOfYear, value: index, to: weekAnchor)!
                            CalendarWeekPage(week: pageWeek, calendar: calendar, scope: scope, selectedDay: selectedDay) { selectedDay = $0 }.tag(index)
                        }
                    }.tabViewStyle(.page(indexDisplayMode: .never)).frame(height: 100)
                        .accessibilityIdentifier("calendar-week-pager")
                }
                if let branch {
                    HStack(spacing: 12) {
                        CampusBranchMark(branch: branch, size: 42)
                        Link(destination: branch.website) {
                            HStack { Text("Open official calendar"); FASymbol("arrow.up.right") }.font(.brand(.subheadline))
                        }
                    }
                }
                if let error = store.refreshError { Text(error).font(.brand(.caption)).foregroundStyle(HawkstopColors.textSecondary) }
                Divider().overlay(HawkstopColors.divider)
            }.padding(.vertical, 12).listRowSeparator(.hidden).listRowBackground(Color.clear)
            Section {
                if store.isLoadingFirstFeed && dayEvents.isEmpty {
                    EventListSkeleton(count: 3)
                } else if dayEvents.isEmpty {
                    AppEmptyState(title: "A Little Space in Your Day", message: plansOnly ? "Save an event or register with its organizer to add a plan." : "There are no events listed for this date.", icon: .calendar, compact: true)
                        .listRowSeparator(.hidden).listRowBackground(Color.clear)
                } else {
                    ForEach(dayEvents) { event in EventRow(event: event) { open(event) } }
                }
            } header: {
                Text(selectedDay.formatted(.dateTime.weekday(.wide).month(.wide).day())).font(.brand(.headline)).textCase(nil)
            }
        }.listStyle(.plain).scrollContentBackground(.hidden).background { CampusBackground() }
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .refreshable { await store.refresh(for: selectedDay, force: true) }
        .task(id: mode == .month ? month : week) { await store.refresh(for: mode == .month ? month : week) }
        .sensoryFeedback(.selection, trigger: selectedDay)
        .onChange(of: monthIndex) { _, _ in
            if mode == .month && !calendar.isDate(selectedDay, equalTo: month, toGranularity: .month) { selectedDay = month }
        }
        .onChange(of: weekIndex) { _, _ in
            guard mode == .week else { return }
            let offset = (calendar.component(.weekday, from: selectedDay) + 5) % 7
            selectedDay = calendar.date(byAdding: .day, value: offset, to: week)!
        }
        .onChange(of: mode) { _, newMode in
            if newMode == .month { monthAnchor = EventCalendarMonth(containing: selectedDay).start; monthIndex = 0 }
            else { weekAnchor = EventCalendarWeek(containing: selectedDay).start; weekIndex = 0 }
        }
    }

    private var weekTitle: String {
        let end = calendar.date(byAdding: .day, value: 6, to: week)!
        return week.formatted(.dateTime.month(.abbreviated).day()) + " – " + end.formatted(.dateTime.month(.abbreviated).day())
    }
    private func showToday() {
        selectedDay = calendar.startOfDay(for: .now)
        monthAnchor = EventCalendarMonth(containing: selectedDay).start; monthIndex = 0
        weekAnchor = EventCalendarWeek(containing: selectedDay).start; weekIndex = 0
    }
    private func movePage(_ offset: Int) {
        let update = {
            if mode == .month { monthIndex = min(120, max(-120, monthIndex + offset)) }
            else { weekIndex = min(520, max(-520, weekIndex + offset)) }
        }
        if reduceMotion { update() } else { withAnimation(.easeInOut(duration: 0.25), update) }
    }
}

struct CalendarScope: Equatable {
    var branch: CampusBranch?
    var plansOnly: Bool
}

extension EventStore {
    func calendarEvents(on day: Date, scope: CalendarScope) -> [CampusEvent] {
        index.events(on: day).filter { event in
            (scope.branch == nil || event.calendarBranch == scope.branch)
                && (!scope.plansOnly || savedIDs.contains(event.id) || registeredIDs.contains(event.id))
        }
    }
}

/// Pages read their own days from the store index, so paging never diffs the whole catalog.
private struct CalendarMonthPage: View {
    @Environment(EventStore.self) private var store
    let month: Date
    let calendar: Calendar
    let scope: CalendarScope
    let selectedDay: Date
    let select: (Date) -> Void
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 6) {
            CalendarWeekdayHeader()
            let cells = EventCalendarMonth(containing: month, calendar: calendar).cells
            ForEach(cells.indices, id: \.self) { index in
                if let date = cells[index] {
                    CalendarDayCell(date: date, matches: store.calendarEvents(on: date, scope: scope), selected: calendar.isDate(date, inSameDayAs: selectedDay), select: select)
                } else { Color.clear.frame(height: 62).accessibilityHidden(true) }
            }
        }.frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct CalendarWeekPage: View {
    @Environment(EventStore.self) private var store
    let week: Date
    let calendar: Calendar
    let scope: CalendarScope
    let selectedDay: Date
    let select: (Date) -> Void
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 6) {
            CalendarWeekdayHeader()
            ForEach(EventCalendarWeek(containing: week, calendar: calendar).dates, id: \.self) { date in
                CalendarDayCell(date: date, matches: store.calendarEvents(on: date, scope: scope), selected: calendar.isDate(date, inSameDayAs: selectedDay), select: select)
            }
        }.frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct CalendarWeekdayHeader: View {
    var body: some View {
        ForEach(Array(["M", "T", "W", "T", "F", "S", "S"].enumerated()), id: \.offset) { _, name in
            Text(name).font(.brand(.caption, weight: .bold)).foregroundStyle(HawkstopColors.textSecondary).frame(height: 26)
        }
    }
}

private struct CalendarDayCell: View {
    let date: Date
    let matches: [CampusEvent]
    let selected: Bool
    let select: (Date) -> Void
    var body: some View {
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
            .background(selected ? HawkstopColors.laurierGold : HawkstopColors.pillBackground, in: RoundedRectangle(cornerRadius: 13))
            .foregroundStyle(selected ? .black : HawkstopColors.textPrimary)
            .overlay(alignment: .topLeading) {
                if Calendar.current.isDateInToday(date) { Circle().fill(HawkstopColors.laurierRed).frame(width: 5, height: 5).padding(6) }
            }
        }.buttonStyle(.plain)
            .accessibilityLabel("\(date.formatted(date: .complete, time: .omitted)), \(matches.count) events")
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
