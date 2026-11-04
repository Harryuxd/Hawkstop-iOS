# Students’ Union / Rubric automatic event import

Investigated November 3, 2026. Implemented in `RubricEventsFeed.swift`.

## Observed public contracts

- The user-provided [university-scoped Rubric search](https://campus.hellorubric.com/search?type=events&country=CA&state=Ontario&universityid=280) serves HTML containing `buildItemList`, which calls `makeCall("getUnifiedSearch", ...)`.
- Its shipped [`custom_merged.js`](https://resources.hellorubric.com/shared_resources/custom_merged.js?bpc=true) defines the API base as `https://api.hellorubric.com` and sends form-encoded POST fields `endpoint` and `details` (a JSON string). Ordinary public browsing needs no credentials or session ID.
- Search details: `countryCode: CA`, `state: Ontario`, `selectedUniversityId: 280`, `desiredType: events`, `sortType: Date`, `sortDirection: ASC`, `limit: 100`, incremental `offset`, `device: web_portal`, `version: 4`. The importer validates the response's selected university remains `280`.
- Search returns `totalItemCount`, `results`, Unix-seconds `sortindex`, `destination` (`/?eid=...`), event `image`, `societylogo`, `societyid`, `societyname`, event category `subtitle`, and price information. Three pages returned 275 distinct Laurier event IDs, from November 3, 2026 through April 22, 2027. Examples include TCF Laurier, AUS, and Laurier Debate Society. This is the university-scoped feed, not all Ontario universities.
- The shipped [`event_details.js`](https://resources.hellorubric.com/shared_resources/event_details.js) sends the same public proxy an endpoint string `https://appserver.getqpay.com:9090/AppServerSwapnil/event/details` and `eventId`. The response includes a full description, start/end display strings, address, coordinates, organizer, `bannerImageURL`, `logoUrl`, contact email, draft/status flags, and canonical event URL.
- Confirmed time semantics: search epoch `1793718000` for event `86168` equals November 3, 2026 at 10 AM in Toronto, matching the detail response. Its 4 PM end gives an actual six-hour duration. Detail end strings are parsed in `America/Toronto` with `en_US_POSIX`; the authoritative search epoch is retained for start dates.

The [Students’ Union club-events page](https://www.yourstudentsunion.ca/club-events) is a Wix page. A bounded inspection of its returned static HTML found no direct Rubric URL or structured event records. The user supplied the explicit university-scoped Rubric URL, which is the import source. This investigation does not claim that static Wix markup alone proves its current embedded calendar configuration.

## Implementation

- `fetch(session:now:)` loads all search pages (100 records each), deduplicates stable `rubric-{eventId}` identities compatible with bundled events, and enriches the first 20 events within 90 days, with at most five concurrent detail requests.
- `fetchDetails(for:session:)` loads the full description/end time/address and current artwork when an individual event is opened. It preserves existing event categories.
- Search pagination is bounded at 1,000 records. If the source grows beyond that bound, refresh fails rather than silently publishing a truncated replacement.
- A failed detail enrichment retains its valid search metadata and original listing link. It does not erase the entire listing. A failed search/university mismatch throws so app-level cache remains available.
- Missing end time stays `endDate == startDate`; no artificial duration. Missing venue is labeled “Location on event page”. Known drafts and explicit cancellations are omitted when detail data supplies those flags. “Offline” is retained as the source's ticket status and is not interpreted as cancelled.
- Source categories map to app categories; trivia maps to both Hobbies and Social. Generic “Other” is not displayed as a tag. Source raw category is otherwise retained. No description-based category inference is presented as publisher metadata.

## Artwork

- `image` / actual `bannerImageURL` populate `remotePosterURL`.
- Rubric's stock `portal.getqpay.com/assets/img/patterns/` images are placeholders, not event posters, and are excluded from `remotePosterURL`.
- `societylogo` / `logoUrl` populate `remoteLogoURL`, separately from poster art.
- Live validation returned **275 events, 37 actual event posters, and 275 organization-logo URLs**. Many organizers have not supplied an event poster; the importer cannot obtain artwork that the source does not publish. It does not substitute a club logo and call it a poster.
- Remote artwork remains at the publisher's URLs. Source asset names use the existing Students’ Union branch artwork as an explicit fallback.

## Validation and evidence boundary

`HAWKSTOP_RUBRIC_LIVE=1 xcrun swift test --filter rubricFeed` passed all three tests, including a real network import and on-demand detail request. Retained test snippets cover actual event metadata, UTC/local time agreement, separate artwork types, multiple category mapping, university mismatch, and drafts. Normal tests do not hit the live service.

REA skill was read and applied as the investigation workflow. REA MCP tools were absent; the parent investigation's doctor had already established unsupported Node 25/stale registration. The recovery guide says to continue supported work without repeating unchanged setup. This work used ordinary read-only HTTP inspection of public HTML, shipped JavaScript, and the endpoints those scripts actually call. No REA Evidence IDs were produced and no authenticated or hidden account operations were attempted.

Captured source SHA-256 values (ordinary HTTP evidence, not REA evidence):

- Search HTML: `e9273db1afcef4c62ba6ce2d4cf2c8fa99cef74f48dc9934f0ae82f26af6d79a`
- `custom_merged.js`: `171187a10661fd500c50118e821e4e199695ea0a497dee0c4e7e25cb50812ff8`
- `event_details.js`: `7853aad1066d5ad067e2c73d3377b8fb81e41358bfba1ec1f82e85eba6b6bf05`
- First search response: `f20fd7359459e758ca00ab6f9c8e438633cfcd5e8a7a512833a56532574aba8b`

These are internal browser contracts rather than a published versioned developer API. Endpoint/schema changes remain a future maintenance risk; cache fallback and parser tests are intentional.
