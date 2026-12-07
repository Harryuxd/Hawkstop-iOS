import SwiftUI
import UIKit
import HawkstopKit

@MainActor
func dismissEditingKeyboard() {
    let resign = {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .forEach { $0.endEditing(true) }
    }
    resign()
    // Search stays first responder through the tap that presents the sheet, so resign again next turn.
    Task { @MainActor in resign() }
}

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
    /// True while the sheet follows a drag, springs back, or closes.
    var isMoving = false
    var topInset: CGFloat = 0
    var bottomInset: CGFloat = 0
    var onPull: @MainActor @Sendable (CGSize) -> Void = { _ in }
    var onRelease: @MainActor @Sendable (CGFloat, CGFloat, Bool) -> Void = { _, _, _ in }
    var close: @MainActor @Sendable () -> Void = {}
    /// A leading-edge swipe slides the whole sheet sideways; past a third of the width, or flicked, it closes.
    var onSwipe: @MainActor @Sendable (CGFloat) -> Void = { _ in }
    var onSwipeEnd: @MainActor @Sendable (CGFloat, CGFloat) -> Void = { _, _ in }
}

extension EnvironmentValues {
    @Entry var eventSheet = EventSheetContext()
    /// Inside the sheet's organizer navigation stack, where further pages push rather than open another stack.
    @Entry var inEventSheetStack = false
}

private struct EventDetailPresentation: ViewModifier {
    @Binding var item: CampusEvent?

    func body(content: Content) -> some View {
        content
            .accessibilityHidden(item != nil)
            .allowsHitTesting(item == nil)
            .fullScreenCover(item: $item) { event in
                FullScreenEventSheet {
                    EventDetailSheet(event: event)
                        .preferredColorScheme(.dark)
                        .environment(\.colorScheme, .dark)
                }
            }
    }
}

struct FullScreenEventSheet<SheetContent: View>: View {
    @ViewBuilder let sheetContent: () -> SheetContent
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(EventStore.self) private var store
    @Environment(VenueMapStore.self) private var maps
    @State private var offset: CGFloat = 0
    @State private var horizontalOffset: CGFloat = 0
    @State private var dimOpacity: CGFloat = 0.35
    @State private var settling = false
    @State private var closing = false
    @State private var dismissalProgress: CGFloat = 0
    /// Safe-area insets measured at rest. They shrink as the sheet slides away from the status bar, so reading them live would shift the content mid-drag.
    @State private var restingInsets: EdgeInsets?

