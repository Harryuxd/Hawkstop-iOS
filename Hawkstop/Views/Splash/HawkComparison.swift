#if DEBUG
import SwiftUI

/// Launch with -CompareHawkReveals to replay the four entrances together.
struct HawkComparison: View {
    @State private var take = Date.now

    var body: some View {
        GeometryReader { proxy in
            let width = (proxy.size.width - 30) / 2
            let height = (proxy.size.height - 110) / 2
            let scale = width / 390
            VStack(spacing: 12) {
                ForEach(0..<2) { row in
                    HStack(spacing: 10) {
                        ForEach(0..<2) { column in
                            let reveal = HawkReveal.allCases[row * 2 + column]
                            VStack(spacing: 5) {
                                SplashView(reveal: reveal, previewStart: take, onFinished: {})
                                    .frame(width: 390, height: height / scale)
                                    .scaleEffect(scale)
                                    .frame(width: width, height: height)
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                                    .allowsHitTesting(false)
                                Text(reveal.rawValue).font(.headline)
                            }
                        }
                    }
                }
                Button("Replay all", systemImage: "arrow.clockwise") { take = .now }
                    .buttonStyle(.borderedProminent)
                    .tint(HawkstopColors.laurierGold)
                    .foregroundStyle(.black)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.black)
        .preferredColorScheme(.dark)
    }
}

#Preview { HawkComparison() }
#endif
