# Laurier Athletics schedule import

## Ticket descriptions — December 4, 2026

Athletics event and game screens now enrich the schedule with the public UniversityTickets description, preserving doors-open times, each doubleheader tip-off, paragraph breaks, bullets and streaming links. Descriptions are cached by canonical ticket URL for one hour and retained offline. Loading tries HTTP first, then a bounded WebKit render; browser checks and missing descriptions never replace existing copy with error-page text.

The Battle of Waterloo listing (`id=1986`, January 8, 2027) also has the organizer copy supplied in the issue as a fallback, verified against its public browser page: doors 5pm, women's tip-off 6pm, men's tip-off 8pm. This fallback matches the ticket ID and Toronto event date only. Other blocked pages retain their schedule descriptions until a successful refresh. Published fixture start times are unchanged; the ticket page's 6pm start applies to the women's game, while the men's game keeps its own 8pm start.

Investigated November 3, 2026. Sources are the public [athletics homepage](https://laurierathletics.com/index.aspx), [Baseball schedule](https://laurierathletics.com/sports/baseball/schedule), and [Composite Calendar](https://laurierathletics.com/calendar).

## Observed findings

The composite calendar's shipped page JavaScript calls `$.getJSON("/services/responsive-calendar.ashx", { type: 'month', sport: self.selectedSport(), location: self.selectedLocation, date: self.selectedDate() })`. Its default sport is `0` (All Sports) and location is `all`.

A successful direct public HTTP request to [November 2026 JSON](https://laurierathletics.com/services/responsive-calendar.ashx?type=month&sport=0&location=all&date=2026-11-01) returned an array of dates, each with nullable `events`. There is no API key or authenticated browser session. The observed response contained 36 event occurrences and 35 distinct game IDs, across seven sports. The grid response included adjacent-month dates through December 5. Repeated IDs must be deduplicated across dates and requested months.

Game records supply an integer ID, local `date`, display `time`, sport title/shortname, opponent, `location`, home/away indicator, optional tournament, optional real ticket URL, optional no-play text, and status code. Current future records used status `A`; September completed games used `O`. These opaque codes are not treated as cancellation labels. Explicit cancellation/postponement text is omitted rather than appearing as an active game. Rescheduled records with the same ID replace their former dates on refresh.

The Baseball page also embeds schema.org `SportsEvent` JSON-LD. It currently represents the 2026 season and provides start/end values that are identical. Its iCalendar-style source was not needed because the composite JSON exposes all teams with stable game IDs through one request per month.

## Implementation and integration

`LaurierAthleticsFeed.fetch(month:session:) async throws -> [CampusEvent]` fetches one official composite calendar grid. `endpoint(month:)` exposes its URL, and `parse(_:importedAt:)` parses retained fixtures without network access.

The app integration should request the selected month and optionally prefetch adjacent months, deduplicate by `laurier-athletics-{gameID}`, and retain the last successful feed if a network response fails. The feed validates HTTP status, enforces a response size bound, and rejects HTML/error bodies rather than treating them as an empty successful schedule.

Each imported record has the Athletics branch, an Athletics category, sport/Home/Away/Neutral tags, its source's actual location, and a link back to the public calendar. A real source ticket URL is preserved if supplied. It does not claim a game is free. All organizers are Laurier teams, including away games; away venues are not changed to Waterloo.

The public response does not provide genuine game durations or event poster art. Imported `endDate` equals `startDate` to preserve the unknown duration. A missing or TBA display time is marked `isTimeTBA` and is not presented as an actual midnight game. These records require the app's Time TBA rendering and countdown suppression. The official Golden Hawks logo is supplied as `remoteLogoURL`, and the opponent logo path/filename is decoded into `remoteOpponentLogoURL`. Both the official own-team `site.png` and McMaster `l13.png` URLs returned HTTP 200 in this investigation. These are team logos, not misrepresented as event poster art; the app can render a fixture card from both teams when a poster is unavailable. Ontario local timestamps are interpreted in `America/Toronto`, with normal DST handling. This is an institution-local timezone inference from the source's offset-free schedule times, not an explicit timezone field in the payload; venue-local time for an out-of-province fixture has not been independently verified.

This endpoint is a public implementation detail, not a documented API compatibility guarantee. Schema or hosting changes can require a parser update. Future-season events are only available when Laurier publishes them. Do not generate a later date for a past Baseball season.

## Verification

- `HAWKSTOP_LIVE_FEEDS=1 xcrun swift test --filter LaurierAthletics`: three tests passed, including a real public URLSession request.
- Retained fixture covers stable IDs and duplicates, Home/Away labels, Toronto DST conversion, true ticket links, TBA times, zero invented duration, cancellation, malformed date rejection, and an HTML error response.
- The live test is opt-in so ordinary package tests are deterministic/offline.

Evidence was collected through ordinary HTTPS and source inspection. REA MCP tools were absent. The requested skill's recovery diagnostic (`npx -y rea-agents@latest doctor --client codex --json`) reported an unsupported Node 25 runtime and client configuration drift. No runtime or client settings were changed, and these observations are not represented as REA Evidence IDs.

Retained response SHA-256 values (temporary captures; test fixture retains only the relevant fields):

| Capture | SHA-256 |
| --- | --- |
| Baseball schedule HTML | `2e3303274a9e675b67293a9322b111f7af29b8601b059b3ca2ef70ae6a9c1b89` |
| Composite calendar HTML | `2d54b665dc3ba2507f6d47accca81c81aefe982aa01d8b133ef83e7c0cefd021` |
| November month JSON | `d474ac8fc65baefa4d28cfd36f6ebaa6ab60e1b27956aec2f5fe57e49aad83c9` |
| September month JSON | `8c4a58e410e434144d7ec813938d9c8c5cad5d50b2d71f05c0e7e8def0dac232` |
