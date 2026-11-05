# U SPORTS feed investigation

How Hawkstop gets league-wide games, box scores, live scores and broadcasts from
`en.usports.ca` (a PrestoSports site). Investigated November 2026 with `curl` and
by reading the site's own JavaScript. Parsers live in
`Packages/HawkstopKit/Sources/HawkstopKit/USportsFeed.swift`; fixtures captured
from the live site are in `Tests/HawkstopKitTests/Fixtures/usports/`.

## Endpoints

| Purpose | URL | Format |
| --- | --- | --- |
| Every game on one day, all sports | `/composite?d=YYYY-MM-DD` | Server-rendered HTML, ~20 KB gzipped |
| Full season for one sport | `/sports/<sport>/<season>/schedule` | HTML, 2.8 MB raw / 118 KB gzipped |
| One team's season | same, with `?teamId=<id>` | HTML |
| Box score | `/sports/<sport>/<season>/boxscores/<date>_<code>.xml` | HTML (despite `.xml`) |
| Live score | `/action/sports/liveupdate?e=<eventId>&h=<hash>` | JSON |
| Championship live hub | `/sports/<sport>/<season>c/live` (e.g. rugby `2026-27c`) | HTML shell + Google Apps Script iframe |
| Championship broadcasts | `/Broadcasts/Broadcast_Info` | HTML table |

`jsRendering=true` is not needed; the pages are complete without JavaScript.

### Composite (daily scoreboard)

Each game is a `<div class="card w-100 event-row ...">`. Inside: a sport link,
two participant blocks (team name, logo, `team-result` score, a winner class,
`at`/`vs` for home vs neutral), `cal-status` (time, "Final", "Final - OT",
a live period/clock, "Postponed", "Canceled") and the box score link.

### Team IDs

A team's ID is the filename of its CDN logo:
`cdn.prestosports.com/action/cdn/logos/id/<teamId>.png`. Laurier is
`zpk0r38uf94wa1r6`. The same ID appears as `teamId=` in schedule links.

### Schedule

Months are delimited by `id="<month>-collapse"`. Dates have no year, so the
season year is used for July–December and season year + 1 for January–June.
Times carry Canadian zone codes (EST/EDT, AST/ADT, NST/NDT, CST/CDT, MST/MDT,
PST/PDT), mapped to the matching `TimeZone`. `fa-caret-right` marks the winner;
`data-boxscore` gives the box score path.

### Box score

Generic tables: line score, "Team Statistics" (three columns), hockey "Shots"
and "Power Plays" ("2 for 7" is shown as "2/7"), "Scoring Summary" (period
headers like `-- 1st --`), "Other Information" and "Game Information".
Team order in the box score is not always away-then-home, so the app re-orders
rows by team name.

The page embeds a config object that the live client reads:
`conf.eventId`, `conf.eventIdHashCode`, `conf.pregame`, `conf.statusFinal`.

### Live updates

Found in `pt3-boxscore-client.js`: the page polls
`/action/sports/liveupdate?e=<eventId>&h=<eventIdHashCode>` on a timer and
renders the result with `pt3-basketball-template.js` (and sibling templates).
The body may be wrapped as `{"data": "<json string>"}`.

Fields used:

- `team[]` with `vh` (`V`/`H`), `name`, `record`, `linescore.score`,
  `linescore.lineprd[].score`, `totals.stats` (`fgm`, `fga`, `treb`, ...)
- `status.period`, `status.clock`
- `network.statusCode` (`"-2"` = pre-game), `network.lastUpdated`

**Unverified:** no game was live during the investigation, so only the pre-game
payload (`liveupdate-pregame.json`) was observed. In-progress field names come
from the template JS; `status.complete` is a guess. Re-capture a payload during
a live game and add it as a fixture.

### Championship live pages (`/sports/<sport>/<season>c/live`)

National-championship seasons use a `c` suffix (`wrugby/2026-27c`) and publish no
Presto box scores, so there is no `/action/sports/liveupdate` feed. The `/live`
page is a shell: JSON-LD `SportsEvent`s (one per game, with `?eid=` links that
all render the same content) around a Google Apps Script iframe
(`script.google.com/macros/s/.../exec?game=QF1`, "U SPORTS women's rugby game
events"). The script exposes `getRugbyEvents` via `google.script.run`, which
needs JavaScript, so the app does not call it.

Live data still flows: the composite carries championship games with live
scores and minute statuses ("53rd minute", Ottawa 14 at Guelph 22), finals and
scheduled times, plus a "Live stats" link to the `/live` page (parsed into
`USportsGame.liveStatsPath`, surfaced as "Live stats on usports.ca" when there
is no box score). Play-by-play-level rugby events live only in that web page.

### Broadcasts

`/Broadcasts/Broadcast_Info` lists championship games only (day, sport code such
as `Rugby-F`, matchup, ET time) with links to CBC Gem, CBCSports.ca, CBC Sports
YouTube, ICI TOU.TV, CBC TV and TVA. Regular-season games have no broadcast data.

### Standings

The U SPORTS standings pages are empty, so the app computes conference tables
from finals in the season schedule (excluding exhibitions and postseason, both
teams in the same conference), sorted by win percentage, wins, then point
differential. Conference membership comes from the U SPORTS logo vault folders.

### Player stats and play-by-play

Box-score pages also carry per-player tables (basketball starters/reserves,
hockey skaters/goalies, soccer players/goalies, football passing, rushing and so
on). Each sport's template differs, so `USportsParsing.players` reads them
generically: a `<th>` header row starts a table, its team comes from the
caption, an `<h4>` row, or a header cell naming a team, and unnamed tables
alternate away/home in line-score order. Basketball repeats the set per half;
only the first (full game) copy is kept.

Basketball and soccer pages include play-by-play inline (basketball rows are
`row visitor` / `row home` with a running score). Hockey and football publish
it at `<boxscore>.xml?view=plays`; the store fetches that only when the main
page has none.

### Team stats

`/sports/<sport>/<season>/teams` ranks every team in tabbed tables (Offense
Shooting, Defense Rebounding, ...). Its team links map Presto team ids (from
logo URLs) to slugs. `/sports/<sport>/<season>/teams/<slug>` has the game log,
split stats and attendance tabs on one page. Both are parsed by
`USportsParsing.labelledTables`, titled by tab.

## Usage limits

`robots.txt` disallows `/action/` for crawlers and sets `Crawl-Delay: 10`.
The app is not a crawler: it fetches only when the user opens a screen, caches
aggressively (today's scoreboard 60 s, past days 6 h, future 30 min, schedules
3 h, final box scores 24 h, broadcasts 12 h), and polls the live endpoint every
20 s only while a game screen is open, from 30 minutes before start until final.

Before a public release, ask U SPORTS / PrestoSports for permission or an
official feed.

## Debug launch arguments

- `-HawkstopOpenGame YES` opens the first matching game on launch
- `-HawkstopOpenGameTeam <name>` picks the game by team name
- `-HawkstopOpenGameDaysAgo <n>` (Scoreboard layout) loads a past day first
- `-HawkstopScoreboardTab Results|Today|Upcoming` forces the Scoreboard tab
- `-HawkstopGameTab <tab>` (match list layout) picks the detail tab
