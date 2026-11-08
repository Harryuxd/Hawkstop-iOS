import SwiftUI
import HawkstopKit

public struct BucketProgressRing: View {
    let completedCount: Int
    let totalCount: Int
    var strokeWidth: CGFloat = 8
    var diameter: CGFloat = 86
    var showLabel: Bool = true

    private var progress: Double {
        guard totalCount > 0 else { return 0 }
        return min(max(Double(completedCount) / Double(totalCount), 0), 1)
    }

    private var percentage: Int {
        Int((progress * 100).rounded())
    }

    public init(
        completedCount: Int,
        totalCount: Int = 100,
        strokeWidth: CGFloat = 8,
        diameter: CGFloat = 86,
        showLabel: Bool = true
    ) {
        self.completedCount = completedCount
        self.totalCount = totalCount
        self.strokeWidth = strokeWidth
        self.diameter = diameter
        self.showLabel = showLabel
    }

    public var body: some View {
        HStack(spacing: 16) {
            if showLabel {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Progress")
                        .font(.brand(.subheadline, weight: .semibold))
                        .foregroundStyle(HawkstopColors.textPrimary)
                    Text("\(percentage)% Completed")
                        .font(.brand(.caption))
                        .foregroundStyle(HawkstopColors.textSecondary)
                }
            }

            ZStack {
                // Background circle ring
                Circle()
                    .stroke(
                        Color(hex: 0x10B981).opacity(0.18),
                        lineWidth: strokeWidth
                    )

                // Foreground active progress ring
                Circle()
                    .trim(from: 0.0, to: progress)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color(hex: 0x10B981),
                                Color(hex: 0x059669)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.spring(response: 0.8, dampingFraction: 0.75), value: progress)

                // Fraction text: e.g. "4/100" or "70/80"
                VStack(spacing: 0) {
                    Text("\(completedCount)/\(totalCount)")
                        .font(.brand(size: 17, weight: .bold))
                        .foregroundStyle(HawkstopColors.textPrimary)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                }
            }
            .frame(width: diameter, height: diameter)
        }
    }
}
