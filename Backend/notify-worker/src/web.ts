/**
 * Public read-only feed behind the wluhawkstop.ca web app. It merges the three calendars the iOS app reads directly
 * (Students' Union clubs on Rubric, Laurier's events.wlu.ca, and laurierathletics.com) into one list.
 *
 * The cron rebuilds the feed into KV every 15 minutes, so a page load is one KV read. Rubric's search lists no
 * description or venue, so the event pane asks `/v1/web/events/rubric-<id>` for those when it opens.
 */

export type WebSource = "su" | "laurier" | "athletics";
export type WebEvent = {
  id: string;
  source: WebSource;
  title: string;
  /** Seconds since the epoch. */
  start: number;
  end: number | null;
  allDay: boolean;
  place: string;
  campus: string;
  organizer: string;
  organizerLogo: string | null;
  image: string | null;
  price: string;
  description: string;
  /** Upstream words that hint at a category, e.g. Rubric's subtitle or Laurier's topic filters. */
  topics: string[];
  url: string;
  sport?: string;
  opponent?: string;
  home?: boolean;
  result?: { outcome: string; us: string; them: string; note: string } | null;
};
export type WebFeed = { generatedAt: number; sources: Record<WebSource, boolean>; events: WebEvent[] };

type Store = { NOTIFY: KVNamespace };

const FEED_KEY = "web:feed";
const RUBRIC = "https://api.hellorubric.com";
const RUBRIC_DETAIL = "https://appserver.getqpay.com:9090/AppServerSwapnil/event/details";
const RUBRIC_PAGE = "https://campus.hellorubric.com/search?type=events&country=CA&state=Ontario&universityid=280";
const LAURIER_FEED = "https://events.wlu.ca/_data/current-live.json";
const ATHLETICS = [
  { host: "https://laurierathletics.com", campus: "Waterloo", prefix: "laurier-athletics-" },
  { host: "https://brantford.laurierathletics.com", campus: "Brantford", prefix: "laurier-brantford-athletics-" },
];
const AGENT = { "User-Agent": "Hawkstop-Web/1.0" };
/** Keep events that ended within this window so "today" still shows this morning's events. */
const PAST_WINDOW = 12 * 3600;

/** Handles `/v1/web/*`, or returns null. */
export async function webRoute(request: Request, env: Store, ctx?: ExecutionContext): Promise<Response | null> {
  const url = new URL(request.url);
  if (!url.pathname.startsWith("/v1/web/")) return null;
  if (request.method !== "GET" && request.method !== "HEAD") return reply({ error: "method not allowed" }, 405);

  if (url.pathname === "/v1/web/feed") {
    const stored = await env.NOTIFY.get(FEED_KEY);
    if (stored) return new Response(stored, { headers: headers(120) });
    const feed = await buildFeed();
    const body = JSON.stringify(feed);
    if (feed.events.length > 0) {
      const write = env.NOTIFY.put(FEED_KEY, body);
      ctx ? ctx.waitUntil(write) : await write;
    }
    return new Response(body, { headers: headers(60) });
  }

  const detail = url.pathname.match(/^\/v1\/web\/events\/rubric-(\d{1,12})$/);
  if (detail) {
    const result = await rubricDetail(detail[1]).catch(() => null);
    return result ? reply(result, 200, 1800) : reply({ error: "not found" }, 404);
  }
  return reply({ error: "not found" }, 404);
}

/** Called by the cron. Keeps the last good copy when every source fails. */
export async function refreshWebFeed(env: Store): Promise<number> {
  const feed = await buildFeed();
  if (feed.events.length > 0) await env.NOTIFY.put(FEED_KEY, JSON.stringify(feed));
  return feed.events.length;
}

export async function buildFeed(now = Math.floor(Date.now() / 1000), fetcher: typeof fetch = fetch): Promise<WebFeed> {
  const [su, laurier, athletics] = await Promise.all([
    rubricEvents(fetcher).catch((error) => { console.log(`web feed: Rubric ${error}`); return null; }),
    laurierEvents(fetcher).catch((error) => { console.log(`web feed: Laurier ${error}`); return null; }),
    athleticsEvents(now, fetcher).catch((error) => { console.log(`web feed: athletics ${error}`); return null; }),
  ]);
  const events = [...(su ?? []), ...(laurier ?? []), ...(athletics ?? [])]
    .filter((event) => (event.end ?? event.start + 2 * 3600) >= now - PAST_WINDOW)
    .sort((a, b) => a.start - b.start || a.title.localeCompare(b.title));
  return { generatedAt: now, sources: { su: su !== null, laurier: laurier !== null, athletics: athletics !== null }, events };
}

