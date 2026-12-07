import SwiftUI
import HawkstopKit

/// Purple header with the campus row and a paging week strip, over a light day-list card (Figma: Hawkstop-MVP 15058:1138).
/// Given a branch, it becomes that branch's calendar: only its events, its colour, and a branch header under the nav bar.
struct EventCalendarView: View {
    @Environment(EventStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.tabReselection) private var reselection
    @State private var selectedDate = Calendar.current.startOfDay(for: .now)
    @State private var scope: CalendarScope = .day
    @State private var filters = CalendarFilters()
    @State private var filterSheetOpen = false
    @State private var revealStart: Date?
    var branch: CampusBranch?
    let open: (CampusEvent) -> Void

    private var headerColor: Color { branch?.calendarColor ?? HawkstopColors.header }

    private func events(for page: Date) -> [CampusEvent] {
        var seen = Set<String>()
        let raw = scope.days(for: page)
            .flatMap { store.index.events(on: $0) }
            .filter { seen.insert($0.id).inserted }
            .filter { branch == nil || $0.calendarBranch == branch }
            .filter { filters.matches($0) }
        return filters.sorted(raw, in: store)
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 9) {
                if let branch {
                    BranchCalendarHeader(branch: branch, selectedDate: $selectedDate, scope: $scope)
                } else {
                    CalendarHeader(selectedDate: $selectedDate, scope: $scope)
                }
                CalendarWeekStrip(selectedDate: $selectedDate, scope: $scope)
            }
            .padding(.bottom, Self.stripGap)
            .background(headerColor.padding(.bottom, -(56 + Self.monthInset)).ignoresSafeArea(edges: .top))

