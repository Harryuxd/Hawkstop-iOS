"use client";

import { CalendarDays, Clock, MapPin, Video } from "lucide-react";
import { useApp } from "./AppState";
import { CATEGORY_ICON, EventPoster, HostLogo } from "./Poster";
import { cn } from "@/lib/utils";
import { CATEGORIES, accentFor, cardTime, isPast, monthShortOf, dayKey, rowTime, shortPlace } from "@/lib/format";
import type { WebEvent } from "@/lib/types";

const isOnline = (event: WebEvent) => /online|virtual|zoom|teams/i.test(event.place);
const placeLabel = (event: WebEvent) => (isOnline(event) ? "Online" : shortPlace(event.place) || event.campus || "Location TBA");

/** The app's card bookmark: the same glyphs, on a white tile. */
export function Bookmark({ event, className, tile = true }: { event: WebEvent; className?: string; tile?: boolean }) {
  const { saved, toggleSaved, toast } = useApp();
  const on = saved.has(event.id);
  return (
    <button type="button" aria-pressed={on} aria-label={on ? `Unsave ${event.title}` : `Save ${event.title}`}
      onClick={(e) => { e.stopPropagation(); toggleSaved(event.id); toast(on ? "Removed from saved" : "Saved"); }}
      className={cn("flex items-center justify-center transition-transform active:scale-90",
        tile ? "size-[30px] rounded-[7px] bg-white/90" : "size-11", className)}>
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src={on ? "/brand/bookmark-saved.svg" : "/brand/bookmark.svg"} alt="" className="h-[15px] w-auto" />
    </button>
  );
}

/** `HomeEventCard`: poster with date and bookmark, then title, host, place, time, the host's logo and "View details". */
export function EventCard({ event, active = false, className }: { event: WebEvent; active?: boolean; className?: string }) {
  const { openEvent } = useApp();
  const accent = accentFor(event.organizer);
  const key = dayKey(event.start);
  return (
    <div className={cn("relative w-[237px] shrink-0 snap-start", className)}>
      <button type="button" onClick={() => openEvent(event.id)} aria-current={active || undefined}
        className={cn("flex h-[289px] w-full flex-col rounded-[18px] bg-card text-left shadow-card outline-none transition",
          "hover:-translate-y-0.5 focus-visible:ring-3 focus-visible:ring-ring/50",
          active && "ring-2 ring-laurier-light")}>
        <div className="relative mx-[9px] mt-[9px]">
          <EventPoster event={event} className="h-[131px] w-full rounded-[10px]" />
          <span aria-hidden="true" className="absolute top-2 left-2 flex size-[45px] flex-col items-center justify-center rounded-[10px] bg-white/95 leading-none text-laurier-light">
            <b className="text-lg font-bold">{Number(key.slice(8))}</b>
            <span className="text-xs font-medium uppercase">{monthShortOf(key)}</span>
          </span>
        </div>
        <div className="flex min-h-0 flex-1 flex-col px-[13px] pt-[15px] pb-2 pl-[14px]">
          <span className="truncate text-base font-bold text-ink">{event.title}</span>
          <span className="mt-1.5 truncate text-[13px] font-bold" style={{ color: accent }}>{event.organizer}</span>
          <span className="mt-[3px] flex items-center gap-[5px] text-[13px] font-medium text-meta">
            {isOnline(event) ? <Video className="size-[13px] shrink-0" /> : <MapPin className="size-[13px] shrink-0 fill-meta text-white" />}
            <span className="truncate">{placeLabel(event)}</span>
          </span>
          <span className="mt-[3px] flex items-center gap-[5px] text-[13px] font-medium text-meta">
            <Clock className="size-[13px] shrink-0 fill-meta text-white" />
            <span className="truncate">{cardTime(event)}</span>
          </span>
          <span className="mt-auto flex items-end justify-between gap-2">
            <HostLogo event={event} className="size-7" />
            <span className="pb-0.5 text-[13px] font-semibold text-ink">View details</span>
          </span>
        </div>
      </button>
      <Bookmark event={event} className="absolute top-[17px] right-[17px]" />
    </div>
  );
}

