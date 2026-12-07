import SwiftUI

/// Stretchy, edge-blurred hero shared by event and bucket experience sheets.
/// Reads its offset from the parent's `"detail"` coordinate space.
struct DetailHeroArtwork<Artwork: View>: View {
    @Environment(\.eventSheet) private var sheet
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ViewBuilder let artwork: () -> Artwork

    var body: some View {
        GeometryReader { geometry in
            // Held at rest while the sheet moves: the live value wobbles a few points mid-drag and would resize the artwork.
            let offset = sheet.isMoving ? sheet.topInset : geometry.frame(in: .named("detail")).minY
            artwork()
                // The status bar overlap shrinks as the sheet is dragged down; respecting it would slide the artwork mid-drag.
                .ignoresSafeArea()
                .frame(width: geometry.size.width, height: 370 + (reduceMotion ? 0 : max(offset, 0)))
                .blur(radius: reduceMotion ? 0 : min(max(-offset * 0.08, 0), 30))
                .overlay(alignment: .top) {
                    if !reduceTransparency { HeroEdgeBlur(top: true).frame(height: 120) }
                }
                .overlay(alignment: .bottom) {
                    if !reduceTransparency { HeroEdgeBlur(top: false).frame(height: 190) }
                }
                // Contain both edge effects before feathering into the sheet backdrop.
                .clipped()
                .mask {
                    VStack(spacing: 0) {
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0),
                                .init(color: .white.opacity(0.6), location: 0.55),
                                .init(color: .white, location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 80)
                        Color.white
                        LinearGradient(
                            stops: [
                                .init(color: .white, location: 0),
                                .init(color: .white.opacity(0.65), location: 0.35),
                                .init(color: .white.opacity(0.2), location: 0.72),
                                .init(color: .clear, location: 0.96),
                                .init(color: .clear, location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 150)
                    }
                }
                .offset(y: reduceMotion ? 0 : -max(offset, 0))
        }
        .frame(height: 330)
    }
}

/// Back and Share over a detail sheet, with the title sliding in once the heading scrolls away.
struct DetailSheetToolbar<Share: View>: View {
    @Environment(\.eventSheet) private var sheet
    let title: String
    let showsTitle: Bool
    let closeLabel: String
    let close: () -> Void
    @ViewBuilder let share: () -> Share

    var body: some View {
        HawkstopGlassGroup {
            HStack {
                Button(action: close) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 28, height: 32)
                }
                .hawkstopGlassButton(shape: .circle)
                .accessibilityLabel(closeLabel)
                Spacer(minLength: 12)
                if showsTitle {
                    Text(title).font(.openSans(.headline, weight: .semibold)).foregroundStyle(.white)
                        .lineLimit(1)
                        .transition(.opacity.combined(with: .offset(y: 6)))
                        .accessibilityHidden(true)
                }
                Spacer(minLength: 12)
                share().hawkstopGlassButton()
            }
        }
        .padding(.horizontal, 20).padding(.top, max(sheet.topInset - 6, 8))
    }
}

struct DetailShareLabel: View {
    var body: some View {
        Label("Share", symbol: "square.and.arrow.up").font(.openSans(.subheadline, weight: .semibold)).frame(minHeight: 32)
    }
}

/// The sheet's own backdrop cut to the toolbar, so the bar reads as part of the sheet once content scrolls under it.
struct DetailBarBackdrop<Backdrop: View>: View {
    private static var overscan: CGFloat { 200 }
    let barBottom: CGFloat
    @ViewBuilder let backdrop: () -> Backdrop

    var body: some View {
        backdrop()
            .mask(alignment: .top) {
                // Reaches up past the safe area so nothing scrolls visibly behind the status bar.
                VStack(spacing: 0) {
                    Color.black.frame(height: Self.overscan + barBottom)
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 28)
                }
                .offset(y: -Self.overscan)
            }
    }
}

/// A thin strip along the leading edge that reads a sideways drag, like the system back swipe. Touches elsewhere
/// pass straight through, so rows that scroll sideways keep working.
struct EdgeSwipeStrip: View {
    let onChanged: (CGFloat) -> Void
    let onEnded: (_ translation: CGFloat, _ predicted: CGFloat) -> Void

    var body: some View {
        Color.clear
            .frame(width: 16)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 8, coordinateSpace: .global)
                    .onChanged { onChanged(max(0, $0.translation.width)) }
                    .onEnded { onEnded(max(0, $0.translation.width), $0.predictedEndTranslation.width) }
            )
            .accessibilityHidden(true)
    }

    static func commits(_ translation: CGFloat, _ predicted: CGFloat, width: CGFloat) -> Bool {
        translation > width * 0.33 || predicted > width * 0.6
    }
}

/// Drags a page that slid in over the event sheet back off to the trailing edge, then calls `back`.
struct EdgeSwipeBack: ViewModifier {
    var isEnabled = true
    let back: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var offset: CGFloat = 0
    @State private var width: CGFloat = 400

    func body(content: Content) -> some View {
        content
            .offset(x: offset)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .overlay(alignment: .leading) {
                if isEnabled {
                    EdgeSwipeStrip { offset = $0 } onEnded: { translation, predicted in
                        if EdgeSwipeStrip.commits(translation, predicted, width: width) {
                            // Left off-screen: the page is removed on `back`, so the offset is never reset.
                            withAnimation(.snappy(duration: reduceMotion ? 0 : 0.22, extraBounce: 0)) { offset = width } completion: { back() }
                        } else {
                            withAnimation(.snappy(duration: 0.25)) { offset = 0 }
                        }
                    }
                }
            }
    }
}

/// SwiftUI turns off UIKit's back swipe when a page hides its navigation bar. Placed on a stack's root page, this
/// turns it back on for every page pushed onto that stack.
struct BackSwipeEnabler: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController, UIGestureRecognizerDelegate {
        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            install()
        }
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            install()
        }
        private func install() {
            guard let pop = navigationController?.interactivePopGestureRecognizer else { return }
            pop.delegate = self
            pop.isEnabled = true
        }
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            (navigationController?.viewControllers.count ?? 0) > 1
        }
    }
}
