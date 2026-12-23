import { athletics, type Pusher } from "./athletics";
import { checkSavedChanges, fetchLaurier, laurierEvents, laurierListings, linkPushDevice, rubricListings, type Branch, type Listing } from "./changes";
import { resolveBucketMatches, type BucketCandidate } from "./bucket";
import { publicLinkRoute } from "./links";
import { pexelsCovers } from "./pexels";
import { pixabayCovers } from "./pixabay";
import { laurierCovers } from "./laurier";
import { organizerPoster, organizers } from "./organizers";
import { reportBucketFeedback, reportEvent, reportMissingLocation } from "./reports";
import { recordSave, saveCounts } from "./saves";
import { interpretQuery } from "./search";
import { resolveTags, type EventInput } from "./tags";
import { refreshWebFeed, webRoute } from "./web";

/**
 * Hawkstop new-event notifier.
 *
 * Every 15 minutes the cron reads Rubric's Laurier event search, finds events it has not seen before,
 * looks up each new event's hosts (co-hosts only appear in the event detail), and sends an APNs push
 * to every device that follows one of those hosts. Devices register their push token and followed
 * organizer IDs through POST /v1/devices.
 *
 * Laurier's calendar is read the same way: new events alert phones that follow their organizer or the Laurier calendar.
 * The same run also compares the Students' Union and Laurier calendars with events push-enabled phones saved, and
 * tells them about cancellations, new times and new locations (`changes.ts`).
 */

export interface Env {
  NOTIFY: KVNamespace;
  SAVES: D1Database;
  APP_KEY: string;
  PEXELS_API_KEY?: string;
  PIXABAY_API_KEY?: string;
  GROQ_API_KEY?: string;
  DISCORD_REPORT_WEBHOOK?: string;
  DISCORD_LOCATION_WEBHOOK?: string;
  DISCORD_BUCKET_WEBHOOK?: string;
  APNS_KEY_P8?: string;
  APNS_KEY_ID?: string;
  APNS_TEAM_ID?: string;
  APNS_TOPIC: string;
  /** Shared Laurier Athletics staff code; staff endpoints return 503 until it is set. */
  ATHLETICS_CODE?: string;
}

type Device = { token: string; environment: "sandbox" | "production"; follows: string[]; updatedAt: string };
/** A newly listed event from either calendar; `follows` are the follow IDs that should hear about it. */
type NewEvent = { key: string; eventID?: string; title: string; start: number; hosts: { id: string; name: string }[]; follows: string[] };

const RUBRIC = "https://api.hellorubric.com";
const DETAIL = "https://appserver.getqpay.com:9090/AppServerSwapnil/event/details";
const SEARCH_PAGE = "https://campus.hellorubric.com/search?type=events&country=CA&state=Ontario&universityid=280";
const SEEN_KEY = "seen:rubric";
const LAURIER_SEEN_KEY = "seen:laurier";
const UNION_BRANCH = "campus-branch-studentsUnion";
const LAURIER_BRANCH = "campus-branch-laurier";
const MAX_SEEN = 6000;
const MAX_DETAILS_PER_RUN = 40;
// Keep a single app request fast: classify at most this many uncached events inline; the rest warm via cron.
const MAX_TAGS_INLINE = 25;
const MAX_TAGS_REQUEST = 150;
// Two Groq batches: about 7k tokens, which fits one minute of the free tier's per-model limit.
const MAX_BUCKET_INLINE = 44;
const MAX_BUCKET_ITEMS = 300;

function eventInputs(raw: unknown, limit: number): EventInput[] {
  return (Array.isArray(raw) ? raw : [])
    .slice(0, limit)
    .flatMap((item: any) =>
      item && typeof item.id === "string" && typeof item.title === "string"
        ? [{
            id: item.id,
            title: String(item.title).slice(0, 300),
            description: typeof item.description === "string" ? item.description.slice(0, 2000) : "",
            organizer: typeof item.organizer === "string" ? item.organizer.slice(0, 200) : "",
          }]
        : [],
    );
}