/** `HomeEventListRow`: rounded poster, title, a time · place line, then the host in its accent colour, with a bookmark. */
export function EventListRow({ event, active = false, dimPast = false, plain = false }: { event: WebEvent; active?: boolean; dimPast?: boolean; plain?: boolean }) {
  const { openEvent } = useApp();
  const accent = accentFor(event.organizer);
  const ended = dimPast && isPast(event);
  return (
    <div className={cn("relative", ended && "opacity-50")}>
      <button type="button" onClick={() => openEvent(event.id)} aria-current={active || undefined}
        className={cn("flex w-full items-center gap-3 rounded-[14px] p-3.5 text-left outline-none transition focus-visible:ring-3 focus-visible:ring-ring/50",
          plain ? "hover:bg-muted" : "bg-card shadow-row hover:bg-white/70", active && (plain ? "bg-accent" : "ring-2 ring-laurier-light"))}>
        <EventPoster event={event} className="size-[71px] shrink-0 rounded-[24px]" />
        <span className="flex min-w-0 flex-1 flex-col gap-1">
          <span className="line-clamp-2 pr-7 text-[15.5px] leading-snug font-semibold text-ink">{event.title}</span>
          <span className="flex min-w-0 items-center gap-[3.5px] text-[12.85px] font-medium text-meta">
            <CalendarDays className="size-3 shrink-0" />
            <span className="shrink-0">{rowTime(event)}</span>
            {event.place && (
              <>
                <span>·</span>
                {isOnline(event) ? <Video className="size-3 shrink-0" /> : <MapPin className="size-3 shrink-0 fill-meta text-white" />}
                <span className="truncate">{placeLabel(event)}</span>
              </>
            )}
          </span>
          <span className="flex min-w-0 items-center gap-1">
            <HostLogo event={event} className="size-4" />
            <span className="truncate text-[13px] font-semibold" style={{ color: accent }}>{event.organizer}</span>
          </span>
        </span>
      </button>
      <Bookmark event={event} tile={false} className="absolute top-0 right-0" />
    </div>
  );
}

/** A sideways row of cards with the next one peeking in, like the app's `HomeEventCardRow`. */
export function CardRow({ events, selected }: { events: WebEvent[]; selected?: string }) {
  return (
    <div className="-mx-5 flex snap-x snap-mandatory gap-4 overflow-x-auto scroll-px-5 px-5 pt-1 pb-7 scrollbar-none">
      {events.map((event) => <EventCard key={event.id} event={event} active={event.id === selected} />)}
    </div>
  );
}

/** The Home category picker: "All" in gold, then white capsules with each category's tinted icon. */
export function CategoryChips({ value, onChange, className, outlined = false }: {
  value: string | null; onChange: (id: string | null) => void; className?: string; outlined?: boolean;
}) {
  return (
    <div role="group" aria-label="Categories" className={cn("-mx-5 flex gap-2.5 overflow-x-auto px-5 py-1 scrollbar-none", className)}>
      {!outlined && (
        <button type="button" aria-pressed={value === null} onClick={() => onChange(null)}
          className={cn("h-[37px] shrink-0 rounded-full px-[18px] text-[15px] font-semibold transition",
            value === null ? "bg-gold text-ink" : "bg-white text-ink shadow-row")}>
          All
        </button>
      )}
      {CATEGORIES.map((category) => {
        const Icon = CATEGORY_ICON[category.id];
        const on = value === category.id;
        return (
          <button key={category.id} type="button" aria-pressed={on} onClick={() => onChange(on ? null : category.id)}
            className={cn("flex h-[37px] shrink-0 items-center gap-2 rounded-full px-4 text-[15px] font-medium text-ink transition",
              outlined ? "border border-border bg-white" : "bg-white shadow-row",
              on && "bg-ink text-white ring-0")}>
            <Icon className="size-[17px]" style={{ color: on ? "#fff" : category.color }} strokeWidth={2.2} />
            {category.title}
          </button>
        );
      })}
    </div>
  );
}

export function SectionTitle({ title, count, action }: { title: string; count?: string; action?: React.ReactNode }) {
  return (
    <div className="mt-7 mb-3 flex items-baseline justify-between gap-3">
      <h2 className="text-[22px] font-semibold tracking-[-0.01em] text-ink">{title}</h2>
      {action ?? (count && <span className="text-[15px] font-medium text-meta">{count}</span>)}
    </div>
  );
}

export function Empty({ title, children }: { title: string; children?: React.ReactNode }) {
  return (
    <div className="rounded-[14px] bg-card px-6 py-10 text-center shadow-row">
      <p className="font-semibold text-ink">{title}</p>
      {children && <div className="mt-1 text-sm text-meta">{children}</div>}
    </div>
  );
}
