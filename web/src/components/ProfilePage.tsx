"use client";

import Link from "next/link";
import { useCallback, useEffect, useMemo, useState } from "react";
import { Check, ChevronLeft, ChevronRight, ExternalLink, MapPin, Plus, Search, X } from "lucide-react";
import { useApp } from "./AppState";
import { Empty, EventListRow } from "./EventCards";
import { HostLogo } from "./Poster";
import { cn } from "@/lib/utils";
import { addDays, dayKey, dayTitle, isPast, plural, todayKey, weekdayOf } from "@/lib/format";
import { BRANCHES, branchHref, campusHref, hostHref, topHosts } from "@/lib/pages";
import type { Source, WebEvent } from "@/lib/types";

/** What the page is about; drives the hero, the logo and the sidebar. */
export type Profile =
  | { kind: "campus"; name: string }
  | { kind: "branch"; source: Source }
  | { kind: "host"; name: string; branch: Source; sample: WebEvent };

// MARK: Marks and artwork (the app's CampusBranchMark and heroArtwork)

export function BranchMark({ source, className }: { source: Source; className?: string }) {
  return (
    <span className={cn("flex shrink-0 items-center justify-center overflow-hidden rounded-full", source === "su" ? "bg-su" : "bg-laurier", className)}>
      {source === "su" ? (
        // eslint-disable-next-line @next/next/no-img-element
        <img src="/brand/su-poster.svg" alt="" className="w-[88%]" />
      ) : source === "laurier" ? (
        <span className="size-[60%] bg-gold" style={{ mask: "url(/brand/laurier-leaf.png) center / contain no-repeat" }} />
      ) : (
        // eslint-disable-next-line @next/next/no-img-element
        <img src="/brand/laurier-hawk.svg" alt="" className="w-[76%]" />
      )}
    </span>
  );
}

/** Wide marks sit centred: Laurier and the Golden Hawks on white, the SU's white Clubs & Associations mark on its blue. */
function BranchArtwork({ source }: { source: Source }) {
  const art = { su: "/brand/su-hero.png", laurier: "/brand/laurier-logo.png", athletics: "/brand/golden-hawks.svg" }[source];
  return (
    <div className={cn("flex size-full items-center justify-center px-8 pt-8 pb-16 md:px-12 md:pt-10", source === "su" ? "bg-su" : "bg-white")}>
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src={art} alt="" className="size-full max-w-[560px] object-contain" />
    </div>
  );
}

// MARK: Follow (kept in this browser, like saves)

const FOLLOW_KEY = "hawkstop.following";

function useFollow(id: string, label: string) {
  const { toast } = useApp();
  const [following, setFollowing] = useState(false);
  useEffect(() => {
    try { setFollowing((JSON.parse(localStorage.getItem(FOLLOW_KEY) ?? "[]") as string[]).includes(id)); } catch {}
  }, [id]);
  const toggle = useCallback(() => {
    let list: string[] = [];
    try { list = JSON.parse(localStorage.getItem(FOLLOW_KEY) ?? "[]"); } catch {}
    const next = list.includes(id) ? list.filter((value) => value !== id) : [...list, id];
    localStorage.setItem(FOLLOW_KEY, JSON.stringify(next));
    setFollowing(next.includes(id));
    toast(next.includes(id) ? `Following ${label}` : `Unfollowed ${label}`);
  }, [id, label, toast]);
  return [following, toggle] as const;
}

// MARK: Page

