import SwiftUI
import HawkstopKit

public struct StreakCelebrationSheet: View {
    @Environment(\.dismiss) private var dismiss

    let pointsAwarded: Int
    let streakCount: Int
    private let tomorrowPoints: Int

    public init(pointsAwarded: Int? = nil, streakCount: Int? = nil) {
        let store = StreakStore.shared
        self.pointsAwarded = pointsAwarded ?? store.todayPointsReward
        self.streakCount = streakCount ?? store.currentStreak
        self.tomorrowPoints = store.tomorrowPointsReward
    }

    public var body: some View {
        GoldRushStreakCelebration(streak: streakCount, points: pointsAwarded, tomorrowPoints: tomorrowPoints) { dismiss() }
            .sensoryFeedback(.success, trigger: streakCount)
            .presentationDetents([.large])
            .presentationDragIndicator(.hidden)
    }
}
