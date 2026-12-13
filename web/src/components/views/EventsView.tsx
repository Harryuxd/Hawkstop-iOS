"use client";

import { useEffect, useMemo, useState } from "react";
import { useApp } from "../AppState";
import { CardRow, Empty, EventListRow, SectionTitle } from "../EventCards";
import { SOURCE_LABEL, addDays, dayKey, dayTitle, isPast, plural, todayKey, weekdayOf } from "@/lib/format";
import type { Source, WebEvent } from "@/lib/types";

const PAGE = 60;

/** The app's Home: categories, today and this week as cards, then every upcoming event as rows. */
export function EventsView() {
  const { events, feed, selection, setFallback, query, saved } = useApp();
  const [shown, setShown] = useState(PAGE);
  const today = todayKey();
  const weekEnd = addDays(today, 7);

  const upcoming = useMemo(
    () => events.filter((event) => !isPast(event)),
    [events],
  );
  const dayOf = (event: WebEvent) => (event.start < Date.now() / 1000 ? today : dayKey(event.start));
  const happening = upcoming.filter((event) => dayOf(event) === today);
  const week = upcoming.filter((event) => dayOf(event) > today && dayOf(event) < weekEnd);
  const savedEvents = upcoming.filter((event) => saved.has(event.id));

  const days = useMemo(() => {
    const groups = new Map<string, WebEvent[]>();
    for (const event of upcoming.slice(0, shown)) {
      const key = event.start < Date.now() / 1000 ? today : dayKey(event.start);
      groups.set(key, [...(groups.get(key) ?? []), event]);
    }
    return [...groups.entries()];
  }, [upcoming, shown, today]);

  const first = happening[0] ?? week[0] ?? upcoming[0];
  useEffect(() => { setFallback(first ? { kind: "event", id: first.id } : null); }, [first, setFallback]);
  const selected = selection?.kind === "event" ? selection.id : undefined;
  const down = Object.entries(feed.sources).filter(([, ok]) => !ok).map(([key]) => SOURCE_LABEL[key as Source]);

  return (
    <>
      <div className="pt-8" />

      {down.length > 0 && feed.events.length > 0 && (
        <p className="mt-4 rounded-[14px] bg-gold/15 px-4 py-3 text-sm text-ink">
          Couldn’t reach {down.join(" and ")} just now, so some events may be missing.
        </p>
      )}

      {feed.events.length === 0 ? (
        <div className="mt-6"><Empty title="Events are loading">We couldn’t load the calendars. Try again in a minute.</Empty></div>
      ) : query ? (
        <>
          <SectionTitle title={`Results for “${query}”`} count={plural(upcoming.length, "event")} />
          {upcoming.length === 0 ? <Empty title="No events match">Try another word, campus or category.</Empty>
            : <div className="flex flex-col gap-3">{upcoming.slice(0, shown).map((event) => <EventListRow key={event.id} event={event} active={event.id === selected} />)}</div>}
        </>
      ) : (
        <>
          {savedEvents.length > 0 && (<><SectionTitle title="Saved" count={String(savedEvents.length)} /><CardRow events={savedEvents} selected={selected} /></>)}
          {happening.length > 0 && (<><SectionTitle title="Happening today" count={String(happening.length)} /><CardRow events={happening} selected={selected} /></>)}
          {week.length > 0 && (<><SectionTitle title="Coming up this week" count={String(week.length)} /><CardRow events={week.slice(0, 20)} selected={selected} /></>)}

          <SectionTitle title="All upcoming events" count={plural(upcoming.length, "event")} />
          {days.length === 0 ? <Empty title="Nothing coming up">Try another category or campus.</Empty> : days.map(([key, list]) => (
            <section key={key} className="mb-2">
              {/* The app's sticky day title bar. */}
              <h3 className="sticky top-14 z-10 -mx-1 mb-2 bg-background/90 px-1 py-2 text-[17px] font-semibold text-ink backdrop-blur">
                {dayTitle(key, today)} <span className="font-medium text-meta">{weekdayOf(key)}</span>
              </h3>
              <div className="flex flex-col gap-3">
                {list.map((event) => <EventListRow key={event.id} event={event} active={event.id === selected} />)}
              </div>
            </section>
          ))}
          {upcoming.length > shown && (
            <button type="button" onClick={() => setShown(shown + PAGE)}
              className="mx-auto mt-5 block rounded-full bg-card px-6 py-3 text-[15px] font-semibold text-ink shadow-row hover:bg-white/70">
              Show more events
            </button>
          )}
        </>
      )}
    </>
  );
}