            CalendarSheetStack(monthInset: Self.monthInset, monthOverlap: Self.stripGap + Self.stripHeight, sheet: sheet) { close in
                CalendarMonthPager(selectedDate: $selectedDate, scope: $scope, rowHeight: Self.monthRowHeight,
                                   background: headerColor, picked: close)
            }
            .padding(.bottom, RootTabView.tabBarHeight)
        }
        // A branch calendar keeps its nav bar (for the back button and swipe), so the header colour is painted
        // up under it here; the header's own background stops at the bar.
        .background {
            VStack(spacing: 0) {
                if branch != nil { headerColor.frame(height: 320) }
                Color.black
            }
            .ignoresSafeArea()
        }
        .toolbar(branch == nil ? .hidden : .visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .sheet(isPresented: $filterSheetOpen) {
            CalendarFilterSheet(filters: $filters)
        }
        .task(id: selectedDate) { await store.refresh(for: selectedDate) }
        .onChange(of: reselection) {
            let today = Calendar.current.startOfDay(for: .now)
            guard scope != .day || selectedDate != today else { return }
            withAnimation(reduceMotion ? nil : .snappy) {
                scope = .day
                selectedDate = today
            }
        }
    }

    private var sheet: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 3).fill(CalendarPalette.handle)
                .frame(width: 36, height: 4.3).padding(.top, 11.7)
                .accessibilityHidden(true)
            dayTitleBar.modifier(CalendarReveal(start: revealStart, delay: 0.03))
            CalendarDayPager(selectedDate: $selectedDate, scope: scope) { day in
                VStack(spacing: 0) {
                    filterRow
                    dayList(on: day)
                }
                // Started once the first page exists, so a slow first build can't use up the stagger.
                .onAppear { if revealStart == nil { revealStart = .now } }
            }
            .id(scope)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(CalendarPalette.sheet)
    }

    private static let stripGap: CGFloat = 12.8
    private static let stripHeight: CGFloat = 70
    private static let monthRowHeight: CGFloat = 44
    /// Pulled down, the card uncovers four more weeks and half of a fifth, so the grid reads as continuing.
    private static let monthInset: CGFloat = monthRowHeight * 4.5

    private var dayTitleBar: some View {
        let title = scope.title(for: selectedDate)
        return HStack(spacing: 0) {
            chevron("chevron.left", step: -1, label: scope.previousLabel)
            Spacer(minLength: 0)
            Text(title)
                .font(.openSans(size: 19.5, weight: .semibold, relativeTo: .title3)).tracking(-0.32)
                .foregroundStyle(CalendarPalette.ink)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.2), value: title)
                .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            chevron("chevron.right", step: 1, label: scope.nextLabel)
        }
        .padding(.horizontal, 17).padding(.top, 9).padding(.bottom, 9.5)
    }

    private func chevron(_ symbol: String, step: Int, label: String) -> some View {
        Button {
            guard let next = scope.step(from: selectedDate, by: step) else { return }
            if reduceMotion { selectedDate = next } else { withAnimation(.snappy) { selectedDate = next } }
        } label: {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
                .foregroundStyle(CalendarPalette.ink)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7.5) {
                Group {
                    CalendarFilterButton(isFiltering: filters.isFiltering) { filterSheetOpen = true }
                    CalendarSortMenu(sort: $filters.sort)
                }
                .modifier(CalendarReveal(start: revealStart, delay: 0.08))
                CalendarFilterPill(title: "Free", isSelected: filters.prices.contains(.free)) {
                    if filters.prices.contains(.free) { filters.prices.remove(.free) }
                    else { filters.prices.insert(.free) }
                }
                .modifier(CalendarReveal(start: revealStart, delay: 0.15))
                ForEach(Array(EventCategory.allCases.enumerated()), id: \.element.id) { index, item in
                    CalendarFilterPill(title: item.rawValue, icon: item.faIcon, tint: item.tint, isSelected: filters.isCategorySelected(item)) {
                        filters.toggleCategory(item)
                    }
                    .modifier(CalendarReveal(start: revealStart, delay: 0.19 + 0.04 * Double(min(index, 3))))
                }
            }
            .padding(.horizontal, 19.5).padding(.vertical, 1)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .padding(.bottom, 23)
    }

    @ViewBuilder private func dayList(on day: Date) -> some View {
        let dayEvents = events(for: day)
        // Also while another month loads, so a day that hasn't arrived yet doesn't read as empty.
        if store.isRefreshing && dayEvents.isEmpty {
            List { EventListSkeleton(count: 4) }
                .listStyle(.plain).scrollContentBackground(.hidden)
                .modifier(CalendarReveal(start: revealStart, delay: 0.22))
        } else if dayEvents.isEmpty {
            ScrollView {
                AppEmptyState(title: "A Little Space in Your Day",
                              message: emptyMessage, icon: .calendar, compact: true)
                    .padding(.top, 24)
                    .modifier(CalendarReveal(start: revealStart, delay: 0.22))
                    .scrollsToTopOnTabReselection()
            }
            .refreshable { await store.refresh(for: day, force: true) }
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16.2) {
                    ForEach(Array(dayEvents.enumerated()), id: \.element.id) { index, event in
                        CalendarEventRow(event: event, showsDate: scope != .day) { open(event) }
                            .modifier(CalendarReveal(start: revealStart, delay: 0.22 + 0.065 * Double(min(index, 7))))
                    }
                }
                // A branch calendar's floating layout switch sits over the list's end.
                .padding(.horizontal, 19.6).padding(.bottom, branch == nil ? 24 : 84)
                .scrollsToTopOnTabReselection()
            }
            .refreshable { await store.refresh(for: day, force: true) }
        }
    }

    private var emptyMessage: String {
        let noun = branch == .athletics ? "games" : "events"
        if filters.isFiltering { return "No \(noun) match these filters on this day. Try clearing a filter." }
        if let branch { return "\(branch.calendarName) has no \(noun) listed for this date." }
        return "There are no events listed for this date."
    }
}

extension CampusBranch {
    /// The header colour of the branch's calendar.
    var calendarColor: Color { self == .studentsUnion ? HawkstopColors.studentsUnion : HawkstopColors.header }
    /// The branch's name without the "Events" suffix some titles carry, for running copy.
    var calendarName: String {
        switch self {
        case .studentsUnion: "The Students’ Union"
        case .locus: "LOCUS / FYLP"
        default: title
        }
    }
}

/// The branch mark and name where the campus picker sits, with the same date-range menu and a link out to
/// the branch's official calendar.
private struct BranchCalendarHeader: View {
    @Environment(EventStore.self) private var store
    let branch: CampusBranch
    @Binding var selectedDate: Date
    @Binding var scope: CalendarScope

    private var upcomingCount: Int {
        store.index.upcoming.lazy.filter { $0.calendarBranch == branch }.count
    }

