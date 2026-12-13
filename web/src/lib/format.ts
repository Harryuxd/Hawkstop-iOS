import type { Source, WebEvent } from "./types";

export const ZONE = "America/Toronto";

const partsFormatter = new Intl.DateTimeFormat("en-CA", { timeZone: ZONE, year: "numeric", month: "2-digit", day: "2-digit" });

/** "2026-12-12" for the Toronto day an epoch second falls on. */
export function dayKey(seconds: number): string {
  return partsFormatter.format(new Date(seconds * 1000));
}

export function todayKey(): string {
  return dayKey(Date.now() / 1000);
}

/** Noon UTC on a day key, a safe anchor for weekday and month labels. */
export function keyDate(key: string): Date {
  const [y, m, d] = key.split("-").map(Number);
  return new Date(Date.UTC(y, m - 1, d, 12));
}

export function addDays(key: string, days: number): string {
  const date = keyDate(key);
  date.setUTCDate(date.getUTCDate() + days);
  return date.toISOString().slice(0, 10);
}

const fmt = (options: Intl.DateTimeFormatOptions) => new Intl.DateTimeFormat("en-US", { timeZone: ZONE, ...options });
const timeFmt = fmt({ hour: "numeric", minute: "2-digit" });
const longDayFmt = fmt({ weekday: "long", month: "long", day: "numeric" });
const shortDayFmt = fmt({ weekday: "short", month: "short", day: "numeric" });
const monthDayFmt = fmt({ month: "short", day: "numeric" });
const utc = (options: Intl.DateTimeFormatOptions) => new Intl.DateTimeFormat("en-US", { timeZone: "UTC", ...options });
const keyWeekday = utc({ weekday: "long" });
const keyWeekdayShort = utc({ weekday: "short" });
const keyMonthDay = utc({ month: "short", day: "numeric" });
const keyMonthYear = utc({ month: "long", year: "numeric" });
const keyMonthShort = utc({ month: "short" });

export const time = (seconds: number) => timeFmt.format(new Date(seconds * 1000));
export const longDay = (seconds: number) => longDayFmt.format(new Date(seconds * 1000));
export const shortDay = (seconds: number) => shortDayFmt.format(new Date(seconds * 1000));
export const monthDay = (seconds: number) => monthDayFmt.format(new Date(seconds * 1000));
export const weekdayOf = (key: string) => keyWeekday.format(keyDate(key));
export const weekdayShortOf = (key: string) => keyWeekdayShort.format(keyDate(key));
export const monthDayOf = (key: string) => keyMonthDay.format(keyDate(key));
export const monthYearOf = (key: string) => keyMonthYear.format(keyDate(key));
export const monthShortOf = (key: string) => keyMonthShort.format(keyDate(key));

/** "Today", "Tomorrow", or "Dec 15" for a day key. */
export function dayTitle(key: string, today = todayKey()): string {
  if (key === today) return "Today";
  if (key === addDays(today, 1)) return "Tomorrow";
  if (key === addDays(today, -1)) return "Yesterday";
  return monthDayOf(key);
}

/** "7:00 PM – 9:00 PM", "All day", or the start alone. */
export function timeRange(event: Pick<WebEvent, "start" | "end" | "allDay">): string {
  const multiDay = event.end !== null && event.end > event.start && dayKey(event.end) !== dayKey(event.start);
  if (event.allDay) return multiDay ? `All day, until ${shortDay(event.end!)}` : "All day";
  const start = time(event.start);
  if (!event.end || event.end <= event.start) return start;
  const end = dayKey(event.end) === dayKey(event.start) ? time(event.end) : `${shortDay(event.end)}, ${time(event.end)}`;
  return `${start} – ${end}`;
}

export function isPast(event: WebEvent, now = Date.now() / 1000): boolean {
  return (event.end ?? event.start + 2 * 3600) < now;
}

export const SOURCE_LABEL: Record<Source, string> = {
  su: "Students’ Union",
  laurier: "Laurier",
  athletics: "Golden Hawks",
};

// MARK: Categories (the app's EventCategory)

export type Category = {
  id: string;
  title: string;
  color: string;
  icon: IconName;
  words: RegExp;
};

export type IconName =
  | "academic" | "arts" | "athletics" | "social" | "workshops" | "hobbies" | "campus" | "music" | "technology" | "wellness"
  | "calendar" | "pin" | "clock" | "ticket" | "share" | "search" | "check" | "back" | "external" | "plus" | "chevronLeft"
  | "chevronRight" | "download" | "users" | "food" | "star" | "trophy" | "map";

