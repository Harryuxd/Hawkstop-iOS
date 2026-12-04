import type { Env } from "./index";

const REASONS = new Set([
  "Wrong date, time or location",
  "Event is cancelled",
  "Spam or scam",
  "Inappropriate or offensive",
  "Safety concern",
  "Something else",
]);
// Per-IP cap so a leaked app key can't flood the moderation channel.
const MAX_REPORTS_PER_HOUR = 10;

const field = (value: unknown, max: number) => (typeof value === "string" ? value.trim().slice(0, max) : "");
// Stops reports from pinging @everyone or roles in Discord.
const clean = (text: string) => text.replace(/@(everyone|here)/gi, "@​$1").replace(/<@/g, "<@​");

export async function reportEvent(request: Request, env: Env): Promise<Response> {
  if (!env.DISCORD_REPORT_WEBHOOK) return json({ error: "reports not configured" }, 503);
  const body = (await request.json().catch(() => null)) as Record<string, unknown> | null;
  const eventID = field(body?.eventID, 120);
  const title = field(body?.title, 250);
  const reason = field(body?.reason, 80);
  if (!eventID || !title || !REASONS.has(reason)) return json({ error: "invalid report" }, 400);

  const ip = request.headers.get("CF-Connecting-IP") ?? "unknown";
  const bucket = `report-rate:${ip}:${Math.floor(Date.now() / 3_600_000)}`;
  const sent = Number((await env.NOTIFY.get(bucket)) ?? 0);
  if (sent >= MAX_REPORTS_PER_HOUR) return json({ error: "too many reports" }, 429);
  await env.NOTIFY.put(bucket, String(sent + 1), { expirationTtl: 3_700 });

  const link = field(body?.url, 500);
  const details = field(body?.details, 1000);
  const fields = [
    { name: "Reason", value: clean(reason), inline: true },
    { name: "Event ID", value: `\`${clean(eventID)}\``, inline: true },
    field(body?.host, 200) && { name: "Host", value: clean(field(body?.host, 200)), inline: true },
    field(body?.venue, 200) && { name: "Venue", value: clean(field(body?.venue, 200)), inline: true },
    field(body?.start, 40) && { name: "Starts", value: clean(field(body?.start, 40)), inline: true },
    details && { name: "Details", value: clean(details) },
  ].filter(Boolean);

  const discord = await fetch(env.DISCORD_REPORT_WEBHOOK, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({
      username: "Hawkstop Reports",
      allowed_mentions: { parse: [] },
      embeds: [{
        title: `🚩 ${clean(title)}`.slice(0, 256),
        url: /^https?:\/\//.test(link) ? link : undefined,
        color: 0xee2737,
        fields,
        timestamp: new Date().toISOString(),
      }],
    }),
  });
  if (!discord.ok) {
    console.log(`discord webhook failed: ${discord.status}`);
    return json({ error: "delivery failed" }, 502);
  }
  return json({ ok: true });
}

const CAMPUSES = new Set(["Brantford", "Waterloo", "Milton", "Other"]);

/** A building or room missing from the Create Event location list, sent to its own Discord channel. */
export async function reportMissingLocation(request: Request, env: Env): Promise<Response> {
  if (!env.DISCORD_LOCATION_WEBHOOK) return json({ error: "location reports not configured" }, 503);
  const body = (await request.json().catch(() => null)) as Record<string, unknown> | null;
  const name = field(body?.name, 200);
  const campus = field(body?.campus, 40);
  if (!name || !CAMPUSES.has(campus)) return json({ error: "invalid report" }, 400);

  const ip = request.headers.get("CF-Connecting-IP") ?? "unknown";
  const bucket = `location-report-rate:${ip}:${Math.floor(Date.now() / 3_600_000)}`;
  const sent = Number((await env.NOTIFY.get(bucket)) ?? 0);
  if (sent >= MAX_REPORTS_PER_HOUR) return json({ error: "too many reports" }, 429);
  await env.NOTIFY.put(bucket, String(sent + 1), { expirationTtl: 3_700 });

  const address = field(body?.address, 300);
  const details = field(body?.details, 1000);
  const fields = [
    { name: "Campus", value: clean(campus), inline: true },
    address && { name: "Address", value: clean(address), inline: true },
    details && { name: "Details", value: clean(details) },
  ].filter(Boolean);

  const discord = await fetch(env.DISCORD_LOCATION_WEBHOOK, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({
      username: "Hawkstop Locations",
      allowed_mentions: { parse: [] },
      embeds: [{ title: `📍 Missing location: ${clean(name)}`.slice(0, 256), color: 0xf2a900, fields, timestamp: new Date().toISOString() }],
    }),
  });
  if (!discord.ok) {
    console.log(`discord location webhook failed: ${discord.status}`);
    return json({ error: "delivery failed" }, 502);
  }
  return json({ ok: true });
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });
}
