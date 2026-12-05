import SwiftUI

/// Single-line text capped at `maxWidth` that fades out its trailing edge instead of
/// truncating with an ellipsis. Text that fits renders untouched.
struct FadingOverflowText: View {
    let text: String
    @ScaledMetric(relativeTo: .subheadline) private var maxWidth: CGFloat = 180
    @ScaledMetric(relativeTo: .subheadline) private var fadeWidth: CGFloat = 24
    @State private var textWidth: CGFloat = 0

    /// Dynamic Type growth is capped so the pill still leaves room for the screen title.
    private let maxWidthCap: CGFloat = 240

    init(_ text: String, maxWidth: CGFloat = 180) {
        self.text = text
        _maxWidth = ScaledMetric(wrappedValue: maxWidth, relativeTo: .subheadline)
    }

    private var limit: CGFloat { min(maxWidth, maxWidthCap) }
    private var overflows: Bool { textWidth > limit + 0.5 }

    var body: some View {
        Text(text)
            .lineLimit(1)
            .fixedSize()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { textWidth = $0 }
            .frame(width: overflows ? limit : nil, alignment: .leading)
            .clipped()
            .mask {
                if overflows {
                    HStack(spacing: 0) {
                        Rectangle()
                        LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: fadeWidth)
                    }
                } else {
                    Rectangle()
                }
            }
    }
}
