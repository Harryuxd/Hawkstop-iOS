"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useEffect, useMemo, useState } from "react";
import {
  CalendarDays, CalendarPlus, Check, ChevronLeft, ChevronRight, ExternalLink, Info, MapPin, Maximize2, Navigation, Share, Ticket, Trophy, Video, X,
} from "lucide-react";
import { useApp } from "./AppState";
import { Bookmark } from "./EventCards";
import { CATEGORY_ICON, EventPoster, HostLogo, TeamLogo } from "./Poster";
import { cn } from "@/lib/utils";
import { hostHref } from "@/lib/pages";
import {
  categoryOf, icsFile, initials, isPast, keywords, longDay, mapsLink, rowTime, shareLink, timeRange,
} from "@/lib/format";
import bucketItems from "@/data/bucket.json";
import type { BucketItem, RubricDetail, Source, WebEvent } from "@/lib/types";

export const BUCKET = bucketItems as BucketItem[];
export type DetailVariant = "pane" | "page";

const details = new Map<string, Promise<RubricDetail | null>>();
export function rubricDetail(id: string): Promise<RubricDetail | null> {
  if (!details.has(id)) {
    details.set(id, fetch(`/v1/web/events/${encodeURIComponent(id)}`)
      .then((response) => (response.ok ? (response.json() as Promise<RubricDetail>) : null))
      .catch(() => null));
  }
  return details.get(id)!;
}

/** The sheet's backdrop: the poster, blurred and darkened (`PosterDetailBackdrop`). */
export function Backdrop({ image, variant, source }: { image: string | null; variant: DetailVariant; source?: Source }) {
  const layer = (
    <div aria-hidden="true" className={cn("pointer-events-none inset-0 overflow-hidden bg-night", variant === "page" ? "fixed" : "absolute")}>
      {image && (
        // eslint-disable-next-line @next/next/no-img-element
        <img src={image} alt="" referrerPolicy="no-referrer" className="absolute inset-0 size-full scale-125 object-cover blur-[70px]" />
      )}
      <div className={cn("absolute inset-0", image ? "bg-black/55" : source === "su" ? "bg-linear-to-b from-su to-night" : "bg-linear-to-b from-laurier/80 to-night")} />
    </div>
  );
  if (variant === "page") return layer;
  // In the pane the sheet scrolls, so pin the backdrop to the pane's visible area instead of the first screenful.
  return (
    <div aria-hidden="true" className="pointer-events-none sticky top-0 z-0 h-0">
      <div className="relative h-dvh lg:h-[calc(100dvh-88px)]">{layer}</div>
    </div>
  );
}

/** Glass circle and capsule controls over the artwork, as in `DetailSheetChrome`. */
const glass = "flex items-center justify-center rounded-full bg-black/30 text-white ring-1 ring-white/15 backdrop-blur-md transition hover:bg-black/45";

function Toolbar({ variant, fullHref, onShare, title }: { variant: DetailVariant; fullHref?: string; onShare?: () => void; title: string }) {
  const { closeDetail } = useApp();
  const router = useRouter();
  const back = () => (variant === "page" ? (window.history.length > 1 ? router.back() : router.push("/events")) : closeDetail());
  return (
    <div className="pointer-events-none sticky top-0 z-20 -mb-16 flex h-16 items-center justify-between px-4">
      <button type="button" onClick={back} aria-label={variant === "page" ? "Back" : `Close ${title}`}
        className={cn(glass, "pointer-events-auto size-10", variant === "pane" && "lg:hidden")}>
        <ChevronLeft className="size-5" />
      </button>
      {variant === "pane" && (
        <button type="button" onClick={closeDetail} aria-label="Close" className={cn(glass, "pointer-events-auto hidden size-10 lg:flex")}>
          <X className="size-5" />
        </button>
      )}
      <div className="pointer-events-auto flex gap-2">
        {fullHref && variant === "pane" && (
          <Link href={fullHref} className={cn(glass, "h-10 gap-2 px-4 text-[15px] font-semibold")}>
            <Maximize2 className="size-4" />Full page
          </Link>
        )}
        {onShare && (
          <button type="button" onClick={onShare} className={cn(glass, "h-10 gap-2 px-4 text-[15px] font-semibold")}>
            <Share className="size-4" />Share
          </button>
        )}
      </div>
    </div>
  );
}