/** A campus, branch or organizer: the app's Luma-style profile, laid out for a wide screen. */
export function ProfilePage({ profile, events: all }: { profile: Profile; events: WebEvent[] }) {
  const { selection } = useApp();
  const [period, setPeriod] = useState<"upcoming" | "past">("upcoming");
  const [chose, setChose] = useState(false);
  const [query, setQuery] = useState("");
  const [day, setDay] = useState<string | null>(null);
  const today = todayKey();

  const title = profile.kind === "campus" ? `Laurier ${profile.name}` : profile.kind === "branch" ? BRANCHES[profile.source].title : profile.name;
  const athletic = profile.kind === "branch" ? profile.source === "athletics" : all.length > 0 && all.every((event) => event.source === "athletics");
  const noun = athletic ? "game" : "event";
  const [following, toggleFollow] = useFollow(`${profile.kind}:${profile.kind === "branch" ? profile.source : profile.name}`, title);

  const upcoming = useMemo(() => all.filter((event) => !isPast(event)).sort((a, b) => a.start - b.start), [all]);
  const past = useMemo(() => all.filter((event) => isPast(event)).sort((a, b) => b.start - a.start), [all]);
  // An off-season team opens on its results, until a tab is chosen.
  const shownPeriod = !chose && upcoming.length === 0 && past.length > 0 ? "past" : period;
  const needle = query.trim().toLowerCase();
  const list = (shownPeriod === "upcoming" ? upcoming : past)
    .filter((event) => !needle || `${event.title} ${event.organizer} ${event.place}`.toLowerCase().includes(needle))
    .filter((event) => !day || dayKey(event.start) === day);
  const days = useMemo(() => {
    const map = new Map<string, WebEvent[]>();
    for (const event of list.slice(0, 120)) {
      const key = dayKey(event.start);
      map.set(key, [...(map.get(key) ?? []), event]);
    }
    return [...map];
  }, [list]);
  const selected = selection?.kind === "event" ? selection.id : undefined;

  const campusLabel = profile.kind === "campus" ? profile.name
    : profile.kind === "host" ? (profile.sample.campus && profile.sample.campus !== "Online" ? profile.sample.campus : "All campuses") : "All campuses";
  const overview = profile.kind === "campus"
    ? `Everything happening at Laurier ${profile.name}: club meetups, Students’ Union events, games and campus programming, in one place.`
    : profile.kind === "branch" ? BRANCHES[profile.source].summary : null;
  const hosts = profile.kind === "host" ? [] : topHosts(upcoming.length ? upcoming : all, 8);
  const branchesHere = profile.kind === "campus" ? (["su", "laurier", "athletics"] as Source[]).filter((source) => all.some((event) => event.source === source)) : [];

  return (
    <div className="pt-4">
      {/* Hero: the campus photo, the branch's artwork, or an organizer's parent branch. */}
      <div className="relative h-[220px] overflow-hidden rounded-[28px] bg-laurier shadow-card md:h-[300px]">
        {profile.kind === "campus" ? (
          // eslint-disable-next-line @next/next/no-img-element
          <img src={`/brand/campus-${profile.name.toLowerCase()}.jpg`} alt="" className="size-full object-cover" />
        ) : (
          <BranchArtwork source={profile.kind === "branch" ? profile.source : profile.branch} />
        )}
        <div aria-hidden="true" className="absolute inset-x-0 top-0 h-24 bg-linear-to-b from-black/25 to-transparent" />
        {profile.kind === "host" && (
          <Link href={branchHref(profile.branch)}
            className="absolute right-4 bottom-4 flex items-center gap-2 rounded-full bg-black/35 py-1 pr-3 pl-1 text-[13px] font-semibold text-white ring-1 ring-white/15 backdrop-blur-md transition hover:bg-black/50">
            <BranchMark source={profile.branch} className="size-6" />
            {BRANCHES[profile.branch].title}
            <ChevronRight className="size-3.5 opacity-80" />
          </Link>
        )}
      </div>

      {/* Profile: logo over the hero's edge, follow on the right, then name, bio and facts. */}
      <div className="px-2 md:px-6">
        <div className="-mt-11 flex items-end justify-between gap-4">
          <span className="relative block size-[88px] overflow-hidden rounded-[22px] bg-white shadow-card ring-4 ring-background">
            {profile.kind === "campus" ? (
              <span className="flex size-full items-center justify-center bg-laurier"><span className="size-[58%] bg-gold" style={{ mask: "url(/brand/laurier-leaf.png) center / contain no-repeat" }} /></span>
            ) : profile.kind === "branch" ? (
              <BranchMark source={profile.source} className="size-full rounded-none" />
            ) : (
              <HostLogo event={profile.sample} className="size-full rounded-none" />
            )}
          </span>
          {profile.kind !== "campus" && (
            <button type="button" onClick={toggleFollow} aria-pressed={following}
              className={cn("flex h-10 items-center gap-1.5 rounded-full px-5 text-[15px] font-semibold transition",
                following ? "bg-laurier/10 text-laurier" : "bg-laurier text-white hover:bg-laurier-light")}>
              {following ? <Check className="size-4" /> : <Plus className="size-4" />}{following ? "Following" : "Follow"}
            </button>
          )}
        </div>

        <h1 className="mt-4 text-[30px] leading-tight font-bold text-ink md:text-[36px]">{title}</h1>
        {overview && <p className="mt-2 max-w-[640px] text-[16px] leading-relaxed text-meta">{overview}</p>}
        <p className="mt-3 flex flex-wrap items-center gap-x-1.5 text-[15px] text-meta">
          <MapPin className="size-4" />{campusLabel}<span>·</span>{plural(upcoming.length, `upcoming ${noun}`)}
          {profile.kind === "branch" && (
            <>
              <span>·</span>
              <a href={BRANCHES[profile.source].website} target="_blank" rel="noopener noreferrer" className="inline-flex items-center gap-1 font-medium text-ink hover:underline">
                {BRANCHES[profile.source].site}<ExternalLink className="size-3.5 text-meta" />
              </a>
            </>
          )}
        </p>
      </div>

      <div className="my-7 h-px bg-border" />

      {/* Events with a sidebar, as Luma's calendars do. */}
      <div className="grid gap-8 px-2 md:px-6 xl:grid-cols-[minmax(0,1fr)_300px]">
        <section className="min-w-0">
          <div className="mb-4 flex flex-wrap items-center gap-3">
            <h2 className="mr-auto text-[22px] font-semibold text-ink">{athletic ? "Games" : "Events"}</h2>
            <div role="tablist" className="flex rounded-full bg-white p-1 shadow-row">
              {(["upcoming", "past"] as const).map((value) => (
                <button key={value} type="button" role="tab" aria-selected={shownPeriod === value}
                  onClick={() => { setPeriod(value); setChose(true); setDay(null); }}
                  className={cn("rounded-full px-4 py-1.5 text-[14px] font-semibold transition", shownPeriod === value ? "bg-ink text-white" : "text-meta hover:text-ink")}>
                  {value === "upcoming" ? "Upcoming" : "Past"} <span className="opacity-60">{value === "upcoming" ? upcoming.length : past.length}</span>
                </button>
              ))}
            </div>
            <label className="flex h-10 w-full items-center gap-2 rounded-full bg-white px-4 shadow-row sm:w-56">
              <Search className="size-4 text-meta" />
              <input value={query} onChange={(event) => setQuery(event.target.value)} placeholder={`Search ${noun}s`}
                className="min-w-0 flex-1 bg-transparent text-[15px] text-ink outline-none placeholder:text-meta" />
            </label>
          </div>

          {day && (
            <button type="button" onClick={() => setDay(null)}
              className="mb-3 inline-flex items-center gap-1.5 rounded-full bg-laurier/10 px-3 py-1 text-[14px] font-semibold text-laurier">
              {dayTitle(day, today)}, {weekdayOf(day)}<X className="size-3.5" />
            </button>
          )}

          {days.length === 0 ? (
            <Empty title={shownPeriod === "upcoming" ? `No upcoming ${noun}s` : `No past ${noun}s`}>
              {needle || day ? "Try another word or day." : shownPeriod === "upcoming" ? `Follow along. New ${noun}s will appear here.` : "Nothing here yet."}
            </Empty>
          ) : days.map(([key, items]) => (
            <section key={key} className="mb-2">
              <h3 className="sticky top-14 z-10 -mx-1 mb-2 bg-background/90 px-1 py-2 text-[17px] font-semibold text-ink backdrop-blur">
                {dayTitle(key, today)} <span className="font-medium text-meta">{weekdayOf(key)}</span>
              </h3>
              <div className="flex flex-col gap-3">
                {items.map((event) => <EventListRow key={event.id} event={event} active={event.id === selected} />)}
              </div>
            </section>
          ))}
        </section>

        <aside className="flex flex-col gap-6 xl:sticky xl:top-[80px] xl:self-start">
          <MiniMonth events={shownPeriod === "upcoming" ? upcoming : past} value={day} onChange={setDay} />

          {branchesHere.length > 0 && (
            <SideCard title="Campus branches">
              {branchesHere.map((source) => (
                <SideLink key={source} href={branchHref(source)} mark={<BranchMark source={source} className="size-9" />}
                  title={BRANCHES[source].title} detail={plural(all.filter((event) => event.source === source && !isPast(event)).length, "upcoming event")} />
              ))}
            </SideCard>
          )}

          {hosts.length > 0 && (
            <SideCard title={profile.kind === "branch" && profile.source === "athletics" ? "Teams and hosts" : "Organizers"}>
              {hosts.map((host) => (
                <SideLink key={host.name} href={hostHref(host.name)} mark={<HostLogo event={host.sample} className="size-9" />}
                  title={host.name} detail={plural(host.count, noun)} />
              ))}
            </SideCard>
          )}

          {profile.kind !== "campus" && (
            <SideCard title="Campuses">
              {(["Waterloo", "Brantford"] as const).map((name) => (
                <SideLink key={name} href={campusHref(name)}
                  mark={/* eslint-disable-next-line @next/next/no-img-element */ <img src={`/brand/campus-${name.toLowerCase()}.jpg`} alt="" className="size-9 rounded-full object-cover" />}
                  title={`Laurier ${name}`} detail="Campus page" />
              ))}
            </SideCard>
          )}
        </aside>
      </div>
    </div>
  );
}

