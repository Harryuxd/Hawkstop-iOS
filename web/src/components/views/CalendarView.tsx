"use client";

import { useMemo, useState } from "react";
import { useApp } from "../AppState";
import { CategoryChips } from "../EventCards";
import EventCalendar, { type CalendarEvent } from "@/components/ui/event-calendar";
import { cn } from "@/lib/utils";
import { SOURCE_LABEL, categoryOf, dayKey, shortPlace, time } from "@/lib/format";
import type { Source, WebEvent } from "@/lib/types";

/** Each campus branch's colour and mark, as the app draws them (Discover's campus branches). */
const BRANCH: Record<Source, { color: string; text: string; logo: React.ReactNode }> = {
  su: {
    color: "#25358D", text: "#FFFFFF",
    // eslint-disable-next-line @next/next/no-img-element
    logo: <span className="flex size-full items-center justify-center bg-su"><img src="/brand/su-poster.svg" alt="" className="w-[88%]" /></span>,
  },
  laurier: {
    color: "#330072", text: "#FFFFFF",
    logo: <span className="flex size-full items-center justify-center bg-laurier"><span className="size-[62%] bg-gold" style={{ mask: "url(/brand/laurier-leaf.png) center / contain no-repeat" }} /></span>,
  },
  athletics: {
    color: "#F2A900", text: "#111116",
    // eslint-disable-next-line @next/next/no-img-element
    logo: <span className="flex size-full items-center justify-center bg-laurier"><img src="/brand/laurier-hawk.svg" alt="" className="w-[78%]" /></span>,
  },
};

/** The Toronto day an event starts on, as a local Date for the calendar grid. */
function localDay(event: WebEvent): Date {
  const [y, m, d] = dayKey(event.start).split("-").map(Number);
  return new Date(y, m - 1, d);
}

/** A month of every campus calendar, coloured by branch, with the chosen day listed beside it. */
export function CalendarView() {
  const { events, selection, openEvent } = useApp();
  const [free, setFree] = useState(false);
  const [categoryId, setCategoryId] = useState<string | null>(null);
  const [hidden, setHidden] = useState<Set<Source>>(() => new Set());

  const items = useMemo<CalendarEvent[]>(() => events
    .filter((event) => !hidden.has(event.source)
      && (!free || /free/i.test(event.price))
      && (categoryId === null || categoryOf(event).id === categoryId))
    .map((event) => ({
      id: event.id,
      title: event.title,
      date: localDay(event),
      time: event.allDay ? "All day" : time(event.start),
      description: [shortPlace(event.place), event.organizer].filter(Boolean).join(" · "),
      color: BRANCH[event.source].color,
      textColor: BRANCH[event.source].text,
      logo: BRANCH[event.source].logo,
    })), [events, hidden, free, categoryId]);

  const toggle = (source: Source) => setHidden((current) => {
    const next = new Set(current);
    if (next.has(source)) next.delete(source); else next.add(source);
    return next;
  });

  return (
    <div className="pt-10">
      <div className="mb-4 flex flex-wrap items-center gap-2.5">
        {(Object.keys(BRANCH) as Source[]).map((source) => {
          const on = !hidden.has(source);
          return (
            <button key={source} type="button" aria-pressed={on} onClick={() => toggle(source)}
              className={cn("flex h-[37px] items-center gap-2 rounded-full pr-4 pl-1 text-[15px] font-semibold transition",
                on ? "" : "bg-white text-meta opacity-70 shadow-row")}
              style={on ? { background: BRANCH[source].color, color: BRANCH[source].text } : undefined}>
              <span className="size-7 overflow-hidden rounded-full ring-1 ring-white/40">{BRANCH[source].logo}</span>
              {SOURCE_LABEL[source]}
            </button>
          );
        })}
      </div>
      <div className="mb-5 flex gap-2.5">
        <button type="button" aria-pressed={free} onClick={() => setFree(!free)}
          className={cn("h-[37px] shrink-0 rounded-full border px-4 text-[15px] font-medium transition", free ? "border-ink bg-ink text-white" : "border-border bg-white text-ink")}>
          Free
        </button>
        <CategoryChips outlined value={categoryId} onChange={setCategoryId} className="mx-0 min-w-0 flex-1 px-0" />
      </div>

      <div className="rounded-[28px] bg-card p-4 shadow-card md:p-6">
        <EventCalendar
          events={items}
          readOnly
          weekStartsOn={0}
          locale="en-CA"
          activeEventId={selection?.kind === "event" ? selection.id : undefined}
          onEventClick={(event) => openEvent(event.id)}
          emptyDayLabel="Nothing on this day. Pick another day."
        />
      </div>
    </div>
  );
}
