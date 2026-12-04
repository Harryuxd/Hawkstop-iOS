import SwiftUI
import HawkstopKit

/// Purple header with the campus row and a paging week strip, over a light day-list card (Figma: Hawkstop-MVP 15058:1138).
struct EventCalendarView: View {
    @Environment(EventStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedDate = Calendar.current.startOfDay(for: .now)
    @State private var sort: CalendarSort = .time
    @State private var freeOnly = false
    @State private var category: EventCategory?
    @State private var revealStart: Date?
    let open: (CampusEvent) -> Void

    private func events(on day: Date) -> [CampusEvent] {
        var events = store.index.events(on: day)
        if freeOnly { events = events.filter(Self.isFree) }
        if let category { events = events.filter { $0.categories.contains(category) } }
        return events.sorted(by: sort.ordering)
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 9) {
                CalendarHeader(selectedDate: $selectedDate)
                CalendarWeekStrip(selectedDate: $selectedDate)
            }
            .padding(.bottom, Self.stripGap)
            .background(HawkstopColors.laurierPurple.padding(.bottom, -(56 + Self.monthInset)).ignoresSafeArea(edges: .top))

            CalendarSheetStack(monthInset: Self.monthInset, monthOverlap: Self.stripGap + Self.stripHeight, sheet: sheet) { close in
                CalendarMonthPager(selectedDate: $selectedDate, rowHeight: Self.monthRowHeight, picked: close)
            }
            .padding(.bottom, RootTabView.tabBarHeight)
        }
        .background(Color.black.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .task(id: selectedDate) { await store.refresh(for: selectedDate) }
    }

    private var sheet: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 3).fill(CalendarPalette.handle)
                .frame(width: 36, height: 4.3).padding(.top, 11.7)
                .accessibilityHidden(true)
            dayTitleBar.modifier(CalendarReveal(start: revealStart, delay: 0.03))
            CalendarDayPager(selectedDate: $selectedDate) { day in
                VStack(spacing: 0) {
                    filterRow
                    dayList(on: day)
                }
                // Started once the first page exists, so a slow first build can't use up the stagger.
                .onAppear { if revealStart == nil { revealStart = .now } }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(CalendarPalette.sheet)
        .environment(\.colorScheme, .light)
    }

    private static let stripGap: CGFloat = 12.8
    private static let stripHeight: CGFloat = 70
    private static let monthRowHeight: CGFloat = 44
    /// Pulled down, the card uncovers four more weeks and half of a fifth, so the grid reads as continuing.
    private static let monthInset: CGFloat = monthRowHeight * 4.5

    private var dayTitleBar: some View {
        HStack(spacing: 0) {
            chevron("chevron.left", step: -1, label: "Previous day")
            Spacer(minLength: 0)
            Text(selectedDate.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                .font(.openSans(size: 19.5, weight: .semibold, relativeTo: .title3)).tracking(-0.32)
                .foregroundStyle(CalendarPalette.ink)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.2), value: selectedDate)
                .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            chevron("chevron.right", step: 1, label: "Next day")
        }
        .padding(.horizontal, 17).padding(.top, 9).padding(.bottom, 9.5)
    }

    private func chevron(_ symbol: String, step: Int, label: String) -> some View {
        Button {
            guard let next = Calendar.current.date(byAdding: .day, value: step, to: selectedDate) else { return }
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
                    CalendarFilterMenu(freeOnly: $freeOnly, category: $category)
                    CalendarSortMenu(sort: $sort)
                }
                .modifier(CalendarReveal(start: revealStart, delay: 0.08))
                CalendarFilterPill(title: "Free", isSelected: freeOnly) { freeOnly.toggle() }
                    .modifier(CalendarReveal(start: revealStart, delay: 0.15))
                ForEach(Array(EventCategory.allCases.enumerated()), id: \.element.id) { index, item in
                    CalendarFilterPill(title: item.rawValue, icon: item.faIcon, tint: item.tint, isSelected: category == item) {
                        category = category == item ? nil : item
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
        let dayEvents = events(on: day)
        if store.isLoadingFirstFeed && dayEvents.isEmpty {
            List { EventListSkeleton(count: 4) }
                .listStyle(.plain).scrollContentBackground(.hidden)
                .modifier(CalendarReveal(start: revealStart, delay: 0.22))
        } else if dayEvents.isEmpty {
            ScrollView {
                AppEmptyState(title: "A Little Space in Your Day",
                              message: emptyMessage, icon: .calendar, compact: true)
                    .padding(.top, 24)
                    .modifier(CalendarReveal(start: revealStart, delay: 0.22))
            }
            .refreshable { await store.refresh(for: day, force: true) }
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16.2) {
                    ForEach(Array(dayEvents.enumerated()), id: \.element.id) { index, event in
                        CalendarEventRow(event: event) { open(event) }
                            .modifier(CalendarReveal(start: revealStart, delay: 0.22 + 0.065 * Double(min(index, 7))))
                    }
                }
                .padding(.horizontal, 19.6).padding(.bottom, 24)
            }
            .refreshable { await store.refresh(for: day, force: true) }
        }
    }

    private var emptyMessage: String {
        if freeOnly || category != nil { return "No events match these filters on this day. Try clearing a filter." }
        return "There are no events listed for this date."
    }

    private static func isFree(_ event: CampusEvent) -> Bool {
        let price = event.priceLabel.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return price.isEmpty || price.contains("free") || price == "$0" || price == "$0.00"
    }
}

