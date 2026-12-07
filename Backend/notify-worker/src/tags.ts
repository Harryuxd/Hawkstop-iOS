/**
 * Groq-backed event auto-tagging.
 *
 * Classifies each event into a locked taxonomy of 10 browse categories plus a curated set of 18 sub-tags,
 * using Groq's cheap `openai/gpt-oss-120b` in JSON mode. Results are cached in a single KV document keyed
 * by event ID + a content hash, so each event is classified at most once per meaningful description change
 * and all users share the same work. Any tag the model invents that is not in the allowed sets is dropped.
 */

export interface TagEnv {
  NOTIFY: KVNamespace;
  GROQ_API_KEY?: string;
}

/** Must stay byte-identical to iOS `EventCategory.rawValue`. */
export const ALLOWED_CATEGORIES = [
  "Academic & Career",
  "Arts & Culture",
  "Athletics",
  "Social",
  "Workshops",
  "Hobbies",
  "Campus Life",
  "Music",
  "Technology",
  "Wellness",
] as const;

/** Must stay byte-identical to iOS `EventTag.rawValue`. */
export const ALLOWED_TAGS = [
  "Free Food",
  "Free Stuff & Merch",
  "Networking",
  "Career & Co-op",
  "Case & Pitch Comp",
  "Club Meeting",
  "Party & Nightlife",
  "Trivia & Games",
  "Arts & Crafts",
  "Live Music",
  "Fitness & Rec",
  "Varsity Game",
  "Coding & Tech",
  "Study & Cram",
  "Mental Health",
  "Volunteering",
  "Cultural & Faith",
  "Outdoors & Trips",
] as const;

const CATEGORY_SET = new Set<string>(ALLOWED_CATEGORIES);
const TAG_SET = new Set<string>(ALLOWED_TAGS);

export const CATALOG_KEY = "tags:v1:catalog";
const MAX_ENTRY_AGE_MS = 90 * 24 * 3600 * 1000;
const GROQ_URL = "https://api.groq.com/openai/v1/chat/completions";
// gpt-oss-120b gives the best taxonomy accuracy on this Groq account while staying cheap; supports JSON mode.
const GROQ_MODEL = "openai/gpt-oss-120b";
const BATCH_SIZE = 20;

export type EventInput = { id: string; title: string; description?: string; organizer?: string };
export type Classification = { categories: string[]; tags: string[] };
export type CatalogEntry = { h: string; c: string[]; t: string[]; u: number };
export type Catalog = Record<string, CatalogEntry>;

/** A stable, fast FNV-1a hash of the fields that drive a classification. */
export function contentHash(event: EventInput): string {
  return fnv1a(`${(event.title ?? "").trim()}|${(event.description ?? "").trim().slice(0, 600)}`);
}

export function fnv1a(input: string): string {
  let hash = 0x811c9dc5;
  for (let i = 0; i < input.length; i++) {
    hash ^= input.charCodeAt(i);
    hash = Math.imul(hash, 0x01000193);
  }
  return (hash >>> 0).toString(16);
}

export async function readCatalog(env: TagEnv): Promise<Catalog> {
  const stored = await env.NOTIFY.get(CATALOG_KEY);
  if (!stored) return {};
  try {
    const parsed = JSON.parse(stored);
    return parsed && typeof parsed === "object" ? (parsed as Catalog) : {};
  } catch {
    return {};
  }
}

/** Merge new classifications in and prune stale entries, keeping the stored document small. */
export async function writeCatalog(env: TagEnv, catalog: Catalog, updates: Catalog): Promise<void> {
  const now = Date.now();
  const merged: Catalog = {};
  for (const [id, entry] of Object.entries({ ...catalog, ...updates })) {
    if (now - entry.u <= MAX_ENTRY_AGE_MS) merged[id] = entry;
  }
  await env.NOTIFY.put(CATALOG_KEY, JSON.stringify(merged));
}

/** Keep only allowed labels; cap to 2 categories and 3 tags; never leave an event with no category. */
export function sanitize(raw: { categories?: unknown; tags?: unknown }): Classification {
  const pick = (value: unknown, set: Set<string>, limit: number) => {
    const list = Array.isArray(value) ? value : [];
    const seen = new Set<string>();
    const out: string[] = [];
    for (const item of list) {
      if (typeof item === "string" && set.has(item) && !seen.has(item)) {
        seen.add(item);
        out.push(item);
        if (out.length >= limit) break;
      }
    }
    return out;
  };
  const categories = pick(raw.categories, CATEGORY_SET, 2);
  if (categories.length === 0) categories.push("Campus Life");
  return { categories, tags: pick(raw.tags, TAG_SET, 3) };
}

