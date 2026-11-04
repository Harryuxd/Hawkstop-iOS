import SwiftUI
import HawkstopKit

/// Moving highlight for loading placeholders. Reduce Motion keeps a static fill.
private struct Shimmer: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = -1

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reduceMotion {
                    GeometryReader { geometry in
                        LinearGradient(colors: [.clear, .white.opacity(0.16), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geometry.size.width * 0.6)
                            .offset(x: phase * geometry.size.width * 1.6)
                    }
                    .mask(content)
                    .allowsHitTesting(false)
                }
            }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.25).repeatForever(autoreverses: false)) { phase = 1 }
            }
    }
}

extension View {
    func shimmering() -> some View { modifier(Shimmer()) }
}

struct SkeletonBlock: View {
    var cornerRadius: CGFloat = 6
    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius).fill(HawkstopColors.pillBackground)
            .shimmering()
            .accessibilityHidden(true)
    }
}

struct SkeletonLine: View {
    var width: CGFloat? = nil
    var height: CGFloat = 11
    var body: some View {
        SkeletonBlock(cornerRadius: height / 2).frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
}

/// Mirrors `EventRow` geometry so content doesn't jump when real rows replace it.
struct EventRowSkeleton: View {
    var horizontalInset: CGFloat = 20
    var body: some View {
        HStack(alignment: .top, spacing: 13) {
            SkeletonBlock(cornerRadius: 11).frame(width: 95, height: 95)
            VStack(alignment: .leading, spacing: 9) {
                SkeletonLine(width: 120, height: 9)
                SkeletonLine(height: 13)
                SkeletonLine(width: 140, height: 9)
                SkeletonLine(width: 170, height: 9)
                HStack(spacing: 5) { SkeletonBlock(cornerRadius: 8).frame(width: 84, height: 20); SkeletonBlock(cornerRadius: 8).frame(width: 64, height: 20) }
            }.padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .listRowSeparator(.hidden).listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 10, leading: horizontalInset, bottom: 10, trailing: horizontalInset))
        .accessibilityHidden(true)
    }
}

/// List placeholder with a single "Loading events" label for VoiceOver.
struct EventListSkeleton: View {
    var count = 5
    var body: some View {
        ForEach(0..<count, id: \.self) { _ in EventRowSkeleton() }
        Color.clear.frame(height: 1).listRowBackground(Color.clear).listRowSeparator(.hidden)
            .accessibilityElement().accessibilityLabel("Loading events")
    }
}

struct DiscoverGridSkeleton: View {
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 24) {
                ForEach(0..<2, id: \.self) { _ in
                    VStack(spacing: 12) {
                        ForEach(0..<3, id: \.self) { _ in
                            VStack(spacing: 10) {
                                EventRowSkeleton(horizontalInset: 0)
                                Divider().overlay(HawkstopColors.divider)
                            }
                        }
                    }.frame(width: 330)
                }
            }.padding(.vertical, 4)
        }
        .scrollDisabled(true).frame(height: 440)
        .accessibilityElement().accessibilityLabel("Loading events")
    }
}

/// Text placeholder for event descriptions while full details load.
struct ParagraphSkeleton: View {
    var lines = 4
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(0..<lines, id: \.self) { line in SkeletonLine(width: line == lines - 1 ? 180 : nil, height: 12) }
        }
        .accessibilityElement().accessibilityLabel("Loading event details")
    }
}
