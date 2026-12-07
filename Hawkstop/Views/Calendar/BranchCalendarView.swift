import SwiftUI
import HawkstopKit

/// A campus branch's own calendar, opened from the branch page. Two layouts behind a floating switch: the
/// Calendar tab's week strip and day card, or the month grid where each day stacks its organizers' logos.
struct BranchCalendarView: View {
    let branch: CampusBranch
    let open: (CampusEvent) -> Void
    @AppStorage("branchCalendarLayout") private var layoutRaw = BranchCalendarLayout.calendar.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selection

    private var layout: BranchCalendarLayout { BranchCalendarLayout(rawValue: layoutRaw) ?? .calendar }

    var body: some View {
        Group {
            switch layout {
            case .calendar: EventCalendarView(branch: branch, open: open)
            case .month: BranchMonthGrid(branch: branch, open: open)
            }
        }
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .bottom) { switcher.padding(.bottom, 12) }
    }

    private var switcher: some View {
        HStack(spacing: 0) {
            ForEach(BranchCalendarLayout.allCases, id: \.self) { option in
                let selected = layout == option
                Button {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.8)) { layoutRaw = option.rawValue }
                } label: {
                    Text(option.label)
                        .font(.openSans(size: 13, weight: .bold, relativeTo: .footnote))
                        .foregroundStyle(selected ? Color.black : HawkstopColors.textPrimary)
                        .padding(.horizontal, 16).frame(height: 36)
                        .background {
                            if selected {
                                Capsule().fill(HawkstopColors.laurierGold)
                                    .matchedGeometryEffect(id: "layout", in: selection)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(option.label) layout")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .modifier(FloatingCapsule())
        .sensoryFeedback(.selection, trigger: layoutRaw)
    }
}

enum BranchCalendarLayout: String, CaseIterable {
    case calendar, month
    var label: String { self == .calendar ? "Calendar" : "Month" }
}

private struct FloatingCapsule: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.glassEffect(.regular, in: .capsule)
        } else {
            content
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().stroke(HawkstopColors.divider, lineWidth: 0.5))
                .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
        }
    }
}

// MARK: Month grid

/// Months stacked vertically, a year either side of today. Each day shows up to four of the branch's
/// organizers as overlapping logo circles; tapping a day lists its events in a sheet.
private struct BranchMonthGrid: View {
    @Environment(EventStore.self) private var store
    let branch: CampusBranch
    let open: (CampusEvent) -> Void
    @State private var visibleMonth: Date?
    @State private var day: BranchCalendarDay?
    @State private var pendingEvent: CampusEvent?

    private static let calendar: Calendar = { var calendar = Calendar.current; calendar.firstWeekday = 2; return calendar }()
    private static let current = EventCalendarMonth(containing: .now, calendar: calendar).start
    private static let months: [Date] = (-12...12).compactMap { calendar.date(byAdding: .month, value: $0, to: current) }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Self.months, id: \.self) { month in
                    BranchMonthSection(branch: branch, month: month, calendar: Self.calendar) { day = BranchCalendarDay(date: $0) }
                }
            }
            .scrollTargetLayout()
            .padding(.bottom, 80)
        }
        .scrollIndicators(.hidden)
        .scrollPosition(id: $visibleMonth, anchor: .top)
        .safeAreaInset(edge: .top, spacing: 0) { weekdayHeader }
        .background { PageBackground() }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(branch.calendarName).font(.brand(.headline)).lineLimit(1)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Today") { withAnimation(.snappy) { visibleMonth = Self.current } }
                    .font(.brand(.subheadline, weight: .semibold))
            }
            ToolbarItem(placement: .topBarTrailing) {
                Link(destination: branch.website) { Image(systemName: "arrow.up.right") }
                    .accessibilityLabel("Official \(branch.calendarName) calendar")
            }
        }
        .onAppear { if visibleMonth == nil { visibleMonth = Self.current } }
        .task(id: visibleMonth) { await store.refresh(for: visibleMonth ?? .now) }
        .sheet(item: $day, onDismiss: {
            guard let event = pendingEvent else { return }
            pendingEvent = nil
            open(event)
        }) { day in
            BranchDaySheet(branch: branch, date: day.date) { event in
                pendingEvent = event
                self.day = nil
            }
        }
    }

    private var weekdayHeader: some View {
        HStack(spacing: 5) {
            ForEach(Array(["M", "T", "W", "T", "F", "S", "S"].enumerated()), id: \.offset) { _, name in
                Text(name).font(.brand(.caption, weight: .bold)).foregroundStyle(HawkstopColors.textSecondary).frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) { Divider().overlay(HawkstopColors.divider) }
        .accessibilityHidden(true)
    }
}

