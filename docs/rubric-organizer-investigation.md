# Rubric organizer directory, profiles, and published history

Investigated November 3, 2026. Implements the user-supplied organizer [UXDSA](https://campus.hellorubric.com/?s=13831), [Rubric Laurier society search](https://campus.hellorubric.com/search?type=societies&country=CA&state=Ontario&universityid=280), and [official Students’ Union club directory](https://www.yourstudentsunion.ca/club-listings).

## Findings and evidence

| Question | Observation and evidence | Status |
| --- | --- | --- |
| Find organizers without upcoming events | `getUnifiedSearch` with `desiredType: societies`, university `280`, country `CA`, state `Ontario`, offset/limit pagination returned 237 Rubric societies over three pages. The university-scoped upcoming-event search is a different result set. Live Swift test verifies multi-page import. | Answered for current public results |
| Obtain profile and history | The organizer HTML calls `getSocietyLandingPage` with `societyid`, `domain`, and no login/session. Returned fields include `description`, `name`, `logo_uploaded`, `club_type`, social URLs and email parts. `sections` contains `Events.array`, including past cards. Live UXDSA response contains seven events, six past. | Answered for published landing-page history |
| Read card dates | `formatteddate`, such as `Wed, 21 Oct 2026, 6.00 PM`, is Toronto local time. Card `sortindex` is a rank (1, 2, ...), not the event epoch used by unified event search. Offline and live tests verify October 21 at 6 PM equals 22:00 UTC. | Answered |
| Fetch full past-event descriptions | Existing public event/details request accepts a past event ID. Event 85355 returns its description, Brantford address, coordinates, and an 8 PM end matching a two-hour event. | Answered |
| Understand `meta-achievements` | Shipped organizer JavaScript populates those anchors from `instagramurl`, `facebookurl`, `discordurl`, `tiktokurl`, `linkedinurl`. Email combines `societyemail` and `emaildomain`. Empty fields hide the link. These are social/contact links, not achievement data. | Answered |
| Join official club listings | Official Wix markup contains 206 club entries, 196 Instagram links, campus and faculty/SU grouping. It has no Rubric IDs in the inspected page. The app joins unique exact normalized names, then unique canonical Instagram handles. Shared handles remain ambiguous. | Answered within fetched HTML |
| Prove complete lifetime history | Landing-page cards expose published history. No evidence establishes that deleted/private/unpublished events or every historical record are available. | Unresolved beyond public landing-page coverage |

The official directory lists both UXDSA (Brantford) and UX Laurier (Waterloo) with a shared Instagram handle. Rubric separately identifies Waterloo’s UX Laurier as society 13729. Exact-name matching resolves the UXDSA campus, and official IDs include name and campus so a shared handle cannot collapse two entries. The combined live directory contains 249 entries: 237 Rubric societies and 12 unmatched official entries. Counts are observations, not permanent limits.

## REA use and limits

Read and applied `/Users/harryoluarry/.agents/skills/reverse-engineer-anything/SKILL.md` and its recovery, JavaScript, and runtime guides. No REA MCP tools were connected. `npx -y rea-agents@latest doctor --client codex --json` reported unsupported installed Node 25.2.1 and registration drift. No client config, Node, skill, or analysis engine was changed.

The standalone REA JavaScript analyzer nevertheless completed on an inert captured tree containing the page's extracted inline scripts and shipped `custom_merged.js`. No target JavaScript or account operations were executed. Complete evidence is retained locally under `.build/research/rubric-organizers/rea-evidence.json`; summary and source snapshots are beside it. This directory is ignored build/research output.

- Parent analysis Evidence: `ev_ca2e7f4564c1896501c01b4c11154a388b7b37cd5ea67d1d8b6aecc7993890e4`.
- Summary Evidence: `ev_70a0c089952e29922ce290e3653e788b4fa03999cda23ae8bbfc8880ef948f51`.
- Artifact SHA-256: `1d1333a18b2965625fe3c8df25ce2e8220bea1d92928a970e205e62db159ad94`.
- HTML SHA-256: `bd63e0b5f67a69f58081e1f3fd3deea816adb7f7414153e844f32a3f9d360531`.
- Extracted inline JS SHA-256: `44610a4e6bcc1df846a5d0ad05f0fcc670bb2c80c868a3953e2096ef1fb1ee4b`.
- Shared JS SHA-256: `171187a10661fd500c50118e821e4e199695ea0a497dee0c4e7e25cb50812ff8`.

REA reports partial semantic/application coverage, a per-file semantic node ceiling, and one recovered syntax source. Its static graph does not establish executed behavior or complete site coverage. The exact endpoint/field observations above are independently corroborated by ordinary read-only HTTP inspection and retained response fixtures, not presented as REA runtime observations. No REA native session was opened.

## App behavior

`RubricOrganizersFeed` loads the independent society directory, merges unmatched official entries, and loads one organizer landing page on demand. Source-returned overview, logo, social and contact links display on organizer pages. The official JSON resource is a dated source snapshot; Rubric directory/profile requests refresh live. An official-only organizer retains the official source link and accurately states when no Rubric history is linked.

Organizer pages separate Upcoming and Past, sorting past events newest first. Event card subtitles are venue labels, not categories. Stock pattern images remain excluded as posters. Source IDs and parsed dates remain stable, and missing durations are not invented. Full event details load on tap through the existing importer.

`EventStore` caches directory/profile/history snapshots independently from the main event catalogue, with a 15-minute profile freshness interval and pull-to-refresh. Failed refreshes preserve cached information and offer retry. Loading or opening historical events does not insert them into the main Discover feed or map; enriched history stays with the organizer cache.

## Verification

- Offline Rubric suite: 9 tests passed, 2 live tests skipped.
- Opt-in live organizer test passed: all directory pages, UXDSA profile/history, and full past-event detail enrichment.
- Tests cover university/society identity validation, duplicate and invalid cards, date/rank semantics, missing poster handling, unsafe schemes, email assembly, official identity uniqueness, and ambiguous cross-campus social links.
- iOS simulator build and interactive UXDSA overview/social/Upcoming/Past navigation verified.

Public browser endpoints are not a published versioned developer API. Tests and cache fallback constrain schema-change failures; no guarantee of perpetual availability is inferred.