export default {
  async fetch(request: Request, env: Env, ctx?: ExecutionContext): Promise<Response> {
    const url = new URL(request.url);
    const link = publicLinkRoute(request);
    if (link) return link;
    if (url.pathname === "/v1/health") {
      const seen = await env.NOTIFY.get(SEEN_KEY);
      return json({ ok: true, apns: apnsConfigured(env), tracked: seen ? JSON.parse(seen).length : 0 });
    }
    const web = await webRoute(request, env, ctx);
    if (web) return web;
    const poster = await organizerPoster(request, env);
    if (poster) return poster;
    if (request.headers.get("X-Hawkstop-App") !== env.APP_KEY) return json({ error: "unauthorized" }, 401);

    if (url.pathname === "/v1/covers/pexels") return pexelsCovers(request, env);
    if (url.pathname === "/v1/covers/pixabay") return pixabayCovers(request, env);
    if (url.pathname === "/v1/covers/laurier") return laurierCovers(request);
    if (url.pathname === "/v1/saves" && request.method === "POST") return recordSave(request, env);
    if (url.pathname === "/v1/saves/counts" && request.method === "POST") return saveCounts(request, env);
    if (url.pathname === "/v1/reports" && request.method === "POST") return reportEvent(request, env);
    if (url.pathname === "/v1/location-reports" && request.method === "POST") return reportMissingLocation(request, env);
    if (url.pathname === "/v1/bucket-feedback" && request.method === "POST") return reportBucketFeedback(request, env);
    if (url.pathname.startsWith("/v1/athletics/")) return athletics(request, env, pusher(env));
    if (url.pathname.startsWith("/v1/organizers/")) return organizers(request, env, pusher(env));

    // Canonical auto-tagging. The app sends event summaries; cached classifications return immediately,
    // a bounded number of cache misses are classified inline via Groq, and any remainder warm on the cron.
    if (url.pathname === "/v1/tags/resolve" && request.method === "POST") {
      const body = (await request.json().catch(() => null)) as { events?: unknown } | null;
      const events = eventInputs(body?.events, MAX_TAGS_REQUEST);
      if (events.length === 0) return json({ tags: {} });
      const { resolved } = await resolveTags(env, events, env.GROQ_API_KEY ? MAX_TAGS_INLINE : 0);
      return json({ tags: resolved });
    }

    // Bucket-list matching. Same shape as tagging: cached matches return immediately, a bounded number of
    // misses are matched inline, and the app asks again later for the rest.
    if (url.pathname === "/v1/bucket/match" && request.method === "POST") {
      const body = (await request.json().catch(() => null)) as { items?: unknown; events?: unknown } | null;
      const items: BucketCandidate[] = (Array.isArray(body?.items) ? body!.items : [])
        .slice(0, MAX_BUCKET_ITEMS)
        .flatMap((item: any) =>
          item && Number.isInteger(item.id) && typeof item.title === "string"
            ? [{ id: item.id, title: String(item.title).slice(0, 120) }]
            : [],
        );
      const events = eventInputs(body?.events, MAX_TAGS_REQUEST);
      if (items.length === 0 || events.length === 0) return json({ matches: {} });
      const { matches } = await resolveBucketMatches(env, items, events, MAX_BUCKET_INLINE);
      return json({ matches });
    }

    // Search fallback: interprets words the app could not read itself. 503 tells the app to keep its own results.
    if (url.pathname === "/v1/search/interpret" && request.method === "POST") {
      const body = (await request.json().catch(() => null)) as { query?: unknown } | null;
      if (typeof body?.query !== "string") return json({ error: "query required" }, 400);
      const interpretation = await interpretQuery(env, body.query);
      return interpretation ? json(interpretation) : json({ error: "unavailable" }, 503);
    }

    if (url.pathname === "/v1/devices" && request.method === "POST") {
      const body = (await request.json().catch(() => null)) as (Partial<Device> & { saveID?: unknown }) | null;
      const token = typeof body?.token === "string" ? body.token.toLowerCase() : "";
      const environment = body?.environment === "production" ? "production" : "sandbox";
      const follows = Array.isArray(body?.follows) ? body!.follows.filter((id) => typeof id === "string" && /^[^\u0000-\u001f]{1,160}$/.test(id)) : [];
      if (!/^[0-9a-f]{64,200}$/.test(token) || follows.length > 1000) return json({ error: "invalid device" }, 400);
      const device: Device = { token, environment, follows: [...new Set(follows)], updatedAt: new Date().toISOString() };
      // Kept with no follows too, so the device can receive a test push; the cron skips it.
      await env.NOTIFY.put(`device:${token}`, JSON.stringify(device));
      // The anonymous ID the app records saves under; linking it lets the cron alert this phone about saved events.
      const saveID = typeof body?.saveID === "string" ? body.saveID.toLowerCase() : "";
      const watchesSaves = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(saveID);
      if (watchesSaves) await linkPushDevice(env, saveID, token, environment);
      return json({ ok: true, follows: device.follows.length, watchesSaves, laurierEvents: true });
    }

    // Sends one confirmation push to an already registered device.
    if (url.pathname === "/v1/test" && request.method === "POST") {
      const body = (await request.json().catch(() => null)) as { token?: string } | null;
      const stored = body?.token ? await env.NOTIFY.get(`device:${body.token.toLowerCase()}`) : null;
      if (!stored) return json({ error: "device not registered" }, 404);
      if (!apnsConfigured(env)) return json({ error: "apns not configured" }, 503);
      const status = await sendPush(env, await providerToken(env), JSON.parse(stored), {
        title: "Hawkstop notifications are on", body: "You’ll hear about new events from clubs you follow.",
      });
      return json({ ok: status === 200, apnsStatus: status }, status === 200 ? 200 : 502);
    }

    const remove = url.pathname.match(/^\/v1\/devices\/([0-9a-f]{64,200})$/);
    if (remove && request.method === "DELETE") {
      await env.NOTIFY.delete(`device:${remove[1]}`);
      await env.SAVES.prepare("DELETE FROM push_devices WHERE token = ?").bind(remove[1]).run();
      return json({ ok: true });
    }
    return json({ error: "not found" }, 404);
  },

  async scheduled(_controller: ScheduledController, env: Env, ctx: ExecutionContext): Promise<void> {
    ctx.waitUntil(runScheduled(env));
  },
};

