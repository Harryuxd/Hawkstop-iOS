"use client";
/*
 * EventCalendar
 * Adapted from mors-component-library (https://github.com/murad-sinatra/mors-component-library)
 * Original author: Murad — MIT License
 *
 * MIT License
 *
 * Copyright (c) 2026 Murad
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in all
 * copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 * SOFTWARE.
 *
 * Hawkstop changes: rebuilt on shadcn/ui and Tailwind; chips show an optional logo and colour instead of the time;
 * `onEventClick` and `activeEventId` let a host app open its own detail view.
 */
import { useMemo, useState, type FormEvent, type HTMLAttributes, type ReactNode } from "react";
import { ChevronLeft, ChevronRight, Pencil, Plus, Trash2 } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { cn } from "@/lib/utils";
import {
  addMonths, dateKey, isSameDay, isSameMonth, monthGrid, startOfDay, startOfMonth, weekdayNames,
} from "@/components/ui/event-calendar-utils/date";
import { useControllableState } from "@/components/ui/event-calendar-utils/use-controllable-state";

export type EventTone = "accent" | "success" | "warning" | "danger" | "info" | "neutral";

export interface CalendarEvent {
  id: string;
  title: string;
  date: Date;
  /** Optional clock time, shown in the day list (e.g. `09:30`); chips leave it out. */
  time?: string;
  description?: string;
  tone?: EventTone;
  /** A colour that overrides `tone`, such as the event's branch colour. */
  color?: string;
  /** Text colour on `color`; white unless given. */
  textColor?: string;
  /** Drawn in a circle before the title. */
  logo?: ReactNode;
}

export interface EventCalendarProps extends Omit<HTMLAttributes<HTMLDivElement>, "onChange" | "defaultValue"> {
  events?: CalendarEvent[];
  defaultEvents?: CalendarEvent[];
  onEventsChange?: (events: CalendarEvent[]) => void;
  onEventAdd?: (event: CalendarEvent) => void;
  onEventUpdate?: (event: CalendarEvent) => void;
  onEventRemove?: (id: string) => void;
  /** Called when an event is chosen; read-only calendars use it to open their own details. */
  onEventClick?: (event: CalendarEvent) => void;
  /** The event shown as chosen. */
  activeEventId?: string;
  month?: Date;
  defaultMonth?: Date;
  onMonthChange?: (month: Date) => void;
  selectedDate?: Date;
  defaultSelectedDate?: Date;
  onSelectedDateChange?: (date: Date) => void;
  locale?: string;
  weekStartsOn?: 0 | 1;
  readOnly?: boolean;
  /** Replaces the default "No events" line in the day list. */
  emptyDayLabel?: ReactNode;
}

/** Tone colours come from the `--mors-color-*` tokens in globals.css. */
const TONES: Record<EventTone, { solid: string; soft: string; text: string }> = {
  accent: { solid: "var(--mors-color-accent)", soft: "var(--mors-color-accent-soft)", text: "var(--mors-color-accent-text)" },
  success: { solid: "var(--mors-color-success)", soft: "var(--mors-color-success-soft)", text: "var(--mors-color-success-text)" },
  warning: { solid: "var(--mors-color-warning)", soft: "var(--mors-color-warning-soft)", text: "var(--mors-color-warning-text)" },
  danger: { solid: "var(--mors-color-danger)", soft: "var(--mors-color-danger-soft)", text: "var(--mors-color-danger-text)" },
  info: { solid: "var(--mors-color-info)", soft: "var(--mors-color-info-soft)", text: "var(--mors-color-info-text)" },
  neutral: { solid: "var(--mors-neutral-600)", soft: "var(--mors-neutral-100)", text: "var(--mors-neutral-900)" },
};

const chipStyle = (event: CalendarEvent) => event.color
  ? { background: event.color, color: event.textColor ?? "#fff" }
  : { background: TONES[event.tone ?? "accent"].soft, color: TONES[event.tone ?? "accent"].text };