function SideCard({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <section className="rounded-[22px] bg-card p-4 shadow-row">
      <h2 className="mb-2 px-1 text-[15px] font-semibold text-meta">{title}</h2>
      <div className="flex flex-col">{children}</div>
    </section>
  );
}

function SideLink({ href, mark, title, detail }: { href: string; mark: React.ReactNode; title: string; detail: string }) {
  return (
    <Link href={href} className="flex items-center gap-3 rounded-[14px] p-1.5 transition hover:bg-muted">
      {mark}
      <span className="min-w-0 flex-1">
        <span className="block truncate text-[15px] font-semibold text-ink">{title}</span>
        <span className="block truncate text-[13px] text-meta">{detail}</span>
      </span>
      <ChevronRight className="size-4 text-meta" />
    </Link>
  );
}

/** A small month with dots on days that have events; picking a day filters the list. */
function MiniMonth({ events, value, onChange }: { events: WebEvent[]; value: string | null; onChange: (day: string | null) => void }) {
  const today = todayKey();
  const [month, setMonth] = useState(() => (value ?? (events[0] ? dayKey(events[0].start) : today)).slice(0, 7));
  const busy = useMemo(() => new Set(events.map((event) => dayKey(event.start))), [events]);
  const [y, m] = month.split("-").map(Number);
  const first = `${month}-01`;
  const lead = new Date(y, m - 1, 1).getDay();
  const count = new Date(y, m, 0).getDate();
  const cells = Array.from({ length: Math.ceil((lead + count) / 7) * 7 }, (_, index) => addDays(first, index - lead));
  const shift = (by: number) => { const date = new Date(y, m - 1 + by, 1); setMonth(`${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}`); };
  const label = new Intl.DateTimeFormat("en-CA", { month: "long", year: "numeric" }).format(new Date(y, m - 1, 1));

  return (
    <section className="rounded-[22px] bg-card p-4 shadow-row">
      <div className="mb-2 flex items-center">
        <h2 className="mr-auto px-1 text-[15px] font-semibold text-ink">{label}</h2>
        <button type="button" aria-label="Previous month" onClick={() => shift(-1)} className="flex size-8 items-center justify-center rounded-full text-meta hover:bg-muted"><ChevronLeft className="size-4" /></button>
        <button type="button" aria-label="Next month" onClick={() => shift(1)} className="flex size-8 items-center justify-center rounded-full text-meta hover:bg-muted"><ChevronRight className="size-4" /></button>
      </div>
      <div className="grid grid-cols-7 text-center text-[11px] font-semibold text-meta uppercase">
        {["S", "M", "T", "W", "T", "F", "S"].map((name, index) => <span key={index} className="py-1">{name}</span>)}
      </div>
      <div className="grid grid-cols-7 gap-y-1">
        {cells.map((key) => {
          const inMonth = key.slice(0, 7) === month;
          const has = busy.has(key);
          const chosen = key === value;
          return (
            <button key={key} type="button" disabled={!has} onClick={() => onChange(chosen ? null : key)}
              aria-pressed={chosen} aria-label={`${key}${has ? ", has events" : ""}`}
              className={cn("relative mx-auto flex size-9 flex-col items-center justify-center rounded-full text-[14px] font-semibold transition",
                chosen ? "bg-laurier text-white" : key === today ? "text-laurier" : inMonth ? "text-ink" : "text-meta/40",
                has && !chosen && "hover:bg-muted", !has && "cursor-default font-medium")}>
              {Number(key.slice(8))}
              {has && <span className={cn("absolute bottom-1 size-1 rounded-full", chosen ? "bg-white" : "bg-gold")} />}
            </button>
          );
        })}
      </div>
    </section>
  );
}