async function runScheduled(env: Env): Promise<void> {
  await refreshWebFeed(env).catch((error) => console.log(`web feed refresh failed: ${error}`));
  const rows = await searchAll().catch((error) => { console.log(`Rubric search failed: ${error}`); return null; });
  const feed = await fetchLaurier().catch((error) => { console.log(`${error}`); return null; });
  const laurier = feed ? laurierListings(feed) : null;
  const fresh = [
    ...(rows ? await newRubricEvents(env, rows).catch((error) => { console.log(`Rubric new-event check failed: ${error}`); return []; }) : []),
    ...(feed ? await newLaurierEvents(env, feed).catch((error) => { console.log(`Laurier new-event check failed: ${error}`); return []; }) : []),
  ];
  await announceNewEvents(env, fresh).catch((error) => console.log(`new-event push failed: ${error}`));
  const live: Listing[] = [...(rows ? rubricListings(rows) : []), ...(laurier ?? [])];
  const refreshed = new Set<Branch>([...(rows ? ["studentsUnion" as const] : []), ...(laurier ? ["laurier" as const] : [])]);
  if (refreshed.size === 0) return;
  let jwt: Promise<string> | undefined;
  try {
    const changes = await checkSavedChanges(env, live, refreshed, async (target, alert) => {
      if (!apnsConfigured(env)) return 0;
      return sendPush(env, await (jwt ??= providerToken(env)), target, alert);
    });
    if (changes.length > 0) console.log(`saved-event changes: ${changes.map((c) => `${c.event.id} ${c.kind.type}`).join(" | ")}`);
  } catch (error) {
    console.log(`saved-event check failed: ${error}`);
  }
}

type SearchRow = { id: string; title: string; start: number; societyId: string; societyName: string };

/**
 * IDs not in the stored seen list. The first run only records what already exists, so nobody gets a flood of old events,
 * and IDs are never forgotten because one fetch came back short.
 */
async function unseen<Row>(env: Env, key: string, rows: Row[], id: (row: Row) => string): Promise<{ fresh: Row[]; commit: () => Promise<void> }> {
  const ids = rows.map(id);
  const stored = await env.NOTIFY.get(key);
  if (!stored) {
    await env.NOTIFY.put(key, JSON.stringify(ids.slice(-MAX_SEEN)));
    console.log(`seeded ${ids.length} events for ${key}`);
    return { fresh: [], commit: async () => {} };
  }
  const seen = new Set<string>(JSON.parse(stored));
  const merged = [...new Set([...seen, ...ids])].slice(-MAX_SEEN);
  return {
    fresh: rows.filter((row) => !seen.has(id(row))),
    commit: async () => { if (merged.length !== seen.size) await env.NOTIFY.put(key, JSON.stringify(merged)); },
  };
}

