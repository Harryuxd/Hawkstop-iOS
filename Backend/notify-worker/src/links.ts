/**
 * Public event links shared from the app: `/e/<event id>?t=title&s=start&d=1&v=place&o=organizer&p=poster&u=listing`.
 * Events come from several feeds this worker can't look up, so the page renders from the query alone.
 * The app's link builder is `EventShareLink` in HawkstopKit; the two must agree on these keys.
 */

const APP_ID = "JCYY9VGSY4.ca.hawkstop.wlu";
const APP_SCHEME = "hawkstop";

/** Handles the unauthenticated link routes, or returns null for every other request. */
export function publicLinkRoute(request: Request): Response | null {
  const url = new URL(request.url);
  if (url.pathname === "/.well-known/apple-app-site-association" || url.pathname === "/apple-app-site-association") {
    return appSiteAssociation();
  }
  const match = url.pathname.match(/^\/e\/([^/]+)\/?$/);
  if (!match) return null;
  if (request.method !== "GET" && request.method !== "HEAD") return new Response("Method not allowed", { status: 405, headers: { allow: "GET, HEAD" } });
  let id: string;
  try {
    id = decodeURIComponent(match[1]);
  } catch {
    return notFound();
  }
  if (id.length === 0 || id.length > 200) return notFound();
  return eventPage(url, id);
}

export function appSiteAssociation(): Response {
  const body = {
    applinks: {
      details: [{ appIDs: [APP_ID], components: [{ "/": "/e/*", comment: "Shared event pages" }] }],
    },
  };
  return new Response(JSON.stringify(body), {
    headers: { "content-type": "application/json", "cache-control": "public, max-age=3600" },
  });
}

type SharedEvent = {
  id: string;
  title: string;
  start: number | null;
  dateOnly: boolean;
  place: string;
  organizer: string;
  poster: URL | null;
  listing: URL | null;
};

export function readSharedEvent(url: URL, id: string): SharedEvent {
  const text = (key: string, limit: number) => (url.searchParams.get(key) ?? "").trim().slice(0, limit);
  const start = Number(url.searchParams.get("s"));
  return {
    id,
    title: text("t", 200),
    start: url.searchParams.has("s") && Number.isFinite(start) && start > 0 ? start : null,
    dateOnly: url.searchParams.get("d") === "1",
    place: text("v", 120),
    organizer: text("o", 120),
    poster: webURL(url.searchParams.get("p")),
    listing: webURL(url.searchParams.get("u")),
  };
}

export function eventPage(url: URL, id: string): Response {
  const event = readSharedEvent(url, id);
  const title = event.title || "An event on Hawkstop";
  const when = event.start === null ? "" : formatStart(event.start, event.dateOnly);
  const summary = [when, event.place, event.organizer && `Hosted by ${event.organizer}`].filter(Boolean).join(" · ") || "Laurier events, every day.";
  const canonical = `${url.origin}${url.pathname}${url.search}`;
  const appLink = `${APP_SCHEME}://e/${encodeURIComponent(id)}${url.search}`;

  const meta = [
    ["og:type", "website"],
    ["og:site_name", "Hawkstop"],
    ["og:title", title],
    ["og:description", summary],
    ["og:url", canonical],
    ...(event.poster ? [["og:image", event.poster.href]] : []),
  ].map(([property, content]) => `<meta property="${property}" content="${escapeHTML(content)}">`);
  meta.push(
    `<meta name="twitter:card" content="${event.poster ? "summary_large_image" : "summary"}">`,
    `<meta name="twitter:title" content="${escapeHTML(title)}">`,
    `<meta name="twitter:description" content="${escapeHTML(summary)}">`,
    ...(event.poster ? [`<meta name="twitter:image" content="${escapeHTML(event.poster.href)}">`] : []),
  );

  const details = [
    when && `<p class="when">${escapeHTML(when)}</p>`,
    event.place && `<p>${escapeHTML(event.place)}</p>`,
    event.organizer && `<p class="host">Hosted by ${escapeHTML(event.organizer)}</p>`,
  ].filter(Boolean).join("\n      ");

  const html = `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${escapeHTML(title)} · Hawkstop</title>
  <meta name="description" content="${escapeHTML(summary)}">
  <link rel="canonical" href="${escapeHTML(canonical)}">
  ${meta.join("\n  ")}
  <style>
    @font-face { font-family: "Allo"; src: url("/fonts/Allo-Regular.woff2") format("woff2"); font-weight: 400; font-display: swap; }
    @font-face { font-family: "Allo"; src: url("/fonts/Allo-Bold.woff2") format("woff2"); font-weight: 700 900; font-display: swap; }
    :root { color-scheme: dark; }
    * { box-sizing: border-box; }
    body { margin: 0; min-height: 100vh; background: #330072; color: #fff; font: 17px/1.45 "Allo", -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif; display: flex; justify-content: center; }
    main { width: 100%; max-width: 480px; padding: 32px 24px 48px; }
    .brand { color: #F2A900; font-weight: 800; letter-spacing: .02em; margin: 0 0 20px; }
    img { display: block; width: 100%; max-height: 70vh; object-fit: contain; border-radius: 20px; margin-bottom: 22px; background: rgba(255,255,255,.08); }
    h1 { font-size: 28px; line-height: 1.2; margin: 0 0 12px; }
    p { margin: 0 0 4px; color: rgba(255,255,255,.82); }
    .when { color: #fff; font-weight: 700; }
    .actions { margin-top: 28px; display: grid; gap: 12px; }
    a.button { display: block; text-align: center; text-decoration: none; font-weight: 800; padding: 16px; border-radius: 28px; background: #fff; color: #330072; }
    a.secondary { background: rgba(255,255,255,.14); color: #fff; font-weight: 700; }
  </style>
</head>
<body>
  <main>
    <p class="brand">Hawkstop</p>
    ${event.poster ? `<img src="${escapeHTML(event.poster.href)}" alt="Poster for ${escapeHTML(title)}">` : ""}
    <h1>${escapeHTML(title)}</h1>
      ${details}
    <div class="actions">
      <a class="button" href="${escapeHTML(appLink)}">Open in Hawkstop</a>
      ${event.listing ? `<a class="button secondary" href="${escapeHTML(event.listing.href)}" rel="noopener noreferrer">View listing on ${escapeHTML(event.listing.hostname)}</a>` : ""}
    </div>
  </main>
</body>
</html>
`;
  return new Response(html, {
    headers: {
      "content-type": "text/html; charset=utf-8",
      "cache-control": "public, max-age=300",
      "content-security-policy": "default-src 'none'; img-src https:; font-src 'self'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'",
      "x-content-type-options": "nosniff",
      "referrer-policy": "strict-origin-when-cross-origin",
    },
  });
}

export function formatStart(seconds: number, dateOnly: boolean): string {
  const options: Intl.DateTimeFormatOptions = dateOnly
    ? { timeZone: "America/Toronto", weekday: "short", month: "short", day: "numeric", year: "numeric" }
    : { timeZone: "America/Toronto", weekday: "short", month: "short", day: "numeric", hour: "numeric", minute: "2-digit" };
  return new Intl.DateTimeFormat("en-CA", options).format(new Date(seconds * 1000));
}

export function escapeHTML(value: string): string {
  return value.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]!);
}

function webURL(value: string | null): URL | null {
  if (!value || value.length > 600) return null;
  try {
    const url = new URL(value);
    return url.protocol === "https:" && url.hostname ? url : null;
  } catch {
    return null;
  }
}

function notFound(): Response {
  return new Response("Not found", { status: 404, headers: { "content-type": "text/plain; charset=utf-8" } });
}
