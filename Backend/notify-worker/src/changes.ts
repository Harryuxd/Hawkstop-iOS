/**
 * Saved-event change alerts. Each cron run compares the Students' Union and Laurier calendars with the last-seen copy
 * of every event a push-enabled phone saved, and tells those phones when one is cancelled, rescheduled, moved or taken
 * off its calendar. The rules match the app's `SavedEventChange`, which still covers phones without push.
 */

export type Branch = "laurier" | "studentsUnion";
/** One calendar listing. `start` is in seconds; `place` is empty when the source doesn't list it. */
export type Listing = { id: string; branch: Branch; title: string; start: number; place: string };
export type Watched = Listing & { removed: boolean };
export type ChangeKind =
  | { type: "cancelled"; postponed: boolean }
  | { type: "removed" }
  | { type: "rescheduled"; from: number }
  | { type: "moved"; from: string };
export type Change = { event: Listing; kind: ChangeKind };
export type PushTarget = { token: string; environment: "sandbox" | "production" };
export type Alert = { title: string; body: string; eventID: string; thread: string; changeKey: string };

type Store = { SAVES: D1Database };

const LAURIER_FEED = "https://events.wlu.ca/_data/current-live.json";
/** Only these IDs come straight from a calendar with a stable ID; recurring Laurier occurrences carry their start time. */
const TRACKABLE = /^(rubric-\d+|wlu-[0-9a-f]+)$/;
const QUERY_CHUNK = 100;

export function isTrackable(eventID: string): boolean {
  return TRACKABLE.test(eventID);
}

// MARK: Detection

/**
 * `refreshed` lists the calendars that loaded this run. A missing event only counts as removed when its calendar
 * loaded, it starts more than two hours out, and it falls inside the dates that calendar listed.
 */
export function detectChanges(previous: Watched[], live: Listing[], refreshed: Set<Branch>, now: number) {
  const byID = new Map(live.map((listing) => [listing.id, listing]));
  const horizon = new Map<Branch, number>();
  for (const listing of live) {
    if (refreshed.has(listing.branch)) horizon.set(listing.branch, Math.max(horizon.get(listing.branch) ?? 0, listing.start));
  }
  const changes: Change[] = [];
  const updates: Watched[] = [];
  for (const old of [...previous].sort((a, b) => a.start - b.start)) {
    if (old.start <= now) continue;
    const current = byID.get(old.id);
    if (!current) {
      const last = horizon.get(old.branch);
      if (!old.removed && refreshed.has(old.branch) && old.start > now + 2 * 3600 && last !== undefined && old.start <= last
        && cancellation(old.title) === null) {
        changes.push({ event: old, kind: { type: "removed" } });
        updates.push({ ...old, removed: true });
      }
      continue;
    }
    const changed = old.removed || current.title !== old.title || current.start !== old.start || current.place !== old.place;
    if (changed) updates.push({ ...current, removed: false });
    const postponed = cancellation(current.title);
    if (postponed !== null && cancellation(old.title) === null) {
      changes.push({ event: current, kind: { type: "cancelled", postponed } });
      continue;
    }
    if (Math.abs(current.start - old.start) >= 5 * 60) changes.push({ event: current, kind: { type: "rescheduled", from: old.start } });
    if (old.place && current.place && normalized(old.place) !== normalized(current.place)) {
      changes.push({ event: current, kind: { type: "moved", from: old.place } });
    }
  }
  return { changes, updates };
}

/** Hosts mark a called-off listing in its title; true means postponed, false cancelled. */
export function cancellation(title: string): boolean | null {
  const lower = title.toLowerCase();
  if (/\bpostponed\b/.test(lower)) return true;
  if (/\bcancell?ed\b/.test(lower)) return false;
  return null;
}

function normalized(text: string): string {
  return text.toLowerCase().split(/[^\p{L}\p{N}]+/u).filter(Boolean).join(" ");
}

// MARK: Wording

/** Identifies this exact change; sent with the push so the app can tell alerts apart. */
export function changeKey(change: Change): string {
  const { event, kind } = change;
  switch (kind.type) {
    case "cancelled": return `${event.id}|cancelled`;
    case "removed": return `${event.id}|removed`;
    case "rescheduled": return `${event.id}|time|${event.start}`;
    case "moved": return `${event.id}|place|${event.place}`;
  }
}

