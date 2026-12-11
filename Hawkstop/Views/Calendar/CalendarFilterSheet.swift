import SwiftUI
import UIKit
import HawkstopKit

enum CalendarSort: String, CaseIterable, Identifiable {
    case forYou = "For you"
    case popular = "Popular"
    case soonest = "Soonest"
    case closest = "Closest"

    var id: Self { self }
}

enum CalendarTimeOfDay: String, CaseIterable, Identifiable, Hashable {
    case morning = "Morning"
    case afternoon = "Afternoon"
    case evening = "Evening"

    var id: Self { self }

    func matches(_ date: Date, isAllDay: Bool, calendar: Calendar = .current) -> Bool {
        if isAllDay { return true }
        let hour = calendar.component(.hour, from: date)
        switch self {
        case .morning: return hour < 12
        case .afternoon: return hour >= 12 && hour < 17
        case .evening: return hour >= 17
        }
    }
}

enum CalendarPriceTier: String, CaseIterable, Identifiable, Hashable {
    case free = "Free"
    case low = "$"
    case medium = "$$"
    case high = "$$$"

    var id: Self { self }

    func matches(_ event: CampusEvent) -> Bool {
        let tier = Self.tier(for: event.priceLabel)
        return tier == self
    }

    static func isFree(_ event: CampusEvent) -> Bool {
        tier(for: event.priceLabel) == .free
    }

    private static func tier(for raw: String) -> CalendarPriceTier {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.isEmpty || trimmed.contains("free") || trimmed == "$0" || trimmed == "$0.00" {
            return .free
        }
        let numbers = trimmed.split { !$0.isNumber && $0 != "." }.compactMap { Double($0) }
        guard let amount = numbers.first else { return .low }
        if amount <= 0 { return .free }
        if amount <= 15 { return .low }
        if amount <= 35 { return .medium }
        return .high
    }
}

enum CalendarVenueFilter: String, CaseIterable, Identifiable, Hashable {
    case indoor = "Indoor"
    case outdoor = "Outdoor"
    case dogFriendly = "Dog-friendly"

    var id: Self { self }

    func matches(_ event: CampusEvent) -> Bool {
        let haystack = ([event.title, event.subtitle, event.description, event.buildingName, event.venue.name] + event.displayTags)
            .joined(separator: " ")
            .lowercased()
        let isOutdoor = event.displayTags.contains(EventTag.outdoorsTrips.rawValue)
            || ["outdoor", "outside", "park", "field", "stadium", "quad", "courtyard", "patio", "trail", "camp"].contains { haystack.contains($0) }
        switch self {
        case .outdoor:
            return isOutdoor
        case .indoor:
            return event.venue.hasPhysicalLocation && !isOutdoor
        case .dogFriendly:
            return ["dog", "puppy", "pet-friendly", "pet friendly", "therapy dog", "paws"].contains { haystack.contains($0) }
        }
    }
}

struct CalendarSubcategory: Identifiable, Hashable {
    let category: EventCategory
    let title: String
    let keywords: [String]
    var id: String { "\(category.rawValue)::\(title)" }

    func matches(_ event: CampusEvent) -> Bool {
        guard event.categories.contains(category) else { return false }
        let haystack = ([event.title, event.subtitle, event.description] + event.displayTags + event.tags)
            .joined(separator: " ")
            .lowercased()
        return keywords.contains { haystack.contains($0) }
    }
}

