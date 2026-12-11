import SwiftUI

/// Midas, the Golden Hawk, in onboarding's poses: the bundled Rive moods plus a few built from the idle hawk.
struct MidasView: View {
    enum Pose {
        case wave, celebrate, spreadWings
        /// A curious head tilt that springs back each time `trigger` changes.
        case tilt
        /// A squash-and-stretch hop each time `trigger` changes.
        case hop
    }

    var pose: Pose
    var trigger = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        switch pose {
        case .wave: LaurierHawkView(mood: .wave)
        case .celebrate: LaurierHawkView(mood: .celebrate)
        case .spreadWings: LaurierHawkView(mood: .spreadWings)
        case .tilt:
            LaurierHawkView(mood: .idle)
                .phaseAnimator(reduceMotion ? [0.0] : [0.0, 12, -4, 0], trigger: trigger) { hawk, angle in
                    hawk.rotationEffect(.degrees(angle), anchor: .bottom)
                } animation: { _ in .spring(duration: 0.35, bounce: 0.4) }
        case .hop:
            LaurierHawkView(mood: .idle)
                .phaseAnimator(reduceMotion ? [Hop.rest] : Hop.allCases, trigger: trigger) { hawk, phase in
                    hawk.scaleEffect(x: phase.scale.width, y: phase.scale.height, anchor: .bottom)
                        .offset(y: phase.lift)
                } animation: { _ in .spring(duration: 0.22, bounce: 0.3) }
        }
    }

    private enum Hop: CaseIterable {
        case rest, squash, stretch, land
        var scale: CGSize {
            switch self {
            case .rest, .land: CGSize(width: 1, height: 1)
            case .squash: CGSize(width: 1.12, height: 0.86)
            case .stretch: CGSize(width: 0.92, height: 1.1)
            }
        }
        var lift: CGFloat { self == .stretch ? -18 : 0 }
    }
}

/// Midas hiding behind whatever sits below this view: only his head shows above the edge, bobbing slowly.
/// Place it directly on top of a card so the card's top edge reads as his hiding spot.
struct MidasPeek: View {
    /// How much of Midas shows above the edge, as a fraction of his height.
    var showing: CGFloat = 0.42
    var height: CGFloat = 120
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bobbing = false

    var body: some View {
        let hawkHeight = height / showing
        LaurierHawkView(mood: .idle)
            .frame(height: hawkHeight)
            .offset(y: (hawkHeight - height) / 2 + (bobbing ? 8 : 0))
            .frame(height: height, alignment: .center)
            .clipped()
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { bobbing = true }
            }
            .accessibilityHidden(true)
    }
}

#Preview("Midas poses") {
    @Previewable @State var trigger = 0
    VStack(spacing: 24) {
        HStack {
            MidasView(pose: .tilt, trigger: trigger).frame(height: 120)
            MidasView(pose: .hop, trigger: trigger).frame(height: 120)
        }
        VStack(spacing: 0) {
            MidasPeek(height: 70)
            RoundedRectangle(cornerRadius: 20).fill(.white).frame(height: 90)
        }
        Button("Animate") { trigger += 1 }
    }
    .padding()
    .background(HawkstopColors.laurierPurple)
}
