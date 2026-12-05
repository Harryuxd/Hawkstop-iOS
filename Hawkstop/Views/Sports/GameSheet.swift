import SwiftUI
import UIKit
import HawkstopKit

/// One page in the game sheet: a league game with U SPORTS data, or a Laurier fixture the league feed doesn't cover.
enum GameCardItem: Identifiable, Hashable {
    case league(GameRoute)
    case laurier(SportsFixture, SportsRecord?)

    var id: String {
        switch self {
        case .league(let route): "u-" + route.game.id
        case .laurier(let fixture, _): "f-" + fixture.id
        }
    }

    var start: Date {
        switch self {
        case .league(let route): route.game.start
        case .laurier(let fixture, _): fixture.start
        }
    }
}

struct GamePager: Identifiable {
    let items: [GameCardItem]
    let start: String
    var id: String { start }
}

// MARK: - Sheet model

/// Card vs. expanded mode and the live pull-down distance for the presented game sheet.
@MainActor @Observable final class GameSheetModel {
    var isExpanded = false
    var isHeaderRevealed = false
    /// Finger distance past the card's top edge, in points.
    var pull: CGFloat = 0
    /// Set only on transitions so the pager doesn't re-render on every finger move.
    private(set) var isPulling = false

    func track(pull: CGFloat) {
        self.pull = pull
        let pulling = pull > 0
        if pulling != isPulling { isPulling = pulling }
    }

    func stageChanged(_ stage: CardScrollStage) {
        let revealed = stage == .pastHeader
        if revealed != isHeaderRevealed {
            withAnimation(.easeInOut(duration: 0.2)) { isHeaderRevealed = revealed }
        }
        if stage >= .scrolled, !isExpanded {
            withAnimation(.spring(duration: 0.4, bounce: 0.08)) { isExpanded = true }
        }
    }

    func collapse() {
        withAnimation(.spring(duration: 0.4, bounce: 0.08)) {
            isExpanded = false
            isHeaderRevealed = false
            pull = 0
        }
        if isPulling { isPulling = false }
    }

    /// `velocity` is in points per second, positive downward.
    func release(pull: CGFloat, velocity: CGFloat, dismiss: DismissAction) {
        if isPulling { isPulling = false }
        if isExpanded {
            if pull > 60 || (velocity > 700 && pull > 8) { collapse(); return }
        } else if Self.shouldDismiss(pull: pull, velocity: velocity) {
            dismiss()
            return
        }
        withAnimation(.spring(duration: 0.35, bounce: 0.15)) { self.pull = 0 }
    }

    /// Apple Sports' overscroll/velocity table (`SportsUI` `0x29f20`, velocity in pt/ms), plus a distance fallback.
    static func shouldDismiss(pull: CGFloat, velocity: CGFloat) -> Bool {
        let v = velocity / 1000
        if pull > 120 { return v > -0.2 }
        if pull <= 10 { return v >= 1.0 }
        if pull < 20 { return v >= 0.7 }
        if pull < 50 { return v >= 0.6 }
        return v > 0.05
    }
}

// MARK: - Card scroll probe (`SportsUI.CardScrollMomentumCanceler` + `ScrollViewInterceptor`)

/// Watches the card's `UIScrollView`: reports scroll stage, and takes over pulls past the top edge so the
/// whole card follows the finger 1:1 (content stays pinned instead of rubber-banding).
@MainActor final class CardScrollCoordinator: NSObject {
    private weak var scrollView: UIScrollView?
    private var observation: NSKeyValueObservation?
    private var card = GameCardContext()
    private var stage = CardScrollStage.top
    private var isPulling = false
    private var isClamping = false
    private var baseline: CGFloat = 0
    private var pull: CGFloat = 0

    func attach(_ scrollView: UIScrollView) {
        guard scrollView !== self.scrollView else { return }
        self.scrollView?.panGestureRecognizer.removeTarget(self, action: #selector(handlePan))
        self.scrollView = scrollView
        scrollView.panGestureRecognizer.addTarget(self, action: #selector(handlePan))
        observation = scrollView.observe(\.contentOffset) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.offsetChanged() }
        }
    }

    func update(_ card: GameCardContext) {
        let wasCurrent = self.card.isCurrent
        self.card = card
        guard let scrollView else { return }
        if wasCurrent && !card.isCurrent {
            scrollView.setContentOffset(CGPoint(x: 0, y: top(scrollView)), animated: false)
        } else if card.isPaging && scrollView.isDecelerating {
            scrollView.setContentOffset(scrollView.contentOffset, animated: false)
        }
    }