/** `DetailHeroArtwork`: the artwork edge to edge, feathered into the backdrop. */
function Hero({ children, variant }: { children: React.ReactNode; variant: DetailVariant }) {
  return (
    <div className={cn("relative w-full [mask-image:linear-gradient(to_bottom,black_55%,transparent)]",
      variant === "page" ? "aspect-square max-h-[480px]" : "h-[370px]")}>
      {children}
    </div>
  );
}

export function Fact({ icon, title, detail, href }: { icon: React.ReactNode; title: string; detail?: string; href?: string }) {
  const body = (
    <>
      <span className="flex size-6 shrink-0 items-center justify-center text-white/55">{icon}</span>
      <span className="min-w-0">
        <span className="block text-[17px] font-semibold text-white">{title}</span>
        {detail && <span className="block text-[15px] text-white/60">{detail}</span>}
      </span>
    </>
  );
  return href
    ? <a href={href} target="_blank" rel="noopener noreferrer" className="flex items-center gap-4 hover:opacity-85">{body}</a>
    : <div className="flex items-center gap-4">{body}</div>;
}

export function QuickAction({ icon, label, onClick, href }: { icon: React.ReactNode; label: string; onClick?: () => void; href?: string }) {
  const style = "flex h-[76px] min-w-0 flex-1 flex-col items-center justify-center gap-1.5 rounded-[18px] bg-white/10 text-[13px] font-semibold text-white transition hover:bg-white/15";
  return href
    ? <a className={style} href={href} target="_blank" rel="noopener noreferrer">{icon}{label}</a>
    : <button type="button" className={style} onClick={onClick}>{icon}{label}</button>;
}

export function Tag({ icon, label }: { icon?: React.ReactNode; label: string }) {
  return (
    <span className="flex h-[34px] items-center gap-2 rounded-full border border-white/15 px-3.5 text-[15px] text-white">
      {icon}{label}
    </span>
  );
}

export function AboutCard({ title, text, loading }: { title: string; text: string; loading?: boolean }) {
  const [open, setOpen] = useState(false);
  const long = text.length > 520 || text.split("\n").length > 9;
  return (
    <section className="rounded-[22px] border border-white/10 bg-white/[0.07] p-5">
      <h2 className="mb-2.5 text-[17px] font-semibold text-white">{title}</h2>
      {loading ? (
        <div className="space-y-2">{[90, 100, 70].map((w) => <div key={w} className="h-4 animate-pulse rounded bg-white/10" style={{ width: `${w}%` }} />)}</div>
      ) : (
        <>
          <p className={cn("text-[16px] leading-[1.65] whitespace-pre-line text-white/85", long && !open && "line-clamp-[9]")}>{text}</p>
          {long && (
            <button type="button" onClick={() => setOpen(!open)} className="mt-2 text-[15px] font-semibold text-gold">
              {open ? "Show less" : "Read more"}
            </button>
          )}
        </>
      )}
    </section>
  );
}

/** Rows on the dark sheet, like the app's similar-events list. */
function DarkRows({ events }: { events: WebEvent[] }) {
  const { openEvent } = useApp();
  return (
    <div className="flex flex-col gap-1">
      {events.map((other) => (
        <button key={other.id} type="button" onClick={() => openEvent(other.id)}
          className="flex items-center gap-3 rounded-[16px] p-2 text-left transition hover:bg-white/[0.06]">
          <EventPoster event={other} className="size-14 shrink-0 rounded-[18px]" />
          <span className="min-w-0">
            <span className="block truncate text-[15.5px] font-semibold text-white">{other.title}</span>
            <span className="block truncate text-[13px] text-white/60">{rowTime(other)}</span>
          </span>
        </button>
      ))}
    </div>
  );
}

