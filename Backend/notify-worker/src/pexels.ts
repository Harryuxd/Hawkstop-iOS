/** Provider credentials live only in Worker secrets. Cache public responses to conserve the shared quota. */
export async function pexelsCovers(request: Request, env: { PEXELS_API_KEY?: string; NOTIFY: KVNamespace }, upstream: typeof fetch = fetch): Promise<Response> {
  const reply = (body: unknown, status = 200) => Response.json(body, { status });
  if (request.method !== "GET") return reply({ error: "method not allowed" }, 405);
  if (!env.PEXELS_API_KEY) return reply({ error: "Photo search is not configured." }, 503);
  const url = new URL(request.url);
  const query = (url.searchParams.get("query") ?? "").trim().replace(/\s+/g, " ");
  const page = Number(url.searchParams.get("page") ?? 1);
  if (query.length > 100 || !Number.isInteger(page) || page < 1 || page > 20) return reply({ error: "invalid search" }, 400);
  const cacheKey = `covers:pexels:${encodeURIComponent(query.toLowerCase())}:${page}`;
  const cached = await env.NOTIFY.get(cacheKey);
  if (cached) return new Response(cached, { headers: { "Content-Type": "application/json" } });
  const provider = new URL(`https://api.pexels.com/v1/${query ? "search" : "curated"}`);
  if (query) provider.searchParams.set("query", query);
  provider.searchParams.set("page", String(page));
  provider.searchParams.set("per_page", "24");
  let response: Response;
  try { response = await upstream(provider, { headers: { Authorization: env.PEXELS_API_KEY }, signal: AbortSignal.timeout(12000) }); }
  catch { return reply({ error: "Photos are temporarily unavailable. Try again." }, 502); }
  if (!response.ok) return reply({ error: response.status === 429 ? "Photo search has reached its limit. Please try again later." : "Photos are temporarily unavailable. Try again." }, response.status === 429 ? 429 : 502);
  let body: any;
  try { body = await response.json(); } catch { return reply({ error: "Invalid photo response." }, 502); }
  if (!Array.isArray(body.photos)) return reply({ error: "Invalid photo response." }, 502);
  const photos = body.photos.flatMap((p: any) => {
    const image = safeURL(p.src?.large2x, "images.pexels.com");
    const thumbnail = safeURL(p.src?.medium, "images.pexels.com");
    const photoURL = safeURL(p.url, "www.pexels.com");
    const photographerURL = safeURL(p.photographer_url, "www.pexels.com");
    return Number.isInteger(p.id) && image && thumbnail && photoURL && photographerURL && typeof p.photographer === "string"
      ? [{ id: p.id, imageURL: image, thumbnailURL: thumbnail, photoURL, photographer: p.photographer, photographerURL, alt: typeof p.alt === "string" ? p.alt : "Event cover photo" }] : [];
  });
  const result = { photos, page, hasMore: Boolean(body.next_page) && page < 20 };
  const encoded = JSON.stringify(result);
  await env.NOTIFY.put(cacheKey, encoded, { expirationTtl: 86400 });
  return new Response(encoded, { headers: { "Content-Type": "application/json" } });
}

function safeURL(value: unknown, host: string): string | null {
  if (typeof value !== "string") return null;
  try { const url = new URL(value); return url.protocol === "https:" && url.hostname === host && !url.username && !url.password ? url.href : null; } catch { return null; }
}
