import SwiftUI
import HawkstopKit

struct RewardCatalogItem: Identifiable {
    enum Artwork {
        case asset(String)
        case branded(brand: String, value: String, subtitle: String, bg: Color, accent: Color, icon: String)
    }

    let id: String
    let title: String
    let pointsCost: Int
    let artwork: Artwork

    static let catalog: [RewardCatalogItem] = [
        RewardCatalogItem(
            id: "hawkshop-25",
            title: "$25 Hawk Shop Gift Card",
            pointsCost: 22_000,
            artwork: .asset("reward-hawkshop-25")
        ),
        RewardCatalogItem(
            id: "hawkshop-50",
            title: "$50 Hawk Shop Gift Card",
            pointsCost: 42_000,
            artwork: .asset("reward-hawkshop-50")
        ),
        RewardCatalogItem(
            id: "hawkshop-100",
            title: "$100 Hawk Shop Gift Card",
            pointsCost: 80_000,
            artwork: .asset("reward-hawkshop-100")
        ),
        RewardCatalogItem(
            id: "tims-10",
            title: "$10 Tim Hortons Card",
            pointsCost: 9_500,
            artwork: .asset("reward-tims-10")
        ),
        RewardCatalogItem(
            id: "doordash-10",
            title: "$10 DoorDash Gift Card",
            pointsCost: 9_500,
            artwork: .asset("reward-doordash-10")
        ),
        RewardCatalogItem(
            id: "skip-10",
            title: "$10 Skip Gift Card",
            pointsCost: 9_500,
            artwork: .asset("reward-skip-10")
        ),
        RewardCatalogItem(
            id: "uber-15",
            title: "$15 Uber / Uber Eats",
            pointsCost: 14_000,
            artwork: .branded(
                brand: "Uber Eats",
                value: "$15",
                subtitle: "Rides & Delivery",
                bg: Color(hex: 0x14141A),
                accent: Color(hex: 0x06C167),
                icon: "takeoutbag.and.cup.and.straw.fill"
            )
        )
    ]
}