/** The floating bar at the bottom: the main action in a gold capsule, and save beside it. */
function BottomBar({ children }: { children: React.ReactNode }) {
  return (
    <div className="pointer-events-none sticky bottom-0 z-20 mt-auto flex gap-3 bg-linear-to-t from-black/50 to-transparent px-6 pt-8 pb-5">
      {children}
    </div>
  );
}

export function PrimaryAction({ href, onClick, icon, label }: { href?: string; onClick?: () => void; icon: React.ReactNode; label: string }) {
  const style = "pointer-events-auto flex h-14 flex-1 items-center justify-center gap-2.5 rounded-full bg-gold px-6 text-[17px] font-bold text-ink shadow-lg transition hover:brightness-105 active:scale-[0.98]";
  return href
    ? <a href={href} target="_blank" rel="noopener noreferrer" className={style}>{icon}<span className="truncate">{label}</span><ExternalLink className="size-4 shrink-0" /></a>
    : <button type="button" onClick={onClick} className={style}>{icon}<span className="truncate">{label}</span></button>;
}

export function useShare(event: WebEvent) {
  const { toast } = useApp();
  return async () => {
    const url = shareLink(event, window.location.origin);
    try {
      if (navigator.share && matchMedia("(pointer: coarse)").matches) await navigator.share({ title: event.title, url });
      else { await navigator.clipboard.writeText(url); toast("Link copied"); }
    } catch {}
  };
}

export function downloadICS(event: WebEvent, description: string) {
  const blob = new Blob([icsFile(event, description)], { type: "text/calendar;charset=utf-8" });
  const link = document.createElement("a");
  link.href = URL.createObjectURL(blob);
  link.download = `${event.title.replace(/[^\w\s-]/g, "").trim().slice(0, 60) || "event"}.ics`;
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href), 1000);
}

function Sheet({ variant, image, source, children }: { variant: DetailVariant; image: string | null; source?: Source; children: React.ReactNode }) {
  return (
    <>
      <Backdrop image={image} variant={variant} source={source} />
      <article className={cn("relative flex min-h-full flex-col", variant === "page" && "mx-auto min-h-dvh max-w-[680px]")}>
        {children}
      </article>
    </>
  );
}

/** "Brantford campus" when the address doesn't already say which campus it's on. */
export function campusLine(event: WebEvent): string | undefined {
  if (/brantford|waterloo|milton/i.test(event.place)) return undefined;
  return event.campus ? `${event.campus} campus` : undefined;
}

export const SOURCE_SITE = { su: "Rubric", laurier: "events.wlu.ca", athletics: "Laurier Athletics" } as const;

