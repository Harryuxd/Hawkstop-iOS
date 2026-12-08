import catalog from "./laurier-covers.json" with { type: "json" };

type LaurierPhoto = { id: number; album: string; title: string };
type Catalog = { albums: { id: string; title: string }[]; photos: LaurierPhoto[] };

const PER_PAGE = 24;
const CREDIT = "Wilfrid Laurier University";
const CREDIT_URL = "https://www.flickr.com/photos/laurierphotos/";

/** Laurier's own campus photos, served from the Worker's static assets. `query` is an album ID or title words. */
export function laurierCovers(request: Request, source: Catalog = catalog as Catalog): Response {
  const reply = (body: unknown, status = 200) => Response.json(body, { status });
  if (request.method !== "GET") return reply({ error: "method not allowed" }, 405);
  const url = new URL(request.url);
  const query = (url.searchParams.get("query") ?? "").trim().toLowerCase().replace(/\s+/g, " ");
  const page = Number(url.searchParams.get("page") ?? 1);
  if (query.length > 100 || !Number.isInteger(page) || page < 1) return reply({ error: "invalid search" }, 400);
  const album = source.albums.find((a) => a.id === query);
  const words = query.split(" ").filter(Boolean);
  const matches = album
    ? source.photos.filter((p) => p.album === album.id)
    : source.photos.filter((p) => words.every((w) => p.title.toLowerCase().includes(w)));
  const origin = url.origin;
  const photos = matches.slice((page - 1) * PER_PAGE, page * PER_PAGE).map((p) => ({
    id: p.id,
    imageURL: `${origin}/covers/laurier/${p.id}.jpg`,
    thumbnailURL: `${origin}/covers/laurier/${p.id}_t.jpg`,
    photoURL: `${CREDIT_URL}${p.id}/`,
    photographer: CREDIT,
    photographerURL: CREDIT_URL,
    alt: p.title,
  }));
  return Response.json(
    { photos, page, hasMore: page * PER_PAGE < matches.length },
    { headers: { "Cache-Control": "public, max-age=3600" } },
  );
}
