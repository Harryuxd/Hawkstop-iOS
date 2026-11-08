import SwiftUI
import HawkstopKit

public struct DuolingoStreakNumberView: View {
    let streakCount: Int
    var isZero: Bool { streakCount == 0 }

    public init(streakCount: Int) {
        self.streakCount = streakCount
    }

    public var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .center) {
                // Realistic animated burning flame placed right atop and crowning the number
                if !isZero {
                    RealisticAnimatedFlameView(size: 130, intensity: 1.0)
                        .offset(y: -48)
                }

                // Massive Streak Number matching the Duolingo reference
                Text("\(streakCount)")
                    .font(.system(size: 104, weight: .heavy, design: .rounded))
                    .foregroundStyle(
                        isZero
                            ? AnyShapeStyle(Color(hex: 0xCBD5E1))
                            : AnyShapeStyle(
                                LinearGradient(
                                    colors: [
                                        Color(hex: 0xF59E0B), // Golden amber
                                        Color(hex: 0xD97706)  // Warm bronze gold
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )
                    // Bold outline effect
                    .overlay(
                        Text("\(streakCount)")
                            .font(.system(size: 104, weight: .heavy, design: .rounded))
                            .foregroundColor(.clear)
                    )
                    .shadow(
                        color: isZero ? Color.clear : Color(hex: 0xF59E0B).opacity(0.35),
                        radius: 18,
                        y: 6
                    )
            }
            .frame(height: 140)

            // "day streak!" text matching the screenshot
            Text(isZero ? "0 day streak" : "\(streakCount) day streak!")
                .font(.brand(size: 28, weight: .heavy))
                .foregroundStyle(
                    isZero
                        ? Color(hex: 0x94A3B8)
                        : Color(hex: 0xD97706)
                )
        }
    }
}