extension EventCategory {
    var filterSubcategories: [CalendarSubcategory] {
        switch self {
        case .academic:
            return [
                CalendarSubcategory(category: self, title: "Career", keywords: ["career", "co-op", "coop", "resume", "interview", "employer", "industry"]),
                CalendarSubcategory(category: self, title: "Conferences", keywords: ["conference", "summit", "symposium", "forum", "case & pitch comp", "case", "pitch"]),
                CalendarSubcategory(category: self, title: "Education", keywords: ["study", "cram", "review", "lecture", "seminar", "academic", "class", "exam", "workshop"]),
                CalendarSubcategory(category: self, title: "Job fairs", keywords: ["job fair", "career fair", "fair", "recruiting", "hiring", "expo"]),
                CalendarSubcategory(category: self, title: "Networking", keywords: ["networking", "mixer", "coffee chat", "panel", "connect", "alumni"]),
            ]
        case .arts:
            return [
                CalendarSubcategory(category: self, title: "Arts & Crafts", keywords: ["arts & crafts", "craft", "pottery", "paint", "drawing", "diy"]),
                CalendarSubcategory(category: self, title: "Exhibitions", keywords: ["exhibition", "gallery", "showcase", "museum", "display"]),
                CalendarSubcategory(category: self, title: "Film & Media", keywords: ["film", "movie", "screening", "cinema", "photography"]),
                CalendarSubcategory(category: self, title: "Cultural & Faith", keywords: ["cultural", "faith", "heritage", "festival", "international"]),
                CalendarSubcategory(category: self, title: "Theatre & Dance", keywords: ["theatre", "theater", "dance", "drama", "comedy", "improv", "performance"]),
            ]
        case .athletics:
            return [
                CalendarSubcategory(category: self, title: "Varsity Game", keywords: ["varsity", "golden hawks", "vs.", "vs ", "oua", "usports", "hockey", "basketball", "football", "soccer"]),
                CalendarSubcategory(category: self, title: "Fitness & Rec", keywords: ["fitness", "rec", "workout", "run", "spin", "gym", "climb"]),
                CalendarSubcategory(category: self, title: "Intramurals", keywords: ["intramural", "league", "drop-in", "pickup"]),
                CalendarSubcategory(category: self, title: "Tournaments", keywords: ["tournament", "championship", "cup", "ringette", "volleyball"]),
                CalendarSubcategory(category: self, title: "Watch Parties", keywords: ["watch party", "viewing", "tailgate", "fan"]),
            ]
        case .social:
            return [
                CalendarSubcategory(category: self, title: "Party & Nightlife", keywords: ["party", "nightlife", "pub", "gala", "formal", "semi-formal", "dance"]),
                CalendarSubcategory(category: self, title: "Free Food", keywords: ["free food", "lunch", "dinner", "breakfast", "pizza", "snacks", "coffee", "tea"]),
                CalendarSubcategory(category: self, title: "Club Meeting", keywords: ["club meeting", "general meeting", "agm", "exec", "social"]),
                CalendarSubcategory(category: self, title: "Mixers", keywords: ["mixer", "icebreaker", "speed friending", "meet & greet", "welcome"]),
                CalendarSubcategory(category: self, title: "Trivia & Games", keywords: ["trivia", "bingo", "game night", "board game", "karaoke"]),
            ]
        case .workshops:
            return [
                CalendarSubcategory(category: self, title: "Skill Building", keywords: ["workshop", "skill", "training", "bootcamp", "certificate"]),
                CalendarSubcategory(category: self, title: "Leadership", keywords: ["leadership", "public speaking", "management", "mentorship"]),
                CalendarSubcategory(category: self, title: "Resume & Interview", keywords: ["resume", "interview", "linkedin", "cover letter", "career"]),
                CalendarSubcategory(category: self, title: "Coding & Tech", keywords: ["coding", "programming", "python", "web", "data", "tech"]),
                CalendarSubcategory(category: self, title: "Hands-on Labs", keywords: ["lab", "hands-on", "maker", "design", "tutorial"]),
            ]
        case .hobbies:
            return [
                CalendarSubcategory(category: self, title: "Trivia & Games", keywords: ["trivia", "games", "bingo", "quiz", "puzzle"]),
                CalendarSubcategory(category: self, title: "Gaming & Esports", keywords: ["smash", "esports", "video game", "gaming", "mario", "valorant", "league"]),
                CalendarSubcategory(category: self, title: "Board Games", keywords: ["board game", "chess", "d&d", "tabletop", "cards"]),
                CalendarSubcategory(category: self, title: "Arts & Crafts", keywords: ["craft", "crochet", "knitting", "origami", "paint"]),
                CalendarSubcategory(category: self, title: "Outdoors & Trips", keywords: ["outdoor", "trip", "hike", "camping", "nature"]),
            ]
        case .campus:
            return [
                CalendarSubcategory(category: self, title: "Free Food", keywords: ["free food", "snack", "lunch", "breakfast", "coffee"]),
                CalendarSubcategory(category: self, title: "Free Stuff & Merch", keywords: ["merch", "giveaway", "swag", "free stuff", "prize"]),
                CalendarSubcategory(category: self, title: "Orientation & Welcome", keywords: ["orientation", "welcome", "o-week", "frost week", "tour"]),
                CalendarSubcategory(category: self, title: "Volunteering", keywords: ["volunteer", "charity", "fundraiser", "community", "drive"]),
                CalendarSubcategory(category: self, title: "Residence", keywords: ["residence", "dorm", "rlc", "first-year", "locus"]),
            ]
        case .music:
            return [
                CalendarSubcategory(category: self, title: "Live Music", keywords: ["live music", "band", "acoustic", "performance"]),
                CalendarSubcategory(category: self, title: "Concerts & Recitals", keywords: ["concert", "recital", "orchestra", "symphony", "ensemble", "choir", "jazz"]),
                CalendarSubcategory(category: self, title: "DJ & Nightlife", keywords: ["dj", "club", "party", "electronic", "dance"]),
                CalendarSubcategory(category: self, title: "Open Mic", keywords: ["open mic", "karaoke", "jam", "showcase"]),
            ]
        case .technology:
            return [
                CalendarSubcategory(category: self, title: "Coding & Tech", keywords: ["coding", "software", "developer", "computer", "programming"]),
                CalendarSubcategory(category: self, title: "Hackathons", keywords: ["hackathon", "hack", "build", "challenge"]),
                CalendarSubcategory(category: self, title: "AI & Data", keywords: ["ai", "machine learning", "data", "analytics", "cloud"]),
                CalendarSubcategory(category: self, title: "Design & Product", keywords: ["ux", "ui", "design", "product", "figma"]),
            ]
        case .wellness:
            return [
                CalendarSubcategory(category: self, title: "Mental Health", keywords: ["mental health", "wellness", "stress", "de-stress", "therapy", "counselling"]),
                CalendarSubcategory(category: self, title: "Mindfulness & Yoga", keywords: ["yoga", "meditation", "mindfulness", "breath", "stretch"]),
                CalendarSubcategory(category: self, title: "Fitness & Rec", keywords: ["fitness", "walk", "run", "movement", "active"]),
                CalendarSubcategory(category: self, title: "Peer Support", keywords: ["support", "circle", "peer", "sharing", "self-care"]),
            ]
        }
    }
}

