import SwiftUI
import HawkstopKit

/// The event's poster at full size: pinch to zoom, drag to pan once zoomed, double-tap to zoom in or reset.
struct PosterViewer: View {
    let event: CampusEvent
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var settledScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var settledOffset: CGSize = .zero

    private static let maxScale: CGFloat = 5

    var body: some View {
        GeometryReader { geometry in
            poster(fitting: geometry.size)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .scaleEffect(scale)
                .offset(offset)
                .gesture(magnify.simultaneously(with: pan(in: geometry.size)))
                .onTapGesture(count: 2) { location in
                    withAnimation(.snappy) {
                        if scale > 1 { reset() } else {
                            scale = 2.5; settledScale = 2.5
                            let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
                            offset = clamped(CGSize(width: (center.x - location.x) * 1.5, height: (center.y - location.y) * 1.5), in: geometry.size)
                            settledOffset = offset
                        }
                    }
                }
                .accessibilityLabel("Poster for \(event.title)")
                .accessibilityZoomAction { action in
                    withAnimation(.snappy) {
                        scale = min(max(scale + (action.direction == .zoomIn ? 1 : -1), 1), Self.maxScale)
                        settledScale = scale
                        if scale == 1 { reset() }
                    }
                }
        }
        .padding(.horizontal, 8)
        .background { EventDetailBackdrop(event: event) }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Text(event.title).font(.brand(.headline)).foregroundStyle(.white).lineLimit(1)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 18, weight: .bold)).frame(width: 34, height: 38)
                }
                .hawkstopGlassButton(shape: .circle)
                .accessibilityLabel("Close poster")
            }
            .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 8)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder private func poster(fitting size: CGSize) -> some View {
        if let effect = event.liveShaderEffect {
            let side = min(size.width, size.height)
            MetalLiveShaderView(effect: effect).frame(width: side, height: side).clipShape(RoundedRectangle(cornerRadius: 24))
        } else if let url = event.remotePosterURL, url.isAnimatedPoster {
            AnimatedPosterImage(url: url, contentMode: .fit)
        } else {
            RemoteImage(url: event.remotePosterURL, maxPixelSize: 2400, contentMode: .fit) { PosterPlaceholder(event: event) }
        }
    }

    private var magnify: some Gesture {
        MagnifyGesture()
            .onChanged { value in scale = min(max(settledScale * value.magnification, 1), Self.maxScale) }
            .onEnded { _ in
                settledScale = scale
                if scale <= 1.01 { withAnimation(.snappy) { reset() } }
            }
    }

    private func pan(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: scale > 1 ? 0 : .infinity)
            .onChanged { value in
                guard scale > 1 else { return }
                offset = clamped(CGSize(width: settledOffset.width + value.translation.width,
                                        height: settledOffset.height + value.translation.height), in: size)
            }
            .onEnded { _ in settledOffset = offset }
    }

    /// Keeps the zoomed poster from being dragged past its own edges.
    private func clamped(_ proposed: CGSize, in size: CGSize) -> CGSize {
        let limitX = size.width * (scale - 1) / 2
        let limitY = size.height * (scale - 1) / 2
        return CGSize(width: min(max(proposed.width, -limitX), limitX), height: min(max(proposed.height, -limitY), limitY))
    }

    private func reset() {
        scale = 1; settledScale = 1; offset = .zero; settledOffset = .zero
    }
}
