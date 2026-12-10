import SwiftUI
import HawkstopKit

/// Every way to earn Hawk Points. Shown once after a new install, and from the Rewards "Earn up to" banner after that.
struct PointsExplainerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var contentHeight: CGFloat = 0

    struct Way: Identifiable {
        let id: String
        let icon: FontAwesomeIcon
        let title: String
        let detail: String
        let minPoints: Int
        let maxPoints: Int

        var amount: String { minPoints == maxPoints ? "+\(maxPoints)" : "+\(minPoints)–\(maxPoints)" }
        var spokenAmount: String { minPoints == maxPoints ? "\(maxPoints) points" : "\(minPoints) to \(maxPoints) points" }
    }

    static var ways: [Way] {
        let streak = (1...7).map(StreakStore.points(forDayInCycle:))
        let bucket = BucketListCatalog.allItems.map(\.points)
        let hawkle = (1...HawkleGame.maxGuesses).map(HawkleGame.points(forGuessCount:))
        return [
            Way(id: "streak", icon: .fire, title: "Check in every day",
                detail: "Open Hawkstop daily. Each day of a 7-day streak pays more.",
                minPoints: streak.min() ?? 0, maxPoints: streak.max() ?? 0),
            Way(id: "claim", icon: .ticket, title: "Claim points on events",
                detail: "Open an upcoming event and claim its points, up to \(StreakStore.dailyEventClaimLimit) a day.",
                minPoints: StreakStore.eventClaimPoints, maxPoints: StreakStore.eventClaimPoints),
            Way(id: "checkin", icon: .locationDot, title: "Check in at events",
                detail: "Be at an event while it's on, check in, and confirm \(Int(CheckInPolicy.minimumStay / 60)) minutes later.",
                minPoints: CheckInPolicy.points, maxPoints: CheckInPolicy.points),
            Way(id: "share", icon: .shareNodes, title: "Share events with friends",
                detail: "Each event you share counts once, up to \(StreakStore.dailyEventShareLimit) a day.",
                minPoints: StreakStore.eventSharePoints, maxPoints: StreakStore.eventSharePoints),
            Way(id: "bucket", icon: .listCheck, title: "Complete Bucket List experiences",
                detail: "Mark Laurier experiences done in the Bucket tab.",
                minPoints: bucket.min() ?? 0, maxPoints: bucket.max() ?? 0),
            Way(id: "hawkle", icon: .gamepad, title: "Win the daily Hawkle",
                detail: "Fewer guesses earn more points.",
                minPoints: hawkle.filter { $0 > 0 }.min() ?? 0, maxPoints: hawkle.max() ?? 0),
        ]
    }

    var body: some View {
        let ways = Self.ways
        ScrollView {
            VStack(spacing: 0) {
                ZStack {
                    Circle().fill(.white.opacity(0.12))
                    HawkCoin(size: 40, relativeTo: .largeTitle).foregroundStyle(.white)
                }
                .frame(width: 84, height: 84)
                .accessibilityHidden(true)

                Text("How to earn points")
                    .font(.brand(size: 28, weight: .heavy))
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 18)

                Text("\(ways.count) ways")
                    .font(.openSans(size: 15, weight: .bold, relativeTo: .subheadline))
                    .foregroundStyle(HawkstopColors.laurierGold)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 22)

                VStack(spacing: 16) {
                    ForEach(ways) { WayRow(way: $0) }
                }
                .padding(.top, 12)

                Button { dismiss() } label: {
                    Text("Got it").font(.brand(size: 17, weight: .heavy)).frame(maxWidth: .infinity)
                        .foregroundStyle(HawkstopColors.laurierPurple)
                }
                .buttonStyle(SizedGlassButtonStyle(height: 56, cornerRadius: 28, tint: .white, prominent: true))
                .padding(.top, 28)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 24)
            .padding(.top, 32)
            .padding(.bottom, 12)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(HawkstopColors.laurierPurple)
        .presentationDetents(contentHeight > 0 ? [.height(contentHeight)] : [.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        .presentationBackground(HawkstopColors.laurierPurple)
        .environment(\.colorScheme, .dark)
    }
}

private struct WayRow: View {
    let way: PointsExplainerSheet.Way
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        layout {
            ZStack {
                Circle().fill(.white.opacity(0.12))
                FAIcon(way.icon, size: 17, color: HawkstopColors.laurierGold)
            }
            .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 2) {
                Text(way.title).font(.openSans(size: 16, weight: .bold, relativeTo: .headline))
                Text(way.detail).font(.openSans(size: 14, weight: .medium, relativeTo: .subheadline))
                    .foregroundStyle(.white.opacity(0.75))
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 4) {
                Text(way.amount).font(.openSans(size: 14, weight: .bold, relativeTo: .subheadline)).monospacedDigit()
                HawkCoin(size: 14, relativeTo: .subheadline)
            }
            .foregroundStyle(HawkstopColors.laurierPurple)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(HawkstopColors.laurierGold, in: Capsule())
            .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(way.title), \(way.spokenAmount). \(way.detail)")
    }
}

#Preview {
    Color.black.sheet(isPresented: .constant(true)) { PointsExplainerSheet() }
}
