import SwiftUI
import HawkstopKit

/// Monday-to-Sunday view of this week in Toronto time, marking which days belong to the current streak.
struct StreakWeek {
    enum State { case done, today, missed, upcoming }
    struct Day: Identifiable {
        let id: Int
        let label: String
        let dayOfMonth: Int
        let state: State
        /// The day that completes a 7-day cycle and pays the 100-point bonus.
        let isBonus: Bool
    }

    let days: [Day]

    init(streak: Int, now: Date = .now) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        let todayIndex = (calendar.component(.weekday, from: now) + 5) % 7
        let labels = ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
        let streak = max(streak, 1)
        days = (0..<7).map { index in
            let offset = index - todayIndex
            let date = calendar.date(byAdding: .day, value: offset, to: now) ?? now
            let state: State = offset == 0 ? .today : offset > 0 ? .upcoming : (-offset < streak ? .done : .missed)
            let cycleDay = ((streak - 1 + offset) % 7 + 7) % 7 + 1
            return Day(id: index, label: labels[index], dayOfMonth: calendar.component(.day, from: date),
                       state: state, isBonus: offset > 0 && cycleDay == 7)
        }
    }
}

private extension View {
    /// Number and flame land with a small spring, skipped under Reduce Motion.
    func streakEntrance(_ shown: Bool, delay: Double = 0) -> some View {
        modifier(StreakEntrance(shown: shown, delay: delay))
    }
}

private struct StreakEntrance: ViewModifier {
    let shown: Bool
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content
            .scaleEffect(shown || reduceMotion ? 1 : 0.6)
            .opacity(shown || reduceMotion ? 1 : 0)
            .animation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.62).delay(delay), value: shown)
    }
}

private func streakNumber(_ value: Int, size: CGFloat) -> some View {
    Text("\(value)")
        .font(.brand(size: size, weight: .heavy))
        .tracking(-size * 0.04)
        .monospacedDigit()
        .contentTransition(.numericText(value: Double(value)))
}

/// Full Laurier-gold daily streak celebration.
struct GoldRushStreakCelebration: View {
    let streak: Int
    let points: Int
    let tomorrowPoints: Int
    let dismiss: () -> Void
    @State private var shown = false
    @State private var shareImage: Image?

    private let background = HawkstopColors.laurierGold
    private let pale = Color(hex: 0xFFF1B8)
    private let deep = Color(hex: 0xC98A00)

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 40)
            StreakSummary(streak: streak, points: points, shown: shown)

            Spacer(minLength: 24)
            // Continue is the main action; sharing is offered underneath.
            Button(action: dismiss) {
                Text("CONTINUE").font(.brand(size: 17, weight: .heavy)).tracking(1).frame(maxWidth: .infinity)
                    .foregroundStyle(background)
            }
            .buttonStyle(SizedGlassButtonStyle(height: 56, cornerRadius: 28, tint: .white, prominent: true))
            .padding(.horizontal, 20)
            Group {
                if let shareImage {
                    // Shares a picture of this card; the line of text rides along as the message.
                    ShareLink(item: shareImage, message: Text(shareMessage),
                              preview: SharePreview("My Hawkstop streak", image: shareImage)) { shareLabel }
                } else {
                    ShareLink(item: shareMessage) { shareLabel }
                }
            }
            .buttonStyle(.plain)
            .padding(.top, 8).padding(.bottom, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(background.ignoresSafeArea())
        .environment(\.colorScheme, .light)
        .onAppear {
            shown = true
            shareImage = StreakShareCard.render(streak: streak, points: points)
        }
    }

    private var shareMessage: String {
        "I’m on a \(streak)-day streak on Hawkstop 🔥 Laurier events, every day."
    }

    private var shareLabel: some View {
        Label("Share My Streak", systemImage: "square.and.arrow.up")
            .font(.brand(size: 16, weight: .bold)).foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 48)
    }
}

/// The hawk, streak number, week and points: the heart of the celebration, shared by the sheet and its image.
private struct StreakSummary: View {
    let streak: Int
    let points: Int
    let shown: Bool
    var staticHawk = false

    private let background = HawkstopColors.laurierGold
    private let pale = Color(hex: 0xFFF1B8)
    private let deep = Color(hex: 0xC98A00)

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle().fill(pale.opacity(0.55)).frame(width: 170, height: 170).blur(radius: 18)
                LaurierHawkView(mood: .spreadWings, isStatic: staticHawk)
                    .frame(width: 180, height: 198)
            }
            .frame(height: 190)
            .streakEntrance(shown)
            streakNumber(streak, size: 128)
                .foregroundStyle(pale)
                .shadow(color: deep.opacity(0.35), radius: 0, y: 5)
                .streakEntrance(shown, delay: 0.12)
                .padding(.top, 6)
            Text("day streak")
                .font(.brand(size: 30, weight: .heavy))
                .foregroundStyle(.white)
                .padding(.top, -10)

            HStack(spacing: 0) {
                ForEach(StreakWeek(streak: streak).days) { day in
                    VStack(spacing: 8) {
                        Text(day.label).font(.brand(size: 14, weight: .bold)).foregroundStyle(.white)
                        ZStack {
                            switch day.state {
                            case .today:
                                Circle().fill(.white)
                                Image(systemName: "checkmark").font(.system(size: 16, weight: .heavy)).foregroundStyle(background)
                            case .done:
                                Circle().fill(pale)
                                Image(systemName: "checkmark").font(.system(size: 16, weight: .heavy)).foregroundStyle(background)
                            case .missed, .upcoming:
                                Circle().fill(deep.opacity(0.75))
                                if day.isBonus { Image(systemName: "gift.fill").font(.system(size: 14)).foregroundStyle(pale) }
                            }
                        }
                        .frame(width: 38, height: 38)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(day.spokenDescription)
                }
            }
            .padding(.horizontal, 18).padding(.top, 40)

            HStack(spacing: 6) {
                HawkCoin(size: 18, relativeTo: .subheadline)
                Text("+\(points) Hawk Points today")
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .font(.brand(size: 15, weight: .bold))
            .foregroundStyle(.white.opacity(0.95))
            .padding(.top, 22)

        }
    }
}

/// The image that "Share My Streak" sends: the celebration card without its buttons, with a Hawkstop sign-off.
private struct StreakShareCard: View {
    let streak: Int
    let points: Int

    var body: some View {
        VStack(spacing: 0) {
            // The live Rive hawk can't be captured in an image, so the card uses its still artwork.
            StreakSummary(streak: streak, points: points, shown: true, staticHawk: true)
            Text("Hawkstop · Laurier events, every day")
                .font(.brand(size: 14, weight: .bold))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.top, 28)
        }
        .padding(.top, 36).padding(.bottom, 32)
        .frame(width: 390)
        .background(HawkstopColors.laurierGold)
        .environment(\.colorScheme, .light)
    }

    @MainActor static func render(streak: Int, points: Int) -> Image? {
        let renderer = ImageRenderer(content: StreakShareCard(streak: streak, points: points))
        renderer.scale = 3
        guard let image = renderer.uiImage else { return nil }
        return Image(uiImage: image)
    }
}

extension StreakWeek.Day {
    var spokenDescription: String {
        let status = switch state {
        case .done: "streak day"
        case .today: "today, streak extended"
        case .missed: "missed"
        case .upcoming: isBonus ? "upcoming, 100 point bonus" : "upcoming"
        }
        return label + ", " + status
    }
}
