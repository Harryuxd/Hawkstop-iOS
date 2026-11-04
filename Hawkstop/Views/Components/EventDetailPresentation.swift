import SwiftUI
import UIKit
import HawkstopKit

extension View {
    func eventDetailSheet(item: Binding<CampusEvent?>) -> some View {
        modifier(EventDetailPresentation(item: item))
    }

    /// Attach inside the event's vertical scroll content so pulls can hand off at its top edge.
    func eventSheetScroll() -> some View {
        background(EventSheetScrollProbe().frame(width: 0, height: 0))
    }
}

struct EventSheetContext: Sendable {
    var isPresented = false
    var canInteract = false
    var topInset: CGFloat = 0
    var bottomInset: CGFloat = 0
    var onPull: @MainActor @Sendable (CGSize) -> Void = { _ in }
    var onRelease: @MainActor @Sendable (CGFloat, CGFloat, Bool) -> Void = { _, _, _ in }
    var close: @MainActor @Sendable () -> Void = {}
}

extension EnvironmentValues {
    @Entry var eventSheet = EventSheetContext()
}

private struct EventDetailPresentation: ViewModifier {
    @Binding var item: CampusEvent?

    func body(content: Content) -> some View {
        content
            .accessibilityHidden(item != nil)
            .allowsHitTesting(item == nil)
            .fullScreenCover(item: $item) { event in
                FullScreenEventSheet(event: event)
            }
    }
}

private struct FullScreenEventSheet: View {
    let event: CampusEvent
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var offset: CGFloat = 0
    @State private var horizontalOffset: CGFloat = 0
    @State private var dimOpacity: CGFloat = 0.35
    @State private var settling = false
    @State private var closing = false
    @State private var dismissalProgress: CGFloat = 0

    var body: some View {
        GeometryReader { geometry in
            let top = geometry.safeAreaInsets.top
            let bottom = geometry.safeAreaInsets.bottom
            let width = geometry.size.width
            let height = geometry.size.height + top + bottom
            let drag = EventSheetGeometry(pull: Double(offset), height: Double(height))
            let scale = reduceMotion ? 1 : CGFloat(drag.scale)
            let translation = reduceMotion ? offset : CGFloat(drag.translation)
            ZStack(alignment: .top) {
                Color.black.opacity(dimOpacity * Double(scale)).ignoresSafeArea()
                    .accessibilityHidden(true)
                EventDetailSheet(event: event)
                    .environment(\.eventSheet, EventSheetContext(
                        isPresented: true,
                        canInteract: !settling && !closing && scenePhase == .active,
                        topInset: top,
                        bottomInset: bottom,
                        onPull: { translation in
                            guard !settling, !closing else { return }
                            offset = min(max(translation.height, 0), height)
                            horizontalOffset = reduceMotion ? 0 : translation.width * 0.28
                        },
                        onRelease: { pull, velocity, cancelled in
                            release(pull: pull, velocity: velocity, height: height, cancelled: cancelled)
                        },
                        close: { close(height: height) }
                    ))
                    .frame(width: width, height: height)
                    .overlay(alignment: .top) {
                        Capsule().fill(.white.opacity(0.5)).frame(width: 36, height: 5)
                            .frame(width: 80, height: 20)
                            .contentShape(Rectangle())
                            .gesture(handleDrag(height: height))
                            .accessibilityLabel("Close event")
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction { close(height: height) }
                            .padding(.top, top)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 56, style: .continuous))
                    .scaleEffect(scale, anchor: .top)
                    .offset(x: horizontalOffset, y: translation + dismissalProgress * height)
                    .accessibilityAction(.escape) { close(height: height) }
            }
            .frame(width: width, height: height, alignment: .top)
            .ignoresSafeArea()
        }
        .presentationBackground(.clear)
        .onChange(of: scenePhase) { _, _ in
            guard !closing else { return }
            offset = 0
            horizontalOffset = 0
            settling = false
        }
    }

    private func handleDrag(height: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 5)
            .onChanged { value in
                guard !settling, !closing, value.translation.height > abs(value.translation.width) else { return }
                offset = min(max(value.translation.height, 0), height)
                horizontalOffset = reduceMotion ? 0 : value.translation.width * 0.25
            }
            .onEnded { value in
                release(pull: offset, velocity: (value.predictedEndTranslation.height - value.translation.height) * 5,
                        height: height, cancelled: false)
            }
    }

    private func release(pull: CGFloat, velocity: CGFloat, height: CGFloat, cancelled: Bool) {
        guard !settling, !closing else { return }
        // Same distance/velocity projection as the supplied Full-Screen-Sheet example.
        let projected = min(max(pull, 0), height) + min(max(velocity / 5, 0), height / 2)
        if !cancelled, projected > height / 2 {
            close(height: height)
        } else {
            settling = true
            withAnimation(.snappy(duration: reduceMotion ? 0 : 0.3, extraBounce: 0), completionCriteria: .removed) {
                offset = 0
                horizontalOffset = 0
            } completion: { settling = false }
        }
    }

    private func close(height: CGFloat) {
        guard !closing else { return }
        closing = true
        withAnimation(.snappy(duration: reduceMotion ? 0 : 0.3, extraBounce: 0), completionCriteria: .removed) {
            dismissalProgress = 1
            horizontalOffset = 0
            dimOpacity = 0
        } completion: {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { dismiss() }
        }
    }
}

