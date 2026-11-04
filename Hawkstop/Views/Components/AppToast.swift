import SwiftUI
import HawkstopKit

/// A short confirmation shown at the bottom of whichever screen is on top.
struct AppToast: Identifiable, Equatable {
    let id = UUID()
    let message: String
    let symbol: String
}

private struct AppToastOverlay: ViewModifier {
    @Environment(EventStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var bottomPadding: CGFloat

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let toast = store.toast {
                ToastCapsule(toast: toast)
                    .padding(.bottom, bottomPadding)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    .task(id: toast.id) {
                        AccessibilityNotification.Announcement(toast.message).post()
                        try? await Task.sleep(for: .seconds(2))
                        store.dismissToast(toast)
                    }
                    .onTapGesture { store.dismissToast(toast) }
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.4, bounce: 0.25), value: store.toast)
    }
}

private struct ToastCapsule: View {
    let toast: AppToast
    var body: some View {
        let label = HStack(spacing: 8) {
            Image(systemName: toast.symbol).font(.system(size: 15, weight: .semibold))
            Text(toast.message).font(.brand(.subheadline, weight: .semibold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18).padding(.vertical, 12)

        if #available(iOS 26, *) {
            label.glassEffect(.regular.tint(HawkstopColors.laurierPurple.opacity(0.55)), in: .capsule)
        } else {
            label.background(HawkstopColors.laurierPurple.opacity(0.85), in: Capsule())
                .background(.ultraThinMaterial, in: Capsule())
        }
    }
}

extension View {
    /// `bottomPadding` keeps the toast clear of a tab bar or a floating action button.
    func appToast(bottomPadding: CGFloat = 96) -> some View {
        modifier(AppToastOverlay(bottomPadding: bottomPadding))
    }
}