/// The light day-list card is designed light-only, so its colours are fixed rather than scheme-adaptive.
private enum CalendarPalette {
    static let sheet = Color(hex: 0xFDFDFD)
    static let ink = Color(hex: 0x1C1C1C)
    static let meta = Color(hex: 0x68645F)
    static let pillStroke = Color(hex: 0xE8E8E8)
    static let handle = Color(hex: 0xE7E7E7)
    static let headerTitle = Color(hex: 0xE3E3E3)
    static let headerSubtitle = Color(hex: 0xA4A4A4)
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

enum CalendarSort: String, CaseIterable, Identifiable {
    case time = "Soonest", name = "Name"
    var id: Self { self }
    var ordering: (CampusEvent, CampusEvent) -> Bool {
        switch self {
        case .time: { $0.startDate < $1.startDate }
        case .name: { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        }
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
                if let icon { FAIcon(icon, size: 15, color: isSelected ? .white : tint).frame(width: 16, height: 16) }
                Text(title).font(.openSans(size: 13, weight: .semibold, relativeTo: .footnote))
                    .foregroundStyle(isSelected ? .white : CalendarPalette.ink)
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

/// The sliders pill: every filter in one menu, plus a reset.
private struct CalendarFilterMenu: View {
    @Binding var freeOnly: Bool
    @Binding var category: EventCategory?
    private var isFiltering: Bool { freeOnly || category != nil }

    var body: some View {
        Menu {
            Toggle("Free only", isOn: $freeOnly)
            Picker("Category", selection: $category) {
                Text("All categories").tag(EventCategory?.none)
                ForEach(EventCategory.allCases) { Text($0.rawValue).tag(Optional($0)) }
            }
            if isFiltering {
                Button("Clear filters", role: .destructive) { freeOnly = false; category = nil }
            }
        } label: {
            Image(systemName: "slider.horizontal.3").font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isFiltering ? .white : CalendarPalette.ink)
                .frame(width: 40)
                .modifier(CalendarPillShape(isSelected: isFiltering))
        }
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
    let open: () -> Void

    private var timeText: String {
        if event.isAllDay { return "All day" }
        if event.isTimeTBA { return "Time TBA" }
        let time = event.startDate.formatted(date: .omitted, time: .shortened).brandSpacing
        if Calendar.current.isDateInToday(event.startDate) { return "Today, " + time }
        if Calendar.current.isDateInTomorrow(event.startDate) { return "Tomorrow, " + time }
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
            if event.attendeeCount > 0 {
                Text("·")
                Image(systemName: "flame.fill").font(.system(size: 10))
                Text("\(event.attendeeCount)")
            }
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

/// Campus thumbnail and picker on the left, jump-to-today and the events map on the right.
private struct CalendarHeader: View {
    @Environment(EventStore.self) private var store
    @Binding var selectedDate: Date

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
            Button {
                withAnimation(.snappy) { selectedDate = Calendar.current.startOfDay(for: .now) }
            } label: {
                FAIcon(.calendar, size: 17, color: .white)
                    .frame(width: 40, height: 40)
                    .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Jump to today")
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

/// Weekday over a date; the selected day sits in a white disc.
private struct CalendarWeekStrip: View {
    @Binding var selectedDate: Date

    var body: some View {
        if #available(iOS 18, *) {
            WeekCalendar(date: $selectedDate) { day in
                CalendarStripDay(day: day, selectedDate: $selectedDate)
            }
            .frame(height: 70)
            .padding(.horizontal, 17.5)
            .sensoryFeedback(.selection, trigger: selectedDate)
        } else {
            FixedWeekStrip(selectedDate: $selectedDate)
        }
    }
}

private struct CalendarStripDay: View {
    let day: WeekCalendarDay
    @Binding var selectedDate: Date

    var body: some View {
        let calendar = Calendar.current
        Button { selectedDate = calendar.startOfDay(for: day.date) } label: {
            VStack(spacing: 11) {
                Text(day.weekdaySymbol)
                    .font(.openSans(size: 13, weight: .semibold, relativeTo: .footnote))
                    .foregroundStyle(.white)
                    .frame(height: 15)
                CalendarDayNumber(date: day.date, selectedDate: selectedDate)
            }
            .padding(.top, 2.5)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.smooth(duration: 0.3, extraBounce: 0), value: selectedDate)
        .accessibilityLabel(day.date.formatted(date: .complete, time: .omitted))
        .accessibilityAddTraits(calendar.isDate(selectedDate, inSameDayAs: day.date) ? .isSelected : [])
    }
}

/// A date in the strip or month grid: white disc when selected, a faint disc for today, dimmed for past days
/// and, in the grid, days outside the page's month.
private struct CalendarDayNumber: View {
    let date: Date
    let selectedDate: Date
    var month: Date?

    var body: some View {
        let calendar = Calendar.current
        let selected = calendar.isDate(selectedDate, inSameDayAs: date)
        let today = calendar.isDateInToday(date)
        let past = date < calendar.startOfDay(for: .now)
        let otherMonth = month.map { !calendar.isDate(date, equalTo: $0, toGranularity: .month) } ?? false
        Text("\(calendar.component(.day, from: date))")
            .font(.openSans(size: 20, weight: .semibold, relativeTo: .title3)).monospacedDigit()
            .foregroundStyle(selected ? .black : (past || otherMonth) && !today ? .white.opacity(0.45) : .white)
            .frame(width: 39.5, height: 39.5)
            .background {
                if selected { Circle().fill(.white).transition(.scale(scale: 0.5).combined(with: .opacity)) }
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
    @State private var open = calendarMonthOpensAtLaunch
    @State private var position: CGFloat = calendarMonthOpensAtLaunch ? 198 : 0
    @State private var dragStart: CGFloat?
    @State private var sheetHeight: CGFloat = 0

    var body: some View {
        ZStack(alignment: .top) {
            month { settle(false) }
                .offset(y: -monthOverlap)
                .opacity(min(1, position / monthInset * 3))
                .allowsHitTesting(open)
                .accessibilityHidden(!open)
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
        open = value
        let target = value ? monthInset : 0
        if reduceMotion { position = target }
        else { withAnimation(.interpolatingSpring(mass: 1, stiffness: 320, damping: 32)) { position = target } }
    }
}

/// The months the month pager offers and the days the day pager offers: two years either side of this month.
private enum CalendarSpan {
    static let months: [Date] = {
        let calendar = Calendar.current
        guard let current = calendar.dateInterval(of: .month, for: .now)?.start else { return [] }
        return (-24...24).compactMap { calendar.date(byAdding: .month, value: $0, to: current) }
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
    let rowHeight: CGFloat
    let picked: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visibleMonth: Date?

    private static let calendar = Calendar.current
    private static var months: [Date] { CalendarSpan.months }
    private static let weekdaySymbols: [String] = {
        let symbols = calendar.shortWeekdaySymbols
        return (0..<7).map { symbols[($0 + calendar.firstWeekday - 1) % 7] }
    }()

    init(selectedDate: Binding<Date>, rowHeight: CGFloat, picked: @escaping () -> Void) {
        _selectedDate = selectedDate
        self.rowHeight = rowHeight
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
        .background(HawkstopColors.laurierPurple)
        .onChange(of: visibleMonth) { _, month in
            guard let month, month != Self.monthStart(selectedDate) else { return }
            selectedDate = Self.calendar.isDate(month, equalTo: .now, toGranularity: .month)
                ? Self.calendar.startOfDay(for: .now) : month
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
                        Button {
                            selectedDate = date
                            picked()
                        } label: {
                            CalendarDayNumber(date: date, selectedDate: selectedDate, month: month)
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

/// The card's filters and list, a day per page across the month pager's range: swiping pages the selected day,
/// and picking a day elsewhere scrolls here (animated when it's within a week).
private struct CalendarDayPager<Page: View>: View {
    @Binding var selectedDate: Date
    @ViewBuilder let page: (Date) -> Page
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visibleDay: Date?

    private static var calendar: Calendar { .current }
    private static var days: [Date] { CalendarSpan.days }

    init(selectedDate: Binding<Date>, @ViewBuilder page: @escaping (Date) -> Page) {
        _selectedDate = selectedDate
        self.page = page
        _visibleDay = State(initialValue: Self.calendar.startOfDay(for: selectedDate.wrappedValue))
    }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 0) {
                ForEach(Self.days, id: \.self) { day in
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
            guard let day, !Self.calendar.isDate(day, inSameDayAs: selectedDate) else { return }
            selectedDate = day
        }
        .onChange(of: selectedDate) { old, date in
            let day = Self.calendar.startOfDay(for: date)
            guard visibleDay != day else { return }
            let distance = abs(Self.calendar.dateComponents([.day], from: old, to: date).day ?? .max)
            withAnimation(distance <= 7 && !reduceMotion ? .smooth(duration: 0.25) : nil) { visibleDay = day }
        }
    }
}

/// iOS 17 lacks the scroll APIs the paging strip needs, so it shows the fixed week around the selected day.
private struct FixedWeekStrip: View {
    @Binding var selectedDate: Date
    private var week: [Date] { EventCalendarWeek(containing: selectedDate).dates }
    private let symbols = Calendar.current.shortWeekdaySymbols

    var body: some View {
        HStack(spacing: 0) {
            ForEach(week, id: \.self) { date in
                let day = WeekCalendarDay(date: date, value: Calendar.current.component(.day, from: date),
                                          weekdaySymbol: symbols[Calendar.current.component(.weekday, from: date) - 1])
                CalendarStripDay(day: day, selectedDate: $selectedDate)
            }
        }
        .frame(height: 70)
        .padding(.horizontal, 17.5)
    }
}