    var body: some View {
        HStack(spacing: 11.4) {
            CampusBranchMark(branch: branch, size: 40).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1.7) {
                Text(branch.calendarName).font(.openSans(size: 16, weight: .semibold, relativeTo: .headline))
                    .foregroundStyle(CalendarPalette.headerTitle).lineLimit(1)
                Text("\(upcomingCount) upcoming \(branch == .athletics ? "games" : "events")")
                    .font(.openSans(size: 12.8, weight: .medium, relativeTo: .caption)).tracking(-0.12)
                    .foregroundStyle(CalendarPalette.headerSubtitle)
                    .contentTransition(.numericText())
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            CalendarRangeMenu(selectedDate: $selectedDate, scope: $scope)
            Link(destination: branch.website) {
                Image(systemName: "arrow.up.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .accessibilityLabel("Official \(branch.calendarName) calendar")
            .accessibilityHint("Opens the website")
        }
        .padding(.leading, 19.6).padding(.trailing, 20)
        .frame(height: 51)
        .padding(.top, 3)
    }
}

private enum CalendarPalette {
    static let sheet = HawkstopColors.sheet
    static let ink = HawkstopColors.sheetInk
    static let inkInverse = HawkstopColors.sheetInkInverse
    static let meta = HawkstopColors.sheetMeta
    static let pillStroke = HawkstopColors.sheetStroke
    static let handle = HawkstopColors.sheetHandle
    static let headerTitle = Color.white.opacity(0.9)
    static let headerSubtitle = Color.white.opacity(0.65)
}

/// The card's first-appearance fade: the title, then the filter pills, then the rows, each a beat after the last.
/// Timed from a shared start rather than this view's own appearance, because the day pages are built lazily;
/// anything that appears after its slot has passed shows at once.
private struct CalendarReveal: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let start: Date?
    let delay: Double
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown || reduceMotion ? 1 : 0)
            .onAppear(perform: reveal)
            .onChange(of: start) { reveal() }
    }

    private func reveal() {
        guard !shown, let start else { return }
        let wait = delay - Date.now.timeIntervalSince(start)
        if wait > -0.15 { withAnimation(.easeOut(duration: 0.15).delay(max(0, wait))) { shown = true } }
        else { shown = true }
    }
}

private struct CalendarPillShape: ViewModifier {
    var isSelected = false
    func body(content: Content) -> some View {
        content
            .frame(height: 32)
            .background(isSelected ? CalendarPalette.ink : CalendarPalette.sheet, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(isSelected ? CalendarPalette.ink : CalendarPalette.pillStroke, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct CalendarFilterPill: View {
    let title: String
    var icon: FontAwesomeIcon?
    var tint: Color = CalendarPalette.ink
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { FAIcon(icon, size: 15, color: isSelected ? CalendarPalette.inkInverse : tint).frame(width: 16, height: 16) }
                Text(title).font(.openSans(size: 13, weight: .semibold, relativeTo: .footnote))
                    .foregroundStyle(isSelected ? CalendarPalette.inkInverse : CalendarPalette.ink)
                    .lineLimit(1)
            }
            .padding(.horizontal, 11)
            .modifier(CalendarPillShape(isSelected: isSelected))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}

/// The sliders pill: opens the full Filter sheet.
private struct CalendarFilterButton: View {
    let isFiltering: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "slider.horizontal.3").font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isFiltering ? CalendarPalette.inkInverse : CalendarPalette.ink)
                .frame(width: 40)
                .modifier(CalendarPillShape(isSelected: isFiltering))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isFiltering ? "Filters, active" : "Filters")
    }
}

private struct CalendarSortMenu: View {
    @Binding var sort: CalendarSort
    var body: some View {
        Menu {
            Picker("Sort", selection: $sort) {
                ForEach(CalendarSort.allCases) { Text($0.rawValue).tag($0) }
            }
        } label: {
            HStack(spacing: 6) {
                Text("Sort").font(.openSans(size: 13, weight: .semibold, relativeTo: .footnote))
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
            }
            .foregroundStyle(CalendarPalette.ink)
            .padding(.horizontal, 12.5)
            .modifier(CalendarPillShape())
        }
        .accessibilityLabel("Sort events, \(sort.rawValue)")
    }
}

/// Poster, title, a time · attendance · place line, then the host.
private struct CalendarEventRow: View {
    let event: CampusEvent
    var showsDate = false
    let open: () -> Void

