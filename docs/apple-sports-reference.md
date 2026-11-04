# Apple Sports 4.5.1 — Reverse-Engineered Sheet & Home Screen Architecture

Extracted directly from the unencrypted `Sports` main binary (`0x100004000..0x100810000`),
`SportsUI.framework`, `SportsCore.framework`, and `SportsBackground.framework` via `__swift5_types`,
`__swift5_fieldmd`, `dyld_info -fixups` stub resolution, and ARM64 disassembly (`llvm-objdump`).

---

## Part 1: The Game Cards Sheet (`SportsUI` + `Sports`)

### 1. Presentation container (`AdaptivePresentationModifier` & `DimmedPresentationBackground`)
- **Source files**: `SportsUI/AdaptivePresentationModifier.swift`, `Sports/DimmedPresentationBackground.swift`, `Sports/DetailsCardSetView.swift`
- **How it's presented**:
  - Uses `.sheet(item:onDismiss:content:)` (or `.fullScreenCover` on compact/full-bleed paths via `AdaptivePresentationModifier`) with `.presentationBackground(Color.clear)` (`Sports` `0x100006800..0x10000e000`).
  - Behind `CardStack`, `DetailsCardSetView` renders `DimmedPresentationBackground`, which draws:
    - A full-screen `Color.black` dimming layer ignoring all safe areas.
    - The date/context title at the top in `.system(.subheadline, weight: .semibold)` white text (`padding` `12` / `6`, `10`), fading with `AnyTransition.opacity.animation(.easeInOut(duration: 0.2))`.
  - VoiceOver escape (`AccessibilityActionKind.escape`) and a named accessibility action (`Sports.Accessibility.Game.dismiss`) call `DismissAction`.

### 2. Horizontal Pager (`CardStack` & `CardStackViewModel`)
- **Source files**: `SportsUI/CardStack.swift`, `SportsUI/CardStackViewModel.swift`
- **State (`CardStackViewModel<Card>`)**:
  - `@Observable` class holding `cardViewModels: [CardViewModel<Card>]`, `cardViewModelsById: [Card.ID: CardViewModel<Card>]`, `currentCardId: Card.ID?`, `containerSize: CGSize`, `safeAreaInsets: EdgeInsets`.
- **View hierarchy (`CardStack.body`)**:
  - `ScrollViewReader` → horizontal `ScrollView` (`scrollIndicators(.hidden)`) → `LazyHStack(alignment: .center, spacing: 10)` with `.scrollTargetLayout()`.
  - `.scrollTargetBehavior(.viewAligned(limitBehavior: .always))`
  - `.scrollPosition(id: $viewModel.currentCardId, anchor: .center)`
  - `.contentMargins(.horizontal, EdgeInsets(20), for: .scrollContent)` — **20 pt** horizontal content margins and **10 pt** inter-card spacing so neighbouring cards peek **10 pt** on each edge (`peekAmount = 14` inside `CardView`).
  - `.scrollDisabled(currentCardViewModel?.isExpanded == true)` — horizontal paging is disabled whenever the current card is expanded.
  - When `currentCardId` changes, non-current cards call `cardViewModel.resetScroll()` inside `withTransaction` (`disablesAnimations = true`) so swiping to a neighbour always starts at the top.

### 3. Single Card (`CardView` & `CardViewModel`)
- **Source file**: `SportsUI/CardView.swift`
- **Per-card `@Observable` state (`CardViewModel`)**:
  - `scrollOffset: CGFloat`
  - `contentHeight: CGFloat`
  - `isExpanded: Bool`
  - `expansionProgress: CGFloat` (`0.0` collapsed card → `1.0` full-screen expanded)
  - `pastEdgeAmount: CGFloat` (overscroll / pull-down distance past top edge)
  - `scrollPhase: ScrollPhase`
  - `isAwaitingFirstInteractionAfterModeChange: Bool`
  - `scrollResetToken: Int`, `mountGeneration: Int`