/** One event, as the app's event sheet shows it. */
export function EventDetail({ event, variant }: { event: WebEvent; variant: DetailVariant }) {
  const { events } = useApp();
  const [extra, setExtra] = useState<RubricDetail | null>(null);
  const [loading, setLoading] = useState(event.source === "su");
  const share = useShare(event);

  useEffect(() => {
    let live = true;
    setExtra(null);
    if (event.source !== "su") { setLoading(false); return; }
    setLoading(true);
    rubricDetail(event.id).then((value) => { if (live) { setExtra(value); setLoading(false); } });
    return () => { live = false; };
  }, [event.id, event.source]);

  const merged: WebEvent = useMemo(() => ({
    ...event,
    place: extra?.place || event.place,
    end: extra?.end && extra.end > event.start ? extra.end : event.end,
    description: extra?.description || event.description,
    url: extra?.url || event.url,
  }), [event, extra]);

  if (event.source === "athletics") return <GameDetail event={event} variant={variant} />;

  const category = categoryOf(event);
  const CategoryIcon = CATEGORY_ICON[category.id];
  const past = isPast(merged);
  const online = /online|virtual|zoom|teams/i.test(merged.place);
  const site = SOURCE_SITE[event.source];
  const free = /free/i.test(event.price);
  const paid = !!event.price && !free;
  const more = events.filter((other) => other.id !== event.id && other.organizer === event.organizer && !isPast(other)).slice(0, 4);
  const hosts = extra?.hosts?.length ? extra.hosts : [event.organizer];
  const status = extra?.status && /sold out|closed|cancel|postpon|wait ?list|full/i.test(extra.status) ? extra.status : null;
  const action = past ? "View listing" : event.source === "su" ? (paid ? `Get tickets · ${event.price}` : free ? "Register for free" : "Register") : `Open on ${site}`;
  const zone = new Intl.DateTimeFormat("en-US", { timeZone: "America/Toronto", timeZoneName: "short" })
    .formatToParts(new Date(event.start * 1000)).find((part) => part.type === "timeZoneName")?.value;

  return (
    <Sheet variant={variant} image={event.image} source={event.source}>
      <Toolbar variant={variant} title={event.title} onShare={share} fullHref={`/event/${encodeURIComponent(event.id)}`} />
      <Hero variant={variant}><EventPoster event={event} className="size-full" fit={variant === "page" ? "contain" : "cover"} eager /></Hero>

      <div className="relative -mt-10 flex flex-col gap-[26px] px-6 pb-6">
        <div className="flex flex-col gap-5">
          <h1 className="text-[32px] leading-[1.15] font-semibold tracking-[-0.01em] text-balance text-white">{event.title}</h1>
          <Link href={hostHref(event.organizer)} className="group flex w-fit max-w-full items-center gap-3">
            <HostLogo event={event} className="size-[30px]" />
            <span className="min-w-0 truncate text-[16px] text-white/85 group-hover:text-white group-hover:underline">{hosts.join(", ")}</span>
            <ChevronRight className="size-4 shrink-0 text-white/50" />
          </Link>
          <Fact icon={<CalendarDays className="size-[22px]" />} title={longDay(merged.start).replace(/^(\w+), (\w+) /, (_, d, m) => `${d}, ${m.slice(0, 3)} `)}
            detail={`${timeRange(merged)}${merged.allDay || !zone ? "" : ` ${zone}`}`} />
          <Fact icon={online ? <Video className="size-[22px]" /> : <MapPin className="size-[22px]" />}
            title={merged.place || "Location to be announced"}
            detail={online ? "Online" : campusLine(merged)}
            href={merged.place && !online ? mapsLink(merged.place, event.campus) : undefined} />
        </div>

        {status && <p className="rounded-[14px] bg-hawk-red/20 px-4 py-3 text-[15px] font-semibold text-white">{status}</p>}

        <div className="flex gap-2.5">
          {!past && <QuickAction icon={<CalendarPlus className="size-5" />} label="Add to calendar" onClick={() => downloadICS(merged, merged.description)} />}
          {merged.place && !online && <QuickAction icon={<Navigation className="size-5" />} label="Directions" href={mapsLink(merged.place, event.campus)} />}
          <QuickAction icon={<Share className="size-5" />} label="Share" onClick={share} />
        </div>

        <div className="flex flex-wrap gap-2">
          <Tag icon={<CategoryIcon className="size-4" />} label={category.title} />
          {event.topics.filter((topic) => topic.toLowerCase() !== category.title.toLowerCase()).slice(0, 4).map((topic) => <Tag key={topic} label={topic} />)}
          {past && <Tag label="Ended" />}
        </div>

        <AboutCard title="About Event" loading={loading}
          text={merged.description || `${event.organizer} hasn’t added a description. Open the listing on ${site} for details.`} />

        {more.length > 0 && (
          <section>
            <h2 className="mb-2 text-[17px] font-semibold text-white">More from {event.organizer}</h2>
            <DarkRows events={more} />
          </section>
        )}

        <p className="flex items-start gap-2 text-[13px] text-white/55">
          <Info className="mt-0.5 size-3.5 shrink-0" />
          From {site}. Times and details can change; check the listing before you go.
        </p>
      </div>

      <BottomBar>
        <PrimaryAction href={merged.url} icon={<Ticket className="size-5" />} label={action} />
        <span className="pointer-events-auto flex size-14 items-center justify-center rounded-full bg-white/90 shadow-lg backdrop-blur-md [&_img]:h-5">
          <Bookmark event={event} tile={false} className="size-14" />
        </span>
      </BottomBar>
    </Sheet>
  );
}

