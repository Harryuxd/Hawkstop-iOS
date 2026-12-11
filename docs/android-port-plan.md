# Hawkstop Android: port plan and screen spec

**Goal:** a 1:1 native Android Hawkstop that looks and behaves the same as the iOS app, with Android conventions only where users expect them (system back, edge-to-edge, Material ripple off, Android share sheet and calendar intent).
**First milestone:** the app shell and the five tab screens: **Home, Discover, Calendar, Bucket, Sports**, one screen at a time.
**Source of truth:** the SwiftUI code in this repo. Every screen section below names the Swift files to port from.

---

## 1. Decisions (recommended defaults)

| # | Decision | Recommendation | Why |
|---|----------|----------------|-----|
| D1 | UI stack | **Kotlin + Jetpack Compose**, single-activity, no XML layouts | Hawkstop's UI is fully custom (curved tab pages, purple headers, pill rows, blur cards). Compose maps almost one-to-one onto SwiftUI (`VStack`→`Column`, `ScrollView`→`LazyColumn`, `@State`→`remember`, `@Observable` store→`StateFlow`). |
| D2 | Repo | New sibling repo **`Hawkstop-Android`** beside `Hawkstop-iOS` | Separate Gradle/Xcode toolchains and CI. The iOS repo keeps this spec. |
| D3 | Feed parsing | **Move parsing into the Worker** as `GET /v1/events` (normalized `CampusEvent` JSON); Android consumes only that | `HawkstopKit` scrapes Laurier JSON, Laurier Athletics, Rubric HTML and U SPORTS on the device (~3,000 lines of Swift). Porting that to Kotlin doubles the fragile scraping. One server-side parser feeds both apps, and iOS can switch later. |
| D4 | Min / target SDK | **minSdk 26 (Android 8), target 35** | Covers ~97% of devices. Blur needs API 31+; older devices get a flat-colour fallback, the same as iOS's Reduce Transparency path. |
| D5 | Sports layouts | Port **Scoreboard only** in the first milestone | iOS ships two exploratory layouts (Scoreboard and Match list) behind a floating switch. Port the default and add Match list later if it stays. |
| D6 | Push | **FCM**, with the Worker sending to FCM beside APNs | The Worker only speaks APNs today (`APNS_TOPIC`). |

Alternatives considered:
- **Skip** (transpiles SwiftUI to Compose). It would reuse code, but Hawkstop relies on Metal shaders, Liquid Glass, UIKit appearance proxies, EventKitUI and custom scroll physics. Skip's SwiftUI subset would force rewrites of exactly the hardest screens.
- **Kotlin Multiplatform**. It only pays off if the shared layer is Kotlin. Today it's Swift, so D3 (share through the server) gets the same benefit for less work.
- **Revive `Hawkstop flutter`**. Its last commit was August 2024 (FlutterFlow), and it predates the current design.

---

## 2. Android architecture

```
app/
  ui/theme/        HawkstopColors, Type (Open Sans), Shapes, Dimens, FAIcon
  ui/components/   EventPoster, HomeEventCard, HomeEventListRow, CompactCard, Chip/Pill,
                   SectionHeader, AppEmptyState, Skeletons, HawkCoin, HostLogos, BottomCurve
  ui/shell/        RootScaffold (tab bar, per-tab back stacks, reselect), EventDetailHost
  ui/home | discover | calendar | bucket | sports/   one package per tab: Screen + ViewModel
  data/            EventRepository, BucketRepository, SportsRepository, StreakRepository,
                   SavedStore, FollowStore, ProfileStore (DataStore), cache (JSON file)
  model/           CampusEvent, Organizer, EventHost, CampusVenue, EventCategory, CampusBranch,
                   BucketItem, SportsFixture … (kotlinx.serialization)
  net/             HawkstopApi (Ktor client to api.wluhawkstop.ca)
```