    private var timeText: String {
        if Calendar.current.isDateInToday(event.startDate) {
            if event.isAllDay { return "Today, All day" }
            if event.isTimeTBA { return "Today, Time TBA" }
            return "Today, " + event.startDate.formatted(date: .omitted, time: .shortened).brandSpacing
        }
        if Calendar.current.isDateInTomorrow(event.startDate) {
            if event.isAllDay { return "Tomorrow, All day" }
            if event.isTimeTBA { return "Tomorrow, Time TBA" }
            return "Tomorrow, " + event.startDate.formatted(date: .omitted, time: .shortened).brandSpacing
        }
        if showsDate {
            let day = event.startDate.formatted(.dateTime.month(.abbreviated).day())
            if event.isAllDay || event.isTimeTBA { return day }
            return day + ", " + event.startDate.formatted(date: .omitted, time: .shortened).brandSpacing
        }
        if event.isAllDay { return "All day" }
        if event.isTimeTBA { return "Time TBA" }
        let time = event.startDate.formatted(date: .omitted, time: .shortened).brandSpacing
        return event.startDate.formatted(.dateTime.weekday(.abbreviated)) + ", " + time
    }

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                EventPoster(event: event)
                    .frame(width: 71, height: 71)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(event.title)
                        .font(.openSans(size: 15.5, weight: .semibold, relativeTo: .subheadline)).tracking(-0.29)
                        .foregroundStyle(CalendarPalette.ink)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    metaLine
                    HStack(spacing: 4) {
                        HostLogos(event: event, size: 16)
                        Text(event.hostSummary).font(.openSans(size: 13, weight: .medium, relativeTo: .footnote)).lineLimit(1)
                    }
                    .foregroundStyle(CalendarPalette.meta)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
            // Flattened first so layered posters fade as one image instead of showing their inner boxes.
            .compositingGroup()
            .opacity(event.isUpcoming() ? 1 : 0.45)
        }
        .buttonStyle(.plain)
    }

    private var metaLine: some View {
        HStack(spacing: 3.5) {
            FAIcon(.calendar, size: 11, color: CalendarPalette.meta).frame(width: 12, height: 12)
            Text(timeText).layoutPriority(1)
            TrendingSavesMeta(eventID: event.id)
            if !event.shortPlace.isEmpty {
                Text("·")
                Image(systemName: "location.fill").font(.system(size: 9))
                Text(event.shortPlace)
            }
        }
        .font(.openSans(size: 12.85, weight: .medium, relativeTo: .caption)).tracking(-0.14)
        .foregroundStyle(CalendarPalette.meta)
        .lineLimit(1)
    }
}

/// Campus thumbnail and picker on the left, date-range menu and the events map on the right.
private struct CalendarHeader: View {
    @Environment(EventStore.self) private var store
    @Binding var selectedDate: Date
    @Binding var scope: CalendarScope

    private var thumbnail: String {
        switch store.campus {
        case .brantford: "campus-brantford"
        case .milton: "campus-milton"
        default: "campus-waterloo"
        }
    }

    var body: some View {
        HStack(spacing: 11.4) {
            Image(thumbnail).resizable().scaledToFill()
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 15.5, style: .continuous))
                .accessibilityHidden(true)
            Menu {
                Picker("Campus", selection: Binding(get: { store.campus }, set: { store.campus = $0 })) {
                    ForEach(HomeCampus.allCases) { Text($0.rawValue).tag($0) }
                }
            } label: {
                VStack(alignment: .leading, spacing: 1.7) {
                    HStack(spacing: 3.5) {
                        Text(store.campus.rawValue).font(.openSans(size: 16, weight: .semibold, relativeTo: .headline))
                            .foregroundStyle(CalendarPalette.headerTitle)
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                            .foregroundStyle(CalendarPalette.headerTitle)
                    }
                    Text("Wilfrid Laurier University")
                        .font(.openSans(size: 12.8, weight: .medium, relativeTo: .caption)).tracking(-0.12)
                        .foregroundStyle(CalendarPalette.headerSubtitle)
                }
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Current campus, \(store.campus.rawValue)")
            Spacer(minLength: 0)
            CalendarRangeMenu(selectedDate: $selectedDate, scope: $scope)
            NavigationLink { CampusMapView() } label: {
                FAIcon(.map, size: 17, color: .white)
                    .frame(width: 40, height: 40)
                    .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Events map")
        }
        .padding(.leading, 19.6).padding(.trailing, 20)
        .frame(height: 51)
        .padding(.top, 3)
    }
}

/// Today, this week, next week, or the whole month.
private struct CalendarRangeMenu: View {
    @Binding var selectedDate: Date
    @Binding var scope: CalendarScope

    var body: some View {
        Menu {
            Picker("Date range", selection: Binding(
                get: { CalendarPreset.matching(date: selectedDate, scope: scope) },
                set: { preset in
                    guard let preset else { return }
                    withAnimation(.snappy) {
                        scope = preset.scope
                        selectedDate = preset.targetDate()
                    }
                }
            )) {
                ForEach(CalendarPreset.allCases) { preset in
                    Text(preset.rawValue).tag(Optional(preset))
                }
            }
        } label: {
            FAIcon(.calendar, size: 17, color: .white)
                .frame(width: 40, height: 40)
                .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Calendar date range")
    }
}

/// Weekday over a date; the selected day or range sits in white discs.
private struct CalendarWeekStrip: View {
    @Binding var selectedDate: Date
    @Binding var scope: CalendarScope