async function newRubricEvents(env: Env, rows: SearchRow[]): Promise<NewEvent[]> {
  const { fresh, commit } = await unseen(env, SEEN_KEY, rows, (row) => row.id);
  const events: NewEvent[] = [];
  for (const row of fresh.slice(0, MAX_DETAILS_PER_RUN)) {
    const found = await hostsFor(row.id).catch(() => null);
    const hosts = found && found.length > 0 ? found : [{ id: row.societyId, name: row.societyName }];
    events.push({ key: `rubric-${row.id}`, eventID: `rubric-${row.id}`, title: row.title, start: row.start, hosts,
      follows: [...hosts.map((host) => host.id), UNION_BRANCH] });
  }
  await commit();
  if (events.length > 0) console.log(`new Students' Union events: ${events.map((e) => e.title).join(" | ")}`);

  // Warm the tag cache for newly discovered events so classifications exist before anyone opens the app.
  if (env.GROQ_API_KEY && events.length > 0) {
    const inputs: EventInput[] = events.map((event) => ({ id: event.key, title: event.title, organizer: event.hosts[0]?.name }));
    try {
      const { classifiedCount } = await resolveTags(env, inputs, inputs.length);
      if (classifiedCount > 0) console.log(`tagged ${classifiedCount} new events`);
    } catch (error) {
      console.log(`tag warm failed: ${error}`);
    }
  }
  return events;
}

async function newLaurierEvents(env: Env, feed: unknown): Promise<NewEvent[]> {
  const now = Math.floor(Date.now() / 1000);
  const { fresh, commit } = await unseen(env, LAURIER_SEEN_KEY, laurierEvents(feed), (event) => event.key);
  await commit();
  const events = fresh.filter((event) => event.start > now).map((event) => ({
    key: event.key, eventID: event.eventID, title: event.title, start: event.start,
    hosts: [{ id: event.organizerID, name: event.organizerName }], follows: [event.organizerID, LAURIER_BRANCH],
  }));
  if (events.length > 0) console.log(`new Laurier events: ${events.map((e) => e.title).join(" | ")}`);
  return events;
}

/** Pushes new events to each phone following one of their organizers or calendars; more than three become one summary. */
async function announceNewEvents(env: Env, events: NewEvent[]): Promise<void> {
  if (events.length === 0) return;
  if (!apnsConfigured(env)) {
    console.log("APNs is not configured; skipping pushes");
    return;
  }
  const jwt = await providerToken(env);
  for (const device of await allDevices(env)) {
    const follows = new Set(device.follows);
    const matches = events.filter((event) => event.follows.some((id) => follows.has(id)));
    if (matches.length === 0) continue;
    const alerts = matches.length > 3
      ? [{ title: `${matches.length} new events from organizers you follow`, body: matches.slice(0, 3).map((e) => e.title).join(", ") }]
      : matches.map((event) => ({ title: `New from ${hostSummary(event)}`, body: `${event.title} · ${torontoTime(event.start)}`, eventID: event.eventID }));
    for (const alert of alerts) {
      const status = await sendPush(env, jwt, device, alert);
      if (status === 410 || status === 400) {
        await env.NOTIFY.delete(`device:${device.token}`);
        break;
      }
    }
  }
}

// MARK: Rubric

async function rubric(endpoint: string, details: Record<string, unknown>): Promise<any> {
  const form = new URLSearchParams({
    endpoint,
    details: JSON.stringify({ ...details, device: "web_portal", version: 4, currentUrl: SEARCH_PAGE }),
  });
  const response = await fetch(RUBRIC, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded; charset=UTF-8", "User-Agent": "Hawkstop-Notifier/1.0" },
    body: form.toString().replace(/\+/g, "%20"),
  });
  if (!response.ok) throw new Error(`Rubric ${endpoint} ${response.status}`);
  return response.json();
}

async function searchAll(): Promise<SearchRow[]> {
  const rows: any[] = [];
  for (let offset = 0; offset < 1000; ) {
    const page = await rubric("getUnifiedSearch", {
      firstCall: offset === 0, sortType: "Date", desiredType: "events", limit: 100, offset, sortDirection: "ASC",
      searchQuery: "", countryCode: "CA", state: "Ontario", selectedUniversityId: "280",
    });
    if (!page.success || page.selectedUniversityId !== "280") throw new Error("unexpected search response");
    rows.push(...page.results);
    offset += page.results.length;
    if (page.results.length === 0 || offset >= page.totalItemCount) break;
  }
  return rows.flatMap((row) => {
    const id = String(row.destination ?? "").match(/eid=(\d+)/)?.[1];
    return id ? [{ id, title: String(row.title), start: Number(row.sortindex), societyId: `rubric-club-${row.societyid}`, societyName: String(row.societyname) }] : [];
  });
}

