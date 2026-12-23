import Lottie
import SwiftUI

/// Launch splash: Laurier purple, the golden hawk, then a short credit lockup.
struct SplashView: View {
    var reveal: HawkReveal = .ribbon
    var previewStart: Date?
    /// Called as the splash starts to leave, so the app can bring Home in underneath it.
    var onLeaving: () -> Void = {}
    var onFinished: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start: Date?
    @State private var revealFinished = false
    @State private var shownNames = 0
    @State private var leaving = false
    @State private var didFinish = false

    var body: some View {
        ZStack {
            HawkstopColors.laurierPurple.ignoresSafeArea()
                .opacity(leaving ? 0 : 1)
            if (previewStart != nil || Self.showsSnowfall()), !reduceMotion {
                LottieView(animation: .named("Snowfall"))
                    // Interpolate the authored frames at the display's refresh rate.
                    // Automatic rendering prefers Core Animation when the asset supports it.
                    .configuration(LottieConfiguration(renderingEngine: .automatic))
                    .configure(\.respectAnimationFrameRate, to: false)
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
        .onChange(of: previewStart) { _, date in start = date }
        .task(id: scenePhase) {
            guard scenePhase == .active, start == nil, !reduceMotion else { return }
            // Let the initial view and snowfall commit before running the reveal.
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled, start == nil, !didFinish else { return }
            start = .now
        }
        .task(id: start) {
            guard reduceMotion || start != nil else { return }
            await play()
        }
    }

    private var mark: some View {
        ZStack {
            Circle()
                .fill(HawkstopColors.laurierGold.opacity(0.16))
                .frame(width: 168, height: 168)
                .blur(radius: 36)
                .opacity(start == nil && !reduceMotion ? 0 : 1)
                .animation(reduceMotion ? nil : .easeIn(duration: 0.5), value: start)
            if reduceMotion {
                HawkMark(reveal: reveal, progress: 1)
            } else if reveal == .ribbon {
                RibbonHawkView(start: start)
                    .frame(width: 188, height: 188 * 191 / 207)
            } else {
                TimelineView(.animation(paused: revealFinished)) { timeline in
                    let elapsed = start.map { max(0, timeline.date.timeIntervalSince($0)) } ?? 0
                    HawkMark(reveal: reveal, progress: revealFinished ? 1 : min(1, elapsed / HawkReveal.duration))
                }
            }
        }
        .accessibilityHidden(true)
    }

    private var credits: some View {
        VStack(spacing: 16) {
            Text("Made by")
                .font(.appFont(size: 13, weight: .semibold, relativeTo: .caption))
                .foregroundStyle(HawkstopColors.laurierGold)
                .opacity(shownNames >= 1 ? 1 : 0)
                .offset(y: shownNames >= 1 || reduceMotion ? 0 : 8)
            creditGroup(kicker: "Alumni", visibleFrom: 1) {
                HStack(spacing: 8) {
                    name("Harry Fatukasi", index: 1)
                    Text("·")
                        .font(.appFont(size: 15, weight: .semibold, relativeTo: .subheadline))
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
                    .font(.appFont(size: 13, weight: .medium, relativeTo: .caption))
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
            .font(.appFont(size: 17, weight: .semibold, relativeTo: .headline))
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
        revealFinished = false
        shownNames = 0
        if reduceMotion {
            shownNames = 3
            try? await Task.sleep(for: .seconds(1.15))
        } else {
            try? await Task.sleep(for: .milliseconds(480))
            for index in 1...3 {
                guard !didFinish, !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) { shownNames = index }
                try? await Task.sleep(for: .milliseconds(240))
            }
            guard !Task.isCancelled else { return }
            revealFinished = true
            try? await Task.sleep(for: .milliseconds(850))
        }
        if previewStart == nil { await dismiss() }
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