function buildPrompt(items: EventInput[]): string {
  const lines = items.map(
    (item, index) =>
      `${index}. TITLE: ${item.title}\n   HOST: ${item.organizer ?? "Unknown"}\n   ABOUT: ${(item.description ?? "").slice(0, 600)}`,
  );
  return (
    `Classify each campus event. Return JSON {"results":[{"i":<index>,"categories":[...],"tags":[...]}]}.\n` +
    `categories: pick 1 (max 2) from EXACTLY: ${ALLOWED_CATEGORIES.join(", ")}.\n` +
    `tags: pick 0 to 3 from EXACTLY: ${ALLOWED_TAGS.join(", ")}. Use only tags clearly supported by the text; fewer is better; it is fine to return no tags.\n` +
    `Match the EVENT'S PURPOSE, not individual words. Tag meanings (apply strictly):\n` +
    `- "Free Food": food or drinks given away at no cost (incl. "snacks provided"). NOT food for sale.\n` +
    `- "Free Stuff & Merch": pre-made swag/merch handed out at no cost. If items are SOLD or it is a fundraiser, do NOT use. A craft you make or decorate yourself and take home (slime, herb blend, ornaments) is "Arts & Crafts", NOT this.\n` +
    `- "Mental Health": de-stressing, wellness, self-care, counselling, finals-stress relief.\n` +
    `- "Trivia & Games": an actual quiz, trivia, or games activity (board games, video games, Kahoot). NOT ordinary meetings or discussions.\n` +
    `- "Party & Nightlife": a real party, dance, club night, or nightlife event. NOT a chill hangout, movie night, or casual social.\n` +
    `- "Study & Cram": exam study, review, or cram sessions. NOT general tutoring or reading programs.\n` +
    `- "Volunteering": volunteering, tutoring others, charity, or community service.\n` +
    `- "Club Meeting": a club's regular or general meeting.\n` +
    `Never invent labels. Copy labels verbatim.\n\nEVENTS:\n${lines.join("\n")}`
  );
}

/** One Groq call per <=20 events. Returns a map index->raw classification, or throws on transport failure. */
async function classifyChunk(items: EventInput[], env: TagEnv, upstream: typeof fetch): Promise<Map<number, Classification>> {
  const response = await upstream(GROQ_URL, {
    method: "POST",
    headers: { Authorization: `Bearer ${env.GROQ_API_KEY}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      model: GROQ_MODEL,
      temperature: 0,
      response_format: { type: "json_object" },
      messages: [
        { role: "system", content: "You are a precise classifier. Output only valid JSON matching the requested schema." },
        { role: "user", content: buildPrompt(items) },
      ],
    }),
    signal: AbortSignal.timeout(20000),
  });
  if (!response.ok) throw new Error(`Groq ${response.status}`);
  const body = (await response.json()) as any;
  const content = body?.choices?.[0]?.message?.content;
  const parsed = typeof content === "string" ? JSON.parse(content) : content;
  const results = Array.isArray(parsed?.results) ? parsed.results : [];
  const map = new Map<number, Classification>();
  for (const row of results) {
    const index = Number(row?.i);
    if (Number.isInteger(index) && index >= 0 && index < items.length) {
      map.set(index, sanitize(row));
    }
  }
  return map;
}

/** Classify every item (chunked). Items the model omits fall back to a safe default so none are left raw. */
export async function classifyBatchWithGroq(items: EventInput[], env: TagEnv, upstream: typeof fetch = fetch): Promise<Map<string, Classification>> {
  const out = new Map<string, Classification>();
  if (!env.GROQ_API_KEY || items.length === 0) return out;
  for (let start = 0; start < items.length; start += BATCH_SIZE) {
    const chunk = items.slice(start, start + BATCH_SIZE);
    let map: Map<number, Classification>;
    try {
      map = await classifyChunk(chunk, env, upstream);
    } catch (error) {
      console.log(`tag classify failed: ${error}`);
      continue;
    }
    chunk.forEach((item, index) => {
      out.set(item.id, map.get(index) ?? { categories: ["Campus Life"], tags: [] });
    });
  }
  return out;
}

/**
 * Resolve classifications for a list of events: serve cached hits, classify misses with Groq (bounded by
 * `inlineLimit`), persist new results, and return `{ id: {categories, tags} }` for everything known so far.
 */
export async function resolveTags(
  env: TagEnv,
  events: EventInput[],
  inlineLimit: number,
  upstream: typeof fetch = fetch,
): Promise<{ resolved: Record<string, Classification>; classifiedCount: number }> {
  const catalog = await readCatalog(env);
  const resolved: Record<string, Classification> = {};
  const misses: EventInput[] = [];
  for (const event of events) {
    if (!event?.id || typeof event.title !== "string") continue;
    const hash = contentHash(event);
    const cached = catalog[event.id];
    if (cached && cached.h === hash) {
      resolved[event.id] = { categories: cached.c, tags: cached.t };
    } else {
      misses.push(event);
    }
  }
  const toClassify = misses.slice(0, inlineLimit);
  const fresh = await classifyBatchWithGroq(toClassify, env, upstream);
  if (fresh.size > 0) {
    const now = Date.now();
    const updates: Catalog = {};
    for (const [id, classification] of fresh) {
      const event = toClassify.find((item) => item.id === id)!;
      updates[id] = { h: contentHash(event), c: classification.categories, t: classification.tags, u: now };
      resolved[id] = classification;
    }
    await writeCatalog(env, catalog, updates);
  }
  return { resolved, classifiedCount: fresh.size };
}
