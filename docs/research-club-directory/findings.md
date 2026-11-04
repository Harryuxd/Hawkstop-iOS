# Official Students' Union club directory

Observed November 3, 2026, America/Toronto, from a public HTTPS fetch of https://www.yourstudentsunion.ca/club-listings. This report uses ordinary shell/HTML-parser observations, not REA-generated Evidence. No REA MCP tools or `rea` executable were available to this worker. The parent investigation handles REA availability and Rubric.

## Observations

The Wix page is server-rendered and contains the whole visible directory in four `data-testid="richTextElement"` blocks. A standard HTML parser can read the first paragraph as the section label and each following nonempty paragraph as one club. The accompanying snapshot records the exact source SHA-256 and retrieval time.

| Campus | Group | Nonempty club paragraphs | Club paragraphs with social links |
| --- | --- | ---: | ---: |
| Brantford | Faculty Based Clubs | 12 | 12 |
| Brantford | Students' Union-Based Clubs | 10 | 7 |
| Waterloo | Faculty Based Clubs | 76 | 74 |
| Waterloo | Students' Union-Based Clubs | 108 | 103 |
| Total | | 206 | 196 |

These are page paragraph counts, not a claim that every club is active or registered in Rubric. The page includes some plain-text listings with no social link. One listing is explicitly named `Golden Hawk Gaming (Multi Campus)` but lives in the Waterloo section; preserve this distinction rather than interpreting the section as exclusive campus eligibility.

`User Experience Design Students Association` is in the Brantford Faculty Based block (`comp-mk46lqyp`) and links directly to `https://www.instagram.com/uxlaurier/`. The page does not itself provide a society ID, overview text, email, Discord link, or event history for UXDSA.

The fetched 975942-byte HTML contains zero case-insensitive `rubric` matches. No Rubric society URLs, society IDs, embedded Rubric iframe, or explicit cross-provider linking key were observed in this source. Club links are direct Instagram links. Campus labels are section context, not individual schema fields.

## Integration implications and limits

- Use this official page as directory/campus/social evidence, including clubs with no upcoming events.
- Treat a normalized matching Instagram URL as stronger cross-source evidence than a fuzzy name match. The UXDSA Instagram link agrees with the user-provided Rubric profile HTML.
- Do not infer a Rubric society ID from page order or Wix component IDs.
- Keep official directory membership separate from Rubric record existence and event availability.
- Overview, other social platforms, email, and past events require the separate Rubric profile/API investigation.
- This was a bounded static HTML inspection. No login, admin dashboard, private API, Instagram profile scraping, or live browser network observation was performed.

Machine-readable extraction: `official-clubs-snapshot.json`. The matching compact package resource is `Packages/HawkstopKit/Sources/HawkstopKit/Resources/StudentsUnionClubs.json`, containing all 206 names and campus section labels, with `instagramURL` only for the 196 observed links. The package already processes its Resources directory.
