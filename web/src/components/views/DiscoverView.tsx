"use client";

import Link from "next/link";
import { useEffect, useMemo, useState } from "react";
import { ChevronRight } from "lucide-react";
import { useApp } from "../AppState";
import { CategoryChips, Empty, EventCard, SectionTitle } from "../EventCards";
import { cn } from "@/lib/utils";
import { addDays, categoryById, categoryOf, dayKey, isPast, plural, todayKey } from "@/lib/format";
import type { Campus, Source, WebEvent } from "@/lib/types";
import { branchHref, campusHref } from "@/lib/pages";

const BRANCHES: { source: Source; title: string; blurb: string; mark: React.ReactNode }[] = [
  {
    source: "su", title: "Students’ Union Events", blurb: "Club nights, socials and SU programming, from Rubric.",
    // eslint-disable-next-line @next/next/no-img-element
    mark: <span className="flex size-full items-center justify-center bg-su"><img src="/brand/su-poster.svg" alt="" className="w-[86%]" /></span>,
  },
  {
    source: "laurier", title: "Laurier Events", blurb: "Talks, performances and university events from events.wlu.ca.",
    mark: <span className="flex size-full items-center justify-center bg-laurier"><span className="size-[58%] bg-gold" style={{ mask: "url(/brand/laurier-leaf.png) center / contain no-repeat" }} /></span>,
  },
  {
    source: "athletics", title: "Golden Hawks Athletics", blurb: "Varsity and extramural games in Waterloo and Brantford.",
    // eslint-disable-next-line @next/next/no-img-element
    mark: <span className="flex size-full items-center justify-center bg-laurier"><img src="/brand/laurier-hawk.svg" alt="" className="w-[70%]" /></span>,
  },
];

/** The app's Discover: categories, campuses, campus branches, then what's on. */
export function DiscoverView() {
  const { events, selection, setFallback, campus } = useApp();
  const [categoryId, setCategoryId] = useState<string | null>(null);
  const today = todayKey();
  const horizon = addDays(today, 30);
  const weekEnd = addDays(today, 7);

  const upcoming = useMemo(() => events.filter((event) => !isPast(event) && dayKey(event.start) <= horizon), [events, horizon]);
  const pool = upcoming.filter((event) => (categoryId === null || categoryOf(event).id === categoryId));
  // Posters first: the cards are built for them.
  const byPoster = (list: WebEvent[]) => [...list].sort((a, b) => Number(!!b.image) - Number(!!a.image) || a.start - b.start);
  const thisWeek = byPoster(pool.filter((event) => dayKey(event.start) < weekEnd)).slice(0, 18);
  const later = pool.filter((event) => dayKey(event.start) >= weekEnd).slice(0, 18);

  const first = thisWeek[0] ?? later[0];
  useEffect(() => { setFallback(first ? { kind: "event", id: first.id } : null); }, [first, setFallback]);
  const selected = selection?.kind === "event" ? selection.id : undefined;
  const filter = categoryById(categoryId)?.title ?? "";

  return (
    <div className="pt-10">
      <h2 className="mb-3 text-[22px] font-semibold text-ink">Browse by Category</h2>
      <CategoryChips outlined value={categoryId} onChange={setCategoryId} className="flex-wrap overflow-visible" />

      <SectionTitle title="Campuses" />
      <div className="grid grid-cols-2 gap-4">
        {(["Waterloo", "Brantford"] as Campus[]).map((name) => (
          <Link key={name} href={campusHref(name)}
            className={cn("relative h-[200px] overflow-hidden rounded-[22px] text-left outline-none transition hover:brightness-105 focus-visible:ring-3 focus-visible:ring-ring/50 md:h-[240px]",
              campus === name && "ring-3 ring-gold")}>
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src={`/brand/campus-${name.toLowerCase()}.jpg`} alt="" className="absolute inset-0 size-full object-cover" />
            <span className="absolute inset-0 bg-linear-to-t from-black/70 via-black/10 to-transparent" />
            <span className="absolute bottom-4 left-5 text-[28px] font-bold text-white">{name}</span>
            {campus === name && <span className="absolute top-3 right-3 rounded-full bg-gold px-3 py-1 text-[13px] font-semibold text-ink">Current campus</span>}
          </Link>
        ))}
      </div>

      <SectionTitle title="Campus branches" />
      <div className="flex flex-col gap-2">
        {BRANCHES.map((item) => {
          const count = upcoming.filter((event) => event.source === item.source).length;
          return (
            <Link key={item.source} href={branchHref(item.source)}
              className="flex items-center gap-4 rounded-[18px] p-2 text-left transition hover:bg-muted">
              <span className="size-[72px] shrink-0 overflow-hidden rounded-[18px]">{item.mark}</span>
              <span className="min-w-0 flex-1">
                <span className="block text-[18px] font-semibold text-ink">{item.title}</span>
                <span className="line-clamp-2 text-[15px] text-meta">{item.blurb}</span>
              </span>
              <span className="shrink-0 text-[15px] font-medium text-meta">{count}</span>
              <ChevronRight className="size-5 shrink-0 text-meta" />
            </Link>
          );
        })}
      </div>

      <SectionTitle title={filter ? `${filter} this week` : "This week"} count={plural(thisWeek.length, "event")} />
      {thisWeek.length === 0 ? <Empty title="Nothing this week">Try another category or branch.</Empty> : <Grid events={thisWeek} selected={selected} />}
      {later.length > 0 && (<><SectionTitle title="Later this month" count={plural(later.length, "event")} /><Grid events={later} selected={selected} /></>)}
    </div>
  );
}

function Grid({ events, selected }: { events: WebEvent[]; selected?: string }) {
  return (
    <div className="grid grid-cols-[repeat(auto-fill,minmax(220px,1fr))] gap-4">
      {events.map((event) => <EventCard key={event.id} event={event} active={event.id === selected} className="w-full" />)}
    </div>
  );
}