private struct BranchCalendarDay: Identifiable {
    let date: Date
    var id: Date { date }
}

private struct BranchMonthSection: View {
    @Environment(EventStore.self) private var store
    let branch: CampusBranch
    let month: Date
    let calendar: Calendar
    let select: (Date) -> Void

    var body: some View {
        let cells = EventCalendarMonth(containing: month, calendar: calendar).cells
        let weeks = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<min($0 + 7, cells.count)]) }
        let dayEvents: [Date: [CampusEvent]] = Dictionary(uniqueKeysWithValues: cells.compactMap { $0 }.map { date in
            (date, store.index.events(on: date).filter { $0.calendarBranch == branch })
        })
        // Placeholder shimmer while the month's feed is still arriving, so empty days don't read as quiet ones.
        let loading = store.isRefreshing && dayEvents.values.allSatisfy(\.isEmpty)
        VStack(alignment: .leading, spacing: 6) {
            Text(month.formatted(.dateTime.month(.wide).year()))
                .font(.brand(.title3, weight: .bold))
                .frame(height: 46, alignment: .bottom)
                .accessibilityAddTraits(.isHeader)
            ForEach(weeks.indices, id: \.self) { row in
                HStack(spacing: 5) {
                    ForEach(weeks[row].indices, id: \.self) { column in
                        if let date = weeks[row][column] {
                            BranchDayCell(date: date, events: dayEvents[date] ?? [], loading: loading, select: select)
                        } else {
                            Color.clear.frame(maxWidth: .infinity).frame(height: 62).accessibilityHidden(true)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16).padding(.bottom, 8)
        .id(month)
    }
}

private struct BranchDayCell: View {
    let date: Date
    let events: [CampusEvent]
    let loading: Bool
    let select: (Date) -> Void

    /// One circle per organizer, so a team with three games that day shows once. Three fit the narrowest cell.
    private var hosts: [CampusEvent] {
        var seen = Set<String>()
        return events.filter { seen.insert($0.organizer.id).inserted }.prefix(3).map { $0 }
    }

    var body: some View {
        let isToday = Calendar.current.isDateInToday(date)
        let isPast = date < Calendar.current.startOfDay(for: .now)
        Button { select(date) } label: {
            VStack(spacing: 5) {
                HStack(spacing: -7) {
                    ForEach(hosts) { event in
                        EventOrganizerLogo(event: event).frame(width: 19, height: 19)
                            .background(.white, in: Circle()).clipShape(Circle())
                            .overlay(Circle().stroke(isToday ? HawkstopColors.laurierGold : HawkstopColors.pillBackground, lineWidth: 1.5))
                    }
                }
                .frame(height: 22).frame(maxWidth: .infinity)
                Text("\(Calendar.current.component(.day, from: date))").font(.brand(.caption, weight: .semibold))
            }
            .frame(maxWidth: .infinity).frame(height: 62)
            .background {
                RoundedRectangle(cornerRadius: 13)
                    .fill(isToday ? HawkstopColors.laurierGold : HawkstopColors.pillBackground)
                    .modifier(LoadingShimmer(active: loading && !isToday))
            }
            .foregroundStyle(isToday ? .black : HawkstopColors.textPrimary)
            .opacity(isPast && !isToday ? 0.55 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(isToday ? "Today, " : "")\(date.formatted(date: .complete, time: .omitted)), \(events.count) \(events.count == 1 ? "event" : "events")")
    }
}

private struct LoadingShimmer: ViewModifier {
    let active: Bool
    func body(content: Content) -> some View {
        if active { content.shimmering() } else { content }
    }
}

private struct BranchDaySheet: View {
    @Environment(EventStore.self) private var store
    let branch: CampusBranch
    let date: Date
    let open: (CampusEvent) -> Void
    private var events: [CampusEvent] { store.index.events(on: date).filter { $0.calendarBranch == branch } }

    var body: some View {
        NavigationStack {
            List {
                if store.isRefreshing && events.isEmpty {
                    EventListSkeleton(count: 3)
                } else if events.isEmpty {
                    AppEmptyState(title: "A Little Space in Your Day",
                                  message: "\(branch.calendarName) has no \(branch == .athletics ? "games" : "events") listed for this date.",
                                  icon: .calendar, compact: true)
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
        .appToast()
    }
}
