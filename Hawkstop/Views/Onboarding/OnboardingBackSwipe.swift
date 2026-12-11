import SwiftUI

/// Drag a step to the right to go back, like a navigation stack's interactive pop: the step follows the finger and the
/// previous one slides in underneath. The drag lives here so each frame only moves the two pages, not the whole flow.
struct OnboardingBackSwipe<Current: View, Previous: View>: View {
    let isEnabled: Bool
    /// Steps whose content scrolls sideways only start a back drag from the leading edge.
    let edgeOnly: Bool
    let current: Current
    let previous: Previous
    let onBack: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var offset: CGFloat = 0
    @State private var tracking: Bool?
    @State private var isFinishing = false

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let progress = width > 0 ? min(1, offset / width) : 0
            ZStack {
                if tracking == true || isFinishing {
                    previous
                        .frame(width: width, height: geometry.size.height)
                        .offset(x: reduceMotion ? 0 : (offset - width) * 0.3)
                        .opacity(reduceMotion ? progress : 1)
                        .overlay { Color.black.opacity(reduceMotion ? 0 : 0.25 * (1 - progress)).allowsHitTesting(false) }
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                current
                    .frame(width: width, height: geometry.size.height)
                    .background(HawkstopColors.laurierPurple)
                    .shadow(color: .black.opacity(offset > 0 ? 0.35 : 0), radius: 16, x: -4)
                    .offset(x: reduceMotion ? 0 : offset)
                    .opacity(reduceMotion ? 1 - progress : 1)
            }
            .simultaneousGesture(drag(width: width), including: isEnabled && !isFinishing ? .all : .subviews)
        }
    }

    private func drag(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                if tracking == nil {
                    tracking = value.translation.width > 0
                        && abs(value.translation.width) > abs(value.translation.height) * 1.3
                        && (!edgeOnly || value.startLocation.x < 32)
                }
                guard tracking == true else { return }
                offset = max(0, value.translation.width)
            }
            .onEnded { value in
                guard tracking == true else { tracking = nil; return }
                let commit = value.translation.width > width * 0.35 || value.predictedEndTranslation.width > width * 0.7
                if commit {
                    isFinishing = true
                    tracking = nil
                    withAnimation(.easeOut(duration: 0.2)) { offset = width } completion: {
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            onBack()
                            offset = 0
                            isFinishing = false
                        }
                    }
                } else {
                    withAnimation(.spring(duration: 0.3)) { offset = 0 } completion: { tracking = nil }
                }
            }
    }
}