// MARK: Students' Union (Rubric)

async function rubric(fetcher: typeof fetch, endpoint: string, details: Record<string, unknown>): Promise<any> {
  const form = new URLSearchParams({
    endpoint,
    details: JSON.stringify({ ...details, device: "web_portal", version: 4, currentUrl: RUBRIC_PAGE }),
  });
  const response = await fetcher(RUBRIC, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded; charset=UTF-8", ...AGENT },
    body: form.toString().replace(/\+/g, "%20"),
  });
  if (!response.ok) throw new Error(`${endpoint} ${response.status}`);
  return response.json();
}

async function rubricEvents(fetcher: typeof fetch): Promise<WebEvent[]> {
  const rows: any[] = [];
  for (let offset = 0; offset < 1000; ) {
    const page = await rubric(fetcher, "getUnifiedSearch", {
      firstCall: offset === 0, sortType: "Date", desiredType: "events", limit: 100, offset, sortDirection: "ASC",
      searchQuery: "", countryCode: "CA", state: "Ontario", selectedUniversityId: "280",
    });
    if (!page.success || page.selectedUniversityId !== "280") throw new Error("unexpected search response");
    rows.push(...page.results);
    offset += page.results.length;
    if (page.results.length === 0 || offset >= page.totalItemCount) break;
  }
  return rubricRows(rows);
}

export function rubricRows(rows: any[]): WebEvent[] {
  return rows.flatMap((row) => {
    const id = String(row?.destination ?? "").match(/eid=(\d+)/)?.[1];
    const start = Number(row?.sortindex);
    const title = plainText(String(row?.title ?? ""));
    if (!id || !Number.isFinite(start) || start <= 0 || !title) return [];
    const society = plainText(String(row.societyname ?? ""));
    const subtitle = plainText(String(row.subtitle ?? ""));
    return [{
      id: `rubric-${id}`, source: "su" as const, title, start, end: null, allDay: false, place: "",
      campus: /brantford/i.test(society) ? "Brantford" : "Waterloo",
      organizer: society.replace(/\s*[-–(]\s*(Laurier\s+)?(Waterloo|Brantford)\)?\s*$/i, ""),
      organizerLogo: httpsURL(row.societylogo),
      // Rubric fills posterless events with stock patterns; the web app draws its own cover for those.
      image: /\/assets\/img\/patterns\//.test(String(row.image ?? "")) ? null : httpsURL(row.image),
      price: plainText(String(row.priceTag ?? row.info ?? "")), description: "",
      topics: subtitle && subtitle.toLowerCase() !== "other" ? [subtitle] : [],
      url: `https://campus.hellorubric.com/?eid=${id}`,
    }];
  });
}

export async function rubricDetail(id: string, fetcher: typeof fetch = fetch) {
  const envelope = await rubric(fetcher, RUBRIC_DETAIL, { eventId: id });
  const detail = envelope?.success === false ? null : envelope?.eventDetails;
  if (!detail) return null;
  const hosts: string[] = (Array.isArray(envelope.collaboratorDetails) ? envelope.collaboratorDetails : [])
    .sort((a: any, b: any) => (a.societyId === detail.societyId ? -1 : b.societyId === detail.societyId ? 1 : 0))
    .map((row: any) => plainText(String(row.societyName ?? "")))
    .filter(Boolean);
  const lat = Number(detail.eventLatitude), lng = Number(detail.eventLongitude);
  return {
    id: `rubric-${id}`,
    description: richText(String(detail.eventDescription ?? "")),
    place: plainText(String(detail.eventAddress ?? "")),
    end: rubricTime(String(detail.eventEndTime ?? "")),
    hosts,
    status: plainText(String(envelope.ticketStatus ?? detail.eventStatus ?? "")),
    url: httpsURL(detail.eventURL) ?? `https://campus.hellorubric.com/?eid=${id}`,
    location: Number.isFinite(lat) && Number.isFinite(lng) && (lat !== 0 || lng !== 0) ? { lat, lng } : null,
  };
}

/** "Fri, 4 Dec 2026 7:00 PM", Toronto time. */
function rubricTime(text: string): number | null {
  const months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"];
  const match = text.match(/(\d{1,2})\s+([A-Za-z]{3})[a-z]*\s+(\d{4})\s+(\d{1,2}):(\d{2})\s*([AP]M)/i);
  if (!match) return null;
  const month = months.indexOf(match[2].toLowerCase());
  if (month < 0) return null;
  const hour = (Number(match[4]) % 12) + (match[6].toUpperCase() === "PM" ? 12 : 0);
  return torontoEpoch(Number(match[3]), month + 1, Number(match[1]), hour, Number(match[5]));
}

