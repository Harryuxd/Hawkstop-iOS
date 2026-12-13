import type { Source, WebEvent } from "./types";

/** Profile pages: a campus, a campus branch, or an organizer (the app's CategoryClubDetailView). */
export type ProfileKind = "campus" | "branch" | "host";

/** "Laurier Debate Society" → "laurier-debate-society". */
export function slugify(name: string): string {
  return name.normalize("NFKD").replace(/[̀-ͯ]/g, "").toLowerCase()
    .replace(/['’]/g, "").replace(/&/g, " and ").replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "");
}

export const hostHref = (organizer: string) => `/host/${slugify(organizer)}`;
export const branchHref = (source: Source) => `/branch/${source}`;
export const campusHref = (campus: string) => `/campus/${slugify(campus)}`;

/** The app's CampusBranch titles and summaries, with each branch's site. */
export const BRANCHES: Record<Source, { title: string; summary: string; website: string; site: string }> = {
  su: {
    title: "Students’ Union Events",
    summary: "Find events that fit your interests and passions, and a place to feel involved and accepted.",
    website: "https://www.yourstudentsunion.ca/club-events", site: "yourstudentsunion.ca",
  },
  laurier: {
    title: "Wilfrid Laurier",
    summary: "Find out what’s happening across Wilfrid Laurier University.",
    website: "https://events.wlu.ca/", site: "events.wlu.ca",
  },
  athletics: {
    title: "Athletics & Recreation",
    summary: "Explore recreation, fitness, intramurals, and campus sport.",
    website: "https://laurierathletics.com/", site: "laurierathletics.com",
  },
};

export const CAMPUSES = ["Waterloo", "Brantford", "Milton"] as const;
export type CampusName = (typeof CAMPUSES)[number];

/** The app's overview line for a campus page. */
export const campusSummary = (campus: string) =>
  `Everything happening at Laurier ${campus}: club meetups, Students’ Union events, games and campus programming, in one place.`;

export function campusFromSlug(slug: string): CampusName | undefined {
  return CAMPUSES.find((name) => slugify(name) === slug);
}

/** The branch most of an organizer's events come from (the app's `heroBranch`). */
export function mainBranch(events: WebEvent[]): Source {
  const counts = new Map<Source, number>();
  for (const event of events) counts.set(event.source, (counts.get(event.source) ?? 0) + 1);
  return [...counts].sort((a, b) => b[1] - a[1])[0]?.[0] ?? "laurier";
}

/** Organizers with the most events, for a branch or campus sidebar. */
export function topHosts(events: WebEvent[], limit = 8): { name: string; count: number; sample: WebEvent }[] {
  const map = new Map<string, { name: string; count: number; sample: WebEvent }>();
  for (const event of events) {
    if (!event.organizer) continue;
    const entry = map.get(event.organizer);
    if (entry) { entry.count += 1; if (!entry.sample.organizerLogo && event.organizerLogo) entry.sample = event; }
    else map.set(event.organizer, { name: event.organizer, count: 1, sample: event });
  }
  return [...map.values()].sort((a, b) => b.count - a.count || a.name.localeCompare(b.name)).slice(0, limit);
}
