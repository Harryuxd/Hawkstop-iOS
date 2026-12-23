import SwiftUI
import HawkstopKit

public struct StreakCelebrationSheet: View {
    @Environment(\.dismiss) private var dismiss

    let pointsAwarded: Int
    let streakCount: Int

    public init(pointsAwarded: Int? = nil, streakCount: Int? = nil) {
        let store = StreakStore.shared
        self.pointsAwarded = pointsAwarded ?? store.weeklyReward
        self.streakCount = streakCount ?? store.currentStreak
    }

    public var body: some View {
        GoldRushStreakCelebration(streak: streakCount, points: pointsAwarded) { dismiss() }
            .sensoryFeedback(.success, trigger: streakCount)
            .presentationDetents([.large])
            .presentationDragIndicator(.hidden)
    }
}

#if DEBUG
/// Compare the eight real state machines without changing a student's streak.
struct MidasGallery: View {
    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                ForEach(0..<4) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<2) { column in
                            let stage = MidasStage.allCases[2 * row + column]
                            VStack(spacing: 0) {
                                LaurierHawkView.weekly(stage.rawValue)
                                    .frame(height: geo.size.height / 4 - 32)
                                Text("W\(stage.rawValue) · \(stage.title)")
                                    .font(.brand(size: 14, weight: .bold))
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
            }
        }
        .padding(.vertical, 10)
        .background(Color(red: 1, green: 0.96, blue: 0.84).ignoresSafeArea())
        .foregroundStyle(Color(red: 0.2, green: 0, blue: 0.45))
    }
}
#endif