    var body: some View {
        if #available(iOS 18, *) {
            WeekCalendar(date: $selectedDate) { day in
                CalendarStripDay(day: day, selectedDate: $selectedDate, scope: $scope)
            }
            .frame(height: 70)
            .padding(.horizontal, 17.5)
            .sensoryFeedback(.selection, trigger: selectedDate)
        } else {
            FixedWeekStrip(selectedDate: $selectedDate, scope: $scope)
        }
    }
}

private struct CalendarStripDay: View {
    let day: WeekCalendarDay
    @Binding var selectedDate: Date
    @Binding var scope: CalendarScope

    var body: some View {
        let calendar = Calendar.current
        let selected = scope.contains(day.date, anchor: selectedDate, calendar: calendar)
        Button {
            scope = .day
            selectedDate = calendar.startOfDay(for: day.date)
        } label: {
            VStack(spacing: 11) {
                Text(day.weekdaySymbol)
                    .font(.openSans(size: 13, weight: .semibold, relativeTo: .footnote))
                    .foregroundStyle(.white)
                    .frame(height: 15)
                CalendarDayNumber(date: day.date, isSelected: selected)
            }
            .padding(.top, 2.5)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.smooth(duration: 0.3, extraBounce: 0), value: selectedDate)
        .animation(.smooth(duration: 0.3, extraBounce: 0), value: scope)
        .accessibilityLabel(day.date.formatted(date: .complete, time: .omitted))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A date in the strip or month grid: white disc when selected, a faint disc for today, dimmed for past days
/// and, in the grid, days outside the page's month.
private struct CalendarDayNumber: View {
    let date: Date
    let isSelected: Bool
    var month: Date?

    var body: some View {
        let calendar = Calendar.current
        let today = calendar.isDateInToday(date)
        let past = date < calendar.startOfDay(for: .now)
        let otherMonth = month.map { !calendar.isDate(date, equalTo: $0, toGranularity: .month) } ?? false
        Text("\(calendar.component(.day, from: date))")
            .font(.openSans(size: 20, weight: .semibold, relativeTo: .title3)).monospacedDigit()
            .foregroundStyle(isSelected ? .black : (past || otherMonth) && !today ? .white.opacity(0.45) : .white)
            .frame(width: 39.5, height: 39.5)
            .background {
                if isSelected { Circle().fill(.white).transition(.scale(scale: 0.5).combined(with: .opacity)) }
                else if today { Circle().fill(.white.opacity(0.2)) }
            }
    }
}

/// `-HawkstopCalendarMonth YES` opens the month for design review, since a drag can't be scripted.
private var calendarMonthOpensAtLaunch: Bool {
    #if DEBUG
    UserDefaults.standard.bool(forKey: "HawkstopCalendarMonth")
    #else
    false
    #endif
}

/// The day card over the month rows it uncovers when pulled down. Drag state lives here so a drag only re-renders
/// this wrapper, and the card moves by offset and mask (no relayout of the event list on each frame).
private struct CalendarSheetStack<Sheet: View, Month: View>: View {
    let monthInset: CGFloat
    /// How far the month view reaches up over the week strip, so its first week lands on the strip's.
    let monthOverlap: CGFloat
    let sheet: Sheet
    @ViewBuilder let month: (_ close: @escaping () -> Void) -> Month
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.tabReselection) private var reselection
    @State private var open = calendarMonthOpensAtLaunch
    @State private var position: CGFloat = calendarMonthOpensAtLaunch ? 198 : 0
    @State private var dragStart: CGFloat?
    @State private var sheetHeight: CGFloat = 0
    /// The month pages sit fully covered until the card is first pulled, so they're built on that first drag
    /// rather than as part of opening the tab.
    @State private var monthBuilt = calendarMonthOpensAtLaunch

    var body: some View {
        ZStack(alignment: .top) {
            if monthBuilt {
                month { settle(false) }
                    .offset(y: -monthOverlap)
                    .opacity(min(1, position / monthInset * 3))
                    .allowsHitTesting(open)
                    .accessibilityHidden(!open)
            }
            sheet
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { sheetHeight = $0 }
                // Shrinking the mask instead of the frame keeps the bottom curve above the tab bar when open.
                .mask(alignment: .top) {
                    RoundedRectangle(cornerRadius: 56, style: .continuous)
                        .frame(height: max(112, sheetHeight - max(0, position)))
                }
                .overlay(alignment: .top) { grabArea }
                .offset(y: position)
        }
        .onChange(of: reselection) { if open { settle(false) } }
    }

    /// Covers the handle and date title, leaving the day chevrons at either end tappable.
    private var grabArea: some View {
        Color.clear
            .frame(height: 69)
            .contentShape(Rectangle())
            .gesture(drag)
            .onTapGesture { if open { settle(false) } }
            .accessibilityElement()
            .accessibilityLabel(open ? "Hide month" : "Show month")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { settle(!open) }
            // Padding outside the content shape, or the hit area spans the inset and swallows the chevrons.
            .padding(.horizontal, 64)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { value in
                monthBuilt = true
                let start = dragStart ?? (open ? monthInset : 0)
                if dragStart == nil { dragStart = start }
                let raw = start + value.translation.height
                position = raw < 0 ? raw / 5 : raw > monthInset ? monthInset + (raw - monthInset) / 5 : raw
            }
            .onEnded { value in
                let start = dragStart ?? 0
                dragStart = nil
                settle(start + value.predictedEndTranslation.height > monthInset / 2)
            }
    }

    private func settle(_ value: Bool) {
        if value { monthBuilt = true }
        open = value
        let target = value ? monthInset : 0
        if reduceMotion { position = target }
        else { withAnimation(.interpolatingSpring(mass: 1, stiffness: 320, damping: 32)) { position = target } }
    }
}

/// Single-day, full-week, or full-month range active on the calendar and sheet.
enum CalendarScope: Hashable {
    case day, week, month

