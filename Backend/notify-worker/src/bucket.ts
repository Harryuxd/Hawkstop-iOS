import { contentHash, fnv1a, type EventInput, type TagEnv } from "./tags.ts";

/**
 * Groq-backed bucket-list ↔ event matching.
 *
 * The app sends its bucket-list items (id + title) and a batch of upcoming events; each event is matched to
 * the at most two items that attending it would accomplish. Results are cached in one KV document keyed by
 * event ID, the event's content hash, and a hash of the bucket list, so a reworded event or an edited list
 * re-matches exactly once and every user shares the work.
 */

export type BucketCandidate = { id: number; title: string };
export type MatchEntry = { h: string; b: string; m: number[]; u: number };
export type MatchCatalog = Record<string, MatchEntry>;

// Bump when the prompt or model changes, so cached matches made by the old one are never served.
export const MATCH_KEY = "bucket:v4:catalog";
const MAX_ENTRY_AGE_MS = 90 * 24 * 3600 * 1000;
const GROQ_URL = "https://api.groq.com/openai/v1/chat/completions";
// qwen3.8-27b matched real Laurier events with the best recall and fewest false matches of the models tried,
// and runs on its own per-model rate limit, apart from the tagger's.
const GROQ_MODEL = "qwen/qwen3.8-27b";
const BATCH_SIZE = 22;
const MAX_MATCHES = 2;

/** Order-independent, so the app can send its list in any order. */
export function bucketHash(items: BucketCandidate[]): string {
  return fnv1a(items.map((item) => `${item.id}:${item.title}`).sort().join("\n"));
}

export async function readMatches(env: TagEnv): Promise<MatchCatalog> {
  const stored = await env.NOTIFY.get(MATCH_KEY);
  if (!stored) return {};
  try {
    const parsed = JSON.parse(stored);
    return parsed && typeof parsed === "object" ? (parsed as MatchCatalog) : {};
  } catch {
    return {};
  }
}

async function writeMatches(env: TagEnv, catalog: MatchCatalog, updates: MatchCatalog): Promise<void> {
  const now = Date.now();
  const merged: MatchCatalog = {};
  for (const [id, entry] of Object.entries({ ...catalog, ...updates })) {
    if (now - entry.u <= MAX_ENTRY_AGE_MS) merged[id] = entry;
  }
  await env.NOTIFY.put(MATCH_KEY, JSON.stringify(merged));
}

/** Keep only ids from the sent list, without duplicates, capped per event. */
export function sanitizeMatches(raw: unknown, allowed: Set<number>): number[] {
  const out: number[] = [];
  for (const value of Array.isArray(raw) ? raw : []) {
    const id = Number(value);
    if (Number.isInteger(id) && allowed.has(id) && !out.includes(id)) out.push(id);
    if (out.length >= MAX_MATCHES) break;
  }
  return out;
}

function buildPrompt(items: BucketCandidate[], events: EventInput[]): string {
  const list = items.map((item) => `${item.id}: ${item.title}`).join("\n");
  const lines = events.map(
    (event, index) =>
      `${index}. TITLE: ${event.title}\n   HOST: ${event.organizer || "Unknown"}\n   ABOUT: ${(event.description ?? "").slice(0, 300)}`,
  );
  return (
    `Match campus events to a student bucket list.\n` +
    `Return JSON {"results":[{"i":<event index>,"items":[<bucket id>, ...]}]} with one entry per event.\n` +
    `An event matches a bucket item ONLY when attending that specific event would itself accomplish the item.\n` +
    `- Good: a Homecoming football game -> "Cheer at Homecoming football"; a club's general meeting -> "Join your first Laurier club"; a leadership workshop -> "Attend a student leadership workshop".\n` +
    `- Bad: loose topic overlap. A study session does not accomplish "Find your library study spot"; a donation booth does not accomplish "Support Laurier Shinerama" unless it is part of Shinerama.\n` +
    `- "Join your first Laurier club" needs a club meeting, info session, or recruitment booth; a club's social alone does not count.\n` +
    `- An item that names a specific place (a restaurant, building, or venue) counts only if the event's Location is that place.\n` +
    `Most events match nothing: return "items": [] for them. At most ${MAX_MATCHES} items per event. Use only ids from the list.\n\n` +
    `BUCKET ITEMS (id: title):\n${list}\n\nEVENTS:\n${lines.join("\n")}`
  );
}

class RateLimited extends Error {}

async function matchChunk(
  items: BucketCandidate[],
  allowed: Set<number>,
  events: EventInput[],
  env: TagEnv,
  upstream: typeof fetch,
): Promise<number[][]> {
  const response = await upstream(GROQ_URL, {
    method: "POST",
    headers: { Authorization: `Bearer ${env.GROQ_API_KEY}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      model: GROQ_MODEL,
      temperature: 0,
      response_format: { type: "json_object" },
      messages: [
        { role: "system", content: "You are a precise matcher. Output only valid JSON matching the requested schema." },
        { role: "user", content: buildPrompt(items, events) },
      ],
    }),
    signal: AbortSignal.timeout(20000),
  });
  if (response.status === 429) throw new RateLimited("Groq 429");
  if (!response.ok) throw new Error(`Groq ${response.status}`);
  const body = (await response.json()) as any;
  const content = body?.choices?.[0]?.message?.content;
  const parsed = typeof content === "string" ? JSON.parse(content) : content;
  // An event the model leaves out matched nothing.
  const matches: number[][] = events.map(() => []);
  for (const row of Array.isArray(parsed?.results) ? parsed.results : []) {
    const index = Number(row?.i);
    if (Number.isInteger(index) && index >= 0 && index < events.length) {
      matches[index] = sanitizeMatches(row?.items, allowed);
    }
  }
  return matches;
}

/**
 * Serve cached matches, match up to `inlineLimit` misses with Groq, persist them, and return
 * `{ eventID: [bucket ids] }` for every event resolved so far. Events left out stay pending for a later call.
 */
export async function resolveBucketMatches(
  env: TagEnv,
  items: BucketCandidate[],
  events: EventInput[],
  inlineLimit: number,
  upstream: typeof fetch = fetch,
): Promise<{ matches: Record<string, number[]>; matchedCount: number }> {
  const listHash = bucketHash(items);
  const allowed = new Set(items.map((item) => item.id));
  const catalog = await readMatches(env);
  const matches: Record<string, number[]> = {};
  const misses: EventInput[] = [];
  for (const event of events) {
    const cached = catalog[event.id];
    if (cached && cached.h === contentHash(event) && cached.b === listHash) {
      matches[event.id] = cached.m;
    } else {
      misses.push(event);
    }
  }
  const updates: MatchCatalog = {};
  const pending = misses.slice(0, env.GROQ_API_KEY && items.length > 0 ? inlineLimit : 0);
  for (let start = 0; start < pending.length; start += BATCH_SIZE) {
    const chunk = pending.slice(start, start + BATCH_SIZE);
    let results: number[][];
    try {
      results = await matchChunk(items, allowed, chunk, env, upstream);
    } catch (error) {
      console.log(`bucket match failed: ${error}`);
      // The per-minute token budget is spent; later chunks would fail the same way.
      if (error instanceof RateLimited) break;
      continue;
    }
    const now = Date.now();
    chunk.forEach((event, index) => {
      updates[event.id] = { h: contentHash(event), b: listHash, m: results[index], u: now };
      matches[event.id] = results[index];
    });
  }
  const matchedCount = Object.keys(updates).length;
  if (matchedCount > 0) await writeMatches(env, catalog, updates);
  return { matches, matchedCount };
}