- **Scroll & visual-effect math (`CardView.swift` `0x18e00..0x228b4`)**:
  - Inner vertical `ScrollView` is tagged `.coordinateSpace(.named("CardScrollContent"))` with a top anchor `.id("top")`.
  - Tracks vertical scroll with `.onScrollPhaseChange` and geometry in `.scrollView(axis: .vertical)`.
  - **Expansion progress**: interpolates from `0` to `1` over the top inset / forehead distance (`28 pt` base, `14 pt` peek).
    - Horizontal padding around the card shrinks from `14 pt` → `0 pt` as `expansionProgress` goes `0 → 1`: `(1 - expansionProgress) * 14`.
    - **Corner radius (`BackgroundCornerRadiusEffect`)**: uses `UnevenRoundedRectangle(cornerRadii: RectangleCornerRadii(topLeft: r, topRight: r, bottomRight: 0, bottomLeft: 0))` (or device screen corner radius when expanded) so the card's top corners smoothly flatten as it reaches the status bar.
  - **Side-card fade & scale (`visualEffect` at `0x1f480..0x1f670`)**:
    - Uses `GeometryProxy.bounds(of: .named("CardScrollContent"))` and `frame(in: .global)` (`CGRectGetMidX`, `CGRectGetWidth`).
    - As the active card expands (`expansionProgress` from `0.9` to `1.0`, constants `0.9`, `-0.9`, `-0.1`), neighbouring cards fade out (`opacity`) and scale with `.scaleEffect(_, anchor: .top)`.
  - **Top forehead accessory (`CardStackAccessory` / `CardForeheadView`)**:
    - Sits above the card (`alignment: .top`) and scales/fades out as `expansionProgress` increases.

### 4. Direction Locking & Scroll Momentum Canceling (`CardScrollMomentumCancelerView`)
- **Source file**: `SportsUI/CardScrollMomentumCanceler.swift` (`0xe800..0xf210`)
- **How Apple prevents diagonal / residual scroll**:
  - Embeds a hidden `UIViewRepresentable` (`ScrollViewInterceptor`) inside the card's vertical `ScrollView`.
  - In `didMoveToWindow`, `ScrollViewInterceptor` walks its `superview` chain (`swift_dynamicCastObjCClass` to `UIScrollView`) and grabs a weak reference to the underlying UIKit `UIScrollView`.
  - Exposes two closures on `CardScrollMomentumCanceler`:
    1. `cancelMomentumAndScrollToTop`: calls `setContentOffset(CGPoint.zero, animated: false)` on the `UIScrollView`.
    2. `cancelInFlightScrollAnimation`: toggles `scrollView.isScrollEnabled = false` then `true` (`setScrollEnabled:`) and sets `contentOffset = scrollView.contentOffset` (`animated: false`) to immediately halt vertical deceleration when horizontal paging begins.

### 5. Pull-to-Dismiss & Collapse (`PullToDismissBehavior` & `PullToDismissModifier`)
- **Source file**: `SportsUI/CardView.swift` (`0x26f00..0x29a00`)
- **How pulling down works**:
  - Implemented as a custom `ScrollTargetBehavior` (`PullToDismissBehavior`) combined with `.onScrollPhaseChange` and `ScrollTargetBehaviorContext.velocity` (`CGVector`)!
  - Instead of attaching a separate `DragGesture` that fights `ScrollView`, Apple lets the card's own vertical `ScrollView` rubber-band past the top edge (`CGRectGetMinY` / `pastEdgeAmount`):
    - While `isExpanded == true`, pulling down past the top edge or tapping the collapsed header scrolls back to `"top"` and collapses the card (`isExpanded = false`) with `.spring(response: 0.35, dampingFraction: 1.0)` / `.easeInOut(duration: 0.2)`.
    - Wait-latch `isAwaitingFirstInteractionAfterModeChange` prevents a single continuous pull from both collapsing from full-screen and immediately dismissing the sheet in the same gesture; you release once to return to card mode, and pull down again from the top of the card to trigger `DismissAction`.

### 6. Collapsed Score Header & Sticky Tabs (`CollapsedHeaderRevealModel`, `StickyHeaderView`, `EventTabsScrollStickModifier`)
- **Source files**: `Sports/CollapsedHeaderRevealModifier.swift`, `Sports/DetailsCardSetView.swift`, `Sports/DetailsCardContentView.swift`, `Sports/StickyHeaderFadeMaskView.swift`
- **Collapsed header reveal (`CollapsedHeaderRevealModel` at `0x10077f000..0x100781000`)**:
  - Uses `.onScrollGeometryChange(for: CGPoint.self, of: \.contentOffset)` plus anchor preferences (`CollapsedHeaderRevealPoint(unitY:)`).
  - When `scrollOffset` passes `_threshold` (the bottom of `TwoCompetitorHeaderView`, offset by `-22 pt` at `0x10006a080`), `_isRevealed` flips to `true` with `.easeInOut(duration: 0.2)`.
  - `TwoCompetitorCollapsedHeaderView` uses a custom `Layout` (`TwoCompetitorCollapsedHeaderLayout`, constants `horizontalSpacing = 16`, `verticalSpacing = 10`, `clockRatio = 0.5`, `3.0`) placing:
    - Away logo + away score on the leading side
    - Status / clock + date centered
    - Home score + home logo on the trailing side
    - `CollapsedHeaderActionButton` (Share / Follow) in the top-right (`actionButtonTopInset`, `actionButtonExtraTrailingOffset`).
