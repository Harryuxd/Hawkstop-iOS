import SwiftUI
import UIKit
import HawkstopKit

/// Design exploration: three photo-card layouts for the Experiences tab, switched from a floating button.
enum BucketCardVariant: String, CaseIterable, Identifiable {
    case explore, feature, hybrid, classic
    var id: Self { self }
    var title: String {
        switch self {
        case .explore: "Explore"
        case .feature: "Feature"
        case .hybrid: "Hybrid"
        case .classic: "Classic list"
        }
    }
    var reference: String {
        switch self {
        case .explore: "Laurier-tinted mosaic, after Tinder Explore"
        case .feature: "Photo colour carousels, after Matter"
        case .hybrid: "Mosaic layout with photo colour cards"
        case .classic: "The original rows"
        }
    }
    var symbol: String {
        switch self {
        case .explore: "square.grid.2x2"
        case .feature: "photo.on.rectangle"
        case .hybrid: "rectangle.3.group.fill"
        case .classic: "list.bullet"
        }
    }
}

struct BucketVariantButton: View {
    @Binding var variant: BucketCardVariant
    var body: some View {
        Menu {
            Picker("Layout", selection: $variant) {
                ForEach(BucketCardVariant.allCases) { item in
                    Label { Text(item.title); Text(item.reference) } icon: { Image(faSymbol: item.symbol) }.tag(item)
                }
            }
        } label: {
            FASymbol(variant.symbol).font(.brand(.title3, weight: .semibold))
                .foregroundStyle(.black)
                .frame(width: 56, height: 56)
                .background(HawkstopColors.laurierGold, in: Circle())
                .shadow(color: .black.opacity(0.25), radius: 12, y: 6)
        }
        .menuOrder(.fixed)
        .accessibilityLabel("Bucket list layout, \(variant.title)")
        .accessibilityHint("Switch between Explore, Feature, Hybrid and Classic layouts")
        .sensoryFeedback(.selection, trigger: variant)
    }
}

// MARK: - Laurier tints

/// A Laurier brand colour as a duotone: `wash` replaces the photo's highlights, `deep` grounds the text.
struct LaurierTone {
    let wash: Color
    let deep: Color
}

extension BucketCategory {
    var laurierTone: LaurierTone {
        switch self {
        case .tradition: LaurierTone(wash: Color(hex: 0xF6C343), deep: Color(hex: 0x6B4700))
        case .athletics: LaurierTone(wash: Color(hex: 0xF26A6E), deep: Color(hex: 0x6E0E18))
        case .social: LaurierTone(wash: Color(hex: 0xC892DA), deep: Color(hex: 0x4A1D5E))
        case .academics: LaurierTone(wash: Color(hex: 0x8A6BD1), deep: Color(hex: 0x24004F))
        case .food: LaurierTone(wash: Color(hex: 0xF29C5A), deep: Color(hex: 0x6A3006))
        case .milestone: LaurierTone(wash: Color(hex: 0x5CC5EE), deep: Color(hex: 0x003F5E))
        }
    }
}

// MARK: - Photo colour

/// The vivid colour along a photo's lower edge, darkened enough to carry white text.
enum BucketPhotoColor {
    @MainActor private static var cache: [String: Color] = [:]

    @MainActor static func cached(_ asset: String) -> Color? { cache[asset] }

    @MainActor static func color(for asset: String) async -> Color? {
        if let cached = cache[asset] { return cached }
        guard let rgb = await Task.detached(priority: .utility, operation: { extract(asset) }).value else { return nil }
        let color = Color(.sRGB, red: rgb.0, green: rgb.1, blue: rgb.2)
        cache[asset] = color
        return color
    }

    private static func extract(_ asset: String) -> (Double, Double, Double)? {
        guard let image = UIImage(named: asset)?.cgImage,
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let side = 32
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }

        // Rows run top to bottom; the card's colour band meets the photo's lower 40%.
        var red = 0.0, green = 0.0, blue = 0.0, total = 0.0
        for row in Int(Double(side) * 0.6)..<side {
            for column in 0..<side {
                let index = (row * side + column) * 4
                let r = Double(pixels[index]) / 255, g = Double(pixels[index + 1]) / 255, b = Double(pixels[index + 2]) / 255
                let high = max(r, g, b), low = min(r, g, b)
                let saturation = high == 0 ? 0 : (high - low) / high
                let weight = 0.08 + saturation * saturation * high
                red += r * weight; green += g * weight; blue += b * weight; total += weight
            }
        }
        guard total > 0 else { return nil }

        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        UIColor(red: red / total, green: green / total, blue: blue / total, alpha: 1)
            .getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        saturation = saturation < 0.12 ? saturation : min(max(saturation * 1.2, 0.32), 0.78)
        brightness = min(max(brightness, 0.24), 0.42)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        UIColor(hue: hue, saturation: saturation, brightness: brightness, alpha: 1).getRed(&r, green: &g, blue: &b, alpha: &alpha)
        return (Double(r), Double(g), Double(b))
    }
}

/// Reads a photo's colour once it's extracted, starting from `placeholder`.
struct PhotoColorReader<Content: View>: View {
    let asset: String
    let placeholder: Color
    @ViewBuilder let content: (Color) -> Content
    @State private var color: Color?