// MARK: Laurier (events.wlu.ca)

async function laurierEvents(fetcher: typeof fetch): Promise<WebEvent[]> {
  const response = await fetcher(LAURIER_FEED, { headers: AGENT });
  if (!response.ok) throw new Error(`${response.status}`);
  return laurierRows(await response.json());
}

export function laurierRows(feed: any): WebEvent[] {
  const rows: any[] = Array.isArray(feed?.events) ? feed.events : [];
  return rows.flatMap((row) => {
    if (typeof row?.id !== "string" || !row.id) return [];
    const allDay = row.allDay === "true" || /^\d{4}-\d{2}-\d{2}$/.test(String(row.startDate ?? ""));
    const start = laurierDate(String(row.startDate ?? ""));
    const title = plainText(String(row.title ?? ""));
    if (start === null || !title) return [];
    const details: any[] = Array.isArray(row.additionDetails) ? row.additionDetails : [];
    const location = details.find((d) => typeof d?.icon === "string" && /map-marker|building/.test(d.icon));
    const campuses: string[] = Array.isArray(row.filter1) ? row.filter1.map(String) : [];
    const recurring = row.recurringEvent === "true";
    return [{
      id: recurring ? `wlu-${row.id}-${start}` : `wlu-${row.id}`, source: "laurier" as const, title, start,
      end: laurierDate(String(row.endDate ?? "")), allDay,
      place: location ? plainText(String(location.text ?? "")) : "",
      campus: campuses.find((c) => /waterloo|brantford|online|virtual/i.test(c)) ?? campuses[0] ?? "",
      organizer: "Wilfrid Laurier University", organizerLogo: null,
      image: httpsURL(row.image?.url), price: "", description: plainText(String(row.description ?? "")),
      topics: Array.isArray(row.filter3) ? row.filter3.map((t: unknown) => plainText(String(t))).filter(Boolean) : [],
      url: httpsURL(row.url) ?? "https://events.wlu.ca/",
    }];
  });
}

function laurierDate(text: string): number | null {
  const timed = text.match(/^(\d{4}-\d{2}-\d{2}T\d{2}:\d{2})([+-]\d{2})(\d{2})$/);
  if (timed) {
    const ms = Date.parse(`${timed[1]}${timed[2]}:${timed[3]}`);
    return Number.isFinite(ms) ? Math.floor(ms / 1000) : null;
  }
  const day = text.match(/^(\d{4})-(\d{2})-(\d{2})$/);
  return day ? torontoEpoch(Number(day[1]), Number(day[2]), Number(day[3]), 0, 0) : null;
}

// MARK: Athletics (laurierathletics.com)

async function athleticsEvents(now: number, fetcher: typeof fetch): Promise<WebEvent[]> {
  const today = new Date(now * 1000);
  const months = [0, 1].map((step) => new Date(Date.UTC(today.getUTCFullYear(), today.getUTCMonth() + step, 1)));
  const requests = ATHLETICS.flatMap((site) => months.map(async (month) => {
    const date = `${month.getUTCMonth() + 1}/1/${month.getUTCFullYear()}`;
    const response = await fetcher(`${site.host}/services/responsive-calendar.ashx?type=month&sport=0&location=all&date=${date}`, {
      headers: { Accept: "application/json", ...AGENT },
    });
    if (!response.ok) throw new Error(`${site.campus} ${response.status}`);
    return athleticsRows(await response.json(), site);
  }));
  const settled = await Promise.allSettled(requests);
  if (settled.every((result) => result.status === "rejected")) throw new Error("every athletics request failed");
  const seen = new Set<string>();
  return settled
    .flatMap((result) => (result.status === "fulfilled" ? result.value : []))
    .filter((event) => !seen.has(event.id) && seen.add(event.id));
}

