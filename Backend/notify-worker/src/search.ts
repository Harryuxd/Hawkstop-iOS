import { ALLOWED_TAGS, fnv1a, type TagEnv } from "./tags.ts";

/**
 * Groq-backed search interpretation.
 *
 * The app reads dates, campus, and common synonyms itself; this only sees the words it could not place, and only
 * when a search found nothing. Each phrase is interpreted once and cached for every student.
 */

export type Interpretation = { tags: string[]; keywords: string[] };

// Bump when the prompt or model changes, so cached interpretations made by the old one are never served.
const KEY_PREFIX = "search:v1:";
const TTL_SECONDS = 30 * 24 * 3600;
const GROQ_URL = "https://api.groq.com/openai/v1/chat/completions";
// The fastest model on the account, with its own per-model rate limit apart from the tagger's and matcher's.
const GROQ_MODEL = "openai/gpt-oss-20b";
const TAG_SET = new Set<string>(ALLOWED_TAGS);
/** Words the model offers that match most of the feed and only dilute the ranking. */
const GENERIC = new Set(["new", "people", "meet", "help", "learn", "practice", "idea", "ideas", "event", "events", "fun",
  "student", "students", "campus", "social", "activity", "activities", "night", "free"]);

export function normalizeQuery(query: string): string {
  return query.toLowerCase().replace(/\s+/g, " ").trim().slice(0, 120);
}

export function sanitizeInterpretation(raw: any): Interpretation {
  const tags = (Array.isArray(raw?.tags) ? raw.tags : []).filter((tag: unknown) => typeof tag === "string" && TAG_SET.has(tag));
  const keywords = (Array.isArray(raw?.keywords) ? raw.keywords : [])
    .filter((word: unknown): word is string => typeof word === "string")
    .map((word: string) => word.toLowerCase().trim())
    .filter((word: string) => word.length >= 3 && word.length <= 30 && !GENERIC.has(word));
  return { tags: [...new Set<string>(tags)].slice(0, 3), keywords: [...new Set<string>(keywords)].slice(0, 6) };
}

function buildPrompt(query: string): string {
  return (
    `A student typed this into a campus events search: "${query}"\n` +
    `Turn it into filters. Return JSON {"tags":[...],"keywords":[...]}.\n` +
    `tags: 0 to 2 from EXACTLY: ${ALLOWED_TAGS.join(", ")}. Only tags the search is clearly about.\n` +
    `keywords: up to 5 lowercase words or short phrases likely to appear in the title or description of a matching event ` +
    `(the key nouns, synonyms, related activities). No generic words such as meet, new, people, or event.\n` +
    `Empty arrays are fine.`
  );
}

/** Returns the cached or fresh interpretation, or null when Groq is unavailable (nothing is cached then). */
export async function interpretQuery(env: TagEnv, query: string, upstream: typeof fetch = fetch): Promise<Interpretation | null> {
  const normalized = normalizeQuery(query);
  if (!normalized) return { tags: [], keywords: [] };
  const key = KEY_PREFIX + fnv1a(normalized);
  const cached = await env.NOTIFY.get(key);
  if (cached) {
    try {
      return sanitizeInterpretation(JSON.parse(cached));
    } catch {}
  }
  if (!env.GROQ_API_KEY) return null;
  try {
    const response = await upstream(GROQ_URL, {
      method: "POST",
      headers: { Authorization: `Bearer ${env.GROQ_API_KEY}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        model: GROQ_MODEL,
        temperature: 0,
        reasoning_effort: "low",
        response_format: { type: "json_object" },
        messages: [
          { role: "system", content: "You map search queries to filters. Output only valid JSON." },
          { role: "user", content: buildPrompt(normalized) },
        ],
      }),
      signal: AbortSignal.timeout(6000),
    });
    if (!response.ok) throw new Error(`Groq ${response.status}`);
    const body = (await response.json()) as any;
    const content = body?.choices?.[0]?.message?.content;
    const interpretation = sanitizeInterpretation(typeof content === "string" ? JSON.parse(content) : content);
    await env.NOTIFY.put(key, JSON.stringify(interpretation), { expirationTtl: TTL_SECONDS });
    return interpretation;
  } catch (error) {
    console.log(`search interpret failed: ${error}`);
    return null;
  }
}