/** A Golden Hawks game: the matchup as the artwork, then the same facts. */
function GameDetail({ event, variant }: { event: WebEvent; variant: DetailVariant }) {
  const { events } = useApp();
  const share = useShare(event);
  const result = event.result?.us ? event.result : null;
  const next = events.filter((other) => other.source === "athletics" && other.sport === event.sport && other.id !== event.id && !isPast(other)).slice(0, 4);
  const us = <Team src="/brand/laurier-hawk.svg" name="Laurier" bare />;
  const them = <Team src={event.image} name={event.opponent ?? "TBA"} />;

  return (
    <Sheet variant={variant} image={null}>
      <Toolbar variant={variant} title={event.title} onShare={share} fullHref={`/event/${encodeURIComponent(event.id)}`} />
      <div className="flex flex-col items-center gap-2 px-6 pt-20 pb-4">
        <span className="text-[15px] text-white/60">{event.sport}</span>
        <div className="grid w-full grid-cols-[1fr_auto_1fr] items-center gap-4">
          {event.home ? us : them}
          <div className="text-center">
            <div className="text-[34px] font-bold text-white">{result ? `${event.home ? result.us : result.them}–${event.home ? result.them : result.us}` : "vs"}</div>
            <div className="text-[15px] text-white/60">
              {result ? (result.outcome === "W" ? "Win" : result.outcome === "L" ? "Loss" : "Final") + (result.note ? ` · ${result.note}` : "") : event.home ? "Home" : "Away"}
            </div>
          </div>
          {event.home ? them : us}
        </div>
      </div>

      <div className="flex flex-col gap-[26px] px-6 pt-4 pb-6">
        <h1 className="text-[30px] leading-[1.15] font-semibold text-balance text-white">{event.title}</h1>
        <Fact icon={<CalendarDays className="size-[22px]" />} title={longDay(event.start)} detail={timeRange(event)} />
        <Fact icon={<MapPin className="size-[22px]" />} title={event.place || "Venue to be announced"}
          detail={event.home ? `${event.campus} campus` : "Away game"} href={event.place ? mapsLink(event.place, event.home ? event.campus : "") : undefined} />
        <div className="flex gap-2.5">
          {!result && !isPast(event) && <QuickAction icon={<CalendarPlus className="size-5" />} label="Add to calendar" onClick={() => downloadICS(event, `${event.sport} · ${event.place}`)} />}
          <QuickAction icon={<Share className="size-5" />} label="Share" onClick={share} />
        </div>
        <AboutCard title={result ? "Final" : event.home ? "Cheer them on" : "On the road"}
          text={result ? "The box score and recap are on Laurier Athletics." : event.home
            ? "Check Laurier Athletics for tickets, admission and start-time updates."
            : "Follow along on Laurier Athletics."} />
        {next.length > 0 && (
          <section>
            <h2 className="mb-2 text-[17px] font-semibold text-white">More {event.sport}</h2>
            <DarkRows events={next} />
          </section>
        )}
      </div>

      <BottomBar>
        <PrimaryAction href={event.url} icon={<Trophy className="size-5" />} label="Open on Laurier Athletics" />
      </BottomBar>
    </Sheet>
  );
}

