import SwiftUI
import HawkstopKit

/// A short confirmation that drops in at the top of whichever screen is on top.
struct AppToast: Identifiable, Equatable {
    let id = UUID()
    let message: String
    let symbol: String
}

private struct AppToastOverlay: ViewModifier {
    @Environment(EventStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var topPadding: CGFloat

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let toast = store.toast {
                ToastCapsule(toast: toast)
                    .padding(.top, topPadding)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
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
        .foregroundStyle(HawkstopColors.laurierPurple)
        .padding(.horizontal, 18).padding(.vertical, 12)

        Group {
            if #available(iOS 26, *) {
                label.glassEffect(.regular.tint(HawkstopColors.laurierGold), in: .capsule)
            } else {
                label.background(HawkstopColors.laurierGold, in: Capsule())
            }
        }
        .shadow(color: .black.opacity(0.25), radius: 16, y: 6)
    }
}

extension View {
    /// `topPadding` keeps the toast clear of a screen's own top bar.
    func appToast(topPadding: CGFloat = 8) -> some View {
        modifier(AppToastOverlay(topPadding: topPadding))
    }
}