public struct PointsStreakView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var store = StreakStore.shared
    @State private var offersStore = StudentOffersStore.shared
    @State private var showingCelebrationSheet = false
    @State private var showingEarnGuide = false
    @State private var showingRules = false
    @State private var selectedReward: RewardCatalogItem?
    @State private var activeTab: RewardsTab = .redeem
    @State private var selectedSource: PointSourceFilter = .all

    // Student offers filters
    @State private var offerSearchQuery = ""
    @State private var selectedOfferCategory: String?

    private static let monthFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "MMMM yyyy"
        return df
    }()

    private static let rowDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "MMM d · h:mm a"
        return df
    }()

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            purpleHeader
            sheetBody
        }
        .background(PointsPalette.sheet.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showingCelebrationSheet) {
            StreakCelebrationSheet(
                pointsAwarded: store.todayPointsReward,
                streakCount: store.currentStreak
            )
        }
        .sheet(isPresented: $showingEarnGuide) { PointsExplainerSheet() }
        .sheet(isPresented: $showingRules) { PointsRulesSheet() }
        .alert(item: $selectedReward) { item in
            let remaining = max(0, item.pointsCost - store.totalPoints)
            if remaining > 0 {
                return Alert(
                    title: Text(item.title),
                    message: Text("You need \(remaining.formatted()) more Hawk Points to unlock this reward. Keep your daily streak going and claim points on campus events!"),
                    dismissButton: .default(Text("Got it"))
                )
            } else {
                return Alert(
                    title: Text("Redeem \(item.title)?"),
                    message: Text("Redeeming for \(item.pointsCost.formatted()) Hawk Points will send this digital gift card to your Laurier student email."),
                    primaryButton: .default(Text("Confirm")),
                    secondaryButton: .cancel()
                )
            }
        }
        .task {
            await offersStore.loadIfNeeded()
        }
        .sensoryFeedback(.selection, trigger: activeTab)
        .sensoryFeedback(.selection, trigger: selectedSource)
        .sensoryFeedback(.selection, trigger: selectedOfferCategory)
    }

    // MARK: - Purple Header

    private var purpleHeader: some View {
        VStack(spacing: 18) {
            HStack {
                Text("Rewards")
                    .font(.openSans(size: 17, weight: .semibold, relativeTo: .headline))
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    showingCelebrationSheet = true
                } label: {
                    HStack(spacing: 5) {
                        FAIcon(.fire, size: 13, color: HawkstopColors.laurierGold)
                        Text("\(store.currentStreak)d Streak")
                            .font(.openSans(size: 13, weight: .bold, relativeTo: .footnote))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .background(.white.opacity(0.14), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("View \(store.currentStreak) day streak")

                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(.white.opacity(0.14), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }

            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("TOTAL BALANCE")
                        .font(.openSans(size: 11, weight: .bold, relativeTo: .caption2))
                        .tracking(0.8)
                        .foregroundStyle(.white.opacity(0.68))

                    HStack(alignment: .center, spacing: 8) {
                        HawkCoin(size: 44, relativeTo: .largeTitle)
                            .foregroundStyle(.white)
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(store.totalPoints.formatted(.number.grouping(.automatic)))
                                .font(.brand(size: 42, weight: .heavy))
                                .foregroundStyle(.white)
                                .monospacedDigit()
                                .contentTransition(.numericText())
                            Text("pts")
                                .font(.openSans(size: 16, weight: .bold, relativeTo: .callout))
                                .foregroundStyle(.white.opacity(0.7))
                        }
                    }
                }

                Spacer(minLength: 8)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 22)
        .background(HawkstopColors.header.padding(.bottom, -44).ignoresSafeArea(edges: .top))
    }

    // MARK: - Sheet Body with Underline Tabs (Redeem · Offers · History)

    private var sheetBody: some View {
        VStack(spacing: 0) {
            tabBar

            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    switch activeTab {
                    case .redeem:
                        sevenDayCycleSection
                        earnMoreBanner
                        redeemCatalogSection
                    case .offers:
                        studentOffersSection
                    case .history:
                        historySection
                    }
                }
                .padding(.top, 22)
                .padding(.bottom, 48)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(PointsPalette.sheet)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 38, topTrailingRadius: 38, style: .continuous))
    }

    private var tabBar: some View {
        HStack(spacing: 28) {
            ForEach(RewardsTab.allCases) { tab in
                let active = activeTab == tab
                Button {
                    withAnimation(.snappy) { activeTab = tab }
                } label: {
                    VStack(spacing: 8) {
                        Text(tab.rawValue)
                            .font(.openSans(size: 14.5, weight: active ? .bold : .semibold, relativeTo: .subheadline))
                            .foregroundStyle(active ? PointsPalette.ink : PointsPalette.meta)
                        Capsule()
                            .fill(active ? PointsPalette.ink : .clear)
                            .frame(height: 2.5)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
            Spacer()
        }
        .padding(.horizontal, 22)
        .padding(.top, 18)
        .overlay(alignment: .bottom) {
            Divider().overlay(PointsPalette.stroke)
        }
    }

    // MARK: - 7-Day Cycle Strip

    private var sevenDayCycleSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                Text("7-Day Login Streak")
                    .font(.openSans(size: 17, weight: .bold, relativeTo: .headline))
                    .foregroundStyle(PointsPalette.ink)
                Spacer()
                HStack(spacing: 5) {
                    FAIcon(.trophy, size: 11, color: .white)
                    Text("Best: \(store.longestStreak)d")
                        .font(.openSans(size: 12, weight: .bold, relativeTo: .caption))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(HawkstopColors.laurierPurple, in: Capsule())
                .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 20)

            HStack(spacing: 6) {
                ForEach(1...7, id: \.self) { day in
                    let pts = StreakStore.points(forDayInCycle: day)
                    let isCurrent = store.currentCycleDay == day
                    let isPast = store.currentCycleDay > day
                    let isDay7 = day == 7

                    VStack(spacing: 7) {
                        Text("D\(day)")
                            .font(.openSans(size: 11, weight: .bold, relativeTo: .caption2))
                            .foregroundStyle(isCurrent ? PointsPalette.ink : PointsPalette.meta)

                        ZStack {
                            Circle()
                                .fill(dayCircleFill(isCurrent: isCurrent, isPast: isPast))
                                .frame(width: 34, height: 34)

                            if isPast {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.white)
                            } else if isCurrent {
                                FAIcon(.fire, size: 14, color: HawkstopColors.laurierGold)
                            } else if isDay7 {
                                Image(systemName: "gift.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(HawkstopColors.sheetPurple)
                            } else {
                                Text("+\(pts)")
                                    .font(.openSans(size: 11, weight: .bold, relativeTo: .caption2))
                                    .foregroundStyle(PointsPalette.ink)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(isCurrent ? HawkstopColors.laurierGold : PointsPalette.stroke, lineWidth: isCurrent ? 1.5 : 1)
                    )
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func dayCircleFill(isCurrent: Bool, isPast: Bool) -> Color {
        if isCurrent || isPast { return HawkstopColors.laurierPurple }
        return PointsPalette.pillFill
    }

    // MARK: - Earn More Banner

    private var earnMoreBanner: some View {
        let remainingClaims = max(0, StreakStore.dailyEventClaimLimit - store.eventClaimsToday)
        let remainingShares = max(0, StreakStore.dailyEventShareLimit - store.eventSharesToday)
        let remainingCheckIns = max(0, CheckInPolicy.dailyLimit - store.checkInsToday)
        let remainingPoints = remainingCheckIns * CheckInPolicy.points
            + remainingClaims * StreakStore.eventClaimPoints + remainingShares * StreakStore.eventSharePoints
        return Button { showingEarnGuide = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "lightbulb")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(HawkstopColors.sheetPurple)
                    .frame(width: 40, height: 40)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("How to earn points")
                        .font(.openSans(size: 16, weight: .bold, relativeTo: .headline))
                        .foregroundStyle(PointsPalette.ink)
                    Text(remainingPoints > 0 ? "+\(remainingPoints) pts left to earn today" : "Today's event points are maxed out")
                        .font(.openSans(size: 14, weight: .medium, relativeTo: .subheadline))
                        .foregroundStyle(PointsPalette.meta)
                }
                .multilineTextAlignment(.leading)

                Spacer(minLength: 0)

                FAIcon(.chevronRight, size: 13, color: PointsPalette.meta)
                    .accessibilityHidden(true)
            }
            .padding(14)
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(PointsPalette.stroke, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows every way to earn Hawk Points")
        .padding(.horizontal, 20)
    }

    // MARK: - Redeem Catalog Section (Progress Cards + Bold Showcase Redeem Button)

    private var redeemCatalogSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose a Reward")
                .font(.openSans(size: 17, weight: .bold, relativeTo: .headline))
                .foregroundStyle(PointsPalette.ink)
                .padding(.horizontal, 20)

            VStack(spacing: 12) {
                ForEach(RewardCatalogItem.catalog) { item in
                    RewardProgressCard(item: item, currentPoints: store.totalPoints) {
                        selectedReward = item
                    }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    // MARK: - Canadian Student Offers Tab (StudentOffers.co API)

    private var filteredOffers: [StudentOfferItem] {
        offersStore.offers.filter { item in
            let matchesCategory: Bool = {
                guard let selectedOfferCategory else { return true }
                if selectedOfferCategory == "Free" {
                    return (item.tags ?? []).contains { $0.caseInsensitiveCompare("Free") == .orderedSame }
                        || item.offer.localizedCaseInsensitiveContains("free")
                }
                return item.categoryMain == selectedOfferCategory
            }()
            guard matchesCategory else { return false }
            guard !offerSearchQuery.trimmingCharacters(in: .whitespaces).isEmpty else { return true }
            let q = offerSearchQuery.trimmingCharacters(in: .whitespaces)
            return item.name.localizedCaseInsensitiveContains(q)
                || item.offer.localizedCaseInsensitiveContains(q)
                || item.description.localizedCaseInsensitiveContains(q)
                || (item.categoryMain?.localizedCaseInsensitiveContains(q) ?? false)
        }
    }

    private var studentOffersSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Canadian Student Offers")
                    .font(.openSans(size: 17, weight: .bold, relativeTo: .headline))
                    .foregroundStyle(PointsPalette.ink)
                Text("Verified discounts and free perks available to Laurier & Canadian university students.")
                    .font(.openSans(size: 13, weight: .medium, relativeTo: .footnote))
                    .foregroundStyle(PointsPalette.meta)
            }
            .padding(.horizontal, 20)

            // Search bar
            HStack(spacing: 8) {
                FAIcon(.magnifyingGlass, size: 13, color: PointsPalette.meta).frame(width: 16, height: 16)
                TextField("Search student perks & discounts", text: $offerSearchQuery)
                    .font(.openSans(size: 14, weight: .medium, relativeTo: .subheadline))
                    .foregroundStyle(PointsPalette.ink)
                    .autocorrectionDisabled()
                if !offerSearchQuery.isEmpty {
                    Button { offerSearchQuery = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(PointsPalette.meta)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 40)
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(PointsPalette.stroke, lineWidth: 1))
            .padding(.horizontal, 20)

            // Filter pills
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7.5) {
                    offerFilterPill(title: "All", value: nil)
                    offerFilterPill(title: "Free", value: "Free")
                    ForEach(offersStore.categories, id: \.self) { category in
                        offerFilterPill(title: category, value: category)
                    }
                }
                .padding(.horizontal, 20)
            }

            if offersStore.isLoading && offersStore.offers.isEmpty {
                VStack(spacing: 10) {
                    ForEach(0..<5, id: \.self) { _ in StudentOfferRowSkeleton() }
                }
                .padding(.horizontal, 20)
                .accessibilityElement()
                .accessibilityLabel("Loading student offers")
            } else if let error = offersStore.errorMessage, offersStore.offers.isEmpty {
                VStack(spacing: 10) {
                    Text(error)
                        .font(.openSans(size: 13, weight: .medium, relativeTo: .footnote))
                        .foregroundStyle(PointsPalette.meta)
                    Button("Retry") {
                        Task { await offersStore.loadIfNeeded(force: true) }
                    }
                    .font(.openSans(size: 13, weight: .bold, relativeTo: .footnote))
                    .foregroundStyle(HawkstopColors.sheetPurple)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
            } else if filteredOffers.isEmpty {
                AppEmptyState(
                    title: "No Matching Offers",
                    message: "Try another search or switch categories.",
                    icon: .magnifyingGlass,
                    compact: true
                )
                .padding(.top, 12)
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(filteredOffers.prefix(80)) { offer in
                        StudentOfferRow(offer: offer) {
                            if let url = offer.destinationURL {
                                openURL(url)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private func offerFilterPill(title: String, value: String?) -> some View {
        let selected = selectedOfferCategory == value
        return Button {
            selectedOfferCategory = value
        } label: {
            Text(title)
                .font(.openSans(size: 13, weight: .semibold, relativeTo: .footnote))
                .foregroundStyle(selected ? PointsPalette.inkInverse : PointsPalette.ink)
                .padding(.horizontal, 13)
                .frame(height: 32)
                .background(selected ? PointsPalette.ink : PointsPalette.sheet, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(selected ? PointsPalette.ink : PointsPalette.stroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: - Activity History

    private var filteredHistory: [PointTransaction] {
        switch selectedSource {
        case .all: store.history
        case .streak: store.history.filter { $0.sourceType == .dailyStreak || $0.sourceType == .welcomeBonus }
        case .events: store.history.filter { $0.sourceType == .eventView || $0.sourceType == .eventCheckin || $0.sourceType == .eventShare }
        case .bucket: store.history.filter { $0.sourceType == .bucketList }
        }
    }

    private var groupedHistory: [(month: String, items: [PointTransaction])] {
        var groups: [(month: String, items: [PointTransaction])] = []
        for tx in filteredHistory {
            let key = Self.monthFormatter.string(from: tx.date)
            if groups.last?.month == key {
                groups[groups.count - 1].items.append(tx)
            } else {
                groups.append((month: key, items: [tx]))
            }
        }
        return groups
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            rulesRow
            HStack(alignment: .firstTextBaseline) {
                Text("Points Activity")
                    .font(.openSans(size: 17, weight: .bold, relativeTo: .headline))
                    .foregroundStyle(PointsPalette.ink)
                Spacer()
            }
            .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7.5) {
                    ForEach(PointSourceFilter.allCases) { filter in
                        let selected = selectedSource == filter
                        Button {
                            selectedSource = filter
                        } label: {
                            Text(filter.rawValue)
                                .font(.openSans(size: 13, weight: .semibold, relativeTo: .footnote))
                                .foregroundStyle(selected ? PointsPalette.inkInverse : PointsPalette.ink)
                                .padding(.horizontal, 13)
                                .frame(height: 32)
                                .background(selected ? PointsPalette.ink : PointsPalette.sheet, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(selected ? PointsPalette.ink : PointsPalette.stroke, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 20)
            }

            if groupedHistory.isEmpty {
                AppEmptyState(
                    title: "No Activity Yet",
                    message: "Check in daily, explore campus events, or complete Bucket List experiences to earn Hawk Points.",
                    icon: .sparkles,
                    compact: true
                )
                .padding(.top, 12)
            } else {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(groupedHistory, id: \.month) { group in
                        Text(group.month.uppercased())
                            .font(.openSans(size: 11, weight: .bold, relativeTo: .caption2))
                            .tracking(0.6)
                            .foregroundStyle(PointsPalette.meta)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 8)
                            .background(PointsPalette.groupBand)

                        ForEach(Array(group.items.enumerated()), id: \.element.id) { index, tx in
                            transactionRow(tx)
                            if index < group.items.count - 1 {
                                Divider()
                                    .overlay(PointsPalette.stroke)
                                    .padding(.leading, 68)
                                    .padding(.trailing, 20)
                            }
                        }
                    }
                }
            }
        }
    }

    private var rulesRow: some View {
        Button { showingRules = true } label: {
            HStack(spacing: 12) {
                FAIcon(.scaleBalanced, size: 18, color: HawkstopColors.sheetPurple)
                    .frame(width: 40, height: 40)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Points rules")
                        .font(.openSans(size: 16, weight: .bold, relativeTo: .headline))
                        .foregroundStyle(PointsPalette.ink)
                    Text("How you earn, limits, check-ins and fair play")
                        .font(.openSans(size: 14, weight: .medium, relativeTo: .subheadline))
                        .foregroundStyle(PointsPalette.meta)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                FAIcon(.chevronRight, size: 13, color: PointsPalette.meta)
                    .accessibilityHidden(true)
            }
            .padding(14)
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(PointsPalette.stroke, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows how points work")
        .padding(.horizontal, 20)
    }

    private func transactionRow(_ tx: PointTransaction) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(PointsPalette.stroke, lineWidth: 1)
                    .frame(width: 38, height: 38)
                Image(systemName: tx.sourceType.icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(sourceTint(for: tx.sourceType))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(tx.title)
                    .font(.openSans(size: 14.5, weight: .semibold, relativeTo: .subheadline))
                    .foregroundStyle(PointsPalette.ink)
                    .lineLimit(2)

                Text("\(tx.sourceType.rawValue) · \(Self.rowDateFormatter.string(from: tx.date))")
                    .font(.openSans(size: 12, weight: .medium, relativeTo: .caption))
                    .foregroundStyle(PointsPalette.meta)
            }

            Spacer(minLength: 8)

            HStack(spacing: 4) {
                Text(tx.amount >= 0 ? "+\(tx.amount)" : "\(tx.amount)")
                    .font(.openSans(size: 15, weight: .bold, relativeTo: .subheadline))
                    .monospacedDigit()
                    .foregroundStyle(PointsPalette.ink)
                HawkCoin(size: 15, relativeTo: .subheadline)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 13)
    }

    private func sourceTint(for source: PointSourceType) -> Color {
        switch source {
        case .dailyStreak: HawkstopColors.orange
        case .bucketList: HawkstopColors.laurierGold
        case .eventCheckin, .eventView: HawkstopColors.sheetPurple
        case .welcomeBonus: HawkstopColors.violet
        case .dailyGame: HawkstopColors.laurierGold
        case .eventShare: HawkstopColors.skyBlue
        }
    }
}

// MARK: - Gift Card Artwork Thumbnail (Aspect-matched so right side isn't clipped)

private struct RewardArtworkView: View {
    let artwork: RewardCatalogItem.Artwork
    var cornerRadius: CGFloat = 12

    var body: some View {
        Group {
            switch artwork {
            case .asset(let name):
                Image(name)
                    .resizable()
                    .scaledToFit()
            case .branded(let brand, let value, let subtitle, let bg, let accent, let icon):
                ZStack(alignment: .bottomLeading) {
                    bg
                    Image(systemName: icon)
                        .font(.system(size: 36, weight: .bold))
                        .foregroundStyle(.white.opacity(0.12))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(8)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(brand.uppercased())
                            .font(.openSans(size: 9, weight: .bold, relativeTo: .caption2))
                            .tracking(0.6)
                            .foregroundStyle(.white.opacity(0.85))
                        Text(value)
                            .font(.brand(size: 24, weight: .heavy))
                            .foregroundStyle(accent)
                        Text(subtitle)
                            .font(.openSans(size: 9.5, weight: .medium, relativeTo: .caption2))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .padding(9)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).stroke(PointsPalette.stroke, lineWidth: 1))
    }
}

// MARK: - Combined Progress Card + Redeem Button (No description, unclipped card image, bigger %)

private struct RewardProgressCard: View {
    let item: RewardCatalogItem
    let currentPoints: Int
    let action: () -> Void

    private var unlocked: Bool { currentPoints >= item.pointsCost }

    private var fraction: Double {
        min(1.0, max(0.0, Double(currentPoints) / Double(item.pointsCost)))
    }

    private var percentText: String {
        "\(Int((fraction * 100).rounded(.down)))%"
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                RewardArtworkView(artwork: item.artwork, cornerRadius: 11)
                    .frame(width: 148, height: 89)
                    .padding(.leading, 10)
                    .padding(.vertical, 10)

                VStack(alignment: .leading, spacing: 6) {
                    Text(item.title)
                        .font(.openSans(size: 14.5, weight: .bold, relativeTo: .subheadline))
                        .foregroundStyle(PointsPalette.ink)
                        .lineLimit(1)

                    HStack(spacing: 4) {
                        HawkCoin(size: 14, relativeTo: .caption)
                        Text("\(item.pointsCost.formatted()) points")
                            .font(.openSans(size: 12.5, weight: .semibold, relativeTo: .caption))
                            .foregroundStyle(PointsPalette.meta)
                    }

                    Spacer(minLength: 2)

                    HStack(alignment: .center) {
                        Text("Redeem")
                            .font(.openSans(size: 12, weight: .bold, relativeTo: .caption))
                            .foregroundStyle(unlocked ? .white : PointsPalette.meta)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 5)
                            .background(
                                unlocked ? HawkstopColors.laurierPurple : .clear,
                                in: Capsule()
                            )
                            .overlay(
                                Capsule()
                                    .stroke(unlocked ? HawkstopColors.laurierPurple : PointsPalette.stroke, lineWidth: 1)
                            )

                        Spacer(minLength: 6)

                        Text(percentText)
                            .font(.openSans(size: 14.5, weight: .bold, relativeTo: .subheadline))
                            .monospacedDigit()
                            .foregroundStyle(PointsPalette.ink)
                    }

                    GeometryReader { geo in
                        Capsule()
                            .fill(PointsPalette.pillFill)
                            .overlay(alignment: .leading) {
                                Capsule()
                                    .fill(unlocked ? Color(hex: 0x10B981) : HawkstopColors.sheetPurple)
                                    .frame(width: max(6, geo.size.width * fraction))
                            }
                    }
                    .frame(height: 5)
                }
                .padding(.trailing, 14)
                .padding(.vertical, 12)
            }
            .frame(minHeight: 110)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(PointsPalette.stroke, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Canadian Student Offer Row

private struct StudentOfferRow: View {
    let offer: StudentOfferItem
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                AsyncImage(url: offer.logoURL) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        ZStack {
                            Color.clear
                            Text(String(offer.name.prefix(1)).uppercased())
                                .font(.openSans(size: 16, weight: .bold, relativeTo: .headline))
                                .foregroundStyle(HawkstopColors.sheetPurple)
                        }
                    }
                }
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(PointsPalette.stroke, lineWidth: 1))

                VStack(alignment: .leading, spacing: 3) {
                    Text(offer.name)
                        .font(.openSans(size: 14.5, weight: .bold, relativeTo: .subheadline))
                        .foregroundStyle(PointsPalette.ink)

                    Text(offer.offer)
                        .font(.openSans(size: 13, weight: .semibold, relativeTo: .footnote))
                        .foregroundStyle(HawkstopColors.sheetPurple)

                    Text(offer.description)
                        .font(.openSans(size: 12, weight: .regular, relativeTo: .caption))
                        .foregroundStyle(PointsPalette.meta)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(PointsPalette.stroke, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// Mirrors `StudentOfferRow` so the list doesn't jump when offers arrive.
private struct StudentOfferRowSkeleton: View {
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            SkeletonBlock(cornerRadius: 11).frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 8) {
                SkeletonLine(width: 140, height: 12)
                SkeletonLine(width: 190, height: 10)
                SkeletonLine(height: 9)
            }
            .padding(.top, 3)
        }
        .padding(12)
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(PointsPalette.stroke, lineWidth: 1))
    }
}

private enum RewardsTab: String, CaseIterable, Identifiable {
    case redeem = "Redeem"
    case offers = "Offers"
    case history = "History"
    var id: String { rawValue }
}

private enum PointSourceFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case streak = "Streak"
    case events = "Events"
    case bucket = "Bucket List"
    var id: String { rawValue }
}

private enum PointsPalette {
    static let sheet = HawkstopColors.sheet
    static let groupBand = HawkstopColors.sheetBand
    static let pillFill = HawkstopColors.sheetPill
    static let ink = HawkstopColors.sheetInk
    static let inkInverse = HawkstopColors.sheetInkInverse
    static let meta = HawkstopColors.sheetMeta
    static let stroke = HawkstopColors.sheetStroke
}

#Preview {
    NavigationStack {
        PointsStreakView()
    }
}