export function athleticsRows(days: any, site: { host: string; campus: string; prefix: string }): WebEvent[] {
  const games: any[] = (Array.isArray(days) ? days : []).flatMap((day) => (Array.isArray(day?.events) ? day.events : []));
  return games.flatMap((game) => {
    const sport = plainText(String(game?.sport?.title ?? ""));
    const opponent = plainText(String(game?.opponent?.title ?? ""));
    const date = String(game?.date ?? "").match(/^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})/);
    if (!sport || !opponent || !date || !Number.isInteger(game.id)) return [];
    const noPlay = `${game.noplay_text ?? ""} ${game.status ?? ""}`.toLowerCase();
    if (noPlay.includes("cancel") || noPlay.includes("postpon")) return [];
    const time = String(game.time ?? "").trim();
    const allDay = !/\d/.test(time);
    const start = torontoEpoch(Number(date[1]), Number(date[2]), Number(date[3]), allDay ? 0 : Number(date[4]), allDay ? 0 : Number(date[5]));
    const home = game.location_indicator === "H";
    const team = `${site.campus === "Brantford" ? "Laurier Brantford" : "Laurier"} ${sport}`;
    const logo = game.opponent?.image?.filename ? `${site.host}${game.opponent.image.path ?? "/images/logos"}/${game.opponent.image.filename}` : null;
    const result = game.result && (game.result.team_score || game.result.status) ? {
      outcome: String(game.result.status ?? ""), us: String(game.result.team_score ?? ""), them: String(game.result.opponent_score ?? ""),
      note: String(game.result.postscore_info ?? ""),
    } : null;
    const ymd = `${date[1]}-${date[2]}-${date[3]}`;
    return [{
      id: `${site.prefix}${game.id}`, source: "athletics" as const,
      title: `${team} ${home ? "vs" : "at"} ${opponent}`, start, end: allDay ? null : start + 2 * 3600, allDay,
      place: plainText(String(game.location ?? "")), campus: site.campus,
      organizer: "Laurier Golden Hawks", organizerLogo: `${site.host}/images/logos/site/site.png`,
      image: httpsURL(logo), price: "", description: "", topics: ["Varsity Game", sport],
      url: httpsURL(game.media?.tickets?.url) ?? `${site.host}/calendar?date=${ymd}`,
      sport, opponent, home, result,
    }];
  });
}

// MARK: Helpers

/** Wall-clock time in Toronto to epoch seconds, correct across daylight saving. */
export function torontoEpoch(year: number, month: number, day: number, hour: number, minute: number): number {
  const guess = Date.UTC(year, month - 1, day, hour, minute);
  const offset = (at: number) => {
    const parts = Object.fromEntries(new Intl.DateTimeFormat("en-US", {
      timeZone: "America/Toronto", hourCycle: "h23", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit",
    }).formatToParts(new Date(at)).map((p) => [p.type, p.value]));
    return Date.UTC(+parts.year, +parts.month - 1, +parts.day, +parts.hour, +parts.minute) - at;
  };
  const first = guess - offset(guess);
  return Math.floor((guess - offset(first)) / 1000);
}

function httpsURL(value: unknown): string | null {
  if (typeof value !== "string" || value.length > 800) return null;
  try {
    const url = new URL(value.trim());
    if (url.protocol === "http:") url.protocol = "https:";
    return url.protocol === "https:" && url.hostname ? url.href : null;
  } catch {
    return null;
  }
}

const NAMED: Record<string, string> = { amp: "&", apos: "’", quot: "\"", lt: "<", gt: ">", nbsp: " ", rsquo: "’", lsquo: "‘", ldquo: "“", rdquo: "”", mdash: "—", ndash: "–", hellip: "…" };

function entities(text: string): string {
  return text.replace(/&(#x?[0-9a-f]+|[a-z]+);/gi, (match, entity: string) => {
    if (entity.startsWith("#")) {
      const code = entity[1].toLowerCase() === "x" ? parseInt(entity.slice(2), 16) : parseInt(entity.slice(1), 10);
      return Number.isFinite(code) && code > 0 && code < 0x110000 ? String.fromCodePoint(code) : match;
    }
    return NAMED[entity.toLowerCase()] ?? match;
  });
}

export function plainText(html: string): string {
  return entities(html.replace(/<[^>]*>/g, " ")).replace(/\s+/g, " ").trim();
}

/** Keeps paragraph and line breaks from an HTML description; the page renders it as text, never as HTML. */
export function richText(html: string): string {
  return entities(html
    .replace(/<\s*br\s*\/?>/gi, "\n")
    .replace(/<\/\s*(p|div|li|h[1-6])\s*>/gi, "\n")
    .replace(/<\s*li[^>]*>/gi, "• ")
    .replace(/<[^>]*>/g, ""))
    .replace(/[ \t\f\v ]+/g, " ")
    .replace(/ *\n */g, "\n")
    .replace(/\n{3,}/g, "\n\n")
    .trim()
    .slice(0, 8000);
}

function headers(maxAge: number): HeadersInit {
  return { "content-type": "application/json; charset=utf-8", "cache-control": `public, max-age=${maxAge}`, "access-control-allow-origin": "*" };
}

function reply(body: unknown, status = 200, maxAge = 0): Response {
  return new Response(JSON.stringify(body), { status, headers: maxAge ? headers(maxAge) : { "content-type": "application/json; charset=utf-8" } });
}