export function alertFor(change: Change): Alert {
  const { event, kind } = change;
  const name = `“${event.title}”`;
  const base = { eventID: event.id, thread: "saved-changes", changeKey: changeKey(change) };
  switch (kind.type) {
    case "cancelled":
      return { ...base, title: kind.postponed ? "Event postponed" : "Event cancelled",
        body: `${name} on ${day(event.start)} is marked ${kind.postponed ? "postponed" : "cancelled"}. Open it for details.` };
    case "removed": {
      const calendar = event.branch === "laurier" ? "Laurier’s calendar" : "the Students’ Union calendar";
      return { ...base, title: "Event no longer listed",
        body: `${name} (${day(event.start)}) was taken off ${calendar}. It may be cancelled, so check with the host.` };
    }
    case "rescheduled":
      return { ...base, title: "Time changed", body: `${name} moved from ${moment(kind.from)} to ${moment(event.start)}.` };
    case "moved":
      return { ...base, title: "Location changed", body: `${name} is now at ${event.place}, not ${kind.from}.` };
  }
}

function day(seconds: number): string {
  return new Intl.DateTimeFormat("en-US", { timeZone: "America/Toronto", weekday: "short", month: "short", day: "numeric" })
    .format(new Date(seconds * 1000));
}

function moment(seconds: number): string {
  return new Intl.DateTimeFormat("en-US", {
    timeZone: "America/Toronto", weekday: "short", month: "short", day: "numeric", hour: "numeric", minute: "2-digit",
  }).format(new Date(seconds * 1000));
}

// MARK: Storage and pushes

/**
 * Runs one comparison: new saves start being watched, changes are pushed to every push-enabled phone that saved the
 * event, and watched rows for unsaved or long-past events are dropped.
 */
export async function checkSavedChanges(env: Store, live: Listing[], refreshed: Set<Branch>,
  send: (target: PushTarget, alert: Alert) => Promise<number>, now = Math.floor(Date.now() / 1000)): Promise<Change[]> {
  const { results: savedRows } = await env.SAVES
    .prepare("SELECT DISTINCT s.event_id FROM saves s JOIN push_devices p ON p.device_id = s.device_id")
    .all<{ event_id: string }>();
  const saved = new Set(savedRows.map((row) => row.event_id).filter(isTrackable));
  const { results: watchedRows } = await env.SAVES
    .prepare("SELECT event_id, branch, title, starts_at, place, removed FROM watched_events")
    .all<{ event_id: string; branch: Branch; title: string; starts_at: number; place: string; removed: number }>();
  const watched = new Map(watchedRows.map((row) => [row.event_id, {
    id: row.event_id, branch: row.branch, title: row.title, start: Number(row.starts_at), place: row.place, removed: Boolean(row.removed),
  } satisfies Watched]));

  const byID = new Map(live.map((listing) => [listing.id, listing]));
  const fresh = [...saved].filter((id) => !watched.has(id) && byID.has(id)).map((id) => ({ ...byID.get(id)!, removed: false }));
  const { changes, updates } = detectChanges([...saved].flatMap((id) => watched.get(id) ?? []), live, refreshed, now);

  for (const row of [...fresh, ...updates]) {
    await env.SAVES.prepare(
      "INSERT OR REPLACE INTO watched_events (event_id, branch, title, starts_at, place, removed, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)",
    ).bind(row.id, row.branch, row.title, row.start, row.place, row.removed ? 1 : 0, now).run();
  }
  const stale = [...watched.values()].filter((row) => !saved.has(row.id) || row.start < now - 86_400).map((row) => row.id);
  for (let start = 0; start < stale.length; start += QUERY_CHUNK) {
    const chunk = stale.slice(start, start + QUERY_CHUNK);
    await env.SAVES.prepare(`DELETE FROM watched_events WHERE event_id IN (${chunk.map(() => "?").join(",")})`).bind(...chunk).run();
  }

  for (const change of changes) {
    const { results: targets } = await env.SAVES
      .prepare("SELECT p.token, p.environment FROM saves s JOIN push_devices p ON p.device_id = s.device_id WHERE s.event_id = ?")
      .bind(change.event.id)
      .all<PushTarget>();
    const alert = alertFor(change);
    for (const target of targets) {
      const status = await send(target, alert);
      // The token is gone (app deleted or notifications reset); stop sending to it.
      if (status === 410 || status === 400) await env.SAVES.prepare("DELETE FROM push_devices WHERE token = ?").bind(target.token).run();
    }
  }
  return changes;
}

