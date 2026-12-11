/**
 * Events published by campus organizations (Residence and LOCUS councils and affinity groups) from the app.
 * Anyone with the app key can read posts. Writing needs that organization's posting code in X-Organizer-Code,
 * with its ID in X-Organizer-ID; codes are issued per organization and stored hashed in D1. The lead host edits
 * and deletes a post; a co-host can only take itself off. Posts are soft-deleted so offline edits can't revive them.
 *
 * `draft` is the app's EventDraft JSON, shared by iOS and Android. The worker checks the fields it relies on
 * (host, co-hosts, title, ID) and stores the rest as is.
 */
import type { Pusher } from "./athletics";

const ORGANIZER_ID = /^[a-z0-9-]{1,80}$/;
const POST_ID = /^[a-z0-9-]{8,64}$/;
const POSTER_ID = /^[0-9a-f-]{36}$/;
const ISO_DATE = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d{1,3})?)?(Z|[+-]\d{2}:\d{2})$/;
const BRANCHES = ["residence", "locus"];
const MAX_CO_HOSTS = 5;
const MAX_DRAFT_BYTES = 40_000;
const MAX_POSTER_BYTES = 4_000_000;
const POSTER_TYPES = ["image/jpeg", "image/png", "image/gif", "image/webp", "image/heic"];
const DAY = 86_400_000;
const HISTORY = 60 * DAY;
const MAX_FAILURES = 10;

export type CoHost = { id: string; name: string };
export type OrganizerPost = {
  id: string; organizerID: string; branches: string[]; startsAt: string; endsAt?: string; posterURL?: string;
  draft: Record<string, unknown>; createdAt: string; updatedAt: string;
};
type KV = {
  get(key: string, type?: "text"): Promise<string | null>;
  put(key: string, value: string | ArrayBuffer, options?: { expirationTtl?: number; metadata?: unknown }): Promise<void>;
  getWithMetadata?(key: string, type: "arrayBuffer"): Promise<{ value: ArrayBuffer | null; metadata: unknown }>;
};
type Store = { SAVES: D1Database; NOTIFY?: KV };

/** Posters load in image views that can't send the app key, so this route runs before the key check. */
export async function organizerPoster(request: Request, env: Store): Promise<Response | null> {
  const match = new URL(request.url).pathname.match(/^\/v1\/organizers\/posters\/([^/]+)$/);
  if (!match || request.method !== "GET") return null;
  if (!POSTER_ID.test(match[1]) || !env.NOTIFY?.getWithMetadata) return Response.json({ error: "not found" }, { status: 404 });
  const { value, metadata } = await env.NOTIFY.getWithMetadata(`poster:${match[1]}`, "arrayBuffer");
  if (!value) return Response.json({ error: "not found" }, { status: 404 });
  const type = (metadata as { type?: string } | null)?.type ?? "image/jpeg";
  return new Response(value, { headers: { "Content-Type": type, "Cache-Control": "public, max-age=31536000, immutable" } });
}

export async function organizers(request: Request, env: Store, pusher: Pusher<any>, now = Date.now()): Promise<Response> {
  const path = new URL(request.url).pathname;
  if (path === "/v1/organizers/posts" && request.method === "GET") return listPosts(env, now);

  const write = path === "/v1/organizers/verify" && request.method === "POST" ? "verify"
    : path === "/v1/organizers/posts" && request.method === "POST" ? "save"
    : path === "/v1/organizers/posters" && request.method === "POST" ? "poster"
    : path.match(/^\/v1\/organizers\/posts\/[^/]+$/) && request.method === "DELETE" ? "delete" : null;
  if (!write) return Response.json({ error: "not found" }, { status: 404 });
  const organizerID = await authorize(request, env);
  if (organizerID instanceof Response) return organizerID;

  if (write === "verify") return Response.json({ ok: true, organizerID });
  if (write === "poster") return savePoster(request, env);
  if (write === "delete") return deletePost(env, organizerID, decodeURIComponent(path.split("/").pop()!), now);
  return savePost(request, env, organizerID, pusher, now);
}

/** The authorized organizer's ID, or the response refusing the request. */
async function authorize(request: Request, env: Store): Promise<string | Response> {
  const client = request.headers.get("CF-Connecting-IP") ?? "unknown";
  const failuresKey = `organizer-failures:${client}`;
  const failures = Number((await env.NOTIFY?.get(failuresKey)) ?? 0);
  if (failures >= MAX_FAILURES) return Response.json({ error: "too many attempts" }, { status: 429 });
  const organizerID = (request.headers.get("X-Organizer-ID") ?? "").trim();
  const code = (request.headers.get("X-Organizer-Code") ?? "").trim();
  if (ORGANIZER_ID.test(organizerID) && code) {
    const row = await env.SAVES.prepare("SELECT code_hash FROM organizer_access WHERE organizer_id = ?").bind(organizerID).first<{ code_hash: string }>();
    if (row && sameHash(await hashCode(code), row.code_hash)) return organizerID;
  }
  await env.NOTIFY?.put(failuresKey, String(failures + 1), { expirationTtl: 900 });
  return Response.json({ error: "wrong organizer code" }, { status: 401 });
}

