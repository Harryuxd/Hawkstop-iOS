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
