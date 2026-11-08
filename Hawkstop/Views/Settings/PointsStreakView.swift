import SwiftUI
import HawkstopKit

public struct PointsStreakView: View {
    @State private var store = StreakStore.shared
    @State private var showingCelebrationSheet: Bool = false

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .short
        return df
    }()

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                // 1. Hero Balance & Streak Card
                heroCard

                // 2. 7-Day Cycle Roadmap
                sevenDayCycleSection

                // 3. Points History / Ledger
                historySection
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(HawkstopColors.background)
        .navigationTitle("Points & Streak")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingCelebrationSheet = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "flame.fill")
                            .foregroundStyle(Color(hex: 0xFF5722))
                        Text("View Streak")
                            .font(.brand(size: 13, weight: .bold))
                            .foregroundStyle(HawkstopColors.textPrimary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(HawkstopColors.cardStroke)
                    .clipShape(Capsule())
                }
            }
        }
        .sheet(isPresented: $showingCelebrationSheet) {
            StreakCelebrationSheet(
                pointsAwarded: store.todayPointsReward,
                streakCount: store.currentStreak
            )
        }
    }

    // MARK: - Hero Balance Card

    private var heroCard: some View {
        VStack(spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Total Balance")
                        .font(.brand(size: 13, weight: .semibold))
                        .foregroundStyle(HawkstopColors.textSecondary)

                    HStack(spacing: 8) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 26))
                            .foregroundStyle(HawkstopColors.laurierGold)

                        Text("\(store.totalPoints)")
                            .font(.brand(size: 38, weight: .heavy))
                            .foregroundStyle(HawkstopColors.textPrimary)

                        Text("pts")
                            .font(.brand(size: 18, weight: .bold))
                            .foregroundStyle(HawkstopColors.textSecondary)
                            .padding(.top, 12)
                    }
                }

                Spacer()

                // Animated Flame & Streak Badge
                Button {
                    showingCelebrationSheet = true
                } label: {
                    VStack(spacing: 4) {
                        ZStack {
                            RealisticAnimatedFlameView(size: 46, intensity: 1.0)
                                .offset(y: -8)
                            Image(systemName: "flame.fill")
                                .font(.system(size: 24))
                                .foregroundStyle(Color(hex: 0xFF5722))
                        }
                        .frame(width: 50, height: 46)

                        Text("\(store.currentStreak) Days")
                            .font(.brand(size: 13, weight: .heavy))
                            .foregroundStyle(Color(hex: 0xD97706))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color(hex: 0xF59E0B).opacity(0.12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(Color(hex: 0xF59E0B).opacity(0.3), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
            }

            Divider().background(HawkstopColors.cardStroke)

            // Bottom stats row
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(HawkstopColors.laurierGold)
                    Text("Longest: \(store.longestStreak) days in a row")
                        .font(.brand(size: 12, weight: .medium))
                        .foregroundStyle(HawkstopColors.textSecondary)
                }

                Spacer()

                HStack(spacing: 4) {
                    Circle()
                        .fill(store.isClaimedToday ? Color(hex: 0x10B981) : Color(hex: 0xF59E0B))
                        .frame(width: 7, height: 7)
                    Text(store.isClaimedToday ? "Today Claimed ✓" : "Ready to Claim")
                        .font(.brand(size: 12, weight: .bold))
                        .foregroundStyle(store.isClaimedToday ? Color(hex: 0x10B981) : Color(hex: 0xF59E0B))
                }
            }
        }
        .padding(18)
        .background(HawkstopColors.cardBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(HawkstopColors.cardStroke, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    // MARK: - 7-Day Cycle Schedule Section

    private var sevenDayCycleSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Label("7-Day Login Rewards", systemImage: "calendar.badge.clock")
                        .font(.brand(size: 17, weight: .bold))
                        .foregroundStyle(HawkstopColors.textPrimary)
                    Spacer()
                    Text("Repeats every 7 days")
                        .font(.brand(size: 11, weight: .medium))
                        .foregroundStyle(HawkstopColors.textSecondary)
                }

                Text("Day 1 is 10 pts, Day 2 is 15 pts, scaling up to 100 pts on Day 7, then resets back to 10 on Day 8!")
                    .font(.brand(size: 12, weight: .regular))
                    .foregroundStyle(HawkstopColors.textSecondary)
            }

            // 7 Days Horizontal Scroll / Row
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(1...7, id: \.self) { day in
                        let pts = StreakStore.points(forDayInCycle: day)
                        let isCurrent = store.currentCycleDay == day
                        let isPast = store.currentCycleDay > day

                        VStack(spacing: 6) {
                            Text("Day \(day)")
                                .font(.brand(size: 11, weight: isCurrent ? .bold : .medium))
                                .foregroundStyle(isCurrent ? Color(hex: 0xD97706) : HawkstopColors.textSecondary)

                            ZStack {
                                Circle()
                                    .fill(
                                        isCurrent
                                            ? Color(hex: 0xF59E0B)
                                            : (isPast ? Color(hex: 0x10B981).opacity(0.2) : HawkstopColors.cardStroke)
                                    )
                                    .frame(width: 38, height: 38)

                                if isPast {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(Color(hex: 0x10B981))
                                } else if isCurrent {
                                    Image(systemName: "flame.fill")
                                        .font(.system(size: 17))
                                        .foregroundStyle(.white)
                                } else {
                                    Text("+\(pts)")
                                        .font(.brand(size: 11, weight: .bold))
                                        .foregroundStyle(HawkstopColors.textSecondary)
                                }
                            }

                            Text("+\(pts) pts")
                                .font(.brand(size: 11, weight: isCurrent ? .bold : .regular))
                                .foregroundStyle(isCurrent ? HawkstopColors.textPrimary : HawkstopColors.textSecondary)
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, 8)
                        .background(
                            isCurrent
                                ? Color(hex: 0xF59E0B).opacity(0.12)
                                : HawkstopColors.cardBackground
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(isCurrent ? Color(hex: 0xF59E0B) : HawkstopColors.cardStroke, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(18)
        .background(HawkstopColors.cardBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(HawkstopColors.cardStroke, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    // MARK: - Points History Ledger Section

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Points History", systemImage: "clock.arrow.circlepath")
                    .font(.brand(size: 17, weight: .bold))
                    .foregroundStyle(HawkstopColors.textPrimary)

                Spacer()

                Text("\(store.history.count) transactions")
                    .font(.brand(size: 12, weight: .medium))
                    .foregroundStyle(HawkstopColors.textSecondary)
            }

            if store.history.isEmpty {
                Text("No points transactions recorded yet.")
                    .font(.brand(size: 13, weight: .regular))
                    .foregroundStyle(HawkstopColors.textSecondary)
                    .padding(.vertical, 14)
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(store.history) { tx in
                        HStack(spacing: 12) {
                            // Source Icon
                            ZStack {
                                Circle()
                                    .fill(tx.sourceType.color.opacity(0.15))
                                    .frame(width: 36, height: 36)
                                Image(systemName: tx.sourceType.icon)
                                    .font(.system(size: 15))
                                    .foregroundStyle(tx.sourceType.color)
                            }

                            // Title & Date
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tx.title)
                                    .font(.brand(size: 14, weight: .semibold))
                                    .foregroundStyle(HawkstopColors.textPrimary)

                                Text(Self.dateFormatter.string(from: tx.date))
                                    .font(.brand(size: 11, weight: .regular))
                                    .foregroundStyle(HawkstopColors.textSecondary)
                            }

                            Spacer()

                            // Points Gain Badge
                            Text("+\(tx.amount) pts")
                                .font(.brand(size: 14, weight: .bold))
                                .foregroundStyle(Color(hex: 0x10B981))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color(hex: 0x10B981).opacity(0.12))
                                .clipShape(Capsule())
                        }
                        .padding(12)
                        .background(HawkstopColors.background)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(HawkstopColors.cardStroke, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
        }
        .padding(18)
        .background(HawkstopColors.cardBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(HawkstopColors.cardStroke, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}

#Preview {
    NavigationStack {
        PointsStreakView()
    }
}