// Titles, tints and order follow the app's EventCategory (HawkstopColors.swift).
export const CATEGORIES: Category[] = [
  { id: "academic", title: "Academic & Career", color: "#F2A900", icon: "academic", words: /\b(academic|lecture|seminar|research|career|review session|final review|midterm|co-?op|info(rmation)? session|thesis|convocation|network|panel|speaker|conference|case comp|pitch|resume|interview|internship|alumni|graduate|study|exam|tutor)/i },
  { id: "arts", title: "Arts & Culture", color: "#A05EB5", icon: "arts", words: /\b(arts?\b|gallery|theat(re|er)|film|movie|poetry|cultur|danc|exhibit|museum|craft|photograph|paint|heritage|diwali|lunar|eid|black history|indigenous|pow ?wow|fashion)/i },
  { id: "athletics", title: "Athletics", color: "#EE2737", icon: "athletics", words: /\b(varsity|hockey|basketball|football|soccer|volleyball|rugby|curling|lacrosse|badminton|tennis|athlet|sport|intramural|tournament|golf|swim|run club|5k|fitness|gym|climb|ringette|cross country|track)/i },
  { id: "social", title: "Social", color: "#EE2737", icon: "social", words: /\b(social|mixer|party|parties|night|gala|formal|pub|karaoke|hang ?out|meet(-| )and(-| )greet|welcome|celebrat|festival|semi|banquet|bingo|trivia|potluck)/i },
  { id: "workshops", title: "Workshops", color: "#E87722", icon: "workshops", words: /\b(workshop|training|bootcamp|skills?\b|class\b|clinic|lesson|certif|first aid|how to|learn)/i },
  { id: "hobbies", title: "Hobbies", color: "#E87722", icon: "hobbies", words: /\b(chess|board game|games? night|anime|gaming|esports|video game|knit|crochet|book club|cook|bak(e|ing)|dungeons|d&d|puzzle|lego|origami)/i },
  { id: "campus", title: "Campus Life", color: "#F2A900", icon: "campus", words: /\b(campus|orientation|open house|union|residence|volunteer|fundrais|election|general meeting|\bagm\b|town hall|club fair|charity|donat|drive)/i },
  { id: "music", title: "Music", color: "#A05EB5", icon: "music", words: /\b(music|concert|band|choir|\bdj\b|open mic|recital|jazz|orchestra|sing|a cappella|rave|album)/i },
  { id: "technology", title: "Technology", color: "#00A3E0", icon: "technology", words: /\b(tech|coding|code|hack|\bai\b|artificial intelligence|data|cyber|software|robot|developer|program(m)?ing|web3|blockchain|startup)/i },
  { id: "wellness", title: "Wellness", color: "#8F993E", icon: "wellness", words: /\b(wellness|well-being|wellbeing|mental|yoga|meditat|mindful|health|therapy dog|self-care|sleep|nutrition|stress|breath|counsel)/i },
];

const categoryCache = new Map<string, Category>();
/** Keyword matching runs in this order so a "social night" isn't read as a workshop. */
const MATCH_ORDER = ["social", "academic", "arts", "athletics", "workshops", "hobbies", "music", "technology", "wellness", "campus"]
  .map((id) => CATEGORIES.find((c) => c.id === id)!);

/** The first category whose words appear in the topics, then the title, then the description. */
export function categoryOf(event: WebEvent): Category {
  const cached = categoryCache.get(event.id);
  if (cached) return cached;
  const athletics = CATEGORIES.find((c) => c.id === "athletics")!;
  const texts = [event.topics.join(" "), event.title, `${event.organizer} ${event.description}`];
  const found = event.source === "athletics" ? athletics
    : texts.reduce<Category | undefined>((hit, text) => hit ?? MATCH_ORDER.find((c) => c.words.test(text)), undefined)
      ?? CATEGORIES.find((c) => c.id === "campus")!;
  categoryCache.set(event.id, found);
  return found;
}

export function categoryById(id: string | null): Category | undefined {
  return CATEGORIES.find((c) => c.id === id);
}

// MARK: Links

/** The same share link the app builds (`EventShareLink`), which opens the app where it's installed. */
export function shareLink(event: WebEvent, origin = "https://wluhawkstop.ca"): string {
  const query = new URLSearchParams();
  query.set("t", event.title);
  query.set("s", String(Math.round(event.start)));
  if (event.allDay) query.set("d", "1");
  if (event.place) query.set("v", event.place);
  if (event.organizer) query.set("o", event.organizer);
  if (event.image) query.set("p", event.image);
  if (event.url) query.set("u", event.url);
  return `${origin}/e/${encodeURIComponent(event.id)}?${query.toString()}`;
}

