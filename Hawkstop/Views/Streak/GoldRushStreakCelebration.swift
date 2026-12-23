import SwiftUI
import HawkstopKit

struct MidasProgress: View {
    let week: Int
    let tint: Color

    var body: some View {
        let stage = MidasStage(week: week)
        VStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(MidasStage.allCases, id: \.rawValue) { item in
                    let current = week > 0 && item == stage
                    VStack(spacing: 5) {
                        ZStack {
                            Circle().fill(tint.opacity(week >= item.rawValue ? 1 : 0.16))
                            if current {
                                Circle().stroke(tint, lineWidth: 1.5).padding(-3)
                            }
                            if week >= item.rawValue {
                                Image(systemName: current ? "star.fill" : "checkmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(HawkstopColors.laurierGold)
                            }
                        }
                        .frame(width: 26, height: 26)
                        Text("\(item.rawValue)").font(.brand(size: 12, weight: .bold))
                    }.frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            if week == 0 {
                Text("Your egg is ready for week 1")
            } else if let next = stage.next {
                Text("\(stage.title) · \(next.title) in week \(next.rawValue)")
            } else {
                Text("Midas is fully grown!")
            }
        }
        .foregroundStyle(tint)
        .font(.brand(size: 15, weight: .bold))
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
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

/// Full Laurier-gold weekly streak celebration.
struct GoldRushStreakCelebration: View {
    let streak: Int
    let points: Int
    let dismiss: () -> Void
    @State private var shown = false
    @State private var shareImage: Image?

    private let background = HawkstopColors.laurierGold
    private let pale = Color(hex: 0xFFF1B8)
    private let deep = Color(hex: 0xC98A00)

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 16)
            StreakSummary(streak: streak, points: points, shown: shown)

            Spacer(minLength: 24)
            // Continue is the main action; sharing is offered underneath.
            Button(action: dismiss) {
                Text("CONTINUE").font(.brand(size: 17, weight: .heavy)).tracking(1).frame(maxWidth: .infinity)
                    .foregroundStyle(background)
            }
            .buttonStyle(SizedGlassButtonStyle(height: 56, cornerRadius: 28, tint: .white, prominent: true))
            .padding(.horizontal, 20)
            if streak > 0 {
                if let shareImage {
                    // Shares a picture of this card; the line of text rides along as the message.
                    ShareLink(item: shareImage, message: Text(shareMessage),
                              preview: SharePreview("My Hawkstop streak", image: shareImage)) { shareLabel }
                } else {
                    ShareLink(item: shareMessage) { shareLabel }
                }
            }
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
        "I’m on a \(streak)-week streak with Midas on Hawkstop!"
    }

    private var shareLabel: some View {
        Label("Share My Streak", systemImage: "square.and.arrow.up")
            .font(.brand(size: 16, weight: .bold)).foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.top, 8).padding(.bottom, 4)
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
                LaurierHawkView.weekly(streak, isStatic: staticHawk)
                    .frame(width: 202, height: 222)
            }
            .frame(height: 190)
            .streakEntrance(shown)
            if streak == 0 {
                Text("Midas is resting")
                    .font(.brand(size: 30, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.top, 14)
            } else {
                streakNumber(streak, size: 106)
                    .foregroundStyle(pale)
                    .shadow(color: deep.opacity(0.35), radius: 0, y: 5)
                    .streakEntrance(shown, delay: 0.12)
                    .padding(.top, 6)
                Text("week streak")
                    .font(.brand(size: 30, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.top, -10)
            }

            MidasProgress(week: streak, tint: .white)
                .padding(.horizontal, 18).padding(.top, 26)

            HStack(spacing: 6) {
                if points > 0 {
                    HawkCoin(size: 18, relativeTo: .subheadline)
                    Text("+\(points) Hawk Points this week")
                } else {
                    Text("Academic break · Growth paused")
                }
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
            Text("Hawkstop · Laurier Golden Hawks")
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
