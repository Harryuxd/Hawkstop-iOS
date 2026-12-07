/**
 * Game days posted by Laurier Athletics staff from the app. Anyone with the app key can read posts; writing needs the
 * shared staff code (secret ATHLETICS_CODE) in X-Athletics-Code. Posts live in D1 and are soft-deleted so edits made
 * while a device is offline can't resurrect them.
 */
const TEAM_ID = /^[a-z0-9-]{1,80}$/;
const POST_ID = /^[a-z0-9-]{8,64}$/;
const EVENT_ID = /^[A-Za-z0-9_.:-]{1,120}$/;
const ISO_DATE = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d{1,3})?)?(Z|[+-]\d{2}:\d{2})$/;
const SCORE = /^\d{1,3}$/;
const CAMPUSES = ["Waterloo", "Brantford"];
const MAX_GAMES = 24;
const DAY = 86_400_000;
const HISTORY = 60 * DAY;
const MAX_FAILURES = 10;

export type AthleticsGame = { startsAt: string; opponent: string; location?: string; teamScore?: string; opponentScore?: string };
export type AthleticsPost = {
  id: string; teamID: string; teamName: string; sport: string; campus: string; title: string;
  startsAt: string; endsAt?: string; venue: string; city?: string; notes?: string;
  games: AthleticsGame[]; linkedEventID?: string; createdAt: string; updatedAt: string;
};
type Alert = { title: string; body: string; eventID?: string };
export type PushTarget = { token: string; follows: string[] };
/** Injected so tests never reach APNs; `send` returns the APNs status. */
export type Pusher<D extends PushTarget = PushTarget> = {
  configured: boolean;
  devices: () => Promise<D[]>;
  send: (device: D, alert: Alert) => Promise<number>;
  remove: (device: D) => Promise<void>;
};
type Store = {
  SAVES: D1Database;
  ATHLETICS_CODE?: string;
  NOTIFY?: { get(key: string): Promise<string | null>; put(key: string, value: string, options?: { expirationTtl?: number }): Promise<void> };
};

export async function athletics(request: Request, env: Store, pusher: Pusher<any>, now = Date.now()): Promise<Response> {
  const path = new URL(request.url).pathname;
  if (path === "/v1/athletics/posts" && request.method === "GET") return listPosts(env, now);

  const write = path === "/v1/athletics/verify" && request.method === "POST" ? "verify"
    : path === "/v1/athletics/posts" && request.method === "POST" ? "save"
    : path.match(/^\/v1\/athletics\/posts\/[^/]+$/) && request.method === "DELETE" ? "delete" : null;
  if (!write) return Response.json({ error: "not found" }, { status: 404 });
  if (!env.ATHLETICS_CODE) return Response.json({ error: "staff posting is not configured" }, { status: 503 });
  const denied = await authorize(request, env);
  if (denied) return denied;

  if (write === "verify") return Response.json({ ok: true });
  if (write === "delete") return deletePost(env, decodeURIComponent(path.split("/").pop()!), now);
  return savePost(request, env, pusher, now);
}

async function authorize(request: Request, env: Store): Promise<Response | null> {
  const client = request.headers.get("CF-Connecting-IP") ?? "unknown";
  const failuresKey = `athletics-failures:${client}`;
  const failures = Number((await env.NOTIFY?.get(failuresKey)) ?? 0);
  if (failures >= MAX_FAILURES) return Response.json({ error: "too many attempts" }, { status: 429 });
  if (await sameSecret(request.headers.get("X-Athletics-Code") ?? "", env.ATHLETICS_CODE!)) return null;
  await env.NOTIFY?.put(failuresKey, String(failures + 1), { expirationTtl: 900 });
  return Response.json({ error: "wrong staff code" }, { status: 401 });
}

/** Hashing first gives equal-length inputs, so the comparison time says nothing about the code. */
async function sameSecret(given: string, expected: string): Promise<boolean> {
  const encoder = new TextEncoder();
  const [a, b] = await Promise.all([given, expected].map((value) => crypto.subtle.digest("SHA-256", encoder.encode(value.trim()))));
  const left = new Uint8Array(a), right = new Uint8Array(b);
  let difference = given.trim().length === 0 ? 1 : 0;
  for (let index = 0; index < left.length; index++) difference |= left[index] ^ right[index];
  return difference === 0;
}

