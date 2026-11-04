# Laurier general events feed investigation

Observed November 3, 2026. Target: https://events.wlu.ca/index.html.

## Public integration

The university's HTML explicitly links a public JSON export at https://events.wlu.ca/_data/current-live.json and iCalendar export at https://events.wlu.ca/_data/current.ics. Its inline `currentDataURL` points to the same JSON; no authentication, private token, or browser session is required. The app uses that published JSON instead of scraping rendered event cards.

The captured export contained 182 records, with `lastPublished` of `Tue Nov 03 12:00:07 EST 2026`. It describes coverage as all upcoming events plus events from the previous month. Twenty-four records carried an image URL and seven carried recurrence definitions. These are observed counts, not guarantees of future coverage. The `cmsEventCount` field is not used as a completeness guarantee.

`LaurierEventsFeed.fetch(session:now:)` performs an HTTPS request with cache revalidation and HTTP status validation. `parse(data:now:)` maps stable university record IDs, source page/registration URLs, department/host, location text, categories, contact email, all-day flags, and optional remote artwork into `CampusEvent`. Unavailable price, geocoordinates, street addresses, and end duration are not invented. A missing end uses the same instant as start, so the UI can omit a duration. Missing locations remain empty addresses and direct people to the source page.

## Recurrence evidence and limits

Published code at https://events.wlu.ca/_files/js/hh-events.js (`recurData`, around lines 1560–1710, and `checkCancellations`, around line 1719) expands daily/weekly/monthly/yearly rules and compares cancellation dates by day. The importer implements those frequencies, weekly day selection, interval, monthly day-of-month / weekday-ordinal, same-day cancellations, and stable occurrence IDs. It honors the published until **instant**, including midnight boundaries. It preserves the initial numeric UTC offset because the university code uses `moment.parseZone` rather than a named timezone; changing that automatically at daylight-saving boundaries would diverge from the published site's recurrence behavior. This can cause a displayed local hour to shift after DST; university calendar semantics remain the authority.

Recurrence expansion is bounded to 32 days before refresh through 550 days after refresh, and capped defensively in iteration count. Non-recurring records are retained as published. Unknown recurrence frequencies retain only a known original occurrence; unsupported future schema changes cannot manufacture extra events. HTTP/schema failures throw so the app can retain its previous successful data.

No dedicated global cancellation/status field was observed in the current feed. Explicit recurrence cancellation dates are excluded. Cancellations encoded in a title remain visible as the publisher wrote them; the importer does not infer a hidden status.

## Evidence provenance

The requested reverse-engineer-anything skill was read. REA MCP tools were absent. A read-only `npx -y rea-agents@latest doctor --client codex --json` reported stale/missing registration and unsupported installed Node 25.2.1. No configuration, engines, or runtime were changed. The successful observations above came from ordinary HTTPS `curl` downloads and source inspection, **not REA evidence records or browser execution**. No REA Evidence IDs are claimed.

SHA-256 of the inspected artifacts:

- `index.html`: `6d3e374d0e0ffd9e6a4d97a2baa74360153b21810571131cfb3f8259709ba972`
- `current-live.json`: `0eeb9d1c9f0f402c00055a132c261e2a4425854cd403b96224a6bef1f2c52a64`
- `hh-events.js`: `f94f589cbaf9d650e5c9776156404c8e4e9b4d219652cda793bcda6e312d1957`

Fixtures in `LaurierEventsFeedTests.swift` contain a small selection of the observed public feed, including multiple categories, remote images, recurring schedules, and cancellations. Tests also check bad envelope rejection and stable occurrence identity. Refresh scheduling, UI error presentation, and durable cache integration belong to the app's EventStore.

## Validation

`xcrun swift test` passed the package's 15 tests during implementation. Then `HAWKSTOP_TEST_LIVE_WLU=1 xcrun swift test --filter university` passed all five university-specific tests, including the actual HTTPS fetch: 250 mapped occurrences, 27 with remote artwork, on November 3, 2026. Date-only/all-day input, entity decoding, and missing-end handling are covered. The network test is opt-in so normal test runs do not depend on the university website being online.
