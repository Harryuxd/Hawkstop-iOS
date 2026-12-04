/**
 * Anonymous save counts in D1. Each device's save is one row, so repeated taps from one phone count once,
 * and the app reads every visible event's total in a few grouped queries. Devices are random app-generated IDs.
 */
const EVENT_ID = /^[A-Za-z0-9_.:-]{1,120}$/;
const DEVICE_ID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const MAX_COUNT_IDS = 200;
// D1 allows at most 100 bound parameters per statement.
const QUERY_CHUNK = 100;

type Store = { SAVES: D1Database };

export async function recordSave(request: Request, env: Store): Promise<Response> {
  const body = (await request.json().catch(() => null)) as { eventID?: unknown; deviceID?: unknown; saved?: unknown } | null;
  const eventID = typeof body?.eventID === "string" ? body.eventID : "";
  const deviceID = typeof body?.deviceID === "string" ? body.deviceID.toLowerCase() : "";
  if (!EVENT_ID.test(eventID) || !DEVICE_ID.test(deviceID) || typeof body?.saved !== "boolean") {
    return Response.json({ error: "invalid save" }, { status: 400 });
  }
  const change = body.saved
    ? env.SAVES.prepare("INSERT OR IGNORE INTO saves (event_id, device_id, saved_at) VALUES (?, ?, ?)").bind(eventID, deviceID, Date.now())
    : env.SAVES.prepare("DELETE FROM saves WHERE event_id = ? AND device_id = ?").bind(eventID, deviceID);
  await change.run();
  const row = await env.SAVES.prepare("SELECT COUNT(*) AS count FROM saves WHERE event_id = ?").bind(eventID).first<{ count: number }>();
  return Response.json({ count: Number(row?.count ?? 0) });
}

export async function saveCounts(request: Request, env: Store): Promise<Response> {
  const body = (await request.json().catch(() => null)) as { ids?: unknown } | null;
  const ids = Array.isArray(body?.ids)
    ? [...new Set(body!.ids.filter((id): id is string => typeof id === "string" && EVENT_ID.test(id)))].slice(0, MAX_COUNT_IDS)
    : [];
  const counts: Record<string, number> = {};
  for (let start = 0; start < ids.length; start += QUERY_CHUNK) {
    const chunk = ids.slice(start, start + QUERY_CHUNK);
    const { results } = await env.SAVES
      .prepare(`SELECT event_id, COUNT(*) AS count FROM saves WHERE event_id IN (${chunk.map(() => "?").join(",")}) GROUP BY event_id`)
      .bind(...chunk)
      .all<{ event_id: string; count: number }>();
    for (const row of results) counts[row.event_id] = Number(row.count);
  }
  return Response.json({ counts });
}
