import SwiftUI

/// The Hawk coin that marks every points amount. Template-rendered, so it takes the surrounding foreground style.
struct HawkCoin: View {
    @ScaledMetric private var size: CGFloat

    init(size: CGFloat, relativeTo textStyle: Font.TextStyle = .body) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: textStyle)
    }

    var body: some View {
        Image("hawk-coin")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