    private func top(_ scrollView: UIScrollView) -> CGFloat { -scrollView.adjustedContentInset.top }

    /// Setting `contentOffset` re-fires KVO, and UIKit pixel-rounds the value, so it can land just under `top` forever.
    private func pin(_ scrollView: UIScrollView, to top: CGFloat) {
        guard scrollView.contentOffset.y < top - 0.5 else { return }
        isClamping = true
        scrollView.contentOffset.y = top
        isClamping = false
    }

    private func offsetChanged() {
        guard let scrollView, !isClamping else { return }
        let top = top(scrollView)
        if isPulling {
            pin(scrollView, to: top)
            return
        }
        let next = CardScrollStage(offset: scrollView.contentOffset.y - top)
        guard next != stage else { return }
        stage = next
        if card.isCurrent { card.onStage(next) }
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard let scrollView, card.isCurrent else { return }
        let top = top(scrollView)
        let translation = gesture.translation(in: nil).y
        switch gesture.state {
        case .began:
            isPulling = false
            pull = 0
        case .changed:
            if !isPulling, scrollView.contentOffset.y <= top + 0.5, gesture.velocity(in: nil).y > 0 {
                isPulling = true
                baseline = translation - max(0, top - scrollView.contentOffset.y)
            }
            guard isPulling else { return }
            pin(scrollView, to: top)
            pull = max(0, translation - baseline)
            card.onPull(pull)
            if translation < baseline - 1 { isPulling = false }
        case .ended, .cancelled, .failed:
            guard isPulling else { return }
            isPulling = false
            scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: top), animated: false)
            card.onRelease(pull, gesture.state == .ended ? gesture.velocity(in: nil).y : 0)
            pull = 0
        default:
            break
        }
    }
}

private struct CardScrollProbe: UIViewRepresentable {
    @Environment(\.gameCard) private var card

    func makeCoordinator() -> CardScrollCoordinator { CardScrollCoordinator() }

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.isUserInteractionEnabled = false
        let coordinator = context.coordinator
        view.onScrollView = { [weak coordinator] in coordinator?.attach($0) }
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) {
        context.coordinator.update(card)
    }

    final class ProbeView: UIView {
        var onScrollView: ((UIScrollView) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            var current = superview
            while let view = current {
                if let scrollView = view as? UIScrollView {
                    onScrollView?(scrollView)
                    return
                }
                current = view.superview
            }
        }
    }
}

// MARK: - Environment

struct GameCardContext: Sendable {
    var isCurrent = false
    var isExpanded = false
    var isHeaderRevealed = false
    var isPaging = false
    var topInset: CGFloat = 0
    var onStage: @MainActor @Sendable (CardScrollStage) -> Void = { _ in }
    var onPull: @MainActor @Sendable (CGFloat) -> Void = { _ in }
    var onRelease: @MainActor @Sendable (CGFloat, CGFloat) -> Void = { _, _ in }
    var onCollapse: @MainActor @Sendable () -> Void = {}
}

enum CardScrollStage: Int, Comparable, Sendable {
    case top, nudged, scrolled, pastHeader
    init(offset y: CGFloat) {
        self = y < 4 ? .top : y < 28 ? .nudged : y < 168 ? .scrolled : .pastHeader
    }
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

extension EnvironmentValues {
    @Entry var gameCard = GameCardContext()
}

extension View {
    /// Apply to the content *inside* a game card's vertical `ScrollView` so the probe can find its `UIScrollView`.
    func gameCardScroll() -> some View {
        background(CardScrollProbe().frame(width: 0, height: 0))
    }
}

// MARK: - GamePagerSheet (`DetailsCardSetView` + `CardStack` + `DimmedPresentationBackground`)

struct GamePagerSheet: View {
    let pager: GamePager
    let open: (CampusEvent) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selection: String?
    @State private var model = GameSheetModel()
    @State private var isPaging = false

    init(pager: GamePager, open: @escaping (CampusEvent) -> Void) {
        self.pager = pager
        self.open = open
        _selection = State(initialValue: pager.start)
    }