    var items: [Date] {
        switch self {
        case .day: CalendarSpan.days
        case .week: CalendarSpan.weeks
        case .month: CalendarSpan.months
        }
    }

    var previousLabel: String {
        switch self {
        case .day: "Previous day"
        case .week: "Previous week"
        case .month: "Previous month"
        }
    }

    var nextLabel: String {
        switch self {
        case .day: "Next day"
        case .week: "Next week"
        case .month: "Next month"
        }
    }

    var animatedDayDistance: Int {
        switch self {
        case .day: 7
        case .week: 14
        case .month: 35
        }
    }

    func anchor(for date: Date, calendar: Calendar = .current) -> Date {
        switch self {
        case .day: calendar.startOfDay(for: date)
        case .week: calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
        case .month: calendar.dateInterval(of: .month, for: date)?.start ?? calendar.startOfDay(for: date)
        }
    }

    func contains(_ date: Date, anchor: Date, calendar: Calendar = .current) -> Bool {
        switch self {
        case .day: calendar.isDate(date, inSameDayAs: anchor)
        case .week: calendar.isDate(date, equalTo: anchor, toGranularity: .weekOfYear)
        case .month: calendar.isDate(date, equalTo: anchor, toGranularity: .month)
        }
    }

    func step(from date: Date, by count: Int, calendar: Calendar = .current) -> Date? {
        switch self {
        case .day:
            return calendar.date(byAdding: .day, value: count, to: calendar.startOfDay(for: date))
        case .week:
            let start = anchor(for: date, calendar: calendar)
            return calendar.date(byAdding: .weekOfYear, value: count, to: start)
        case .month:
            let start = anchor(for: date, calendar: calendar)
            return calendar.date(byAdding: .month, value: count, to: start)
        }
    }

    func days(for date: Date, calendar: Calendar = .current) -> [Date] {
        switch self {
        case .day:
            return [calendar.startOfDay(for: date)]
        case .week:
            let start = anchor(for: date, calendar: calendar)
            return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
        case .month:
            guard let interval = calendar.dateInterval(of: .month, for: date) else { return [calendar.startOfDay(for: date)] }
            return Array(sequence(first: interval.start) { day in
                calendar.date(byAdding: .day, value: 1, to: day).flatMap { $0 < interval.end ? $0 : nil }
            })
        }
    }

    func title(for date: Date, calendar: Calendar = .current) -> String {
        switch self {
        case .day:
            return date.formatted(.dateTime.weekday(.wide).month(.wide).day())
        case .week, .month:
            let span = days(for: date, calendar: calendar)
            guard let first = span.first, let last = span.last else {
                return date.formatted(.dateTime.weekday(.wide).month(.wide).day())
            }
            let startMonth = first.formatted(.dateTime.month(.abbreviated))
            let startDay = Self.ordinal(calendar.component(.day, from: first))
            let endDay = Self.ordinal(calendar.component(.day, from: last))
            if calendar.isDate(first, equalTo: last, toGranularity: .month) {
                return "\(startMonth) \(startDay) – \(endDay)"
            }
            let endMonth = last.formatted(.dateTime.month(.abbreviated))
            return "\(startMonth) \(startDay) – \(endMonth) \(endDay)"
        }
    }