function Team({ src, name, bare = false }: { src: string | null; name: string; bare?: boolean }) {
  return (
    <div className="flex min-w-0 flex-col items-center gap-2">
      <TeamLogo src={src} name={name} bare={bare} className="size-[76px]" />
      <span className="max-w-full truncate text-center text-[16px] font-semibold text-white">{name}</span>
    </div>
  );
}

/** A bucket list experience: its photo, what to do, and events that could tick it off. */
export function BucketDetail({ item, variant }: { item: BucketItem; variant: DetailVariant }) {
  const { done, toggleDone, events, campus } = useApp();
  const checked = done.has(item.id);
  const photo = `/bucket/${campus === "Brantford" ? item.photoBrantford : item.photo}.jpg`;
  const matches = useMemo(() => {
    const words = keywords(`${item.title} ${item.description}`);
    if (words.length === 0) return [];
    return events
      .filter((event) => !isPast(event))
      .map((event) => {
        const text = `${event.title} ${event.topics.join(" ")}`.toLowerCase();
        return { event, score: words.filter((word) => text.includes(word.replace(/’/g, "'")) || text.includes(word)).length };
      })
      .filter((entry) => entry.score >= (words.length > 4 ? 2 : 1))
      .sort((a, b) => b.score - a.score || a.event.start - b.event.start)
      .slice(0, 4)
      .map((entry) => entry.event);
  }, [item, events]);

  return (
    <Sheet variant={variant} image={photo}>
      <Toolbar variant={variant} title={item.title} />
      <Hero variant={variant}>
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src={photo} alt="" className="size-full object-cover" />
      </Hero>
      <div className="relative -mt-10 flex flex-col gap-[22px] px-6 pb-6">
        <span className="text-[15px] font-semibold text-gold">Year {item.year} · {item.category}</span>
        <h1 className="-mt-3 text-[32px] leading-[1.15] font-semibold text-balance text-white">{item.title}</h1>
        <p className="text-[17px] leading-relaxed text-white/85">{item.description}</p>
        <div className="flex flex-wrap gap-2">
          <Tag label={`+${item.points} pts`} />
          <Tag label={item.campus === "All" ? "Both campuses" : item.campus} />
          {checked && <Tag icon={<Check className="size-4" />} label="Experienced" />}
        </div>
        {item.tips && <AboutCard title="Tips" text={item.tips} />}
        <section>
          <h2 className="mb-2 text-[17px] font-semibold text-white">Events that could tick this off</h2>
          {matches.length > 0 ? <DarkRows events={matches} /> : <p className="text-[15px] text-white/60">Nothing on the calendar matches yet. New events land every 15 minutes.</p>}
        </section>
        <p className="text-[13px] text-white/50">Photo: {item.credit}. Your progress is saved in this browser; the Hawkstop app keeps its own list.</p>
      </div>
      <BottomBar>
        <PrimaryAction onClick={() => toggleDone(item.id)} icon={<Check className="size-5" />} label={checked ? "Experienced · undo" : "Mark as experienced"} />
        {item.url && (
          <a href={item.url} target="_blank" rel="noopener noreferrer" aria-label="Learn more"
            className="pointer-events-auto flex size-14 items-center justify-center rounded-full bg-white/15 text-white backdrop-blur-md">
            <ExternalLink className="size-5" />
          </a>
        )}
      </BottomBar>
    </Sheet>
  );
}

export function MissingDetail({ variant }: { variant: DetailVariant }) {
  return (
    <Sheet variant={variant} image={null}>
      <Toolbar variant={variant} title="Event" />
      <div className="flex flex-1 flex-col items-center justify-center gap-2 px-8 py-24 text-center">
        <span className="text-[20px] font-semibold text-white">This event is no longer listed</span>
        <span className="text-white/60">It may have ended or been taken off its calendar.</span>
        <Link href="/events" className="mt-4 rounded-full bg-gold px-5 py-2.5 font-semibold text-ink">See what’s on</Link>
      </div>
    </Sheet>
  );
}

export { initials };