    var body: some View {
        let current = pager.items.first { $0.id == selection } ?? pager.items.first
        let expanded = model.isExpanded
        GeometryReader { proxy in
            let top = proxy.safeAreaInsets.top
            ZStack(alignment: .top) {
                PullDim(model: model)
                    .onTapGesture { dismiss() }
                    .accessibilityHidden(true)
                VStack(spacing: 0) {
                    forehead(current, top: top)
                        .frame(height: expanded ? 0 : top + 44, alignment: .bottom)
                        .opacity(expanded ? 0 : 1)
                        .clipped()
                    pages(top: top, width: proxy.size.width, expanded: expanded)
                }
            }
            .ignoresSafeArea()
        }
        .environment(\.colorScheme, .dark)
        .presentationBackground(.clear)
        .accessibilityAction(.escape) { dismiss() }
        .onChange(of: selection) { model.collapse() }
    }

    private func forehead(_ current: GameCardItem?, top: CGFloat) -> some View {
        Text(current.map { SportsBoard.relativeDay(USportsStore.day($0.start)) } ?? "")
            .font(.brand(.subheadline, weight: .semibold))
            .foregroundStyle(.white)
            .contentTransition(.opacity)
            .animation(.easeInOut(duration: 0.2), value: current?.id)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
            .gesture(foreheadDrag)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint("Swipe down to close")
    }

    /// Slots never change size, so expanding can't knock the scroll position off a page; the expanded card
    /// overflows its slot by the inset on each side instead.
    private func pages(top: CGFloat, width: CGFloat, expanded: Bool) -> some View {
        let inset: CGFloat = 22
        // `scrollPosition(id:)` ignores its initial value in a lazy stack, so the pager would open on the first
        // card while `selection` still named the tapped game. Every slot is the same width, so this unit anchor
        // lands exactly on the tapped page; the reader below re-centres it once the stack has laid out.
        let index = pager.items.firstIndex { $0.id == pager.start } ?? 0
        let anchor = UnitPoint(x: pager.items.count > 1 ? CGFloat(index) / CGFloat(pager.items.count - 1) : 0, y: 0.5)
        return ScrollViewReader { reader in ScrollView(.horizontal) {
            LazyHStack(spacing: 12) {
                ForEach(pager.items) { item in
                    let cardExpanded = expanded && item.id == selection
                    Color.clear
                        .frame(width: width - inset * 2)
                        .overlay {
                            card(item, top: top, expanded: expanded, width: cardExpanded ? width : width - inset * 2)
                        }
                        .id(item.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
        .contentMargins(.horizontal, inset, for: .scrollContent)
        .defaultScrollAnchor(anchor)
        .scrollPosition(id: $selection, anchor: .center)
        .scrollIndicators(.hidden)
        .scrollDisabled(expanded || model.isPulling)
        .modifier(PagingPhase(isPaging: $isPaging))
        .sensoryFeedback(.selection, trigger: selection)
        .task {
            await Task.yield()
            reader.scrollTo(pager.start, anchor: .center)
            selection = pager.start
        }
        }
    }

    private func card(_ item: GameCardItem, top: CGFloat, expanded: Bool, width: CGFloat) -> some View {
        let isCurrent = item.id == selection
        let cardExpanded = isCurrent && expanded
        let radius: CGFloat = cardExpanded ? 0 : 34
        let shape = UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius, style: .continuous)
        let model = model
        let dismiss = dismiss
        let context = GameCardContext(
            isCurrent: isCurrent,
            isExpanded: cardExpanded,
            isHeaderRevealed: cardExpanded && model.isHeaderRevealed,
            isPaging: isPaging,
            topInset: cardExpanded ? top : 0,
            onStage: { model.stageChanged($0) },
            onPull: { model.track(pull: $0) },
            onRelease: { model.release(pull: $0, velocity: $1, dismiss: dismiss) },
            onCollapse: { model.collapse() }
        )
        return PullOffset(model: model, isActive: isCurrent) {
            Group {
                switch item {
                case .league(let route):
                    GameDetailView(route: route, style: .scoreboard, open: openEvent)
                case .laurier(let fixture, let record):
                    FixturePage(fixture: fixture, record: record, open: openEvent)
                }
            }
            .environment(\.gameCard, context)
            .frame(width: width)
            .clipShape(shape)
            .overlay(shape.stroke(.white.opacity(cardExpanded ? 0 : 0.12), lineWidth: 1))
        }
        .opacity(expanded && !isCurrent ? 0 : 1)
    }

    private var foreheadDrag: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { model.track(pull: max(0, $0.translation.height)) }
            .onEnded { model.release(pull: max(0, $0.translation.height), velocity: $0.velocity.height, dismiss: dismiss) }
    }

    private func openEvent(_ event: CampusEvent) {
        dismiss()
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            open(event)
        }
    }
}

/// Moves only the card being pulled. Reads `pull` in its own body so finger tracking doesn't re-render the pager.
private struct PullOffset<Content: View>: View {
    let model: GameSheetModel
    let isActive: Bool
    @ViewBuilder let content: Content
    var body: some View {
        content.offset(y: isActive ? (model.isExpanded ? model.pull * 0.4 : model.pull) : 0)
    }
}

private struct PullDim: View {
    let model: GameSheetModel
    var body: some View {
        Color.black.opacity(model.isExpanded ? 0.85 : max(0.25, 0.85 - Double(model.pull) / 500))
    }
}

private struct PagingPhase: ViewModifier {
    @Binding var isPaging: Bool

    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.onScrollPhaseChange { _, phase in isPaging = phase.isScrolling }
        } else {
            content
        }
    }
}

