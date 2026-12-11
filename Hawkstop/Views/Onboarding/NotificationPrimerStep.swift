import SwiftUI
import UserNotifications

/// Explains notifications with a realistic sample before the system prompt (HelloFresh style), Midas peeking over it.
struct NotificationPrimerStep: View {
    /// A real upcoming or saved event's title for the sample, when there is one.
    let sampleTitle: String?
    let isDenied: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            OnboardingHeading(title: "Never miss the good stuff",
                              subtitle: "Midas can give you a heads-up before events you save and ones from clubs you follow.")
            VStack(spacing: 0) {
                MidasPeek(showing: 0.4, height: 86)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 28)
                sampleNotification
            }
            VStack(alignment: .leading, spacing: 16) {
                Text("Why we ask").font(.appFont(size: 15, weight: .bold, relativeTo: .subheadline))
                    .foregroundStyle(HawkstopColors.laurierGold)
                    .accessibilityAddTraits(.isHeader)
                reason("bell.badge.fill", "Reminders for events you save")
                reason("megaphone.fill", "New events from groups you follow")
                reason("hand.raised.fill", "No spam. Choose what you get in Settings.")
            }
            if isDenied {
                Text("Notifications are off for Hawkstop. You can turn them on in Settings.")
                    .font(.appFont(size: 14, weight: .medium, relativeTo: .subheadline))
                    .foregroundStyle(.white.opacity(0.75))
            }
        }
    }

    private var sampleNotification: some View {
        HStack(alignment: .top, spacing: 12) {
            Image("laurier-leaf").renderingMode(.template).resizable().scaledToFit()
                .foregroundStyle(HawkstopColors.laurierGold)
                .padding(7)
                .frame(width: 38, height: 38)
                .background(HawkstopColors.laurierPurple, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("Hawkstop").font(.system(size: 15, weight: .semibold))
                    Spacer()
                    Text("now").font(.system(size: 13)).foregroundStyle(.secondary)
                }
                Text("\(sampleTitle ?? "Trivia Night at the Turret") starts in 1 hour")
                    .font(.system(size: 15)).lineLimit(2)
                Text("Tap for directions and details.").font(.system(size: 15)).foregroundStyle(.secondary)
            }
        }
        .foregroundStyle(Color(hex: 0x1C1C1C))
        .padding(14)
        .background(.white.opacity(0.94), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.25), radius: 16, y: 6)
        .environment(\.colorScheme, .light)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Sample notification: \(sampleTitle ?? "Trivia Night at the Turret") starts in 1 hour")
    }

    private func reason(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 16, weight: .semibold))
                .foregroundStyle(HawkstopColors.laurierGold)
                .frame(width: 38, height: 38)
                .background(.white.opacity(0.1), in: Circle())
            Text(text).font(.appFont(size: 16, weight: .semibold, relativeTo: .body)).foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