/** Codes are compared case-insensitively, since people type them from a message or a whiteboard. */
export async function hashCode(code: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(code.trim().toUpperCase()));
  return [...new Uint8Array(digest)].map((byte) => byte.toString(16).padStart(2, "0")).join("");
}

function sameHash(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let difference = 0;
  for (let index = 0; index < a.length; index++) difference |= a.charCodeAt(index) ^ b.charCodeAt(index);
  return difference === 0;
}

async function listPosts(env: Store, now: number): Promise<Response> {
  const { results } = await env.SAVES
    .prepare("SELECT body FROM organizer_posts WHERE deleted = 0 AND starts_at >= ? ORDER BY starts_at LIMIT 500")
    .bind(now - HISTORY)
    .all<{ body: string }>();
  return Response.json({ posts: results.map((row) => JSON.parse(row.body)) });
}

async function savePoster(request: Request, env: Store): Promise<Response> {
  const type = (request.headers.get("Content-Type") ?? "").split(";")[0].trim().toLowerCase();
  if (!POSTER_TYPES.includes(type)) return Response.json({ error: "unsupported image type" }, { status: 400 });
  const bytes = await request.arrayBuffer();
  if (bytes.byteLength === 0 || bytes.byteLength > MAX_POSTER_BYTES) return Response.json({ error: "image too large" }, { status: 400 });
  if (!env.NOTIFY) return Response.json({ error: "poster storage is not configured" }, { status: 503 });
  const id = crypto.randomUUID();
  await env.NOTIFY.put(`poster:${id}`, bytes, { metadata: { type }, expirationTtl: 400 * DAY / 1000 });
  return Response.json({ url: `${new URL(request.url).origin}/v1/organizers/posters/${id}` });
}

async function deletePost(env: Store, organizerID: string, id: string, now: number): Promise<Response> {
  if (!POST_ID.test(id)) return Response.json({ error: "invalid post id" }, { status: 400 });
  const existing = await env.SAVES.prepare("SELECT organizer_id, deleted, body FROM organizer_posts WHERE id = ?").bind(id)
    .first<{ organizer_id: string; deleted: number; body: string }>();
  if (!existing || existing.deleted) return Response.json({ error: "post not found" }, { status: 404 });
  if (existing.organizer_id === organizerID) {
    await env.SAVES.prepare("UPDATE organizer_posts SET deleted = 1, updated_at = ? WHERE id = ?").bind(now, id).run();
    return Response.json({ ok: true, removed: "post" });
  }
  const post = JSON.parse(existing.body) as OrganizerPost;
  const coHosts = coHostsOf(post.draft);
  if (!coHosts.some((host) => host.id === organizerID)) return Response.json({ error: "not a host of this post" }, { status: 403 });
  post.draft = { ...post.draft, coHosts: coHosts.filter((host) => host.id !== organizerID) };
  post.updatedAt = iso(now);
  await env.SAVES.prepare("UPDATE organizer_posts SET updated_at = ?, body = ? WHERE id = ?").bind(now, JSON.stringify(post), id).run();
  return Response.json({ ok: true, removed: "coHost", post });
}

async function savePost(request: Request, env: Store, organizerID: string, pusher: Pusher<any>, now: number): Promise<Response> {
  const body = (await request.json().catch(() => null)) as { post?: unknown; notify?: unknown } | null;
  const parsed = parsePost(body?.post, now);
  if (typeof parsed === "string") return Response.json({ error: parsed }, { status: 400 });
  if (parsed.organizerID !== organizerID) return Response.json({ error: "you can only post as your own organization" }, { status: 403 });

  let createdAt = iso(now);
  const existing = await env.SAVES.prepare("SELECT organizer_id, deleted, body FROM organizer_posts WHERE id = ?").bind(parsed.id)
    .first<{ organizer_id: string; deleted: number; body: string }>();
  if (existing) {
    if (existing.deleted) return Response.json({ error: "post not found" }, { status: 404 });
    if (existing.organizer_id !== organizerID) return Response.json({ error: "only the lead host can edit this post" }, { status: 403 });
    createdAt = JSON.parse(existing.body).createdAt ?? createdAt;
  }
  const post: OrganizerPost = { ...parsed, createdAt, updatedAt: iso(now) };
  await env.SAVES
    .prepare(`INSERT INTO organizer_posts (id, organizer_id, starts_at, updated_at, deleted, body) VALUES (?, ?, ?, ?, 0, ?)
      ON CONFLICT(id) DO UPDATE SET starts_at = excluded.starts_at, updated_at = excluded.updated_at, body = excluded.body`)
    .bind(post.id, post.organizerID, Date.parse(post.startsAt), now, JSON.stringify(post))
    .run();

  const notified = body?.notify === true && !existing ? await notifyFollowers(post, pusher) : 0;
  return Response.json({ post, notified });
}