/** An .ics file for one event, so "Add to calendar" works with any calendar app. */
export function icsFile(event: WebEvent, description = event.description): string {
  const stamp = (seconds: number) => new Date(seconds * 1000).toISOString().replace(/[-:]/g, "").replace(/\.\d{3}/, "");
  const escape = (text: string) => text.replace(/\\/g, "\\\\").replace(/;/g, "\\;").replace(/,/g, "\\,").replace(/\r?\n/g, "\\n");
  const key = dayKey(event.start).replace(/-/g, "");
  const timing = event.allDay
    ? [`DTSTART;VALUE=DATE:${key}`, `DTEND;VALUE=DATE:${addDays(dayKey(event.start), 1).replace(/-/g, "")}`]
    : [`DTSTART:${stamp(event.start)}`, `DTEND:${stamp(event.end && event.end > event.start ? event.end : event.start + 3600)}`];
  return [
    "BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Hawkstop//wluhawkstop.ca//EN", "BEGIN:VEVENT",
    `UID:${event.id}@wluhawkstop.ca`, `DTSTAMP:${stamp(Date.now() / 1000)}`, ...timing,
    `SUMMARY:${escape(event.title)}`,
    ...(event.place ? [`LOCATION:${escape(event.place)}`] : []),
    `DESCRIPTION:${escape([description, event.url].filter(Boolean).join("\n\n").slice(0, 1500))}`,
    `URL:${event.url}`, "END:VEVENT", "END:VCALENDAR",
  ].join("\r\n");
}

export function mapsLink(place: string, campus: string): string {
  const where = /waterloo|brantford|ontario|\d/i.test(place) ? place : `${place}, Wilfrid Laurier University ${campus}`.trim();
  return `https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(where)}`;
}

export function initials(name: string): string {
  const words = name.replace(/[^\p{L}\p{N}\s]/gu, " ").split(/\s+/).filter((w) => w && !/^(of|the|and|at|for|laurier|wlu)$/i.test(w));
  return (words.slice(0, 2).map((w) => w[0]).join("") || name.slice(0, 2)).toUpperCase();
}

/** Bucket items matched to upcoming events by shared words, like a light version of the app's matcher. */
const STOP = new Set("your with from that this have into about their every other first some more than what when where which while laurier campus student students golden hawks event events visit join take make find learn".split(" "));
export function keywords(text: string): string[] {
  return [...new Set(text.toLowerCase().split(/[^a-z0-9’']+/).filter((w) => w.length > 3 && !STOP.has(w)))];
}

export const plural = (count: number, word: string) => `${count} ${word}${count === 1 ? "" : "s"}`;

/** The app's per-organizer accent (HomeEventCard.accent): a stable colour from the name. */
const ACCENTS = ["#FF8A00", "#0082E0", "#A05EB5", "#8F993E", "#E0457B", "#00A39A", "#25358D"];
export function accentFor(organizer: string): string {
  let hash = 5381;
  for (const char of organizer) hash = (Math.imul(hash, 33) + char.codePointAt(0)!) >>> 0;
  return ACCENTS[hash % ACCENTS.length];
}

/** The app's card time line: "Today 7:00pm", "Tomorrow · All day", "Tuesday 9:00am". */
export function cardTime(event: WebEvent, today = todayKey()): string {
  const key = dayKey(event.start);
  const day = key === today ? "Today" : key === addDays(today, 1) ? "Tomorrow" : weekdayOf(key);
  if (event.start < Date.now() / 1000 && !isPast(event)) return "Happening now";
  if (event.allDay) return `${day} · All day`;
  return `${day} ${time(event.start).replace(" ", "").toLowerCase()}`;
}

/** The app's list-row time: "Today, 7:00 PM", "Sat, Dec 13, 3:00 PM". */
export function rowTime(event: WebEvent, today = todayKey()): string {
  const key = dayKey(event.start);
  const day = key === today ? "Today" : key === addDays(today, 1) ? "Tomorrow" : shortDay(event.start);
  if (event.start < Date.now() / 1000 && !isPast(event)) return "Happening now";
  return `${day}, ${event.allDay ? "All day" : time(event.start)}`;
}

/** The first part of a listed address, as the app's cards show it. */
export function shortPlace(place: string): string {
  return place.split(/,|\|/)[0].trim();
}