    var body: some View {
        GeometryReader { geometry in
            let insets = restingInsets ?? geometry.safeAreaInsets
            let top = insets.top
            let bottom = insets.bottom
            let width = geometry.size.width
            let height = geometry.size.height + top + bottom
            let drag = EventSheetGeometry(pull: Double(offset), height: Double(height))
            let scale = reduceMotion ? 1 : CGFloat(drag.scale)
            let translation = reduceMotion ? offset : CGFloat(drag.translation)
            ZStack(alignment: .top) {
                Color.black.opacity(dimOpacity * Double(scale)).ignoresSafeArea()
                    .accessibilityHidden(true)
                // Hosted without safe areas: SwiftUI measures the status-bar overlap from the dragged position, so the
                // page would be re-inset on every frame. The sheet passes its resting insets in instead.
                SafeAreaFreeHost(content: AnyView(sheetContent()
                    .font(.brand(.body))
                    .tint(HawkstopColors.laurierGold)
                    .environment(store)
                    .environment(maps)
                    .environment(\.eventSheet, EventSheetContext(
                        isPresented: true,
                        canInteract: !settling && !closing && scenePhase == .active,
                        isMoving: offset > 0 || settling || closing,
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
                        close: { close(height: height) },
                        onSwipe: { x in
                            guard !settling, !closing, offset == 0 else { return }
                            horizontalOffset = x
                        },
                        onSwipeEnd: { translation, predicted in
                            guard !settling, !closing, offset == 0 else { return }
                            if EdgeSwipeStrip.commits(translation, predicted, width: width) {
                                closeSideways(width: width)
                            } else {
                                settling = true
                                withAnimation(.snappy(duration: reduceMotion ? 0 : 0.3, extraBounce: 0), completionCriteria: .removed) {
                                    horizontalOffset = 0
                                } completion: { settling = false }
                            }
                        }
                    ))))
                    .frame(width: width, height: height)
                    .clipShape(RoundedRectangle(cornerRadius: 56, style: .continuous))
                    .scaleEffect(scale, anchor: .top)
                    .offset(x: horizontalOffset, y: translation + dismissalProgress * height)
                    .accessibilityAction(.escape) { close(height: height) }
            }
            .frame(width: width, height: height, alignment: .top)
            .ignoresSafeArea()
            .onAppear {
                restingInsets = geometry.safeAreaInsets
                dismissEditingKeyboard()
            }
            .onChange(of: geometry.safeAreaInsets) { _, insets in
                if offset == 0, !closing, !settling { restingInsets = insets }
            }
        }
        .presentationBackground(.clear)
        .onChange(of: scenePhase) { _, _ in
            guard !closing else { return }
            offset = 0
            horizontalOffset = 0
            settling = false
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

    private func closeSideways(width: CGFloat) {
        guard !closing else { return }
        closing = true
        withAnimation(.snappy(duration: reduceMotion ? 0 : 0.25, extraBounce: 0), completionCriteria: .removed) {
            horizontalOffset = width
            dimOpacity = 0
        } completion: {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { dismiss() }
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

private struct SafeAreaFreeHost: UIViewControllerRepresentable {
    let content: AnyView

    func makeUIViewController(context: Context) -> UIHostingController<AnyView> {
        let controller = UIHostingController(rootView: content)
        controller.safeAreaRegions = []
        controller.view.backgroundColor = .clear
        return controller
    }

    func updateUIViewController(_ controller: UIHostingController<AnyView>, context: Context) {
        controller.rootView = content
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
        /// The scroll view's top inset when the pull began. UIKit shrinks the live value as the sheet slides away from the status bar.
        private var pinnedTop: CGFloat = 0
        private var holdingTop = false

        func attach(_ scrollView: UIScrollView) {
            guard scrollView !== self.scrollView else { return }
            detach()
            self.scrollView = scrollView
            // The sheet pads for the status bar itself. UIKit's automatic inset tracks the status bar overlap, which changes every frame while the sheet is dragged.
            scrollView.contentInsetAdjustmentBehavior = .never
            updateTopBounce()
            scrollView.panGestureRecognizer.addTarget(self, action: #selector(handlePan))
            observation = scrollView.observe(\.contentOffset) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.updateTopBounce()
                    // A drag that starts at the top hands over to the sheet without rubber-banding the page first.
                    guard self.pulling || self.holdingTop else { return }
                    self.pin()
                }
            }
        }

        func detach() {
            scrollView?.panGestureRecognizer.removeTarget(self, action: #selector(handlePan))
            observation = nil
            scrollView = nil
        }

        /// No rubber band at the top: pulling down there moves the sheet instead. Resetting a rubber band would
        /// update the page a frame before the sheet moves, which reads as a jump.
        private func updateTopBounce() {
            guard let scrollView else { return }
            let atTop = scrollView.contentOffset.y <= -scrollView.adjustedContentInset.top + 0.5
            let bounces = !(atTop && sheet.isPresented)
            if scrollView.bounces != bounces { scrollView.bounces = bounces }
        }

        private func pin() {
            guard let scrollView, !pinning else { return }
            let top = -pinnedTop
            guard pulling ? abs(scrollView.contentOffset.y - top) > 0.5 : scrollView.contentOffset.y < top - 0.5 else { return }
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
                pinnedTop = scrollView.adjustedContentInset.top
                startedAtTop = scrollView.contentOffset.y + pinnedTop <= 1
                holdingTop = startedAtTop && sheet.canInteract
                // The pan is recognised only after the page has already rubber-banded; hand that distance to the sheet
                // so the page keeps its place on screen instead of snapping back for a frame.
                let overscroll = max(0, -pinnedTop - scrollView.contentOffset.y)
                if holdingTop, overscroll > 0, translation > 0 {
                    pulling = true
                    baseline = translation - overscroll
                    pin()
                    pull = overscroll
                    sheet.onPull(CGSize(width: rawTranslation.x, height: pull))
                } else if holdingTop {
                    pin()
                }
            case .changed:
                guard sheet.canInteract else { return }
                let velocity = gesture.velocity(in: nil)
                if !pulling, startedAtTop, velocity.y > abs(velocity.x), translation > 0 {
                    pulling = true
                    baseline = max(0, translation - max(0, -pinnedTop - scrollView.contentOffset.y))
                }
                if holdingTop || pulling { pin() }
                guard pulling else { return }
                pull = max(0, translation - baseline)
                sheet.onPull(CGSize(width: rawTranslation.x, height: pull))
            case .ended, .cancelled, .failed:
                holdingTop = false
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
