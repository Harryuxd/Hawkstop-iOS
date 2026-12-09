import Lottie
import SwiftUI

/// Launch splash: Laurier purple, the golden hawk, then a short credit lockup.
struct SplashView: View {
    /// Called as the splash starts to leave, so the app can bring Home in underneath it.
    var onLeaving: () -> Void = {}
    var onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hawkIn = false
    @State private var shownNames = 0
    @State private var leaving = false
    @State private var didFinish = false

    var body: some View {
        ZStack {
            HawkstopColors.laurierPurple.ignoresSafeArea()
                .opacity(leaving ? 0 : 1)
            if Self.showsSnowfall(), !reduceMotion {
                LottieView(animation: .named("Snowfall"))
                    .playing(loopMode: .loop)
                    .resizable()
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .opacity(leaving ? 0 : 1)
            }
            // The hawk lifts toward the viewer and fades as Home comes up behind it.
            mark
                .scaleEffect(leaving && !reduceMotion ? 1.25 : 1)
                .blur(radius: leaving && !reduceMotion ? 8 : 0)
                .opacity(leaving ? 0 : 1)
            credits
                .offset(y: leaving && !reduceMotion ? 24 : 0)
                .opacity(leaving ? 0 : 1)
        }
        .contentShape(Rectangle())
        .onTapGesture { skip() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hawkstop. Made by alumni Harry Fatukasi and Brett White, and student Timmy Fatukasi.")
        .accessibilityAddTraits(.isStaticText)
        .accessibilityAction(named: "Skip") { skip() }
        // Its colours are fixed; this only keeps system pieces inside it dark without changing the app's appearance.
        .environment(\.colorScheme, .dark)
        .allowsHitTesting(!leaving)
        .task { await play() }
    }

    private var mark: some View {
        ZStack {
            Circle()
                .fill(HawkstopColors.laurierGold.opacity(0.16))
                .frame(width: 168, height: 168)
                .blur(radius: 36)
                .opacity(hawkIn ? 1 : 0)
            Image("laurier-hawk-logo")
                .resizable()
                .scaledToFit()
                .frame(width: 188)
                .scaleEffect(hawkIn ? 1 : 0.82)
                .offset(y: hawkIn || reduceMotion ? 0 : 18)
                .opacity(hawkIn ? 1 : 0)
        }
        .accessibilityHidden(true)
    }

    private var credits: some View {
        VStack(spacing: 16) {
            Text("Made by")
                .font(.openSans(size: 13, weight: .semibold, relativeTo: .caption))
                .foregroundStyle(HawkstopColors.laurierGold)
                .opacity(shownNames >= 1 ? 1 : 0)
                .offset(y: shownNames >= 1 || reduceMotion ? 0 : 8)
            creditGroup(kicker: "Alumni", visibleFrom: 1) {
                HStack(spacing: 8) {
                    name("Harry Fatukasi", index: 1)
                    Text("·")
                        .font(.openSans(size: 15, weight: .semibold, relativeTo: .subheadline))
                        .foregroundStyle(.white.opacity(shownNames >= 2 ? 0.45 : 0))
                    name("Brett White", index: 2)
                }
            }
            creditGroup(kicker: "Student", visibleFrom: 3) {
                name("Timmy Fatukasi", index: 3)
            }
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, 36)
        .padding(.horizontal, 24)
    }

    private func creditGroup<Content: View>(kicker: String, visibleFrom index: Int, @ViewBuilder content: () -> Content) -> some View {
        let shown = shownNames >= index
        return VStack(spacing: 4) {
            HStack(spacing: 6) {
                Image("laurier-leaf")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(HawkstopColors.laurierGold)
                    .frame(width: 14, height: 14)
                    .scaleEffect(shown ? 1 : 0.6)
                    .accessibilityHidden(true)
                Text(kicker)
                    .font(.openSans(size: 13, weight: .medium, relativeTo: .caption))
                    .foregroundStyle(.white.opacity(0.55))
            }
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 8)
            content()
        }
    }

    private func name(_ text: String, index: Int) -> some View {
        let shown = shownNames >= index
        return Text(text)
            .font(.openSans(size: 17, weight: .semibold, relativeTo: .headline))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 12)
    }

    /// Snow runs through the end of March, then returns the following December.
    static func showsSnowfall(_ date: Date = .now, calendar: Calendar = .current) -> Bool {
        let month = calendar.component(.month, from: date)
        return month == 12 || month <= 3
    }

    private func play() async {
        if reduceMotion {
            hawkIn = true
            shownNames = 3
            try? await Task.sleep(for: .seconds(1.15))
        } else {
            withAnimation(.spring(response: 0.62, dampingFraction: 0.74)) { hawkIn = true }
            try? await Task.sleep(for: .milliseconds(480))
            for index in 1...3 {
                guard !didFinish else { return }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) { shownNames = index }
                try? await Task.sleep(for: .milliseconds(240))
            }
            try? await Task.sleep(for: .milliseconds(850))
        }
        await dismiss()
    }

    private func skip() {
        guard !didFinish else { return }
        didFinish = true
        Task { await dismiss() }
    }

    private func dismiss() async {
        guard !leaving else { return }
        didFinish = true
        onLeaving()
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.2)) { leaving = true }
            try? await Task.sleep(for: .milliseconds(220))
        } else {
            withAnimation(.smooth(duration: 0.55)) { leaving = true }
            try? await Task.sleep(for: .milliseconds(560))
        }
        onFinished()
    }
}

#Preview {
    SplashView { }
}
