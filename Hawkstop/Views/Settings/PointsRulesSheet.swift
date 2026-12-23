import SwiftUI
import HawkstopKit

/// The full points policy, opened from the Rewards History tab. Every number comes from the live rule constants.
struct PointsRulesSheet: View {
    @Environment(\.dismiss) private var dismiss

    private struct Rule: Identifiable {
        let id: String
        let icon: FontAwesomeIcon
        let title: String
        let lines: [String]
    }

    private var rules: [Rule] {
        let streak = (1...7).map { String(WeeklyStreak.points(week: $0)) }
        let hawkle = (1...HawkleGame.maxGuesses).map(HawkleGame.points(forGuessCount:))
        let stay = Int(CheckInPolicy.minimumStay / 60)
        return [
            Rule(id: "streak", icon: .fire, title: "Weekly streak", lines: [
                "Open Hawkstop once a week. Weeks 1 to 7 pay \(ListFormatter.localizedString(byJoining: streak)) points, then 100 points each week.",
                "Weeks start Monday at midnight in Toronto. Reading weeks and winter closure pause your streak.",
                "Miss a full active week and Midas returns to an egg. Your next visit starts week 1.",
            ]),
            Rule(id: "checkin", icon: .locationDot, title: "Checking in at events (\(CheckInPolicy.points) points)", lines: [
                "Only official, in-person events with a set time and place count. Events made in Hawkstop and Athletics games don't count yet.",
                "Check-in opens \(Int(CheckInPolicy.opensBeforeStart / 60)) minutes before the event starts. Start it at least \(stay) minutes before the event ends.",
                "You need to be within \(Int(CheckInPolicy.radiusMeters)) m of the event with Precise Location on.",
                "Stay \(stay) minutes, then tap Confirm. Points are added when you confirm, up to \(Int(CheckInPolicy.confirmGraceAfterEnd / 60)) minutes after the event ends.",
                "Once per event, at most \(CheckInPolicy.maximumOverlapping) events happening at the same time, and \(CheckInPolicy.dailyLimit) check-ins a day.",
            ]),
            Rule(id: "claim", icon: .ticket, title: "Event points (\(StreakStore.eventClaimPoints) points)", lines: [
                "Claim points on an upcoming event from anywhere, once per event, up to \(StreakStore.dailyEventClaimLimit) events a day.",
            ]),
            Rule(id: "share", icon: .shareNodes, title: "Sharing events (\(StreakStore.eventSharePoints) points)", lines: [
                "The first time you share an event counts, up to \(StreakStore.dailyEventShareLimit) events a day.",
            ]),
            Rule(id: "bucket", icon: .listCheck, title: "Bucket List", lines: [
                "Each experience pays its listed points once.",
                "Marking an experience as to do again takes its points back.",
            ]),
            Rule(id: "hawkle", icon: .gamepad, title: "Hawkle", lines: [
                "Win the daily puzzle for \(hawkle.first ?? 0) points in 1 guess, down to \(hawkle.last ?? 0) in \(HawkleGame.maxGuesses). Points are paid once a day.",
            ]),
            Rule(id: "redeem", icon: .wallet, title: "Redeeming rewards", lines: [
                "Each reward costs the points shown on it.",
                "Points are saved on this phone. Deleting Hawkstop removes them.",
            ]),
            Rule(id: "fair", icon: .scaleBalanced, title: "Fair play", lines: [
                "Faking your location, changing your phone's clock, or editing app data to get points isn't allowed. Points and rewards earned that way can be removed.",
                "Hawkstop only reads your location when you tap Check in or Confirm. It isn't tracked in the background, and only the event and time of each check-in are saved.",
                "These rules can change. This page always shows the current ones.",
            ]),
        ]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ForEach(rules) { rule in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 10) {
                                FAIcon(rule.icon, size: 15, color: HawkstopColors.sheetPurple)
                                    .frame(width: 22)
                                    .accessibilityHidden(true)
                                Text(rule.title)
                                    .font(.appFont(size: 16, weight: .bold, relativeTo: .headline))
                                    .foregroundStyle(HawkstopColors.sheetInk)
                                    .accessibilityAddTraits(.isHeader)
                            }
                            ForEach(rule.lines, id: \.self) { line in
                                HStack(alignment: .firstTextBaseline, spacing: 10) {
                                    Text("•").accessibilityHidden(true)
                                    Text(line).fixedSize(horizontal: false, vertical: true)
                                }
                                .font(.appFont(size: 14.5, weight: .medium, relativeTo: .subheadline))
                                .foregroundStyle(HawkstopColors.sheetMeta)
                                .padding(.leading, 32)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(HawkstopColors.sheet)
            .navigationTitle("Points rules")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDragIndicator(.visible)
    }
}

#Preview {
    Color.black.sheet(isPresented: .constant(true)) { PointsRulesSheet() }
}