struct CalendarFilters: Equatable {
    var sort: CalendarSort = .soonest
    var timesOfDay: Set<CalendarTimeOfDay> = []
    var prices: Set<CalendarPriceTier> = []
    var venues: Set<CalendarVenueFilter> = []
    var categories: Set<EventCategory> = []
    var subcategories: Set<String> = []
    var branches: Set<CampusBranch> = []

    var isDefault: Bool {
        self == CalendarFilters()
    }

    var isFiltering: Bool {
        !timesOfDay.isEmpty || !prices.isEmpty || !venues.isEmpty || !categories.isEmpty || !subcategories.isEmpty || !branches.isEmpty
    }

    var freeOnly: Bool {
        get { prices == [.free] }
        set {
            if newValue { prices.insert(.free) }
            else { prices.remove(.free) }
        }
    }

    func isCategorySelected(_ category: EventCategory) -> Bool {
        if categories.contains(category) { return true }
        let subs = category.filterSubcategories.map(\.id)
        return !subs.isEmpty && !subcategories.isDisjoint(with: subs)
    }

    func isAllCategorySelected(_ category: EventCategory) -> Bool {
        categories.contains(category)
    }

    mutating func toggleCategory(_ category: EventCategory) {
        let subIDs = Set(category.filterSubcategories.map(\.id))
        if isCategorySelected(category) {
            categories.remove(category)
            subcategories.subtract(subIDs)
        } else {
            categories.insert(category)
            subcategories.formUnion(subIDs)
        }
    }

    mutating func toggleSubcategory(_ sub: CalendarSubcategory) {
        let allSubIDs = Set(sub.category.filterSubcategories.map(\.id))
        if categories.contains(sub.category) {
            categories.remove(sub.category)
            subcategories.formUnion(allSubIDs)
            subcategories.remove(sub.id)
        } else if subcategories.contains(sub.id) {
            subcategories.remove(sub.id)
        } else {
            subcategories.insert(sub.id)
            if allSubIDs.isSubset(of: subcategories) {
                categories.insert(sub.category)
            }
        }
    }

    func isSubcategorySelected(_ sub: CalendarSubcategory) -> Bool {
        categories.contains(sub.category) || subcategories.contains(sub.id)
    }