async function listPosts(env: Store, now: number): Promise<Response> {
  const { results } = await env.SAVES
    .prepare("SELECT body FROM athletics_posts WHERE deleted = 0 AND starts_at >= ? ORDER BY starts_at LIMIT 500")
    .bind(now - HISTORY)
    .all<{ body: string }>();
  return Response.json({ posts: results.map((row) => JSON.parse(row.body)) });
}

async function deletePost(env: Store, id: string, now: number): Promise<Response> {
  if (!POST_ID.test(id)) return Response.json({ error: "invalid post id" }, { status: 400 });
  const existing = await env.SAVES.prepare("SELECT deleted FROM athletics_posts WHERE id = ?").bind(id).first<{ deleted: number }>();
  if (!existing || existing.deleted) return Response.json({ error: "post not found" }, { status: 404 });
  await env.SAVES.prepare("UPDATE athletics_posts SET deleted = 1, updated_at = ? WHERE id = ?").bind(now, id).run();
  return Response.json({ ok: true });
}

async function savePost(request: Request, env: Store, pusher: Pusher<any>, now: number): Promise<Response> {
  const body = (await request.json().catch(() => null)) as { post?: unknown; notify?: unknown } | null;
  const parsed = parsePost(body?.post, now);
  if (typeof parsed === "string") return Response.json({ error: parsed }, { status: 400 });

  let createdAt = iso(now);
  let id = parsed.id;
  if (id) {
    const existing = await env.SAVES.prepare("SELECT deleted, body FROM athletics_posts WHERE id = ?").bind(id).first<{ deleted: number; body: string }>();
    if (!existing || existing.deleted) return Response.json({ error: "post not found" }, { status: 404 });
    createdAt = JSON.parse(existing.body).createdAt ?? createdAt;
  } else {
    id = crypto.randomUUID();
  }
  const post: AthleticsPost = { ...parsed, id, createdAt, updatedAt: iso(now) };
  await env.SAVES
    .prepare(`INSERT INTO athletics_posts (id, team_id, starts_at, updated_at, deleted, body) VALUES (?, ?, ?, ?, 0, ?)
      ON CONFLICT(id) DO UPDATE SET team_id = excluded.team_id, starts_at = excluded.starts_at, updated_at = excluded.updated_at, body = excluded.body`)
    .bind(post.id, post.teamID, Date.parse(post.startsAt), now, JSON.stringify(post))
    .run();

  const notified = body?.notify === true ? await notifyFollowers(post, pusher, Boolean(parsed.id)) : 0;
  return Response.json({ post, notified });
}

async function notifyFollowers(post: AthleticsPost, pusher: Pusher<any>, isEdit: boolean): Promise<number> {
  if (!pusher.configured) return 0;
  const alert: Alert = {
    title: post.teamName,
    body: `${isEdit ? "Updated: " : ""}${post.title} · ${torontoTime(post.startsAt)}`,
    eventID: post.linkedEventID ?? `athletics-post-${post.id}`,
  };
  let sent = 0;
  for (const device of await pusher.devices()) {
    if (!device.follows?.includes(post.teamID)) continue;
    const status = await pusher.send(device, alert);
    if (status === 200) sent++;
    else if (status === 410 || status === 400) await pusher.remove(device);
  }
  return sent;
}

