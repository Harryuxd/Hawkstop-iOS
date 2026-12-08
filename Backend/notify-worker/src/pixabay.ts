/** Pixabay requires the key in the query string and asks clients to cache results for 24 hours. */
export async function pixabayCovers(request: Request, env: { PIXABAY_API_KEY?: string; NOTIFY: KVNamespace }, upstream: typeof fetch = fetch): Promise<Response> {
  const reply = (body: unknown, status = 200) => Response.json(body, { status });
  if (request.method !== "GET") return reply({ error: "method not allowed" }, 405);
  if (!env.PIXABAY_API_KEY) return reply({ error: "Illustration search is not configured." }, 503);
  const url = new URL(request.url);
  const query = (url.searchParams.get("query") ?? "").trim().replace(/\s+/g, " ");
  const page = Number(url.searchParams.get("page") ?? 1);
  if (query.length > 100 || !Number.isInteger(page) || page < 1 || page > 20) return reply({ error: "invalid search" }, 400);
  const cacheKey = `covers:pixabay:${encodeURIComponent(query.toLowerCase())}:${page}`;
  const cached = await env.NOTIFY.get(cacheKey);
  if (cached) return new Response(cached, { headers: { "Content-Type": "application/json" } });
  const perPage = 24;
  const provider = new URL("https://pixabay.com/api/");
  provider.searchParams.set("key", env.PIXABAY_API_KEY);
  if (query) provider.searchParams.set("q", query);
  provider.searchParams.set("image_type", "illustration");
  provider.searchParams.set("safesearch", "true");
  provider.searchParams.set("order", "popular");
  provider.searchParams.set("page", String(page));
  provider.searchParams.set("per_page", String(perPage));
  let response: Response;
  try { response = await upstream(provider, { signal: AbortSignal.timeout(12000) }); }
  catch { return reply({ error: "Illustrations are temporarily unavailable. Try again." }, 502); }
  if (!response.ok) return reply({ error: response.status === 429 ? "Illustration search has reached its limit. Please try again later." : "Illustrations are temporarily unavailable. Try again." }, response.status === 429 ? 429 : 502);
  let body: any;
  try { body = await response.json(); } catch { return reply({ error: "Invalid illustration response." }, 502); }
  if (!Array.isArray(body.hits)) return reply({ error: "Invalid illustration response." }, 502);
  const photos = body.hits.flatMap((h: any) => {
    const image = safeURL(h.largeImageURL);
    const thumbnail = safeURL(h.webformatURL);
    const pageURL = safeURL(h.pageURL);
    return Number.isInteger(h.id) && image && thumbnail && pageURL && typeof h.user === "string" && Number.isInteger(h.user_id)
      ? [{ id: h.id, imageURL: image, thumbnailURL: thumbnail, photoURL: pageURL, photographer: h.user, photographerURL: `https://pixabay.com/users/${encodeURIComponent(h.user)}-${h.user_id}/`, alt: typeof h.tags === "string" && h.tags ? h.tags : "Event cover illustration" }] : [];
  });
  const total = Number.isInteger(body.totalHits) ? body.totalHits : 0;
  const result = { photos, page, hasMore: page * perPage < total && page < 20 };
  const encoded = JSON.stringify(result);
  await env.NOTIFY.put(cacheKey, encoded, { expirationTtl: 86400 });
  return new Response(encoded, { headers: { "Content-Type": "application/json" } });
}

function safeURL(value: unknown): string | null {
  if (typeof value !== "string") return null;
  try {
    const url = new URL(value);
    return url.protocol === "https:" && (url.hostname === "pixabay.com" || url.hostname === "cdn.pixabay.com") && !url.username && !url.password ? url.href : null;
  } catch { return null; }
}