    func matches(_ event: CampusEvent, calendar: Calendar = .current) -> Bool {
        if !branches.isEmpty && !branches.contains(where: event.isListed) { return false }
        if !timesOfDay.isEmpty {
            let matchesTime = timesOfDay.contains { $0.matches(event.startDate, isAllDay: event.isAllDay || event.isTimeTBA, calendar: calendar) }
            if !matchesTime { return false }
        }
        if !prices.isEmpty {
            let matchesPrice = prices.contains { $0.matches(event) }
            if !matchesPrice { return false }
        }
        if !venues.isEmpty {
            let matchesVenue = venues.contains { $0.matches(event) }
            if !matchesVenue { return false }
        }
        if !categories.isEmpty || !subcategories.isEmpty {
            let matchesWholeCategory = !categories.isDisjoint(with: event.categories)
            let activeSubs = EventCategory.allCases.flatMap(\.filterSubcategories).filter { subcategories.contains($0.id) }
            let matchesSub = activeSubs.contains { $0.matches(event) }
            if !matchesWholeCategory && !matchesSub { return false }
        }
        return true
    }

    @MainActor
    func sorted(_ events: [CampusEvent], in store: EventStore) -> [CampusEvent] {
        switch sort {
        case .soonest:
            return events.sorted { $0.startDate < $1.startDate }
        case .popular:
            return events.sorted { lhs, rhs in
                let leftScore = store.saveCounts.count(for: lhs.id) * 10 + lhs.attendeeCount
                let rightScore = store.saveCounts.count(for: rhs.id) * 10 + rhs.attendeeCount
                if leftScore != rightScore { return leftScore > rightScore }
                return lhs.startDate < rhs.startDate
            }
        case .forYou:
            return events.sorted { lhs, rhs in
                let leftFollowed = store.isFollowedEvent(lhs) || store.savedIDs.contains(lhs.id)
                let rightFollowed = store.isFollowedEvent(rhs) || store.savedIDs.contains(rhs.id)
                if leftFollowed != rightFollowed { return leftFollowed && !rightFollowed }
                let leftSaves = store.saveCounts.count(for: lhs.id)
                let rightSaves = store.saveCounts.count(for: rhs.id)
                if leftSaves != rightSaves { return leftSaves > rightSaves }
                return lhs.startDate < rhs.startDate
            }
        case .closest:
            let preferredCity: String = {
                switch store.campus {
                case .brantford: "Brantford"
                case .milton: "Milton"
                default: "Waterloo"
                }
            }()
            return events.sorted { lhs, rhs in
                let leftOnCampus = lhs.venue.city.localizedCaseInsensitiveContains(preferredCity) && lhs.venue.hasPhysicalLocation
                let rightOnCampus = rhs.venue.city.localizedCaseInsensitiveContains(preferredCity) && rhs.venue.hasPhysicalLocation
                if leftOnCampus != rightOnCampus { return leftOnCampus && !rightOnCampus }
                if lhs.venue.hasPhysicalLocation != rhs.venue.hasPhysicalLocation {
                    return lhs.venue.hasPhysicalLocation && !rhs.venue.hasPhysicalLocation
                }
                return lhs.startDate < rhs.startDate
            }
        }
    }
}

/// Modal filter sheet for the Calendar view, with category drill-down pages and a sticky "Show events" CTA.
struct CalendarFilterSheet: View {
    @Binding var filters: CalendarFilters
    @Environment(\.dismiss) private var dismiss
    @State private var draft: CalendarFilters
    @State private var activeCategory: EventCategory?
    /// A branch's own calendar already shows only that branch.
    private let showsBranches: Bool

    private static let ink = HawkstopColors.sheetInk
    private static let inkInverse = HawkstopColors.sheetInkInverse
    private static let meta = HawkstopColors.sheetMeta
    private static let outline = HawkstopColors.sheetStroke
    private static let divider = HawkstopColors.dynamic(light: UIColor(Color(hex: 0xEFEFEF)), dark: UIColor(Color(hex: 0x2C2C2E)))
    private static let segmentTrack = HawkstopColors.dynamic(light: UIColor(Color(hex: 0xEFECE7)), dark: UIColor(Color(hex: 0x2A2A2C)))
    private static let segmentThumb = HawkstopColors.dynamic(light: .white, dark: UIColor(Color(hex: 0x3A3A3C)))
    private static let resetMuted = HawkstopColors.dynamic(light: UIColor(Color(hex: 0x8E8E93)), dark: UIColor(Color(hex: 0x636366)))