/** Returns the cleaned post, or a message naming the first invalid field. */
export function parsePost(value: unknown, now = Date.now()): Omit<AthleticsPost, "id" | "createdAt" | "updatedAt"> & { id?: string } | string {
  if (!value || typeof value !== "object") return "missing post";
  const raw = value as Record<string, unknown>;
  const id = optionalText(raw.id, 64);
  if (id === null || (id !== undefined && !POST_ID.test(id))) return "invalid id";
  const teamID = typeof raw.teamID === "string" ? raw.teamID : "";
  if (!TEAM_ID.test(teamID)) return "invalid teamID";
  const teamName = text(raw.teamName, 80), sport = text(raw.sport, 60), title = text(raw.title, 120), venue = text(raw.venue, 120);
  if (!teamName) return "invalid teamName";
  if (!sport) return "invalid sport";
  if (!title) return "invalid title";
  if (!venue) return "invalid venue";
  const campus = typeof raw.campus === "string" && CAMPUSES.includes(raw.campus) ? raw.campus : "";
  if (!campus) return "invalid campus";
  const startsAt = date(raw.startsAt);
  if (!startsAt || Date.parse(startsAt) < now - 365 * DAY || Date.parse(startsAt) > now + 730 * DAY) return "invalid startsAt";
  const endsAt = raw.endsAt == null || raw.endsAt === "" ? undefined : date(raw.endsAt);
  if (endsAt === null || (endsAt && (Date.parse(endsAt) < Date.parse(startsAt) || Date.parse(endsAt) > Date.parse(startsAt) + 7 * DAY))) return "invalid endsAt";
  const city = optionalText(raw.city, 80), notes = optionalText(raw.notes, 2000);
  if (city === null) return "invalid city";
  if (notes === null) return "invalid notes";
  let linkedEventID: string | undefined;
  if (raw.linkedEventID != null && raw.linkedEventID !== "") {
    if (typeof raw.linkedEventID !== "string" || !EVENT_ID.test(raw.linkedEventID)) return "invalid linkedEventID";
    linkedEventID = raw.linkedEventID;
  }
  const rawGames = raw.games ?? [];
  if (!Array.isArray(rawGames) || rawGames.length > MAX_GAMES) return "invalid games";
  const games: AthleticsGame[] = [];
  for (const item of rawGames) {
    const game = (item && typeof item === "object" ? item : {}) as Record<string, unknown>;
    const gameStart = date(game.startsAt);
    const opponent = text(game.opponent, 80);
    const location = optionalText(game.location, 80);
    const teamScore = score(game.teamScore), opponentScore = score(game.opponentScore);
    if (!gameStart || Math.abs(Date.parse(gameStart) - Date.parse(startsAt)) > 7 * DAY) return "invalid game time";
    if (!opponent) return "invalid game opponent";
    if (location === null) return "invalid game location";
    if (teamScore === null || opponentScore === null || (teamScore === undefined) !== (opponentScore === undefined)) return "invalid game score";
    games.push(clean({ startsAt: gameStart, opponent, location, teamScore, opponentScore }));
  }
  games.sort((a, b) => Date.parse(a.startsAt) - Date.parse(b.startsAt));
  return clean({ id, teamID, teamName, sport, campus, title, startsAt, endsAt, venue, city, notes, games, linkedEventID });
}

function text(value: unknown, max: number): string {
  if (typeof value !== "string") return "";
  const trimmed = value.trim();
  return trimmed.length <= max ? trimmed : "";
}

/** `undefined` when absent or blank, `null` when present but invalid. */
function optionalText(value: unknown, max: number): string | undefined | null {
  if (value == null) return undefined;
  if (typeof value !== "string") return null;
  const trimmed = value.trim();
  if (!trimmed) return undefined;
  return trimmed.length <= max ? trimmed : null;
}

function score(value: unknown): string | undefined | null {
  if (value == null || value === "") return undefined;
  const textValue = typeof value === "number" ? String(value) : typeof value === "string" ? value.trim() : null;
  if (textValue === "") return undefined;
  return textValue !== null && SCORE.test(textValue) ? textValue : null;
}

function date(value: unknown): string | null {
  if (typeof value !== "string" || !ISO_DATE.test(value)) return null;
  const time = Date.parse(value);
  return Number.isFinite(time) ? iso(time) : null;
}

function iso(time: number): string {
  return new Date(time).toISOString().replace(/\.\d{3}Z$/, "Z");
}

function clean<T extends Record<string, unknown>>(value: T): T {
  return Object.fromEntries(Object.entries(value).filter(([, item]) => item !== undefined)) as T;
}

function torontoTime(value: string): string {
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: "America/Toronto", weekday: "short", month: "short", day: "numeric", hour: "numeric", minute: "2-digit",
  }).format(new Date(value));
}