- **Sticky Tabs (`EventTabsScrollStickModifier` & `TabScrollToTopViewModifier`)**:
  - The `Stats | Play-By-Play | Standings` tab bar (`EventTabsView`) measures its minY against `cardStickyHeaderHeight`. Once it reaches the bottom of the collapsed header, it pins there and switches foreground colors from `selectedForegroundColor` / `unselectedForegroundColor` to `scrolledSelectedForegroundColor` / `scrolledUnselectedForegroundColor`.
  - Under the pinned header + tabs sits `StickyHeaderFadeMaskView` (`LinearGradient` top → bottom).
  - Tapping a tab records `EventTabTapInfo(tapDate:isAnimated:shouldScrollToTop:)` and uses `ScrollViewProxy.scrollTo` (`UnitPoint.top`) so switching tabs while scrolled resets the scroll position cleanly to the top of the tab content.

### 7. Split Team-Color Background (`SportsBackground.framework` + `SportsUI.BackgroundGradient`)
- **Source files**: `SportsBackground/Flag.swift`, `SportsBackground/CloudShadow.swift`, `SportsUI/BackgroundGradient` (`0x39d440..0x39dd00`)
- **Two layers**:
  1. **Base card color (`BackgroundView.backgroundSolidColor` at `0x4994`)**: `Color(.sRGB, red: 0.18, green: 0.19, blue: 0.20, opacity: 1.0)` (`#2E3033`).
  2. **Top team-color banner (`teamFlag`)**: renders `colorLeft` (away) and `colorRight` (home) with a cloth/flag shader (`cloth_texture.png`, `layerBrightness = -0.1`, `layerContrast = 1.8`) masked by `BackgroundView.blackGradient` (`0x4894`):
     - `0.0`: `.black.opacity(1.0)`
     - `0.6`: `.black.opacity(0.5)`
     - `0.8`: `.black.opacity(0.15)`
     - `1.0`: `.clear`
  3. **WCAG contrast guard (`SportsUI.BackgroundGradient` at `0x39d540`)**:
     - Computes sRGB relative luminance `L = 0.2126 * R + 0.7152 * G + 0.0722 * B` (with standard `0.04045 / 12.92` and `((c + 0.055) / 1.055)^2.4` linearization).
     - Checks contrast ratio `(L + 0.05) / 0.05` against `1.75`. If a team's color is too dark (`< 1.75`), it blends `0.5` with `UIColor.systemGray3` so the header never turns pitch-black.

---

## Part 2: The Apple Sports Home Screen (`Sports`)

### 1. Top-Level Structure (`HomeView`, `HomeViewModel`, `HomeDropdown`, `HomeGamesFeedView`)
- **Source files**: `Sports/HomeView.swift`, `Sports/HomeViewModel.swift`, `Sports/HomeDropdown.swift`, `Sports/MySportsDropdownPresentationView.swift`
- **Horizontal League/Feed Pager (`HomeGamesFeedView` at `0x1005a6fb8`)**:
  - The entire Home screen body is a horizontal paging `ScrollView` (`PagingScrollTargetBehavior`, `.scrollIndicators(.hidden)`) over `viewModel.feeds` (`LazyHStack` + `.scrollTargetLayout()` + `.containerRelativeFrame(.horizontal)` + `.scrollPosition(id:)`).
  - Swiping left/right anywhere on the home feed switches between your feeds (`Home`, `My Teams`, and each league in `MySports`) with a spring animation (`.spring(response:dampingFraction:blendDuration:)`), while the background color cross-fades to the selected league's `backgroundColor` (`Color.defaultGreen` on Home).
- **Scale-back effect when presenting a destination**:
  - `HomeViewModel` has `_navigatingScaleEffect` (`0.94` / `1.0`) and `_isLogoHidden` so the home screen subtly scales back when a full-screen destination or dropdown opens.

