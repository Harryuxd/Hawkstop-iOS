import SwiftUI
import HawkstopKit

/// The bucket-list experiences an event counts toward, under the event's tags. Each row opens the experience.
struct EventBucketItems: View {
    let items: [BucketItem]
    let open: (BucketItem) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 { Divider().overlay(.white.opacity(0.25)).padding(.leading, 64) }
                Button { open(item) } label: { row(item) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Counts toward your bucket list: \(item.title), \(item.points) points")
                    .accessibilityHint("Opens the experience")
            }
        }
        .background(HawkstopColors.olive, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func row(_ item: BucketItem) -> some View {
        HStack(spacing: 14) {
            Image("tab-bucket")
                .resizable()
                .renderingMode(.template)
                .scaledToFit()
                .frame(width: 18, height: 18)
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(.white.opacity(0.2), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("Counts toward your bucket list")
                    .font(.openSans(.caption, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                Text(item.title)
                    .font(.openSans(.subheadline, weight: .semibold)).foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
            HStack(spacing: 4) {
                HawkCoin(size: 18)
                Text("\(item.points)").font(.openSans(.subheadline, weight: .bold)).foregroundStyle(.white)
            }
            .fixedSize()
            FASymbol("chevron.right").font(.openSans(.caption2)).foregroundStyle(.white.opacity(0.7))
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
    }
}
