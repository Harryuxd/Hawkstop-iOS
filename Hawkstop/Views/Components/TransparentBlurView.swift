import SwiftUI
import UIKit

/// Adapted from the user-supplied TransparentBlur example by Balaji (June 21, 2023).
/// Keeps the visual effect transparent instead of adding the material's color wash.
struct TransparentBlurView: UIViewRepresentable {
    func makeUIView(context: Context) -> TransparentBlurSurface {
        TransparentBlurSurface()
    }

    func updateUIView(_ view: TransparentBlurSurface, context: Context) { }

    final class TransparentBlurSurface: UIVisualEffectView {
        init() {
            super.init(effect: UIBlurEffect(style: .systemUltraThinMaterial))
            backgroundColor = .clear
            isUserInteractionEnabled = false
            removeTintFilters()
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: TransparentBlurSurface, _) in
                view.setNeedsLayout()
            }
        }

        required init?(coder: NSCoder) { nil }

        override func layoutSubviews() {
            super.layoutSubviews()
            removeTintFilters()
        }

        private func removeTintFilters() {
            // Same transparent-filter treatment as the supplied example.
            if let backdrop = layer.sublayers?.first, !(backdrop.filters?.isEmpty ?? true) {
                backdrop.filters = []
            }
        }
    }
}

/// Blur tapers toward the sharp center. The hero's outer alpha mask then blends into its backdrop.
struct HeroEdgeBlur: View {
    let top: Bool

    var body: some View {
        TransparentBlurView()
            .padding(.horizontal, -24).padding(.vertical, -24)
            .blur(radius: top ? 16 : 22, opaque: false)
            .mask {
                LinearGradient(stops: [
                    .init(color: .white, location: 0),
                    .init(color: .white, location: top ? 0.22 : 0.35),
                    .init(color: .white.opacity(0.75), location: top ? 0.5 : 0.62),
                    .init(color: .clear, location: 1)
                ], startPoint: top ? .top : .bottom, endPoint: top ? .bottom : .top)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