| Concern | iOS | Android |
|---|---|---|
| State | `@Observable EventStore`, `@AppStorage` | `ViewModel` + `StateFlow`; preferences in **DataStore** |
| Offline cache | JSON in Application Support | JSON file in `filesDir` (same schema, so caches are comparable) |
| Images | `RemoteImageLoader` | **Coil 3** with a downsampling size per call site (`maxPixelSize` → `size()`) |
| Navigation | `NavigationStack` per tab, re-tap pops or scrolls to top | **Navigation Compose**, one `NavHost` per tab kept alive; re-tap = pop to root, or scroll to top when already at root |
| Event detail | full-screen cover with pull-to-dismiss | full-screen `Dialog`/overlay route with the same drag-to-dismiss scale (spec'd in a later milestone; M1 uses a basic detail page) |
| Menus (`Menu`/`Picker`) | native iOS menus | `DropdownMenu` restyled to Hawkstop (rounded 14dp, Open Sans) |
| Haptics | `.sensoryFeedback(.selection)` | `HapticFeedbackType.TextHandleMove` / `performHapticFeedback(CLOCK_TICK)` |
| Pull to refresh | `.refreshable` | `PullToRefreshBox` (Material3), indicator restyled to purple/gold |
| Add to calendar | EventKitUI editor | `Intent.ACTION_INSERT` on `CalendarContract.Events` (no permission needed) |
| Share links | Universal Links (`wluhawkstop.ca`) | **App Links** with `assetlinks.json` served from the Worker's `public/.well-known/` |
| Analytics | PostHog (if present) | PostHog Android SDK, same event names |

**Units:** 1 iOS pt = 1 dp. Text sizes in pt become sp, but **Open Sans is scaled the iOS way** (`BrandFont.opticalScale`: ×1.0 under 14, ×0.96 under 18, ×0.93 above). Put that in one `brandSp()` helper so every size in this spec can be copied over as-is.

---

## 3. Foundation (Phase 0, before any screen)

### 3.1 Design tokens: port `Hawkstop/Theme/HawkstopColors.swift` exactly

| Token | Light | Dark |
|---|---|---|
| laurierPurple | `#330072` | same |
| laurierPurpleLight | `#4B1B9C` | same |
| laurierGold | `#F2A900` | same |
| laurierRed / violet / orange / skyBlue / olive | `#EE2737` / `#A05EB5` / `#E87722` / `#00A3E0` / `#8F993E` | same |
| studentsUnion | `#25358D` | same |
| background | `#FFFFFF` | `#1B1B1B` |
| homePageBackground | `#F5F6F7` | `#1B1B1B` |
| cardBackground | `#F8F9FC` | `#2A2A2A` |
| cardStroke | black 8% | white 10% |
| textPrimary | `#111116` | white |
| textSecondary | `#6E6E7A` | white 65% |
| accent | laurierPurpleLight | laurierGold |
| header | laurierPurple | black |
| sheet / sheetInk / sheetMeta | `#FDFDFD` / `#1C1C1C` / `#68645F` | `#1B1B1B` / `#F5F5F5` / `#A8A8A8` |
| sheetStroke / sheetHandle / sheetPill / sheetBand | `#E8E8E8` / `#E7E7E7` / `#EDEDEA` / `#F3F3F0` | `#333333` / `#4A4A4A` / `#2C2C2C` / `#242424` |
| sheetPurple | laurierPurple | `#B79CF2` |
| pillBackground / divider | black 5% / black 8% | white 8% / white 12% |

Category tints: academic/campus gold, arts/music violet, athletics/social red, workshops/hobbies orange, technology skyBlue, wellness olive.

### 3.2 Type
- Bundle `Hawkstop/Resources/Fonts/OpenSans-{Regular,Medium,SemiBold,Bold}.ttf` (OFL) as one `FontFamily`.
- `sectionTitle` = SemiBold 19.5, tracking −0.32.
- Text styles map to `BrandFont.metrics` (largeTitle 34, title 28, title2 22, title3 20, headline 17 SemiBold, subheadline 15, callout 16, footnote 14, caption 13, caption2 12).

### 3.3 Icons and assets
- **Font Awesome**: iOS uses `FontAwesomeIcon` (in `HawkstopKit/FontAwesome.swift`). Ship the same FA Free font (OFL) and port the enum, so glyphs match exactly. Don't swap in Material icons.
- Export from `Assets.xcassets` to `res/drawable` (SVG → VectorDrawable, PNG → WebP): `UI/` (card-bookmark, card-bookmark-saved, card-map-pin, card-clock, home-header-corner), `Branding/` (team-laurier, laurier-shield), tab icons (`tab-sports-hawk`, `tab-bucket`), `Covers/`, campus photos, `BucketList/` photos, `Sports/` team logos.
- Write a one-off `scripts/export-android-assets.py` so assets can be re-exported when iOS changes.

### 3.4 Data (needs D3)
- **Worker:** add `GET /v1/events?from=&to=` that returns normalized `CampusEvent[]` (same JSON as iOS's `Codable` cache), built from the existing parsers ported to TypeScript, cached in KV and refreshed by the existing 15-minute cron. Add `GET /v1/sports/season` and `GET /v1/sports/league?date=` for U SPORTS.
- **Android repository** behaviour matches `EventStore`: refresh on app open and on resume, 15-minute freshness, pull-to-refresh forces it, one failed source keeps the others, and the cache loads before the network.
- Local stores: saved IDs, followed organizer IDs, followed category IDs, followed branches (`campus-branch-{raw}`), campus choice, profile name/photo, points and streak, bucket completions, My Teams.

### 3.5 Shell: `RootTabView.swift`
- **Tab bar:** solid black strip, **45dp** above the nav-bar inset, top padding 13dp, horizontal padding 6dp. Five equal items, 48dp tall (deliberately overhanging into the gesture area), icon 23×23 above a 15dp label, 3dp gap.
  - Label: Open Sans SemiBold 12, one line, shrinks to 80% minimum.
  - Colours: selected white, unselected white 60%. The asset icons tint when selected: **Bucket olive `#8F993E`**, **Sports hawk gold `#F2A900`**.
  - Icons: Home `house`, Discover `compass`, Calendar `calendar` (FA, 21sp); Bucket `tab-bucket` (22dp tall); Sports `tab-sports-hawk` (23dp).
- **Curved page bottom:** Home, Discover, Bucket and Sports are masked with **56dp bottom corner radii** over black, ending at the tab bar. Calendar draws its own on the day card.
- **Re-tap behaviour:** a pushed tab pops to its root; at the root, scroll to top with a snappy spring.
- **Selection haptic** on tab change.
- **Edge-to-edge:** transparent status bar with light icons over purple/black headers. Use `enableEdgeToEdge()`; the nav bar is black under the tab bar.
- **Launch sequence:** splash → Home → points explainer (first run) → daily streak celebration, one sheet at a time (`presentNextSheet`). Port the queue logic in M1; port the celebration visuals later.
- **Deep links:** `https://wluhawkstop.ca/...` resolves an event (wait for refresh, retry for that date, or toast "This event is no longer listed").

### 3.6 Shared components (built once, used by several screens)
| Component | Swift source | Used by |
|---|---|---|
| `EventPoster` (remote poster, aspect fill; organizer placeholder; athletics matchup) | `Components/EventComponents.swift`, `AnimatedPosterImage.swift` | all |
| `HomeEventCard` 237×289 | `Feed/HomeEventCard.swift` | Home |
| `HomeEventListRow` (71dp poster r24, title, meta line, host) | `Feed/HomeScreenView.swift` | Home, search |
| `CalendarEventRow` | `Calendar/EventCalendarView.swift` | Calendar |
| `EventRow` | `Components/EventComponents.swift` | Discover grid |
| `HostLogos`, `HawkCoin`, `TrendingSavesMeta` | `Components/` | rows/cards |
| `AppEmptyState`, `EventListSkeleton`, `DiscoverGridSkeleton` | `Components/` | all |
| Sheet pill (Calendar/Bucket filter pills) | `CalendarFilterPill`, `BucketSheetPill` | Calendar, Bucket |
| Purple header + rounded light sheet (r56 top) | Calendar/Bucket | Calendar, Bucket |

**Phase 0 done when:** the app launches to the five tabs with correct bar visuals, light/dark tokens, fonts and icons; events load from cache then network; tapping any event opens a basic detail page.

---

## 4. Screen specs (build order: Home → Calendar → Discover → Bucket → Sports)

Each screen lists anatomy (top to bottom), states, interactions, data, then acceptance criteria. Measurements are iOS pt = dp.

### Screen 1: Home
**Port from:** `Views/Feed/HomeScreenView.swift`, `Views/Feed/HomeEventCard.swift`, `Views/Saved/SavedEventsView.swift`

**Anatomy**
1. **Pinned header** (stays put while the feed scrolls under it).
   - Purple (`header`) block, bottom corners r33, extending up behind the status bar. A `home-header-corner` decoration sits bottom-left in the page-background colour, 83dp up. A `team-laurier` watermark 81×67 at 50% opacity sits 15dp from the top.
   - Padding: leading 26, trailing 32, top 6, bottom 76.
   - Row (centred vertically): **profile avatar** (36dp circle; photo or initials in Medium 16 purple on white; 44dp hit area) → spacer → **campus picker** ("Current Campus" Bold 12 white 70% + 9sp chevron; campus name Medium 13 `#F4F4FE`; opens a menu of `HomeCampus` values) → spacer → **points pill** (HawkCoin 18 + total in Bold 15 monospaced, white on white 14%, r16, height 40; numeric roll animation).
   - **Search field** 18dp below the row: magnifier SemiBold 17 white 85%, placeholder "Search events, clubs, venues" white 55%, text Medium 17 white, clear (x) button when non-empty, height 46, horizontal padding 16. No autocorrect or capitalization; the IME action is Search.
2. **Category chips**, overlapping the header's bottom edge by **−30dp**, 12dp below. Horizontal scroll, spacing 10, padding h32 v4.
   - Chips: "All", then every `EventCategory` with its FA icon (14).
   - Style: capsule, min height 41, h-padding 16, SemiBold 14. Unselected: white (dark `#2A2A2A`), 1dp `cardStroke`, shadow black 6% r6 y3, icon in `accent`. Selected: gold fill, black text/icon, no stroke.
   - Tapping the selected category clears it back to All. Selection haptic.
3. **Feed** (padding bottom 120): carousels in this order, each shown only if non-empty:
   - **Saved** (compact cards; also shown if there are archived saved events), **Happening today**, **From clubs you follow** (host followed, branch followed, or category followed), **Coming up this week** (next 7 days excluding today, Toronto time).
   - Each carousel has a **section header**: title Bold 17, and "See All ▸" (SemiBold 13 + 7sp triangle, `textSecondary`) that pushes a list view (`SavedEventsView` for Saved, otherwise `HomeEventListView` grouped by day with a sticky day title). The carousel shows up to 10 cards.
   - **All upcoming events**: header, then a vertical list of `HomeEventListRow` with 16 spacing and h-padding 16. Paged 20 at a time; a progress row at the end loads the next 20.
4. **Saved snapshot rule:** the Saved carousel's contents are captured on appear and on refresh, not live. Saving a card must not insert a row above it and shift the scroll.

**HomeEventCard** (237×289, r18, surface white/dark card, two shadows): poster 218×131 r10 inset 9 with a **date badge** (45×45, white 94%, r10; day Bold 18 and month Medium 12 uppercase, `laurierPurpleLight`) → title Bold 16, one line → host Bold 13 in the organizer accent → map-pin row → clock row → bottom row with HostLogos 28 and "View details" SemiBold 13. Bookmark (30×30) top-right, 17dp inset; it toggles save without opening the card.

**HomeEventListRow:** poster 71×71 r24; title SemiBold 15.5, tracking −0.29, 2 lines, 28dp right padding for the bookmark; meta line (calendar icon 11 + "Today/Tomorrow/EEE MMM d, h:mm a" or "All day"/"Time TBA" · trending saves · pin + short place), Medium 12.85, one line; host logos 16 + host summary SemiBold 13 in accent. Bookmark is a 44×44 hit area top-right.

**States**
- Loading the first feed: `EventListSkeleton(4)`.
- Empty (no upcoming events on this campus or category): "Your Next Plan Awaits" with a category-specific message, plus a gold "Discover events" button that switches to the Discover tab.
- **Search active:** the feed is replaced by results.
  - Header: "N results" / "No matches" / "Related events".
  - When the query was understood as filters, show the "understood" row.
  - Results are `HomeEventListRow`s, capped at 60.
  - No matches: "No Matches — Try a club, venue or another word." A related-search progress indicator shows while related results resolve.
  - Search logic ports `SmartSearch.swift` and `EventSearchQuery` (or `/v1/search/interpret`).

**Interactions:** pull to refresh (force refresh, then re-snapshot Saved); the profile avatar pushes Profile/Settings (stub in M1); the points pill opens the Points & Streak sheet (stub in M1); campus or category changes reset paging to 20; scrolling dismisses the keyboard.

**Acceptance:** side-by-side screenshots against iOS (same device width, light and dark) match at the pixel level for the header, chips, card and row; carousel rules give identical sections for the same cache.

---

### Screen 2: Calendar
**Port from:** `Views/Calendar/EventCalendarView.swift` (1,034 lines), `CalendarFilterSheet.swift`, `Components/WeekCalendar.swift`, `DayTitleBar.swift`

**Anatomy**
1. **Purple header** (navigation bar hidden):
   - `CalendarHeader`: campus thumbnail and campus picker ("Wilfrid Laurier University") on the left; the date-range menu (Today / This week / Next week / Whole month) and an events-map button on the right.
   - Below it, 9dp down: **CalendarWeekStrip**, a horizontally paging week strip 70dp tall. Each day is a weekday letter over a date number. The selected day or range sits in white discs, today in a faint disc, and past days are dimmed.
   - 12.8dp gap to the card.
2. **Day card** (`sheet` colour, top corners r56, over black):
   - Grab handle 36×4.3, r3, 11.7dp from the top.
   - **Day title bar:** a 44dp chevron ‹ on each side, title centred in `sectionTitle` ("Tuesday, December 9th" / week range / month), cross-fading on change, shrinking to 80% minimum. Padding h17, t9, b9.5.
   - **Filter row**, horizontal: filter button (sliders; filled when filtering) → Sort menu → "Free" pill → one pill per category with icon and tint. Spacing 7.5, padding h19.5, then 23dp bottom.
   - **Event list:** `CalendarEventRow`, spacing 16.2, padding h19.6. Rows show the date when the scope isn't Day.
3. **Pull-down month:** dragging the card down reveals a **month pager** behind it. The month grid starts exactly where the week strip draws (so it reads as the strip growing), with row height 44 and 4.5 rows uncovered. Picking a day closes it. Build the month pages lazily, on the first drag.
4. **Horizontal paging of the card:** swiping the card's content pages the active range (day, week or month) and keeps scope and filters. The range spans two years either side of the current month.

**Scope model** (port `CalendarScope`, `CalendarPreset`, `CalendarSpan` as pure Kotlin with unit tests): day/week/month titles with ordinal suffixes (1st, 2nd, 11th…), step forward/back, anchor computation (week start by locale).

**Reveal animation:** on first appearance the title, then the pills, then the rows fade in, staggered (title +0.03s, pills +0.08s, Free +0.15s, categories +0.19s + 0.04 each up to 3, rows +0.22s + 0.065 each up to 7). Skip it when the system's "remove animations" setting is on.

**States**
- Refreshing with nothing for that day: skeleton.
- Empty: "A Little Space in Your Day", with messages for filtered, branch and default.
- Pull to refresh on each list refreshes that day with force.

**Data:** `refresh(for: selectedDate)` on every date change (the Worker returns that month plus the next two). Events are deduped by ID, then filtered (`CalendarFilters`) and sorted.

**Re-tap the tab:** back to Day scope and today.

**Branch mode** (`branch != null`, reached from Discover → Campus branches): same screen, the branch's colour (Students' Union `#25358D`), a branch header with "N upcoming events/games" and an official calendar link, and a visible top bar with back. Build it in this screen, because Discover depends on it.

**Acceptance:** week/month paging, the drag-to-month gesture and the filter sheet behave like iOS. Unit tests cover scope math across DST and month boundaries in America/Toronto.

---

### Screen 3: Discover
**Port from:** `Views/Feed/DiscoverView.swift`, `Components/DiscoverSections.swift`, `Components/BrowseComponents.swift` (`ClubStrip`), `Categories/CategoriesGridView.swift` (`CategoryBrowseChips`), `Categories/CategoryClubDetailView.swift`, `Search/EventSearchView.swift`

**Anatomy**
- Top bar: title "Discover" (or "Search" while searching), inline, with an **always-visible search field** under it ("Search events, clubs, venues…").
- Page background `PageBackground(plain: true)`.
- Scroll content (padding h20, top 12, bottom 96, sections 28dp apart, section titles in `sectionTitle`):
  1. **Browse by Category:** category chips that open category pages.
  2. **Daily Game:** a Hawkle entry card ("Hawkle" Heavy 24, "Guess the Laurier word in 6 tries" 14 at 80%). The tap opens Hawkle; in M1 it's a placeholder screen.
  3. **Campuses:** horizontal row of 184×184 photo cards, r18, 1dp white 25% stroke.
     - The lower part of the photo is blurred (mask clear at 42% → full at 85%) under a black 0→80% gradient (from 35%).
     - Top-left: a 42dp glass badge with the campus icon. Bottom-left: campus name, title3 Bold, white.
     - Cards: Waterloo, Brantford, Milton. Each pushes the campus page.
  4. **Campus branches:** a list of rows with a 66dp square branch mark, title Bold 16, summary 13 (2 lines) and a chevron, separated by dividers. Each pushes the branch page (overview with expandable 4-line text, official link, outline Follow, Upcoming/Past underline tabs).
  5. **Clubs strip:** `ClubStrip`, a horizontal row of followed and popular organizers.
  6. **Upcoming Events:** a horizontal **3-row grid** of `EventRow`s, each 330dp wide with a divider, 24dp column spacing, 396dp total height, showing the first 9 upcoming events. Loading shows `DiscoverGridSkeleton`; empty shows "Nothing Here, Yet".
- **Create FAB:** 56dp circle bottom-right (18 trailing, 14 bottom).
  - Fill `laurierPurpleLight` (gold in dark mode), white `+` (black in dark), Semibold 22.
  - White 18% ring, shadow black 25% r10 y5.
  - Hidden while searching, with a scale and fade transition.
  - Opens Create Event, which is out of scope for M1 (open a placeholder).
- **Search mode** (the field is focused or has text): the content swaps to `EventSearchContent` with category capsule filters. Ending search clears the query and the category.

**Interactions:** pull to refresh; scrolling dismisses the keyboard; re-tap scrolls to top.

**Sub-screens needed in M1:** campus page and branch page (reusing the Calendar branch mode for its calendar link), category page, organizer page (overview, socials, Upcoming/Past). Follow buttons write to `FollowStore` and must feed Home's "From clubs you follow".

**Acceptance:** every section renders from the same data as iOS, follows round-trip to Home, and search returns the same results as iOS for a fixed set of 20 queries (keep the queries as a test fixture).

---

### Screen 4: Bucket
**Port from:** `Views/BucketList/BucketListView.swift`, `BucketSheetView.swift`, `BucketHybridCardsView.swift`, `BucketRoadmapView.swift`, `BucketCardKit.swift`, `BucketDetailSheet.swift`, `BucketCompletionSheet.swift`; data `Data/BucketListStore.swift`, `BucketListModel.swift`, `BucketListCatalog.swift` (+ `docs/bucket-list-catalog.json`), `BucketPhotography.swift`, `BucketEventMatcher.swift`

**Anatomy**
1. **Purple header** (navigation bar hidden):
   - `BucketSheetHeader`: campus thumbnail and picker (Waterloo / Brantford), the subtitle "Bucket List · N experiences", a points pill (HawkCoin + total), and the **view-mode toggle**: *Campus experiences* (list icon) or *Your journey* (bar-chart icon).
   - **Progress**, 12dp below: "X of Y experienced" SemiBold 13, then a 12dp capsule track (white 14%) with a gold fill (minimum 12dp wide) that animates. Padding h19.6, bottom 16.
2. **Light sheet** (r56 top corners, `sheet`):
   - The mode title in `sectionTitle` cross-fades, min height 44.
   - **Search field**, padding h19.5, b10.
   - **Filter row:** filter menu (year, category, reset) → sort menu → "To do" / "Done" pills → one pill per `BucketCategory` with its icon and colour. Spacing 7.5.
   - Content scrolls (top 8, bottom 96) under an 18dp sheet-colour fade at the top edge.
3. **Campus experiences (Hybrid cards):**
   - Sections headed by `BucketSectionHeader` and a done/total pill (gold with black text when the section is complete, otherwise `pillBackground`).
   - A **mosaic** of rows (`BucketMosaic.rows`): one wide card, or two tall cards side by side, 12dp spacing, h16. A single column at accessibility font sizes.
   - **HybridCard**, r22: a photo fill with a **feather blur** (radius 24, from 40% to 80% of the height) and a gradient tinted with the **colour sampled from the photo** (black 16% at 0 → clear at 28% → 72% at 68% → 95% at the bottom).
   - Card text, bottom-aligned: category SemiBold 13 at 82%, title Bold 24 wide / 20 tall (4 lines), description 14 at 78% (2 lines, wide cards only).
   - Heights 230 (wide) / 270 (tall), scaled with font size. A completion pill sits top-right.
   - Long-press offers quick-complete (`bucketCardInteractions`).
   - Android: sample the colour with **Palette** (androidx.palette) and cache it per asset. Blur with `RenderEffect` on API 31+, or a pre-blurred bitmap or plain gradient below that.
4. **Your journey:** `BucketRoadmapView`, the progression roadmap.
5. Tapping a card opens the full-screen **BucketDetailSheet** (completion, grouped "tried" options, related events from `BucketEventMatcher` or `/v1/bucket/match`). Completing one awards points through the streak store and shows `BucketCompletionSheet`.

**States:** empty filter result shows "No Experiences Found" with a "Clear search and filters" pill.

**Acceptance:** the catalog, filters, sort and completion persistence match iOS; points totals match the Home pill; the cards' sampled colours look visually equivalent.

---

### Screen 5: Sports (Scoreboard)
**Port from:** `Views/Sports/SportsView.swift`, `ScoreboardSportsView.swift`, `SportsBoard.swift`, `USportsComponents.swift`, `GameSheet.swift`, `GameDetailView.swift`, `GameStatsSections.swift`, `GameDetailData.swift`, `Components/TeamLogos.swift`, `TeamColors.swift`; data `Data/USportsStore.swift`, `HawkstopKit/USports*.swift`, `LaurierAthleticsFeed.swift`, `AthleticsPosts.swift`

**Anatomy:** a dark, Laurier-purple-tinted scoreboard after Apple Sports.
1. **Header:**
   - `laurier-shield` (34dp tall) and "Sports" Bold 30 white.
   - `GameDayStaffButton`, shown to athletics staff only; hide it in M1.
   - **Team menu:** a white glass capsule showing the current filter ("All teams", "My Teams" or a team name, with fade-out overflow at 140dp). The menu lists All teams, My Teams and a "Golden Hawks" section of every team with its sport icon, plus "Edit My Teams".
2. **Next-game banner** (dismissible): gradient `#1B2A8C` → `#4B1B9C`, r22, padding 16.
   - Headline "{Sport} is home / plays {today|tomorrow|on Day}." in white.
   - Subline "Tap for game details and tickets" (or "…details") at 70%.
   - Opponent logo 52dp; × dismiss button 30dp.
3. **Tabs:** Results / Today / Upcoming. Headline, bold and white when selected, medium at 50% otherwise. Min height 44, divider under.
   - Default: Today if Laurier plays today, otherwise the next game day.
   - Results covers the last 2 weeks (most recent first). Upcoming covers the next 3 weeks.
4. **Game list:** grouped by day and sport. My Teams come first, then the others alphabetically.
   - **ScoreboardRow:** Laurier on the left. Records are replaced by scores once a final is posted, and the loser's score dims. The time is centred with Home/Away under it; all-day tournaments show neither "Started" nor "TBA".
   - Result priority: Laurier's own feed, then U SPORTS live/final.
5. **Around U SPORTS:** the league day under Laurier's games (yesterday's results, today's slate or tomorrow's). A card with black 28% fill, r26 and a white 8% stroke.
6. **Game sheet:** tapping a row opens `GameSheet`, where every on-screen game is one swipe away, with `GameDetailView` (box score, stats, tickets).
7. **My Teams editor:** star teams. This is the **same follow** as organizer follows, so they show up in Home's followed carousel.