/** Stores which push token belongs to a phone's save ID. */
export async function linkPushDevice(env: Store, saveID: string, token: string, environment: string): Promise<void> {
  await env.SAVES.prepare("INSERT OR REPLACE INTO push_devices (device_id, token, environment, updated_at) VALUES (?, ?, ?, ?)")
    .bind(saveID, token, environment, Date.now()).run();
}

// MARK: Calendars

/** Students' Union events from Rubric's search rows. The search lists no venue, so place stays empty. */
export function rubricListings(rows: { id: string; title: string; start: number }[]): Listing[] {
  return rows.map((row) => ({ id: `rubric-${row.id}`, branch: "studentsUnion", title: row.title, start: row.start, place: "" }));
}

/** One-off events from Laurier's public feed, with the same IDs and place text as the app's `LaurierEventsFeed`. */
export function laurierListings(feed: any): Listing[] {
  const rows: any[] = Array.isArray(feed?.events) ? feed.events : [];
  return rows.flatMap((row) => {
    if (typeof row?.id !== "string" || !row.id || row.recurringEvent === "true") return [];
    const start = laurierDate(String(row.startDate ?? ""));
    const title = plainText(String(row.title ?? ""));
    if (start === null || !title) return [];
    const details: any[] = Array.isArray(row.additionDetails) ? row.additionDetails : [];
    const location = details.find((d) => typeof d?.icon === "string" && (d.icon.includes("map-marker") || d.icon.includes("building")));
    return [{ id: `wlu-${row.id}`, branch: "laurier" as const, title, start, place: location ? plainText(String(location.text ?? "")) : "" }];
  });
}

/** A newly listed Laurier event with its organizer, for new-event alerts. Recurring events alert once, by their series ID. */
export type LaurierEvent = { key: string; eventID?: string; title: string; start: number; organizerID: string; organizerName: string };

/** The organizer ID matches the app's `wlu-organization-` IDs, which follow buttons store. */
export function laurierEvents(feed: any): LaurierEvent[] {
  const rows: any[] = Array.isArray(feed?.events) ? feed.events : [];
  return rows.flatMap((row) => {
    if (typeof row?.id !== "string" || !row.id) return [];
    const start = laurierDate(String(row.startDate ?? ""));
    const title = plainText(String(row.title ?? ""));
    if (start === null || !title) return [];
    const contact = typeof row.contactDetails?.name === "string" && row.contactDetails.name ? row.contactDetails.name : null;
    const organizer: string = contact ?? (Array.isArray(row.filter6) && typeof row.filter6[0] === "string" ? row.filter6[0] : "Wilfrid Laurier University");
    const recurring = row.recurringEvent === "true";
    return [{
      key: `wlu-${row.id}`, eventID: recurring ? undefined : `wlu-${row.id}`, title, start,
      organizerID: `wlu-organization-${organizer.toLowerCase()}`, organizerName: plainText(organizer),
    }];
  });
}

export async function fetchLaurier(): Promise<unknown> {
  const response = await fetch(LAURIER_FEED, { headers: { "User-Agent": "Hawkstop-Notifier/1.0" } });
  if (!response.ok) throw new Error(`Laurier feed ${response.status}`);
  const feed = await response.json();
  if (laurierListings(feed).length === 0) throw new Error("Laurier feed was empty");
  return feed;
}

/** "2027-02-25T14:30-0500", or a bare date for all-day events (taken as midnight in Toronto). */
function laurierDate(text: string): number | null {
  const timed = text.match(/^(\d{4}-\d{2}-\d{2}T\d{2}:\d{2})([+-]\d{2})(\d{2})$/);
  const iso = timed ? `${timed[1]}${timed[2]}:${timed[3]}` : /^\d{4}-\d{2}-\d{2}$/.test(text) ? `${text}T00:00-05:00` : null;
  const ms = iso ? Date.parse(iso) : NaN;
  return Number.isFinite(ms) ? Math.floor(ms / 1000) : null;
}

function plainText(html: string): string {
  const named: Record<string, string> = { amp: "&", apos: "’", quot: "\"", lt: "<", gt: ">", nbsp: " " };
  return html
    .replace(/<[^>]*>/g, " ")
    .replace(/&(#x?[0-9a-f]+|[a-z]+);/gi, (match, entity: string) => {
      if (entity.startsWith("#")) {
        const code = entity[1].toLowerCase() === "x" ? parseInt(entity.slice(2), 16) : parseInt(entity.slice(1), 10);
        return Number.isFinite(code) ? String.fromCodePoint(code) : match;
      }
      return named[entity.toLowerCase()] ?? match;
    })
    .replace(/\s+/g, " ")
    .trim();
}
