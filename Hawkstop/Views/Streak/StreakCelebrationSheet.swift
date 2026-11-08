import SwiftUI
import HawkstopKit

public struct StreakCelebrationSheet: View {
    @Environment(\.dismiss) private var dismiss
    var store: StreakStore = StreakStore.shared

    let pointsAwarded: Int
    let streakCount: Int

    private static let dayLabels = ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]

    public init(pointsAwarded: Int? = nil, streakCount: Int? = nil) {
        let store = StreakStore.shared
        self.pointsAwarded = pointsAwarded ?? store.todayPointsReward
        self.streakCount = streakCount ?? store.currentStreak
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                Spacer(minLength: 12)

                // 1. Massive Streak Number with Realistic Animated Flame
                DuolingoStreakNumberView(streakCount: streakCount)
                    .padding(.top, 10)

                // 2. 7-Day Week Card (Matches User's Duolingo Screenshot)
                weekStreakCard

                // 3. Points Earned Celebration Banner
                pointsRewardBanner

                Spacer(minLength: 20)

                // 4. Continue Button matching Duolingo
                Button {
                    dismiss()
                } label: {
                    Text("CONTINUE")
                        .font(.brand(size: 18, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            LinearGradient(
                                colors: [
                                    Color(hex: 0x330072), // Laurier Purple
                                    Color(hex: 0x51109B)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .clipShape(Capsule())
                        .shadow(color: Color(hex: 0x330072).opacity(0.35), radius: 12, y: 6)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
                .sensoryFeedback(.success, trigger: streakCount)
            }
            .background(HawkstopColors.background)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(HawkstopColors.textSecondary)
                            .frame(width: 36, height: 36)
                            .background(HawkstopColors.cardStroke, in: Circle())
                    }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - Week Streak Card (Matches Duolingo UI)

    private var weekStreakCard: some View {
        let calendar = Calendar.current
        let todayWeekday = calendar.component(.weekday, from: Date()) // 1 = Sun, 2 = Mon ... 7 = Sat
        // Convert to Mon=0..Sun=6
        let todayIndex = (todayWeekday + 5) % 7

        return VStack(spacing: 14) {
            // Week days row
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    let label = Self.dayLabels[i]
                    let isToday = i == todayIndex
                    let isPast = i < todayIndex
                    let daysInPastStreak = min(streakCount - 1, todayIndex)
                    let isStreakDay = isPast && (i >= todayIndex - daysInPastStreak)

                    VStack(spacing: 8) {
                        Text(label)
                            .font(.brand(size: 13, weight: isToday ? .bold : .medium))
                            .foregroundStyle(isToday ? Color(hex: 0xD97706) : HawkstopColors.textSecondary)

                        ZStack {
                            if isToday {
                                // Today burning flame
                                Circle()
                                    .fill(Color(hex: 0xF59E0B))
                                    .frame(width: 32, height: 32)
                                Image(systemName: "flame.fill")
                                    .font(.system(size: 16))
                                    .foregroundStyle(.white)
                            } else if isStreakDay {
                                // Completed past streak day checkmark
                                Circle()
                                    .fill(Color(hex: 0xF59E0B))
                                    .frame(width: 30, height: 30)
                                Image(systemName: "checkmark")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(.white)
                            } else {
                                // Inactive / upcoming day
                                Circle()
                                    .fill(HawkstopColors.cardStroke)
                                    .frame(width: 24, height: 24)
                            }
                        }
                        .frame(height: 34)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 4)

            Divider().background(HawkstopColors.cardStroke)

            // Subtitle text matching Duolingo
            Text("Open Hawkstop each day so your daily streak won’t reset!")
                .font(.brand(size: 14, weight: .regular))
                .foregroundStyle(HawkstopColors.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 10)
        }
        .padding(18)
        .background(HawkstopColors.cardBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(HawkstopColors.cardStroke, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .padding(.horizontal, 24)
    }

    // MARK: - Points Reward Banner

    private var pointsRewardBanner: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color(hex: 0xF2A900).opacity(0.18))
                    .frame(width: 44, height: 44)
                Image(systemName: "star.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(Color(hex: 0xF2A900))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("+\(pointsAwarded) Golden Hawk Points!")
                    .font(.brand(size: 17, weight: .bold))
                    .foregroundStyle(HawkstopColors.textPrimary)

                let cycleDay = store.currentCycleDay
                Text("Day \(cycleDay) of 7-Day Cycle • Next up: +\(store.tomorrowPointsReward) pts tomorrow")
                    .font(.brand(size: 13, weight: .regular))
                    .foregroundStyle(HawkstopColors.textSecondary)
            }

            Spacer()
        }
        .padding(14)
        .background(Color(hex: 0xF2A900).opacity(0.1))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color(hex: 0xF2A900).opacity(0.3), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal, 24)
    }
}