private struct EventSheetScrollProbe: UIViewRepresentable {
    @Environment(\.eventSheet) private var sheet

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.isUserInteractionEnabled = false
        let coordinator = context.coordinator
        view.onScrollView = { [weak coordinator] in coordinator?.attach($0) }
        return view
    }
    func updateUIView(_ view: ProbeView, context: Context) { context.coordinator.sheet = sheet }
    static func dismantleUIView(_ view: ProbeView, coordinator: Coordinator) { coordinator.detach() }

    final class ProbeView: UIView {
        var onScrollView: ((UIScrollView) -> Void)?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            var ancestor = superview
            while let view = ancestor {
                if let scrollView = view as? UIScrollView { onScrollView?(scrollView); return }
                ancestor = view.superview
            }
        }
    }

    @MainActor final class Coordinator: NSObject {
        var sheet = EventSheetContext()
        private weak var scrollView: UIScrollView?
        private var observation: NSKeyValueObservation?
        private var pulling = false
        private var pinning = false
        private var baseline: CGFloat = 0
        private var pull: CGFloat = 0
        private var startedAtTop = false

        func attach(_ scrollView: UIScrollView) {
            guard scrollView !== self.scrollView else { return }
            detach()
            self.scrollView = scrollView
            scrollView.panGestureRecognizer.addTarget(self, action: #selector(handlePan))
            observation = scrollView.observe(\.contentOffset) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    guard let self, self.pulling else { return }
                    self.pin()
                }
            }
        }

        func detach() {
            scrollView?.panGestureRecognizer.removeTarget(self, action: #selector(handlePan))
            observation = nil
            scrollView = nil
        }

        private func pin() {
            guard let scrollView, !pinning else { return }
            let top = -scrollView.adjustedContentInset.top
            guard abs(scrollView.contentOffset.y - top) > 0.5 else { return }
            pinning = true
            scrollView.contentOffset.y = top
            pinning = false
        }

        @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
            guard let scrollView, sheet.isPresented else { return }
            let rawTranslation = gesture.translation(in: nil)
            let translation = rawTranslation.y
            switch gesture.state {
            case .began:
                pulling = false
                pull = 0
                baseline = 0
                startedAtTop = scrollView.contentOffset.y + scrollView.adjustedContentInset.top <= 1
            case .changed:
                guard sheet.canInteract else { return }
                let velocity = gesture.velocity(in: nil)
                if !pulling, startedAtTop, velocity.y > abs(velocity.x), translation > 0 {
                    pulling = true
                    baseline = max(0, translation - max(0, -scrollView.adjustedContentInset.top - scrollView.contentOffset.y))
                }
                guard pulling else { return }
                pin()
                pull = max(0, translation - baseline)
                sheet.onPull(CGSize(width: rawTranslation.x, height: pull))
            case .ended, .cancelled, .failed:
                guard pulling else { return }
                pulling = false
                pin()
                sheet.onRelease(pull, gesture.velocity(in: nil).y, gesture.state != .ended)
                pull = 0
            default: break
            }
        }
    }
}
