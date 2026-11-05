# Hawkstop iOS

Independent native iOS scaffold beside `Hawkstop flutter`. Open `Hawkstop.xcodeproj`, select the **Hawkstop** scheme, and run on an iPhone simulator. Requires Xcode 26+ with Swift 6; deployment target iOS 17. No CocoaPods or remote dependencies.

## Structure

- `Hawkstop/App`: SwiftUI lifecycle and root state ownership.
- `Hawkstop/Theme`: Laurier palette, obsidian surfaces, glass and button styles.
- `Hawkstop/Views`: Home, Discover/search, Calendar, Campus map, Settings/profile, tickets, event details and shared components.
- `Hawkstop/Data`: Observation store with live feed refresh, offline event cache, device-local bookmarks, subscriptions and organizer follows.
- `Packages/HawkstopKit`: local Swift package for Sendable models, public feed clients, recurrence parsing and fixtures.
- `docs/migration-plan.md`: original migration brief, retained as reference.

## Verify

```sh
xcodebuild -project Hawkstop.xcodeproj -scheme Hawkstop -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
cd Packages/HawkstopKit
xcrun swift test
```

Select a development team and confirm the provisional `ca.hawkstop.ios` bundle ID before running on a physical device.

## Scaffold scope

Navigation uses Apple’s native Liquid Glass tab bar on iOS 26+, with the custom floating material bar retained on iOS 17–25. Both versions share tab selection, navigation and event sheets.

iOS 26+ controls use shared native glass/glassProminent button styles with Laurier tints. Event details use a full-screen blurred poster background and the supplied Luma reference’s title/host/date hierarchy, neutral white Liquid Glass quick actions, full-width location map, About/Contact panels, and a floating registration capsule. The hero preserves aspect fill and scroll blur, blending into the background at both edges with gradient-masked transparent blur bands and an outer alpha fade.

The feed has category filters, an event detail sheet with scroll blur and stretch, organizer following, persistent bookmarks, category navigation and an interactive campus map. Artwork uses native gradients and SF Symbols. Reduced Motion is respected; controls have accessibility labels.

The running app refreshes three public sources automatically: Laurier’s published events JSON, the Laurier Athletics all-team calendar, and Rubric university 280 search/details. Refresh runs when the app opens or becomes active, with a 15-minute in-session freshness interval and pull-to-refresh. Athletics initially loads the current and next two months; calendar paging requests the selected month and following two. Events are cached in Application Support for offline use, and one unavailable source does not clear the others. Bundled Rubric records are startup fallback until a successful live import; old saved records can remain accessible.

Posters and organizer/team logos are separate remote fields. Uploaded source posters use aspect fill; missing posters use an organizer placeholder or athletics matchup with official Laurier/opponent marks. Rubric’s stock patterns are excluded. No actual poster is fabricated when a source supplies none. Rubric loads all listing pages, enriches the first 20 nearby events, and fetches further details on tap. The public endpoints have no guaranteed integration contract, so failures retain available cached data. Investigation records are in `docs/general-feed-investigation.md`, `docs/athletics-feed-investigation.md`, and `docs/rubric-feed-investigation.md`.

Attendance and rewards are not fabricated for imported events. The floating source button opens the organizer’s event or ticket page. Share opens a poster preview sheet with Messages, WhatsApp, poster export, Copy URL and native More sharing options. Add to Calendar opens Apple’s prefilled event editor without reading personal calendars. Authentication remains unconnected; saved events and follows remain device-local.

Campus Organizers uses the independent Rubric society directory plus an official Students’ Union club snapshot, including organizers without upcoming events. Organizer pages load overview text, published social/contact links and Upcoming/Past event history on demand, cached separately from the main event feed. See `docs/rubric-organizer-investigation.md` for source contracts and coverage limits.

Next: add account authentication, shared organizer publishing, confirmed registration and richer campus wayfinding. Add final brand artwork and an app icon before distribution.

## Current UI navigation (November 3, 2026)

Tabs are Home, Discover, Calendar, and Campus. Home contains For You, Following, and Saved feeds. Discover switches to search results and capsule filters while its native search field is active. Calendar pages horizontally in Month or Week mode and displays events or saved/registered plans for the selected day. A text-and-chevron contextual menu below its title selects a department calendar. Residence and LOCUS/FYLP have official links; their separate feeds are not imported yet.