**States:**
- Loading: `FixtureRowSkeleton`.
- Empty with My Teams and no teams: "No teams yet", star copy, and a "Choose Teams" button.
- Other empties use the per-tab copy from `emptyMessage` (e.g. "No Golden Hawks games today" plus "Next: Sport, Day").

**Data:** `refreshAthleticsSeason()` on appear (current and next two months), plus the U SPORTS league day.

**Acceptance:** for a fixed date (iOS debug `-HawkstopSportsDaysAgo` equivalent → Android debug intent extra), the scoreboard shows the same games, scores and ordering as iOS.

---

## 5. Milestones

| Phase | Scope | Exit check |
|---|---|---|
| **0. Foundation** | Repo, Gradle, CI (assemble + unit tests), tokens, fonts, FA icons, asset export, models, Worker `/v1/events` + Android repository + cache, tab shell, basic event detail | Five empty tabs with a correct bar; events load offline and online |
| **1. Home** | §4 Screen 1 + Saved list + "See All" lists + search | Screenshot parity, light and dark |
| **2. Calendar** | §4 Screen 2 incl. month pull-down, paging, filter sheet, branch mode | Gesture parity + scope unit tests |
| **3. Discover** | §4 Screen 3 + campus/branch/category/organizer pages + follows | Follows feed Home; search fixture passes |
| **4. Bucket** | §4 Screen 4 + detail + completion + roadmap | Progress and points match iOS |
| **5. Sports** | §4 Screen 5 Scoreboard + game sheet + My Teams | Fixed-date parity |
| Later | Full event detail (pull-to-dismiss cover, share sheet, weather, map, add to calendar), Create Event + covers, Settings/Profile, streak/points celebrations, Hawkle, FCM push, Safety, Indoor Lab, Sports Match list | |

