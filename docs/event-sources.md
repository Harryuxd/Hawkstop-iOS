# Event sources

## Live imports — November 3, 2026

The app now refreshes Laurier general events, Athletics team fixtures, and Rubric university 280 automatically, with local event caching and per-source failure isolation. See [general calendar evidence](general-feed-investigation.md), [Athletics evidence](athletics-feed-investigation.md), and [Rubric evidence](rubric-feed-investigation.md) for observed endpoints, media fields, date handling, and integration limits. Uploaded posters, organization logos and opponent logos remain distinct; missing artwork uses a fallback.

## Original bundled snapshot

The following records document the initial UI preview and remain bundled as startup fallback. They are superseded by successful live Students’ Union imports.

Imported November 2, 2026. This is a bundled snapshot for UI review, not a continuously synchronized calendar.

Source: [Laurier SU Club Events](https://www.yourstudentsunion.ca/club-events). The page embeds [Rubric’s Laurier calendar](https://campus.hellorubric.com/search?country=CA&state=Ontario&type=events&universityid=280&iframe=true&showall=true). The calendar’s public search returned 242 listings at import time.

Selected current events with uploaded posters:

| Event | Date in Toronto | Original listing |
| --- | --- | --- |
| Dias de los Muertos | November 2, 2026 | https://campus.hellorubric.com/?eid=80168 |
| LOC Biweekly Meetings | November 3, 2026 | https://campus.hellorubric.com/?eid=74169 |
| Breakfast on AUS & Merch Sale | November 4, 2026 | https://campus.hellorubric.com/?eid=89620 |
| Fall Cleanup & Social | November 4, 2026 | https://campus.hellorubric.com/?eid=85237 |
| Pottery Smash | November 4, 2026 | https://campus.hellorubric.com/?eid=87114 |
| Laurier Poker Club - Poker Tournament | November 6, 2026 | https://campus.hellorubric.com/?eid=86429 |

The imported JSON preserves source IDs, descriptions converted from HTML to plain text, dates, host names, organizer contact email, price labels, ticket status and original listing links. Categories are mapped into Hawkstop’s existing taxonomy. Source venue coordinates are used directly by MapKit. Campus-level locations are displayed as campus-level locations; no room numbers are invented.

Six original event posters and six club logos are bundled in the asset catalog. Source image URLs are retained in the JSON. Posters use centered aspect fill in the existing fixed hero geometry. Overflow is clipped consistently for portrait and landscape assets; detail feathering and scroll blur are retained.

The source gives Fall Cleanup & Social the same start and end time. The app displays its duration as “Not listed,” instead of inventing an end time. Ticket availability is not inferred from the price. The floating CTA opens Rubric, where the organizer manages registration.

No fabricated attendance counts or Hawk Points are shown for imported events. No 2024 archive records are used. Only public event and organizer display fields are included; no subscriber lists, viewer references or user account data are copied.