    var body: some View {
        content(color ?? BucketPhotoColor.cached(asset) ?? placeholder)
            .task(id: asset) {
                guard color == nil, BucketPhotoColor.cached(asset) == nil else { return }
                let extracted = await BucketPhotoColor.color(for: asset)
                withAnimation(.easeOut(duration: 0.35)) { color = extracted }
            }
    }
}

// MARK: - Shared pieces

/// A photo that fills its container without pushing the layout wider.
struct BucketPhotoFill: View {
    let asset: String
    var body: some View {
        Color.clear
            .overlay { Image(asset).resizable().scaledToFill() }
            .clipped()
            .accessibilityHidden(true)
    }
}

/// Fades a blurred copy of `content` in from `start`, so text over the lower card reads against a soft field.
struct FeatherBlur<Content: View>: View {
    var radius: CGFloat = 22
    var start: CGFloat = 0.45
    var end: CGFloat = 0.85
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            content()
            content()
                .blur(radius: radius, opaque: true)
                .mask(LinearGradient(stops: [.init(color: .clear, location: start), .init(color: .black, location: end)],
                                     startPoint: .top, endPoint: .bottom))
        }
    }
}

/// The card's points badge, which doubles as the completion toggle.
struct BucketCompletionPill: View {
    let item: BucketItem
    var store: BucketListStore

    var body: some View {
        let completed = store.isCompleted(item)
        Button { store.toggleCompleted(item: item) } label: {
            HStack(spacing: 5) {
                FASymbol(completed ? "checkmark" : "circle").font(.openSans(size: 11, weight: .bold, relativeTo: .caption2))
                Text(completed ? "Done" : "\(item.points) pts")
            }
            .font(.openSans(size: 12, weight: .bold, relativeTo: .caption))
            .foregroundStyle(completed ? .black : .white)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background {
                if completed {
                    Capsule().fill(HawkstopColors.laurierGold)
                } else {
                    Capsule().fill(.black.opacity(0.22)).overlay(Capsule().strokeBorder(.white.opacity(0.9), lineWidth: 1))
                }
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel(completed ? "Mark \(item.title) as to do" : "Mark \(item.title) as experienced")
        .accessibilityValue(completed ? "Completed" : "To do, \(item.points) points")
        .sensoryFeedback(.selection, trigger: completed)
    }
}

extension View {
    /// Completion shortcuts shared by every photo card.
    func bucketCardInteractions(item: BucketItem, store: BucketListStore) -> some View {
        let completed = store.isCompleted(item)
        return contextMenu {
            Button(completed ? "Mark as to do" : "Mark as experienced", systemImage: completed ? "arrow.uturn.backward" : "checkmark.circle") {
                store.toggleCompleted(item: item)
            }
        }
        .accessibilityAction(named: completed ? "Mark as to do" : "Mark as experienced") { store.toggleCompleted(item: item) }
    }
}

// MARK: - Sections

struct BucketCardSection: Identifiable {
    let id: String
    let title: String
    let subtitle: String?
    let items: [BucketItem]
}

extension BucketListStore {
    /// Grouped by category while browsing in recommended order; a single list for searches, a chosen category and other sorts.
    var cardSections: [BucketCardSection] {
        let items = filteredItems
        let browsing = sortOption == .idAsc && selectedCategory == nil
            && searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard browsing else {
            let title = selectedCategory?.rawValue ?? (completionFilter == .all ? "All experiences" : completionFilter.rawValue)
            return [BucketCardSection(id: "all", title: title, subtitle: Self.count(items.count), items: items)]
        }
        return BucketCategory.allCases.compactMap { category in
            let categoryItems = items.filter { $0.category == category }
            guard !categoryItems.isEmpty else { return nil }
            return BucketCardSection(id: category.rawValue, title: category.rawValue, subtitle: Self.count(categoryItems.count), items: categoryItems)
        }
    }

    private static func count(_ n: Int) -> String { n == 1 ? "1 experience" : "\(n) experiences" }
}

/// One wide card, then up to two rows of two, repeating; a leftover single card goes wide.
enum BucketMosaic {
    struct Row: Identifiable {
        let items: [BucketItem]
        var id: Int { items[0].id }
        var isWide: Bool { items.count == 1 }
    }

    static func rows(_ items: [BucketItem], singleColumn: Bool) -> [Row] {
        if singleColumn { return items.map { Row(items: [$0]) } }
        var rows: [Row] = []
        var index = 0
        while index < items.count {
            rows.append(Row(items: [items[index]]))
            index += 1
            for _ in 0..<2 where index < items.count {
                let pair = Array(items[index..<min(index + 2, items.count)])
                rows.append(Row(items: pair))
                index += pair.count
            }
        }
        return rows
    }
}

struct BucketSectionHeader: View {
    let section: BucketCardSection
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(section.title)
                .font(.brand(.headline, weight: .bold))
                .foregroundStyle(HawkstopColors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            if let subtitle = section.subtitle {
                Text(subtitle)
                    .font(.brand(.subheadline))
                    .foregroundStyle(HawkstopColors.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct BucketCardsEmptyState: View {
    var store: BucketListStore
    var body: some View {
        ContentUnavailableView {
            Label("No experiences found", systemImage: "magnifyingglass")
        } description: {
            Text("Try another search or clear your filters.")
        } actions: {
            Button("Clear search and filters") { store.resetFilters() }
        }
        .padding(.top, 24)
    }
}