const EMPTY_EVENTS: CalendarEvent[] = [];

function createId(): string {
  return `mors-evt-${Math.random().toString(36).slice(2, 9)}`;
}

function byDay(events: readonly CalendarEvent[]): Map<string, CalendarEvent[]> {
  const map = new Map<string, CalendarEvent[]>();
  for (const event of events) {
    const key = dateKey(event.date);
    const list = map.get(key);
    if (list) list.push(event);
    else map.set(key, [event]);
  }
  for (const list of map.values()) {
    list.sort((a, b) => (a.time ?? "").localeCompare(b.time ?? "") || a.title.localeCompare(b.title));
  }
  return map;
}

function Logo({ event, size }: { event: CalendarEvent; size: "chip" | "row" }) {
  if (!event.logo) return null;
  return (
    <span aria-hidden="true" className={cn("flex shrink-0 items-center justify-center overflow-hidden rounded-full ring-1 ring-white/40",
      size === "chip" ? "size-4" : "size-9")}>
      {event.logo}
    </span>
  );
}

export default function EventCalendar({
  events, defaultEvents = EMPTY_EVENTS, onEventsChange, onEventAdd, onEventUpdate, onEventRemove, onEventClick, activeEventId,
  month, defaultMonth, onMonthChange, selectedDate, defaultSelectedDate, onSelectedDateChange,
  locale, weekStartsOn = 1, readOnly = false, emptyDayLabel, className, ...rest
}: EventCalendarProps) {
  const [items, setItems] = useControllableState(events, defaultEvents, onEventsChange);
  const [visibleMonth, setVisibleMonth] = useControllableState(
    month, startOfMonth(defaultMonth ?? selectedDate ?? defaultSelectedDate ?? new Date()), onMonthChange);
  const [selected, setSelected] = useControllableState(selectedDate, startOfDay(defaultSelectedDate ?? new Date()), onSelectedDateChange);
  const [draftTitle, setDraftTitle] = useState("");
  const [draftDescription, setDraftDescription] = useState("");
  const [draftTime, setDraftTime] = useState("");
  const [draftTone, setDraftTone] = useState<EventTone>("accent");
  const [editingId, setEditingId] = useState<string | null>(null);
  const [editTitle, setEditTitle] = useState("");
  const [editDescription, setEditDescription] = useState("");

  const today = startOfDay(new Date());
  const days = monthGrid(visibleMonth, weekStartsOn);
  const weekdays = weekdayNames(locale, weekStartsOn);
  const grouped = useMemo(() => byDay(items), [items]);
  const monthLabel = new Intl.DateTimeFormat(locale, { month: "long", year: "numeric" }).format(visibleMonth);
  const dayHeading = new Intl.DateTimeFormat(locale, { weekday: "long", month: "long", day: "numeric" }).format(selected);
  const selectedEvents = grouped.get(dateKey(selected)) ?? [];

  const addEvent = (event: FormEvent) => {
    event.preventDefault();
    const title = draftTitle.trim();
    if (!title) return;
    const next: CalendarEvent = {
      id: createId(), title, date: startOfDay(selected),
      time: draftTime.trim() || undefined, description: draftDescription.trim() || undefined, tone: draftTone,
    };
    setItems([...items, next]);
    onEventAdd?.(next);
    setDraftTitle(""); setDraftDescription(""); setDraftTime("");
  };

  const beginEdit = (entry: CalendarEvent) => {
    setEditingId(entry.id); setEditTitle(entry.title); setEditDescription(entry.description ?? "");
  };

  const saveEdit = (id: string) => {
    const title = editTitle.trim();
    if (!title) return;
    let updated: CalendarEvent | undefined;
    setItems(items.map((entry) => {
      if (entry.id !== id) return entry;
      updated = { ...entry, title, description: editDescription.trim() || undefined };
      return updated;
    }));
    if (updated) onEventUpdate?.(updated);
    setEditingId(null);
  };

  const removeEvent = (id: string) => {
    setItems(items.filter((entry) => entry.id !== id));
    onEventRemove?.(id);
    if (editingId === id) setEditingId(null);
  };

  const choose = (date: Date) => {
    setSelected(startOfDay(date));
    if (!isSameMonth(date, visibleMonth)) setVisibleMonth(startOfMonth(date));
  };

  return (
    <div className={cn("@container font-sans text-ink", className)} {...rest}>
      <div className="mb-4 flex items-center gap-1">
        <h2 className="mr-auto text-[22px] font-semibold">{monthLabel}</h2>
        <Button size="sm" variant="ghost" className="rounded-full px-3 text-[14px]"
          onClick={() => { const now = startOfDay(new Date()); setVisibleMonth(startOfMonth(now)); setSelected(now); }}>
          Today
        </Button>
        <Button size="icon-sm" variant="ghost" className="rounded-full" aria-label="Previous month"
          onClick={() => setVisibleMonth(startOfMonth(addMonths(visibleMonth, -1)))}><ChevronLeft /></Button>
        <Button size="icon-sm" variant="ghost" className="rounded-full" aria-label="Next month"
          onClick={() => setVisibleMonth(startOfMonth(addMonths(visibleMonth, 1)))}><ChevronRight /></Button>
      </div>

      <div className="grid gap-5 @4xl:grid-cols-[minmax(0,1fr)_300px]">
        <div>
          <div className="grid grid-cols-7 pb-1.5">
            {weekdays.map((day) => (
              <span key={day.long} className="text-center text-[12px] font-semibold tracking-[0.06em] text-meta uppercase">{day.short}</span>
            ))}
          </div>
          <div className="grid grid-cols-7 overflow-hidden rounded-[18px] border border-border bg-border gap-px">
            {days.map((date) => {
              const key = dateKey(date);
              const dayEvents = grouped.get(key) ?? [];
              const overflow = Math.max(0, dayEvents.length - 3);
              const visible = dayEvents.slice(0, overflow > 0 ? 2 : 3);
              const outside = !isSameMonth(date, visibleMonth);
              const isSelected = isSameDay(date, selected);
              const isToday = isSameDay(date, today);
              return (
                <div key={key} role="button" tabIndex={0} aria-pressed={isSelected}
                  aria-label={`${date.toDateString()}${dayEvents.length ? `, ${dayEvents.length} events` : ""}`}
                  onClick={() => choose(date)}
                  onKeyDown={(event) => { if (event.key === "Enter" || event.key === " ") { event.preventDefault(); choose(date); } }}
                  className={cn("flex min-h-[104px] min-w-0 cursor-pointer flex-col gap-1 p-1.5 text-left outline-none transition-colors focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-inset",
                    outside ? "bg-muted/60" : "bg-card", isSelected ? "bg-accent" : "hover:bg-muted/70")}>
                  <span className={cn("flex size-7 items-center justify-center self-start rounded-full text-[14px] font-semibold",
                    isToday ? "bg-laurier text-white" : isSelected ? "text-laurier" : outside ? "text-meta/60" : "text-ink")}>
                    {date.getDate()}
                  </span>
                  <span className="flex min-w-0 flex-col gap-1">
                    {visible.map((entry) => (
                      <button key={entry.id} type="button" title={entry.title}
                        onClick={(event) => { event.stopPropagation(); choose(date); onEventClick?.(entry); }}
                        style={chipStyle(entry)}
                        className={cn("flex min-w-0 items-center gap-1 rounded-full py-0.5 pr-2 pl-0.5 text-left text-[11.5px] leading-4 font-semibold transition hover:brightness-110",
                          !entry.logo && "pl-2", entry.id === activeEventId && "ring-2 ring-gold ring-offset-1")}>
                        <Logo event={entry} size="chip" />
                        <span className="truncate">{entry.title}</span>
                      </button>
                    ))}
                    {overflow > 0 && <span className="px-1.5 text-[11.5px] font-semibold text-meta">+{overflow + 1} more</span>}
                  </span>
                </div>
              );
            })}
          </div>
        </div>

        <section aria-label={dayHeading} className="flex min-w-0 flex-col gap-3">
          <header>
            <h3 className="text-[18px] font-semibold">{dayHeading}</h3>
            <p className="text-[14px] text-meta">
              {selectedEvents.length === 0 ? "No events" : `${selectedEvents.length} event${selectedEvents.length === 1 ? "" : "s"}`}
            </p>
          </header>

          <ul className="flex flex-col gap-2">
            {selectedEvents.length === 0 && emptyDayLabel && <li className="py-6 text-center text-[14px] text-meta">{emptyDayLabel}</li>}
            {selectedEvents.map((entry) => (
              <li key={entry.id}>
                {editingId === entry.id ? (
                  <form className="flex flex-col gap-2 rounded-[14px] bg-card p-3 shadow-row"
                    onSubmit={(event) => { event.preventDefault(); saveEdit(entry.id); }}>
                    <Input aria-label="Title" value={editTitle} onChange={(event) => setEditTitle(event.currentTarget.value)} required />
                    <Input aria-label="Description" placeholder="Optional note" value={editDescription} onChange={(event) => setEditDescription(event.currentTarget.value)} />
                    <div className="flex justify-between">
                      <Button type="button" variant="ghost" size="sm" aria-label={`Delete ${entry.title}`} onClick={() => removeEvent(entry.id)}><Trash2 />Delete</Button>
                      <Button type="submit" size="sm">Save</Button>
                    </div>
                  </form>
                ) : (
                  <div className={cn("flex items-center gap-3 rounded-[14px] bg-card p-3 shadow-row transition",
                    entry.id === activeEventId && "ring-2 ring-laurier-light")}>
                    {entry.logo ? <Logo event={entry} size="row" />
                      : <span aria-hidden="true" className="size-3 shrink-0 rounded-full" style={{ background: entry.color ?? TONES[entry.tone ?? "accent"].solid }} />}
                    <button type="button" disabled={!onEventClick} onClick={() => onEventClick?.(entry)}
                      className="flex min-w-0 flex-1 flex-col text-left disabled:cursor-default">
                      {entry.time && <span className="text-[13px] font-semibold text-laurier-light">{entry.time}</span>}
                      <span className="line-clamp-2 text-[15px] leading-snug font-semibold">{entry.title}</span>
                      {entry.description && <span className="truncate text-[13px] text-meta">{entry.description}</span>}
                    </button>
                    {!readOnly && (
                      <Button size="icon-sm" variant="ghost" aria-label={`Edit ${entry.title}`} onClick={() => beginEdit(entry)}><Pencil /></Button>
                    )}
                  </div>
                )}
              </li>
            ))}
          </ul>

          {!readOnly && (
            <form className="flex flex-col gap-2 rounded-[14px] bg-card p-3 shadow-row" onSubmit={addEvent}>
              <Input aria-label="Title" placeholder="Event title" value={draftTitle} onChange={(event) => setDraftTitle(event.currentTarget.value)} required />
              <Input aria-label="Description" placeholder="Optional note" value={draftDescription} onChange={(event) => setDraftDescription(event.currentTarget.value)} />
              <div className="flex items-center gap-2">
                <Input aria-label="Time" type="time" value={draftTime} onChange={(event) => setDraftTime(event.currentTarget.value)} className="w-32" />
                <div role="radiogroup" aria-label="Colour" className="flex gap-1.5">
                  {(Object.keys(TONES) as EventTone[]).map((tone) => (
                    <button key={tone} type="button" role="radio" aria-checked={draftTone === tone} aria-label={tone} onClick={() => setDraftTone(tone)}
                      className={cn("size-6 rounded-full transition", draftTone === tone && "ring-2 ring-ring ring-offset-2")}
                      style={{ background: TONES[tone].solid }} />
                  ))}
                </div>
              </div>
              <Button type="submit" size="sm" className="w-full"><Plus />Add</Button>
            </form>
          )}
        </section>
      </div>
    </div>
  );
}
