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
        HStack(alignment: .top, spacing: 12) {
            SkeletonBlock(cornerRadius: 24).frame(width: 71, height: 71)
            VStack(alignment: .leading, spacing: 8) {
                SkeletonLine(height: 13)
                SkeletonLine(width: 160, height: 10)
                SkeletonLine(width: 110, height: 10)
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

/// Home's first load, laid out like the feed it becomes: a carousel of event cards, then the upcoming rows.
struct HomeFeedSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionTitle(width: 130)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(0..<3, id: \.self) { _ in HomeEventCardSkeleton() }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4).padding(.bottom, 28)
            }
            .scrollDisabled(true)
            sectionTitle(width: 170)
            VStack(spacing: 16) {
                ForEach(0..<3, id: \.self) { _ in HomeEventListRowSkeleton() }
            }
            .padding(.horizontal, 16).padding(.top, 4)
        }
        .accessibilityElement()
        .accessibilityLabel("Loading events")
    }

    private func sectionTitle(width: CGFloat) -> some View {
        SkeletonLine(width: width, height: 15)
            .frame(minHeight: 30, alignment: .leading)
            .padding(.horizontal, 16)
    }
}

/// Mirrors `HomeEventCard`: poster, title, organizer, place and time, then logo and "View details".
struct HomeEventCardSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SkeletonBlock(cornerRadius: 10)
                .frame(width: 218, height: 131)
                .padding([.top, .horizontal], 9)
            VStack(alignment: .leading, spacing: 0) {
                SkeletonLine(width: 170, height: 14)
                SkeletonLine(width: 120, height: 11).padding(.top, 9)
                SkeletonLine(width: 150, height: 11).padding(.top, 8)
                SkeletonLine(width: 110, height: 11).padding(.top, 8)
                Spacer(minLength: 0)
                HStack {
                    SkeletonBlock(cornerRadius: 14).frame(width: 28, height: 28)
                    Spacer(minLength: 8)
                    SkeletonLine(width: 70, height: 11)
                }
            }
            .padding(.top, 15).padding(.leading, 14).padding(.trailing, 13).padding(.bottom, 8)
        }
        .frame(width: 237, height: 289, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(HomeCardStyle.surface)
                .shadow(color: Color(hex: 0x505588).opacity(0.06), radius: 15, y: 8)
        }
        .accessibilityHidden(true)
    }
}

/// Mirrors `HomeEventListRow`, including its card surface.
struct HomeEventListRowSkeleton: View {
    var body: some View {
        HStack(spacing: 12) {
            SkeletonBlock(cornerRadius: 24).frame(width: 71, height: 71)
            VStack(alignment: .leading, spacing: 8) {
                SkeletonLine(height: 13).padding(.trailing, 28)
                SkeletonLine(width: 180, height: 10)
                SkeletonLine(width: 130, height: 10)
            }
        }
        .homeRowCardSurface()
        .accessibilityHidden(true)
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
        .scrollDisabled(true).frame(height: 436)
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