/** Followers of any host, or of a branch the event is listed under, hear about a new post once. */
async function notifyFollowers(post: OrganizerPost, pusher: Pusher<any>): Promise<number> {
  if (!pusher.configured) return 0;
  const audience = new Set([post.organizerID, ...coHostsOf(post.draft).map((host) => host.id), ...post.branches.map((branch) => `campus-branch-${branch}`)]);
  const alert = {
    title: String(post.draft.organizerName ?? "New event"),
    body: `${String(post.draft.title)} · ${torontoTime(post.startsAt)}`,
    eventID: `created-${String(post.draft.id)}`,
  };
  let sent = 0;
  for (const device of await pusher.devices()) {
    if (!device.follows?.some((id: string) => audience.has(id))) continue;
    const status = await pusher.send(device, alert);
    if (status === 200) sent++;
    else if (status === 410 || status === 400) await pusher.remove(device);
  }
  return sent;
}

/** Returns the cleaned post, or a message naming the first invalid field. */
export function parsePost(value: unknown, now = Date.now()): Omit<OrganizerPost, "createdAt" | "updatedAt"> | string {
  if (!value || typeof value !== "object") return "missing post";
  const raw = value as Record<string, unknown>;
  const draft = raw.draft;
  if (!draft || typeof draft !== "object" || Array.isArray(draft)) return "missing draft";
  if (JSON.stringify(draft).length > MAX_DRAFT_BYTES) return "draft too large";
  const fields = draft as Record<string, unknown>;
  const id = typeof raw.id === "string" ? raw.id : "";
  if (!POST_ID.test(id) || typeof fields.id !== "string" || fields.id.toLowerCase() !== id) return "invalid id";
  const organizerID = typeof fields.organizerID === "string" ? fields.organizerID : "";
  if (!ORGANIZER_ID.test(organizerID)) return "invalid organizerID";
  if (!text(fields.organizerName, 120)) return "invalid organizerName";
  if (!text(fields.title, 120)) return "invalid title";
  const rawCoHosts = fields.coHosts ?? [];
  if (!Array.isArray(rawCoHosts) || rawCoHosts.length > MAX_CO_HOSTS) return "invalid coHosts";
  const coHosts: CoHost[] = [];
  for (const item of rawCoHosts) {
    const host = (item && typeof item === "object" ? item : {}) as Record<string, unknown>;
    const hostID = typeof host.id === "string" ? host.id : "", name = text(host.name, 120);
    if (!ORGANIZER_ID.test(hostID) || !name || hostID === organizerID || coHosts.some((other) => other.id === hostID)) return "invalid coHosts";
    coHosts.push({ id: hostID, name });
  }
  const branches = Array.isArray(raw.branches) ? [...new Set(raw.branches)] : [];
  if (branches.length === 0 || !branches.every((branch) => typeof branch === "string" && BRANCHES.includes(branch))) return "invalid branches";
  const startsAt = date(raw.startsAt);
  if (!startsAt || Date.parse(startsAt) < now - 365 * DAY || Date.parse(startsAt) > now + 730 * DAY) return "invalid startsAt";
  const endsAt = raw.endsAt == null || raw.endsAt === "" ? undefined : date(raw.endsAt);
  if (endsAt === null || (endsAt && (Date.parse(endsAt) < Date.parse(startsAt) || Date.parse(endsAt) > Date.parse(startsAt) + 30 * DAY))) return "invalid endsAt";
  let posterURL: string | undefined;
  if (raw.posterURL != null && raw.posterURL !== "") {
    if (typeof raw.posterURL !== "string" || raw.posterURL.length > 600 || !raw.posterURL.startsWith("https://")) return "invalid posterURL";
    posterURL = raw.posterURL;
  }
  const cleaned: Omit<OrganizerPost, "createdAt" | "updatedAt"> = {
    id, organizerID, branches: branches as string[], startsAt, draft: { ...fields, coHosts },
  };
  if (endsAt) cleaned.endsAt = endsAt;
  if (posterURL) cleaned.posterURL = posterURL;
  return cleaned;
}

function coHostsOf(draft: Record<string, unknown>): CoHost[] {
  return Array.isArray(draft.coHosts) ? draft.coHosts as CoHost[] : [];
}

function text(value: unknown, max: number): string {
  if (typeof value !== "string") return "";
  const trimmed = value.trim();
  return trimmed.length <= max ? trimmed : "";
}

function date(value: unknown): string | null {
  if (typeof value !== "string" || !ISO_DATE.test(value)) return null;
  const time = Date.parse(value);
  return Number.isFinite(time) ? iso(time) : null;
}

function iso(time: number): string {
  return new Date(time).toISOString().replace(/\.\d{3}Z$/, "Z");
}

function torontoTime(value: string): string {
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: "America/Toronto", weekday: "short", month: "short", day: "numeric", hour: "numeric", minute: "2-digit",
  }).format(new Date(value));
}