async function hostsFor(eventID: string): Promise<{ id: string; name: string }[]> {
  const detail = await rubric(DETAIL, { eventId: eventID });
  const primary = detail?.eventDetails?.societyId;
  const collaborators: any[] = detail?.collaboratorDetails ?? [];
  return collaborators
    .sort((a, b) => (a.societyId === primary ? -1 : b.societyId === primary ? 1 : 0))
    .map((row) => ({ id: `rubric-club-${row.societyId}`, name: String(row.societyName) }));
}

function hostSummary(event: NewEvent): string {
  const names = event.hosts.map((host) => host.name);
  if (names.length <= 1) return names[0] ?? "a club you follow";
  if (names.length === 2) return `${names[0]} & ${names[1]}`;
  return `${names[0]} & ${names.length - 1} others`;
}

function torontoTime(seconds: number): string {
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: "America/Toronto", weekday: "short", month: "short", day: "numeric", hour: "numeric", minute: "2-digit",
  }).format(new Date(seconds * 1000));
}

// MARK: APNs

function apnsConfigured(env: Env): boolean {
  return Boolean(env.APNS_KEY_P8 && env.APNS_KEY_ID && env.APNS_TEAM_ID);
}

function pusher(env: Env): Pusher<Device> {
  let jwt: Promise<string> | undefined;
  return {
    configured: apnsConfigured(env),
    devices: () => allDevices(env),
    send: async (device, alert) => sendPush(env, await (jwt ??= providerToken(env)), device, alert),
    remove: (device) => env.NOTIFY.delete(`device:${device.token}`),
  };
}

async function allDevices(env: Env): Promise<Device[]> {
  const devices: Device[] = [];
  let cursor: string | undefined;
  do {
    const page = await env.NOTIFY.list({ prefix: "device:", cursor });
    for (const key of page.keys) {
      const value = await env.NOTIFY.get(key.name);
      if (value) devices.push(JSON.parse(value));
    }
    cursor = page.list_complete ? undefined : page.cursor;
  } while (cursor);
  return devices;
}

/** Apple rejects provider tokens refreshed more than every 20 minutes, so one is kept for 50. */
async function providerToken(env: Env): Promise<string> {
  const cached = await env.NOTIFY.get("apns:jwt", "json") as { token: string; issuedAt: number } | null;
  const now = Math.floor(Date.now() / 1000);
  if (cached && now - cached.issuedAt < 50 * 60) return cached.token;
  const pem = env.APNS_KEY_P8!.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const header = base64url(JSON.stringify({ alg: "ES256", kid: env.APNS_KEY_ID }));
  const claims = base64url(JSON.stringify({ iss: env.APNS_TEAM_ID, iat: now }));
  const signature = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(`${header}.${claims}`));
  const token = `${header}.${claims}.${base64url(new Uint8Array(signature))}`;
  await env.NOTIFY.put("apns:jwt", JSON.stringify({ token, issuedAt: now }), { expirationTtl: 55 * 60 });
  return token;
}

type PushAlert = { title: string; body: string; eventID?: string; thread?: string; changeKey?: string };

async function sendPush(env: Env, jwt: string, device: { token: string; environment: string }, alert: PushAlert): Promise<number> {
  const host = device.environment === "production" ? "https://api.push.apple.com" : "https://api.sandbox.push.apple.com";
  const response = await fetch(`${host}/3/device/${device.token}`, {
    method: "POST",
    headers: {
      authorization: `bearer ${jwt}`,
      "apns-topic": env.APNS_TOPIC,
      "apns-push-type": "alert",
      "apns-priority": "10",
    },
    body: JSON.stringify({
      aps: { alert: { title: alert.title, body: alert.body }, sound: "default", "thread-id": alert.thread ?? "new-events" },
      ...(alert.eventID ? { eventID: alert.eventID } : {}),
      ...(alert.changeKey ? { changeKey: alert.changeKey } : {}),
    }),
  });
  if (!response.ok) console.log(`APNs ${response.status} ${await response.text()}`);
  return response.status;
}

function base64url(input: string | Uint8Array): string {
  const bytes = typeof input === "string" ? new TextEncoder().encode(input) : input;
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });
}