    private static func ordinal(_ day: Int) -> String {
        switch day % 100 {
        case 11, 12, 13: return "\(day)th"
        default:
            switch day % 10 {
            case 1: return "\(day)st"
            case 2: return "\(day)nd"
            case 3: return "\(day)rd"
            default: return "\(day)th"
            }
        }
    }
}

private enum CalendarPreset: String, CaseIterable, Identifiable {
    case today = "Today"
    case thisWeek = "This week"
    case nextWeek = "Next week"
    case wholeMonth = "Whole month"

    var id: Self { self }

    var scope: CalendarScope {
        switch self {
        case .today: .day
        case .thisWeek, .nextWeek: .week
        case .wholeMonth: .month
        }
    }

    func targetDate(now: Date = .now, calendar: Calendar = .current) -> Date {
        switch self {
        case .today, .thisWeek, .wholeMonth:
            return calendar.startOfDay(for: now)
        case .nextWeek:
            let next = calendar.date(byAdding: .weekOfYear, value: 1, to: now) ?? now
            return calendar.dateInterval(of: .weekOfYear, for: next)?.start ?? calendar.startOfDay(for: next)
        }
    }

    static func matching(date: Date, scope: CalendarScope, now: Date = .now, calendar: Calendar = .current) -> CalendarPreset? {
        switch scope {
        case .day:
            return calendar.isDate(date, inSameDayAs: now) ? .today : nil
        case .week:
            if calendar.isDate(date, equalTo: now, toGranularity: .weekOfYear) { return .thisWeek }
            if let next = calendar.date(byAdding: .weekOfYear, value: 1, to: now),
               calendar.isDate(date, equalTo: next, toGranularity: .weekOfYear) { return .nextWeek }
            return nil
        case .month:
            return calendar.isDate(date, equalTo: now, toGranularity: .month) ? .wholeMonth : nil
        }
    }
}

/// The months, weeks, and days the pagers offer: two years either side of this month.
private enum CalendarSpan {
    static let months: [Date] = {
        let calendar = Calendar.current
        guard let current = calendar.dateInterval(of: .month, for: .now)?.start else { return [] }
        return (-24...24).compactMap { calendar.date(byAdding: .month, value: $0, to: current) }
    }()
    static let weeks: [Date] = {
        let calendar = Calendar.current
        guard let firstMonth = months.first,
              let first = calendar.dateInterval(of: .weekOfYear, for: firstMonth)?.start,
              let lastMonth = months.last,
              let end = calendar.dateInterval(of: .month, for: lastMonth)?.end else { return [] }
        return Array(sequence(first: first) { week in
            calendar.date(byAdding: .weekOfYear, value: 1, to: week).flatMap { $0 < end ? $0 : nil }
        })
    }()
    static let days: [Date] = {
        let calendar = Calendar.current
        guard let first = months.first, let last = months.last,
              let end = calendar.dateInterval(of: .month, for: last)?.end else { return [] }
        return Array(sequence(first: first) { day in
            calendar.date(byAdding: .day, value: 1, to: day).flatMap { $0 < end ? $0 : nil }
        })
    }()
}

/// Whole months laid over the week strip, uncovered when the day card is pulled down. Pages snap a month at a time
/// and land on the 1st (or today in the current month); picking a day closes the month.
private struct CalendarMonthPager: View {
    @Binding var selectedDate: Date
    @Binding var scope: CalendarScope
    let rowHeight: CGFloat
    let background: Color
    let picked: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visibleMonth: Date?

    private static let calendar = Calendar.current
    private static var months: [Date] { CalendarSpan.months }
    private static let weekdaySymbols: [String] = {
        let symbols = calendar.shortWeekdaySymbols
        return (0..<7).map { symbols[($0 + calendar.firstWeekday - 1) % 7] }
    }()

    init(selectedDate: Binding<Date>, scope: Binding<CalendarScope>, rowHeight: CGFloat, background: Color, picked: @escaping () -> Void) {
        _selectedDate = selectedDate
        _scope = scope
        self.rowHeight = rowHeight
        self.background = background
        self.picked = picked
        _visibleMonth = State(initialValue: Self.monthStart(selectedDate.wrappedValue))
    }

    private static func monthStart(_ date: Date) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? date
    }

