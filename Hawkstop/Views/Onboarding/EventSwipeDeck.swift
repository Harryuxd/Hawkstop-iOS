import SwiftUI
import HawkstopKit

/// Interests by swiping real upcoming events (variant B): right is interested, left skips.
struct EventSwipeDeck: View {
    let events: [CampusEvent]
    @Binding var position: Int
    let likedCount: Int
    let onSwipe: (CampusEvent, _ interested: Bool) -> Void

    @State private var drag: CGSize = .zero
    @State private var flying = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let threshold: CGFloat = 110

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                if position >= events.count {
                    VStack(spacing: 10) {
                        Image(systemName: "checkmark.seal.fill").font(.system(size: 44)).foregroundStyle(HawkstopColors.laurierGold)
                        Text("That’s the deck").font(.brand(size: 22, weight: .heavy))
                        Text(likedCount == 0 ? "No worries, Home still shows everything coming up." : "Your picks are in Saved and shape Home.")
                            .font(.appFont(size: 15, weight: .medium, relativeTo: .subheadline))
                            .foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ForEach(Array(events.enumerated().dropFirst(position).prefix(3).reversed()), id: \.element.id) { offset, event in
                        let depth = CGFloat(offset - position)
                        let isTop = offset == position
                        SwipeEventCard(event: event, verdict: isTop ? verdict : nil)
                            .scaleEffect(1 - depth * 0.05, anchor: .bottom)
                            .offset(y: depth * 14)
                            .offset(isTop ? drag : .zero)
                            .rotationEffect(.degrees(isTop ? Double(drag.width / 18) : 0), anchor: .bottom)
                            .allowsHitTesting(isTop)
                            .gesture(isTop ? dragGesture(event) : nil)
                            .accessibilityHidden(!isTop)
                            .accessibilityAction(named: "Interested") { decide(event, interested: true) }
                            .accessibilityAction(named: "Skip") { decide(event, interested: false) }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if position < events.count {
                HStack(spacing: 28) {
                    roundButton("xmark", label: "Skip", tint: .white) { decide(events[position], interested: false) }
                    Text("\(likedCount) saved").font(.appFont(size: 15, weight: .bold, relativeTo: .subheadline))
                        .foregroundStyle(.white.opacity(0.8)).monospacedDigit()
                        .frame(minWidth: 70)
                    roundButton("heart.fill", label: "Interested", tint: HawkstopColors.laurierGold) { decide(events[position], interested: true) }
                }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: position)
    }

    private var verdict: Bool? {
        if drag.width > 40 { return true }
        if drag.width < -40 { return false }
        return nil
    }

    private func dragGesture(_ event: CampusEvent) -> some Gesture {
        DragGesture()
            .onChanged { if !flying { drag = $0.translation } }
            .onEnded { value in
                let width = value.translation.width + (value.predictedEndTranslation.width - value.translation.width) * 0.3
                if abs(width) > Self.threshold {
                    decide(event, interested: width > 0)
                } else {
                    withAnimation(.spring(duration: 0.3, bounce: 0.35)) { drag = .zero }
                }
            }
    }

    private func decide(_ event: CampusEvent, interested: Bool) {
        guard !flying, position < events.count, events[position].id == event.id else { return }
        flying = true
        let finish = {
            onSwipe(event, interested)
            drag = .zero
            position += 1
            flying = false
        }
        if reduceMotion {
            finish()
        } else {
            withAnimation(.easeIn(duration: 0.22)) { drag = CGSize(width: interested ? 600 : -600, height: drag.height + 40) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { finish() }
        }
    }

    private func roundButton(_ symbol: String, label: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 24, weight: .bold))
                .foregroundStyle(HawkstopColors.laurierPurple)
                .frame(width: 64, height: 64)
                .background(tint, in: Circle())
                .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
        }
        .buttonStyle(OnboardingPressStyle())
        .accessibilityLabel(label)
    }
}

private struct SwipeEventCard: View {
    let event: CampusEvent
    /// Shows the stamp while the card is dragged: true for interested, false for skip.
    let verdict: Bool?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            EventPoster(event: event, maxPixelSize: 700)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 150, maxHeight: .infinity)
                .clipped()
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    FAIcon(event.category.faIcon, size: 11)
                    Text(event.category.rawValue)
                }
                    .font(.appFont(size: 12, weight: .bold, relativeTo: .caption))
                    .foregroundStyle(HawkstopColors.laurierPurple)
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(HawkstopColors.laurierGold.opacity(0.25), in: Capsule())
                Text(event.title).font(.brand(size: 20, weight: .heavy)).lineLimit(2)
                    .foregroundStyle(Color(hex: 0x1C1C1C))
                Text(event.startDate.formatted(.dateTime.weekday(.wide).month(.abbreviated).day().hour().minute()))
                    .font(.appFont(size: 14, weight: .semibold, relativeTo: .subheadline))
                    .foregroundStyle(Color(hex: 0x4A4A4A))
                Text(event.hostSummary).font(.appFont(size: 14, weight: .medium, relativeTo: .subheadline))
                    .foregroundStyle(Color(hex: 0x68645F)).lineLimit(1)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(alignment: .top) {
            if let verdict {
                Text(verdict ? "INTERESTED" : "SKIP")
                    .font(.brand(size: 22, weight: .heavy))
                    .foregroundStyle(verdict ? Color(hex: 0x1E9E5A) : HawkstopColors.laurierRed)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(verdict ? Color(hex: 0x1E9E5A) : HawkstopColors.laurierRed, lineWidth: 3) }
                    .background(.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 10))
                    .rotationEffect(.degrees(verdict ? -12 : 12))
                    .padding(.top, 24)
                    .frame(maxWidth: .infinity, alignment: verdict ? .leading : .trailing)
                    .padding(.horizontal, 22)
                    .transition(.opacity)
            }
        }
        .shadow(color: .black.opacity(0.3), radius: 18, y: 8)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Swipe right if you’re interested, left to skip, or use the actions.")
    }
}

/// Placeholder cards while the first feed loads.
struct SwipeDeckSkeleton: View {
    var body: some View {
        ZStack {
            ForEach(0..<3) { depth in
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(.white.opacity(0.12 - Double(depth) * 0.03))
                    .scaleEffect(1 - CGFloat(depth) * 0.05, anchor: .bottom)
                    .offset(y: CGFloat(depth) * 14)
                    .zIndex(Double(-depth))
            }
            VStack(spacing: 12) {
                ProgressView().tint(.white)
                Text("Finding events near you…").font(.appFont(size: 15, weight: .semibold, relativeTo: .subheadline))
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
        .accessibilityElement(children: .combine)
    }
}