The profile avatar opens native grouped Settings with local profile editing, appearance, notification preferences, permissions, organizer support contacts, and app information. Category subscriptions and club/organization follows persist locally and populate Home’s Following feed. Notification delivery and account authentication are not connected yet.

Discover campus branches open shared event detail pages with an overview, official calendar link, outline Follow control and Upcoming/Past underline tabs. Branch follows persist using reserved `campus-branch-{rawValue}` IDs and include that branch’s upcoming events in Home’s Following feed. Organizer and branch overview text starts at four lines and expands or collapses when tapped.

Event details present as a full-screen cover with the supplied Full-Screen-Sheet example’s distance/velocity pull-down behavior. At the scroll top, the event follows a downward drag and either snaps back or dismisses; scrolling within the event remains independent. During a pull, the fixed-size event surface scales down into a rounded card over a stationary, dimmed presenting page. Its canvas and corner radius stay constant, and a continuous resistance curve keeps the bottom edge visible without changing crop height. The card returns to full size on a cancelled pull; the presenting page is never transformed. Share and organizer panels remain native nested sheets. The implementation supports iOS 17+, respects Reduce Motion, and keeps Close and VoiceOver escape actions.


## Local event creation — November 4, 2026

Discover’s + button opens Your Events, with Create, Edit, and Delete. Residence and LOCUS / FYLP branch pages also have a + shortcut. The composer uses a cover-tinted background, compact fields, grouped Start/End rows with wheel pickers, and pushed editors within one navigation flow inspired by the supplied Luma screenshots, with the campus-specific fields from the supplied Figma screenshot. It supports multiple campuses, in-person/virtual/hybrid attendance, RSVP with an external registration link, building/room, formatting controls, multiple tags/categories, target audience, what to bring, and an Instagram reference. Times use America/Toronto.

The cover picker contains twelve original vector designs in themed collections, searchable by theme, plus Photos uploads. Artwork is stored as a JPEG in Application Support; no external image service or API key is needed. Created events and drafts are stored separately from imported feed caches. Local events appear in their branch, normal feed/search/calendar, and Following when the branch is followed. Saved-event notifications use the existing reminder system. Creating an event does not publish it to other devices, award points, or confirm a registration. Local events without a registration link use Add to Calendar as their primary action.

Draft changes save locally, with Restore Draft on reopening. Edits are saved only when confirmed. The Your Events list provides deletion confirmation. Stored poster filenames are relative to the app’s Application Support folder so restored records do not depend on a previous container path.

Add to Calendar uses EventKitUI’s system event editor. The user reviews the details, chooses a calendar, and saves or cancels. TBA entries use all-day dates with an explicit note; timed listings with no end use an editable one-hour suggestion with a note. This is a calendar export, not ongoing calendar synchronization.


All custom creation editors push inside the composer’s existing NavigationStack. Cover selection, description, location, tags, audience, requirements, and Start/End editing share the same cover-derived background and return via Back or Done. Native Photos remains the system picker. Draft restoration is loaded once per composer session, so returning from an editor cannot reset the active draft.

## Pexels event covers

The cover editor defaults to Photos with curated Pexels images, a debounced search field, explicit pagination, photographer links, and a prominent Pexels credit. Hawkstop Covers and Photos-library uploads remain available within the same navigation flow. Selecting a photo downloads a bounded-size JPEG into local poster storage before returning to the form; its provider/photographer metadata persists in the draft and event, with a credit link in the form and event details. Switching to an original cover or uploading a photo clears the previous provider credit.

The app calls `GET /v1/covers/pexels?query=…&page=…` on the existing Hawkstop Worker. Empty queries use Pexels curated photos; nonempty queries use search. Results are normalized to photo/thumbnail URLs and credit metadata, with 24 results per page. Provider responses are cached for 24 hours, and failures/rate limits expose retry states. `PEXELS_API_KEY` is stored as a Worker secret, never in Swift source or the app bundle. Set it with `wrangler secret put PEXELS_API_KEY` in `Backend/notify-worker`, then deploy. No key belongs in this README or a checked-in config.

Validation: `node --test Backend/notify-worker/tests/pexels.test.ts` checks normalization, upstream authorization, caching, URL host validation, pagination validation and rate-limit errors. Swift package tests check photo-credit persistence and compatibility with older drafts.