    private static func weeks(of month: Date) -> [[Date]] {
        guard let start = calendar.dateInterval(of: .weekOfYear, for: month)?.start else { return [] }
        return (0..<6).map { week in
            (0..<7).compactMap { calendar.date(byAdding: .day, value: week * 7 + $0, to: start) }
        }
    }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 0) {
                ForEach(Self.months, id: \.self) { month in
                    page(month).containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .frame(height: pageHeight)
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $visibleMonth)
        .background(background)
        .onChange(of: visibleMonth) { _, month in
            guard let month, month != Self.monthStart(selectedDate) else { return }
            if scope == .month {
                selectedDate = month
            } else {
                selectedDate = Self.calendar.isDate(month, equalTo: .now, toGranularity: .month)
                    ? Self.calendar.startOfDay(for: .now) : month
            }
        }
        .onChange(of: selectedDate) { old, date in
            let month = Self.monthStart(date)
            guard visibleMonth != month else { return }
            let distance = abs(Self.calendar.dateComponents([.month], from: Self.monthStart(old), to: month).month ?? .max)
            withAnimation(distance == 1 && !reduceMotion ? .smooth(duration: 0.3) : nil) { visibleMonth = month }
        }
        .sensoryFeedback(.selection, trigger: visibleMonth)
    }

    /// Weekday labels and the first week sit exactly where the strip draws them, so opening the month reads as the
    /// strip growing rather than a new view appearing.
    private func page(_ month: Date) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(Self.weekdaySymbols, id: \.self) { symbol in
                    Text(symbol).font(.openSans(size: 13, weight: .semibold, relativeTo: .footnote))
                        .foregroundStyle(.white).frame(maxWidth: .infinity)
                }
            }
            .frame(height: 15).padding(.top, 2.5)
            .accessibilityHidden(true)
            ForEach(Self.weeks(of: month), id: \.first) { week in
                HStack(spacing: 0) {
                    ForEach(week, id: \.self) { date in
                        let selected = scope.contains(date, anchor: selectedDate, calendar: Self.calendar)
                        Button {
                            scope = .day
                            selectedDate = date
                            picked()
                        } label: {
                            CalendarDayNumber(date: date, isSelected: selected, month: month)
                                .frame(maxWidth: .infinity).frame(height: rowHeight)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
                    }
                }
            }
            .padding(.top, 8.75)
        }
        .padding(.horizontal, 17.5)
        .frame(height: pageHeight, alignment: .top)
    }

    /// Weekday labels, the gap to the first week, then six weeks: fixed so the scroll view can't stretch the rows.
    private var pageHeight: CGFloat { 2.5 + 15 + 8.75 + rowHeight * 6 }
}

/// The card's filters and list, a day, week, or month per page across the calendar's range: swiping pages the active
/// range while keeping the selected scope and filters on.
private struct CalendarDayPager<Page: View>: View {
    @Binding var selectedDate: Date
    let scope: CalendarScope
    @ViewBuilder let page: (Date) -> Page
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visibleDay: Date?

    private static var calendar: Calendar { .current }

    init(selectedDate: Binding<Date>, scope: CalendarScope, @ViewBuilder page: @escaping (Date) -> Page) {
        _selectedDate = selectedDate
        self.scope = scope
        self.page = page
        _visibleDay = State(initialValue: scope.anchor(for: selectedDate.wrappedValue, calendar: Self.calendar))
    }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 0) {
                ForEach(scope.items, id: \.self) { day in
                    page(day)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $visibleDay)
        .onChange(of: visibleDay) { _, day in
            guard let day, day != scope.anchor(for: selectedDate, calendar: Self.calendar) else { return }
            selectedDate = day
        }
        .onChange(of: selectedDate) { old, date in
            let day = scope.anchor(for: date, calendar: Self.calendar)
            guard visibleDay != day else { return }
            let distance = abs(Self.calendar.dateComponents([.day], from: old, to: date).day ?? .max)
            withAnimation(distance <= scope.animatedDayDistance && !reduceMotion ? .smooth(duration: 0.25) : nil) { visibleDay = day }
        }
    }
}

/// iOS 17 lacks the scroll APIs the paging strip needs, so it shows the fixed week around the selected day.
private struct FixedWeekStrip: View {
    @Binding var selectedDate: Date
    @Binding var scope: CalendarScope
    private var week: [Date] { EventCalendarWeek(containing: selectedDate).dates }
    private let symbols = Calendar.current.shortWeekdaySymbols

    var body: some View {
        HStack(spacing: 0) {
            ForEach(week, id: \.self) { date in
                let day = WeekCalendarDay(date: date, value: Calendar.current.component(.day, from: date),
                                          weekdaySymbol: symbols[Calendar.current.component(.weekday, from: date) - 1])
                CalendarStripDay(day: day, selectedDate: $selectedDate, scope: $scope)
            }
        }
        .frame(height: 70)
        .padding(.horizontal, 17.5)
    }
}
