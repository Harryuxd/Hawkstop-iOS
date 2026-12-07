import SwiftUI
import HawkstopKit

/// The bucket-list experiences an event counts toward, under the event's tags. Each row opens the experience.
struct EventBucketItems: View {
    let items: [BucketItem]
    let open: (BucketItem) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 { Divider().overlay(.white.opacity(0.12)).padding(.leading, 64) }
                Button { open(item) } label: { row(item) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Counts toward your bucket list: \(item.title), \(item.points) points")
                    .accessibilityHint("Opens the experience")
            }
        }
        .detailSurface(cornerRadius: 22)
    }

    private func row(_ item: BucketItem) -> some View {
        HStack(spacing: 14) {
            FASymbol(item.sfIcon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(HawkstopColors.laurierGold)
                .frame(width: 36, height: 36)
                .background(HawkstopColors.laurierGold.opacity(0.16), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text("Counts toward your bucket list")
                    .font(.openSans(.caption, weight: .semibold)).foregroundStyle(.white.opacity(0.65))
                Text(item.title)
                    .font(.openSans(.subheadline, weight: .semibold)).foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            HStack(spacing: 4) {
                HawkCoin(size: 18)
                Text("\(item.points)").font(.openSans(.subheadline, weight: .bold)).foregroundStyle(.white)
            }
            FASymbol("chevron.right").font(.openSans(.caption2)).foregroundStyle(.white.opacity(0.4))
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
    }
}