### 2. The "Home / For You" Contextual Dropdown (`MySportsDropdownPresentationView` & `Modifier`)
- **Source files**: `Sports/MySportsDropdownPresentationView.swift`, `Sports/MySportsDropdownState.swift`, `Sports/MySportsSelectionButton.swift`
- **Not a native `Menu`**: Apple Sports builds a custom morphing glass dropdown (`MySportsDropdownPresentationViewModifier` at `0x1006333ac`) attached to the top-right pill button (`MySportsSelectionButton`):
  - **Button (`MySportsSelectionButtonLayout`)**:
    - Capsule button using `glassEffectIfAvailable(type:in: Capsule())` (fallback `.regularMaterial` + `white.opacity(0.08)` stroke).
    - Compact/standard icon sizes (`24` / `28` / `30 pt`, horizontal padding `12` / `14 pt`), font `.body.weight(.semibold)` (or `.callout.weight(.semibold)`).
  - **Opening the dropdown (`MySportsDropdownState`)**:
    - Tapping the pill sets `dropdownState.isDropdown = true`.
    - The underlying `HomeView` gets `.allowsHitTesting(false)` and `.blur(radius: 10, opaque: false)` (or dimmed overlay) and a tap-outside + `DragGesture(minimumDistance: 10, coordinateSpace: .local)` that dismisses the menu on tap or swipe.
    - The menu itself (`MySportsDropdownContentView`) scales and fades in from `UnitPoint.topTrailing` (`AnyTransition.scale(scale: 0.25, anchor: .topTrailing).combined(with: .opacity)`) using `.interpolatingSpring(mass:stiffness:damping:initialVelocity:)` / `.spring(response:dampingFraction:)`.
  - **Inside the dropdown (`MySportsDropdownHeaderView` + `MySportsItemView`)**:
    - Top bar: user profile avatar on the left, gear/settings icon and `"Edit"` button (`MySportsManageButton`) on the right.
    - Rows (`itemHeight`, `subtitledItemHeight`, `numberOfDefaultItems`): `Search` (magnifyingglass), `Home` (house.fill, highlighted in a rounded capsule pill when selected), `My Teams` (star.fill), followed by each league/team with its logo.
    - Pulling down further inside the dropdown transitions `dropdownState` from `_isDropdown` → `_isFullscreen` (`MySportsMenuPresentation.dropdown` vs `.fullscreen`)!

### 3. Feed Scroll & Sticky Date / League Headers (`FeedView`, `FeedViewLayout`, `FeedPinnedHeaderSection`)
- **Source files**: `Sports/FeedView.swift`, `Sports/FeedViewLayout.swift`, `Sports/FeedPinnedDateHeaderView.swift`, `Sports/FeedPinnedHeaderSection.swift`, `Sports/FeedHeaderScrollMaskViewModifier.swift`, `Sports/FeedPlatterFadeOutEffectViewModifier.swift`
- **Vertical feed (`FeedView` at `0x1003ac7d4`)**:
  - Vertical `ScrollView` with `.scrollIndicators(.hidden)`, `.scrollClipDisabled(true)`, and a top reset anchor `.id("feedViewScrollViewResetAnchor")`.
  - Inside is a `LazyVStack(alignment: .center, spacing: ..., pinnedViews: [.sectionHeaders])`.
- **Translucent platters (`FeedPlatterBackground` & `FeedPlatterFadeOutEffectViewModifier` at `0x1002ebbfc`)**:
  - Each day/section sits in a rounded platter using `.materialBackground(in: RoundedRectangle(...), isEnabled: true, isOutlineVisible: true, materialContrast: 0.4, materialDarkness: 0.25, materialSaturation: 1.0)`.
  - As a platter scrolls up under the sticky header (`_visualEffect` reading `frame(in: .scrollView).minY` over a `25 pt` window with `-12 pt` offset), its content fades (`opacity`) and offsets slightly so it never harshly clips against the top bar.
- **Sticky Date & Subsection Headers (`FeedPinnedDateHeaderView` & `EventFeedSubsectionHeaderView`)**:
  - Date headers (`Yesterday`, `Today`, `Upcoming` / dates) pin via `pinnedViews: [.sectionHeaders]` and track their `minY` in `.scrollView` coordinate space through `FeedViewLayout._stickyDatesCache`.
  - League subsection headers (`EventFeedSubsectionHeaderView`) are collapsible (`Section(isExpanded:)`): tapping a league header toggles `isCollapsed` with a rotating chevron (`3.14159` rad = 180°) and spring animation (`.move(edge:).combined(with: .opacity)`).
- **Long-press context menu on any game row (`EventContextMenuViewModifier` at `0x1002e9800`)**:
  - Every game row in the feed has a `.contextMenu` with **Follow / Unfollow** (`Start Live Activity`) and **Share** (`square.and.arrow.up`).