// MARK: - TeamSplitBackground (`SportsBackground.BackgroundView` + `SportsUI.BackgroundGradient` WCAG guard)

/// Away colour on the left, home colour on the right, carried the full height of the card with a light darkening toward the bottom.
struct TeamSplitBackground: View {
    let away: Color
    let home: Color

    /// Apple Sports `BackgroundView.backgroundSolidColor` (`0x4994`): sRGB (0.18, 0.19, 0.20, 1.0) = `#2E3033`.
    static let cardBaseColor = Color(.sRGB, red: 0.18, green: 0.19, blue: 0.20, opacity: 1.0)

    /// Apple Sports `SportsUI.BackgroundGradient` (`0x39d540`): if WCAG contrast against black is `< 1.75`,
    /// blend `0.5` with `UIColor.systemGray3` so very dark team colours remain visible.
    private static func contrastSafe(_ color: Color) -> Color {
        let ui = UIColor(color)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard ui.getRed(&r, green: &g, blue: &b, alpha: &a) else { return color }
        func lin(_ c: CGFloat) -> CGFloat {
            c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        let lum = 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
        let contrast = (lum + 0.05) / 0.05
        guard contrast < 1.75 else { return color }
        var gr: CGFloat = 0, gg: CGFloat = 0, gb: CGFloat = 0, ga: CGFloat = 0
        UIColor.systemGray3.getRed(&gr, green: &gg, blue: &gb, alpha: &ga)
        return Color(.sRGB, red: Double((r + gr) * 0.5), green: Double((g + gg) * 0.5), blue: Double((b + gb) * 0.5), opacity: 1.0)
    }

    var body: some View {
        let safeAway = Self.contrastSafe(away)
        let safeHome = Self.contrastSafe(home)
        ZStack(alignment: .top) {
            Self.cardBaseColor
            LinearGradient(
                stops: [
                    .init(color: safeAway, location: 0.0),
                    .init(color: safeAway, location: 0.32),
                    .init(color: safeHome, location: 0.68),
                    .init(color: safeHome, location: 1.0),
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .brightness(-0.06)
            .contrast(1.25)
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: .black.opacity(0.2), location: 0.5),
                    .init(color: .black.opacity(0.35), location: 1.0),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }
}

struct FollowTeamButton: View {
    @Environment(EventStore.self) private var store
    let organizer: Organizer
    var body: some View {
        let following = store.followedIDs.contains(organizer.id)
        Button { store.toggleFollow(organizer) } label: {
            Label(following ? "Following" : "Follow", symbol: following ? "checkmark.circle.fill" : "plus.circle")
                .font(.brand(.subheadline, weight: .semibold)).padding(.horizontal, 6)
        }
        .hawkstopGlassButton()
        .sensoryFeedback(.selection, trigger: following)
        .accessibilityHint(following ? "Removes \(organizer.name) from My Teams" : "Adds \(organizer.name) to My Teams")
    }
}

struct BuyTicketsButton: View {
    let url: URL
    @Environment(\.openURL) private var openURL
    var body: some View {
        Button { openURL(url) } label: {
            HStack(spacing: 6) {
                Text("Purchase Tickets")
                FASymbol("arrow.up.right").font(.brand(.caption, weight: .bold))
            }
            .font(.brand(.subheadline, weight: .semibold)).padding(.horizontal, 6)
        }
        .hawkstopGlassButton()
        .accessibilityHint("Opens the ticket site")
    }
}

/// Text tabs with a sliding underline under the selected one.
struct UnderlineTabs: View {
    let titles: [String]
    @Binding var selection: Int
    @Namespace private var underline

    var body: some View {
        HStack(spacing: 0) {
            ForEach(titles.indices, id: \.self) { index in
                let selected = index == selection
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selection = index }
                } label: {
                    VStack(spacing: 8) {
                        Text(titles[index])
                            .font(.brand(.subheadline, weight: .semibold))
                            .foregroundStyle(Color.primary.opacity(selected ? 1 : 0.5))
                            .lineLimit(1).minimumScaleFactor(0.8)
                        ZStack {
                            Rectangle().fill(.clear).frame(height: 2)
                            if selected {
                                Capsule().fill(Color.primary).frame(height: 2)
                                    .matchedGeometryEffect(id: "underline", in: underline)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 0.5) }
        .sensoryFeedback(.selection, trigger: selection)
    }
}

struct GameShareButton: View {
    let url: URL
    var body: some View {
        ShareLink(item: url) {
            FASymbol("square.and.arrow.up").font(.brand(.body, weight: .semibold)).frame(width: 30, height: 30)
        }
        .hawkstopGlassButton(shape: .circle)
        .accessibilityLabel("Share game")
    }
}

/// A Laurier game U SPORTS doesn't list (meets, non-conference opponents): only what the athletics feed published.
/// A Laurier fixture opens at once: a skeleton while the day's U SPORTS slate loads, then the full game
/// when U SPORTS lists it, or the Laurier-only card when it doesn't.
private struct FixturePage: View {
    let fixture: SportsFixture
    let record: SportsRecord?
    let open: (CampusEvent) -> Void
    @Environment(USportsStore.self) private var usports
    @State private var isResolved = false

    var body: some View {
        if let game = usports.game(for: fixture) {
            GameDetailView(route: GameRoute(game: game, fixture: fixture), style: .scoreboard, open: open)
        } else if fixture.fixture.isMeet || isResolved {
            FixtureGameCard(fixture: fixture, record: record, open: open)
        } else {
            GameCardSkeleton()
                .task {
                    await usports.loadScoreboard(fixture.start)
                    withAnimation(.easeOut(duration: 0.2)) { isResolved = true }
                }
        }
    }
}

struct GameCardSkeleton: View {
    @Environment(\.gameCard) private var card
    var body: some View {
        VStack(spacing: 14) {
            Color.clear.frame(height: 44).padding(.top, 10 + card.topInset)
            VStack(spacing: 14) {
                SkeletonLine(width: 150, height: 10)
                HStack(alignment: .top) {
                    team
                    Spacer()
                    VStack(spacing: 8) { SkeletonLine(width: 110, height: 44); SkeletonLine(width: 54, height: 12) }.padding(.top, 8)
                    Spacer()
                    team
                }
            }.padding(.horizontal, 8)
            ForEach([120, 180, 220] as [CGFloat], id: \.self) { height in
                SkeletonBlock(cornerRadius: 22).frame(height: height)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(white: 0.16))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading game")
    }

    private var team: some View {
        VStack(spacing: 8) { SkeletonBlock(cornerRadius: 32).frame(width: 64, height: 64); SkeletonLine(width: 70, height: 12) }
            .frame(width: 96)
    }
}

private struct FixtureGameCard: View {
    let fixture: SportsFixture
    let record: SportsRecord?
    let open: (CampusEvent) -> Void
    @Environment(\.gameCard) private var card
    @Environment(USportsStore.self) private var usports

    private var laurierColor: Color { TeamColor.color(for: TeamLogoAsset.laurier) }
    private var opponentColor: Color { fixture.fixture.isMeet ? TeamColor.neutral : TeamColor.color(for: fixture.opponentAsset) }
    private var laurierIsHome: Bool { fixture.fixture.side != .away }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                topBar
                if fixture.fixture.isMeet { meetHeader } else { matchHeader }
                HStack(spacing: 10) {
                    if !fixture.isPast {
                        FollowTeamButton(organizer: fixture.event.organizer)
                        if let url = fixture.event.ticketURL { BuyTicketsButton(url: url) }
                    }
                    GameDayEditButton(postID: fixture.fixture.staffPostID)
                }
                information
                GameDayScheduleSection(fixture: fixture.fixture)
                TicketEventDetailsSection(event: fixture.event)
            }
            .padding(.horizontal, 12).padding(.bottom, 40)
            .gameCardScroll()
        }
        .scrollIndicators(.hidden)
        .background {
            TeamSplitBackground(away: laurierIsHome ? opponentColor : laurierColor, home: laurierIsHome ? laurierColor : opponentColor)
        }
    }

    private var topBar: some View {
        HStack {
            Spacer()
            if let url = fixture.event.source?.url { GameShareButton(url: url) }
        }
        .frame(height: 44).padding(.top, 10 + card.topInset)
    }

    private var competition: String {
        [fixture.sport, fixture.competitionLabel].compactMap { $0 }.joined(separator: " · ")
    }

    @ViewBuilder private var matchHeader: some View {
        let laurier = side(name: "Laurier", asset: TeamLogoAsset.laurier, url: fixture.laurierLogo, record: record?.text)
        let opponent = side(name: fixture.opponent, asset: fixture.opponentAsset, url: fixture.opponentLogo,
                            record: usports.conferenceRecord(team: fixture.opponent, sport: fixture.sport, on: fixture.start)?.text)
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                if let venue = fixture.venueLine { GameVenueLine(venue: venue) }
                Text(competition).font(.brand(.caption, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
            }
            HStack(alignment: .top) {
                if laurierIsHome { opponent } else { laurier }
                Spacer()
                VStack(spacing: 6) {
                    if let result = fixture.result {
                        let laurierScore = Text(result.teamScore).opacity(result.outcome == .loss ? 0.45 : 1)
                        let opponentScore = Text(result.opponentScore).opacity(result.outcome == .win ? 0.45 : 1)
                        HStack(spacing: 8) {
                            if laurierIsHome { opponentScore } else { laurierScore }
                            Text("-").opacity(0.45)
                            if laurierIsHome { laurierScore } else { opponentScore }
                        }
                        .font(.brand(size: HeaderScore.size([result.teamScore, result.opponentScore]), weight: .heavy, design: .rounded))
                        .monospacedDigit().foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5)
                        Text("Final").font(.brand(.subheadline, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
                    } else {
                        Text(fixture.statusLabel).font(.brand(size: 30, weight: .bold, design: .rounded)).foregroundStyle(.white)
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Text(fixture.dayLabel).font(.brand(.subheadline, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
                    }
                }.padding(.top, 8)
                Spacer()
                if laurierIsHome { laurier } else { opponent }
            }
        }
        .padding(.horizontal, 8)
        .accessibilityElement(children: .combine)
    }

    private var meetHeader: some View {
        VStack(spacing: 10) {
            VStack(spacing: 6) {
                if let venue = fixture.venueLine { GameVenueLine(venue: venue) }
                Text(competition).font(.brand(.caption, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
            }
            TeamLogo(asset: fixture.meetAsset, url: fixture.laurierLogo, size: 72)
            Text(fixture.opponent).font(.brand(.title2, weight: .bold)).foregroundStyle(.white).multilineTextAlignment(.center)
            Text("\(fixture.dayLabel) · \(fixture.statusLabel)").font(.brand(.subheadline, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
        }
        .padding(.horizontal, 8)
        .accessibilityElement(children: .combine)
    }

    private func side(name: String, asset: String?, url: URL?, record: String?) -> some View {
        VStack(spacing: 6) {
            TeamLogo(asset: asset, url: url, size: 64)
            Text(name).font(.brand(.headline)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            if let record { Text(record).font(.brand(.caption)).foregroundStyle(.white.opacity(0.6)).monospacedDigit() }
        }.frame(width: 96)
    }

    private var information: some View {
        let rows: [(String, String)] = [
            ("Date", fixture.start.formatted(.dateTime.weekday(.wide).month(.wide).day().year())),
            ("Time", fixture.timeLabel),
            ("Venue", fixture.event.buildingName),
            ("Side", fixture.sideLabel),
        ].filter { !$0.1.isEmpty }
        return VStack(spacing: 8) {
            Text("Game Information").font(.brand(.headline)).foregroundStyle(.white)
            ForEach(rows, id: \.0) { row in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(row.0 + ":").foregroundStyle(.white.opacity(0.6))
                    Text(row.1).foregroundStyle(.white)
                    Spacer()
                }.font(.brand(.subheadline))
            }
            Text("U SPORTS doesn't publish live data for this game.").font(.brand(.caption)).foregroundStyle(.white.opacity(0.5))
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
        }
        .padding(16)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.08)))
    }
}