## 6. Verification: Android phone screenshot vs iOS app (every screen)
A screen is **done only when a screenshot from a real Android phone matches the same view in the iOS app, 1:1.**

1. **Same data:** run both apps on the **same cache fixture** (export iOS's `events.json`, load it on Android with a debug flag) and the same date/campus, so the content is identical.
2. **Capture the pair:**
   - Android: screenshot on the physical phone (`adb exec-out screencap -p > android.png`).
   - iOS: screenshot of the same view in the iOS app (simulator or device).
   - Same state in both: tab, scroll position, selected chip/day/filter.
3. **Compare side by side** at matched width (scale both to the same dp/pt width) and check:
   - layout: positions, spacing and paddings
   - sizes, corner radii, colours
   - fonts and weights, icons
   - text and copy
   - states: loading, empty and search
4. **Pairs per screen:** default view, light + dark, each empty/loading state, and every sheet/menu the screen opens.
5. **Record** every pair and any differences in `docs/android-parity.md`. Mark each difference **fixed** or **intended** (an Android convention: system back, share sheet, status bar). An unexplained difference fails the screen.
6. Also check:
   - TalkBack labels match iOS `accessibilityLabel` copy.
   - At 200% font scale nothing clips, matching iOS Dynamic Type.

Each screen's **Acceptance** line in §4 is met only through this screenshot comparison.

## 7. Open questions
- Should iOS also move to `/v1/events` (D3) once Android uses it, so both share one parser?
- Package name / application ID (iOS uses `ca.hawkstop.wlu` in the Worker and `ca.hawkstop.ios` in the README).
- Play Console account and signing: who owns them?
- Is there a Figma file (Hawkstop-MVP, referenced in code comments) to use as a second parity reference?