    init(filters: Binding<CalendarFilters>, showsBranches: Bool = true) {
        _filters = filters
        self.showsBranches = showsBranches
        _draft = State(initialValue: filters.wrappedValue)
    }

    var body: some View {
        VStack(spacing: 0) {
            if let category = activeCategory {
                subcategoryPage(for: category)
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .trailing).combined(with: .opacity)
                    ))
            } else {
                mainPage
                    .transition(.asymmetric(
                        insertion: .move(edge: .leading).combined(with: .opacity),
                        removal: .move(edge: .leading).combined(with: .opacity)
                    ))
            }
            footer
        }
        .background(HawkstopColors.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(32)
        .presentationBackground(HawkstopColors.sheet)
        .sensoryFeedback(.selection, trigger: draft)
    }

    private var mainPage: some View {
        VStack(spacing: 0) {
            mainHeader
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    sortSection
                    sectionDivider
                    if showsBranches {
                        branchSection
                        sectionDivider
                    }
                    timeOfDaySection
                    sectionDivider
                    priceSection
                    sectionDivider
                    venueSection
                    sectionDivider
                    categorySection
                }
                .padding(.bottom, 24)
            }
        }
    }

    private var mainHeader: some View {
        ZStack {
            Text("Filter")
                .font(.appFont(size: 17, weight: .semibold, relativeTo: .headline))
                .foregroundStyle(Self.ink)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Self.ink)
                        .frame(width: 40, height: 40)
                        .background(HawkstopColors.sheet, in: Circle())
                        .overlay(Circle().stroke(Self.outline, lineWidth: 1))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")

                Spacer()

                Button {
                    withAnimation(.snappy(duration: 0.2)) { draft = CalendarFilters() }
                } label: {
                    Text("Reset")
                        .font(.appFont(size: 15, weight: .medium, relativeTo: .subheadline))
                        .foregroundStyle(draft.isDefault ? Self.resetMuted : Self.ink)
                        .padding(.horizontal, 16)
                        .frame(height: 40)
                        .background(HawkstopColors.sheet, in: Capsule())
                        .overlay(Capsule().stroke(Self.outline, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(draft.isDefault)
                .accessibilityLabel("Reset filters")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 14)
    }

    private var sortSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Sort by")
            HStack(spacing: 0) {
                ForEach(CalendarSort.allCases) { option in
                    let selected = draft.sort == option
                    Button {
                        withAnimation(.snappy(duration: 0.22)) { draft.sort = option }
                    } label: {
                        Text(option.rawValue)
                            .font(.appFont(size: 14.5, weight: selected ? .semibold : .medium, relativeTo: .subheadline))
                            .foregroundStyle(Self.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                            .background {
                                if selected {
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .fill(Self.segmentThumb)
                                        .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(4)
            .background(Self.segmentTrack, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 20)
    }

    private var timeOfDaySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Time of day")
            HStack(spacing: 8) {
                ForEach(CalendarTimeOfDay.allCases) { item in
                    let selected = draft.timesOfDay.contains(item)
                    chipButton(title: item.rawValue, isSelected: selected) {
                        if selected { draft.timesOfDay.remove(item) }
                        else { draft.timesOfDay.insert(item) }
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
    }

    private var priceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Price")
            HStack(spacing: 8) {
                ForEach(CalendarPriceTier.allCases) { item in
                    let selected = draft.prices.contains(item)
                    chipButton(title: item.rawValue, isSelected: selected) {
                        if selected { draft.prices.remove(item) }
                        else { draft.prices.insert(item) }
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
    }

    private var venueSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Venue")
            HStack(spacing: 8) {
                ForEach(CalendarVenueFilter.allCases) { item in
                    let selected = draft.venues.contains(item)
                    chipButton(title: item.rawValue, isSelected: selected) {
                        if selected { draft.venues.remove(item) }
                        else { draft.venues.insert(item) }
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
    }

    private var branchSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("Campus branch")
                .padding(.bottom, 6)
            ForEach(CampusBranch.allCases) { branch in
                let checked = draft.branches.contains(branch)
                Button {
                    if checked { draft.branches.remove(branch) } else { draft.branches.insert(branch) }
                } label: {
                    HStack(spacing: 12) {
                        checkbox(checked: checked)
                            .frame(width: 32, alignment: .leading)
                        CampusBranchMark(branch: branch, size: 26)
                            .overlay(Circle().stroke(Self.outline, lineWidth: 1))
                        Text(branch.filterTitle)
                            .font(.appFont(size: 16, weight: .semibold, relativeTo: .body))
                            .foregroundStyle(Self.ink)
                        Spacer()
                    }
                    .frame(height: 46)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(checked ? .isSelected : [])
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
    }

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("Category")
                .padding(.bottom, 6)
            ForEach(EventCategory.allCases) { item in
                let checked = draft.isCategorySelected(item)
                HStack(spacing: 12) {
                    Button {
                        draft.toggleCategory(item)
                    } label: {
                        checkbox(checked: checked)
                            .frame(width: 32, height: 32, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Select \(item.rawValue)")

                    Button {
                        withAnimation(.snappy(duration: 0.25)) { activeCategory = item }
                    } label: {
                        HStack(spacing: 10) {
                            FAIcon(item.faIcon, size: 16, color: item.tint)
                                .frame(width: 22, height: 22)
                            Text(item.rawValue)
                                .font(.appFont(size: 16, weight: .semibold, relativeTo: .body))
                                .foregroundStyle(Self.ink)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Self.meta)
                        }
                        .frame(height: 46)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
    }

    private func subcategoryPage(for category: EventCategory) -> some View {
        VStack(spacing: 0) {
            ZStack {
                Text(category.rawValue)
                    .font(.appFont(size: 17, weight: .semibold, relativeTo: .headline))
                    .foregroundStyle(Self.ink)
                    .accessibilityAddTraits(.isHeader)
                HStack {
                    Button {
                        withAnimation(.snappy(duration: 0.25)) { activeCategory = nil }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Self.ink)
                            .frame(width: 40, height: 40)
                            .background(HawkstopColors.sheet, in: Circle())
                            .overlay(Circle().stroke(Self.outline, lineWidth: 1))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Back to filters")
                    Spacer()
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 14)

            sectionDivider

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 4) {
                    let allSelected = draft.isAllCategorySelected(category)
                    Button {
                        draft.toggleCategory(category)
                    } label: {
                        HStack(spacing: 14) {
                            checkbox(checked: allSelected)
                            Text("All \(category.rawValue)")
                                .font(.appFont(size: 16, weight: .semibold, relativeTo: .body))
                                .foregroundStyle(Self.ink)
                            Spacer()
                        }
                        .frame(height: 48)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    ForEach(category.filterSubcategories) { sub in
                        let selected = draft.isSubcategorySelected(sub)
                        Button {
                            draft.toggleSubcategory(sub)
                        } label: {
                            HStack(spacing: 14) {
                                checkbox(checked: selected)
                                Text(sub.title)
                                    .font(.appFont(size: 16, weight: .semibold, relativeTo: .body))
                                    .foregroundStyle(Self.ink)
                                Spacer()
                            }
                            .frame(height: 48)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
        }
    }

    private var footer: some View {
        Button {
            filters = draft
            dismiss()
        } label: {
            Text("Show events")
                .font(.appFont(size: 16, weight: .semibold, relativeTo: .body))
                .foregroundStyle(Self.inkInverse)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(Self.ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.appFont(size: 16, weight: .semibold, relativeTo: .body))
            .foregroundStyle(Self.ink)
    }

    private var sectionDivider: some View {
        Rectangle()
            .fill(Self.divider)
            .frame(height: 1)
    }

    private func chipButton(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.appFont(size: 15, weight: .semibold, relativeTo: .subheadline))
                .foregroundStyle(isSelected ? Self.inkInverse : Self.ink)
                .padding(.horizontal, 15)
                .frame(minWidth: 42, minHeight: 38)
                .background(isSelected ? Self.ink : HawkstopColors.sheet, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(isSelected ? Self.ink : Self.outline, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func checkbox(checked: Bool) -> some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(checked ? Self.ink : .clear)
            .frame(width: 22, height: 22)
            .overlay {
                if checked {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Self.inkInverse)
                } else {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(Self.meta.opacity(0.65), lineWidth: 1.6)
                }
            }
    }
}

private extension CampusBranch {
    var filterTitle: String { self == .studentsUnion ? "Students’ Union" : title }
}
