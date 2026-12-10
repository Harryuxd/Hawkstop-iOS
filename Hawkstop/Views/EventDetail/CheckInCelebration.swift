import SwiftUI
import UIKit
import HawkstopKit

/// Covers the event sheet when a check-in is confirmed: confetti, then the points counting up. Tap or wait to close.
struct CheckInCelebration: View {
    let points: Int
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shownPoints = 0
    @State private var appeared = false

    var body: some View {
        ZStack {
            Color.black.opacity(appeared ? 0.45 : 0).ignoresSafeArea()
            VStack(spacing: 14) {
                HawkCoin(size: 72, relativeTo: .largeTitle)
                    .scaleEffect(appeared ? 1 : 0.3)
                    .rotation3DEffect(.degrees(appeared || reduceMotion ? 0 : -180), axis: (x: 0, y: 1, z: 0))
                Text("+\(shownPoints)")
                    .font(.brand(size: 56, weight: .heavy))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(shownPoints)))
                Text("Hawk Points claimed")
                    .font(.openSans(.headline, weight: .bold))
                Text("Thanks for showing up!")
                    .font(.openSans(.subheadline))
                    .foregroundStyle(.white.opacity(0.75))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 36).padding(.vertical, 30)
            .background(HawkstopColors.olive, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .scaleEffect(appeared ? 1 : 0.85)
            .opacity(appeared ? 1 : 0)
            if !reduceMotion { HawkleConfetti().ignoresSafeArea() }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onFinish)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(points) Hawk Points claimed")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Closes the celebration")
        .sensoryFeedback(.success, trigger: appeared)
        .task {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { appeared = true }
            UIAccessibility.post(notification: .announcement, argument: "\(points) Hawk Points claimed")
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(.snappy(duration: 0.9)) { shownPoints = points }
            try? await Task.sleep(for: .seconds(3))
            onFinish()
        }
    }
}
