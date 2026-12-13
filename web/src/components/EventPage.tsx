"use client";

import Link from "next/link";
import { useEffect, useMemo, useState } from "react";
import { CalendarDays, CalendarPlus, ChevronRight, Info, MapPin, Navigation, Share, Ticket, Trophy, Video } from "lucide-react";
import { useApp } from "./AppState";
import { BottomTabs, TopBar } from "./TopBar";
import { Bookmark } from "./EventCards";
import { CATEGORY_ICON, EventPoster, HostLogo } from "./Poster";
import { AboutCard, Backdrop, Fact, PrimaryAction, QuickAction, SOURCE_SITE, Tag, campusLine, downloadICS, rubricDetail, useShare } from "./EventDetail";
import { cn } from "@/lib/utils";
import { branchHref, hostHref } from "@/lib/pages";
import { SOURCE_LABEL, categoryOf, isPast, longDay, mapsLink, rowTime, timeRange } from "@/lib/format";
import type { RubricDetail, Source, WebEvent } from "@/lib/types";

/** Each campus branch's mark, small, for the "Featured in" pill. */
function BranchMark({ source, className }: { source: Source; className?: string }) {
  return (
    <span className={cn("flex shrink-0 items-center justify-center overflow-hidden", source === "su" ? "bg-su" : "bg-laurier", className)}>
      {source === "su" ? (
        // eslint-disable-next-line @next/next/no-img-element
        <img src="/brand/su-poster.svg" alt="" className="w-[88%]" />
      ) : source === "laurier" ? (
        <span className="size-[62%] bg-gold" style={{ mask: "url(/brand/laurier-leaf.png) center / contain no-repeat" }} />
      ) : (
        // eslint-disable-next-line @next/next/no-img-element
        <img src="/brand/laurier-hawk.svg" alt="" className="w-[78%]" />
      )}
    </span>
  );
}

const BRANCH_PAGE: Record<Source, string> = { su: "Students’ Union Events", laurier: "Laurier Events", athletics: "Golden Hawks Athletics" };

/** The app's event sheet on a wide screen: same dark poster backdrop and parts, arranged in two columns (poster and hosts left, details right). */
export function EventPage({ id }: { id: string }) {
  const { byId, events } = useApp();
  const event = byId.get(id);
  const [extra, setExtra] = useState<RubricDetail | null>(null);
  const [loading, setLoading] = useState(event?.source === "su");

  useEffect(() => {
    let live = true;
    setExtra(null);
    if (!event || event.source !== "su") { setLoading(false); return; }
    setLoading(true);
    rubricDetail(event.id).then((value) => { if (live) { setExtra(value); setLoading(false); } });
    return () => { live = false; };
  }, [event]);

  const merged = useMemo<WebEvent | undefined>(() => event && ({
    ...event,
    place: extra?.place || event.place,
    end: extra?.end && extra.end > event.start ? extra.end : event.end,
    description: extra?.description || event.description,
    url: extra?.url || event.url,
  }), [event, extra]);

  return (
    <div className="relative min-h-dvh text-white">
      {/* The app's sheet: the poster blurred behind everything, darkened. */}
      <Backdrop image={event?.image ?? null} variant="page" source={event?.source} />
      <TopBar curve={false} clear />
      {event && merged ? <Content event={event} merged={merged} loading={loading} hosts={extra?.hosts} status={extra?.status} events={events} /> : <Missing />}
      <BottomTabs />
    </div>
  );
}

function Content({ event, merged, loading, hosts, status, events }: {
  event: WebEvent; merged: WebEvent; loading: boolean; hosts?: string[]; status?: string; events: WebEvent[];
}) {
  const share = useShare(event);
  const category = categoryOf(event);
  const CategoryIcon = CATEGORY_ICON[category.id];
  const past = isPast(merged);
  const online = /online|virtual|zoom|teams/i.test(merged.place);
  const site = SOURCE_SITE[event.source];
  const free = /free/i.test(event.price);
  const paid = !!event.price && !free;
  const hostNames = hosts?.length ? hosts : [event.organizer];
  const more = events.filter((other) => other.id !== event.id && other.organizer === event.organizer && !isPast(other)).slice(0, 4);
  const notice = status && /sold out|closed|cancel|postpon|wait ?list|full/i.test(status) ? status : null;
  const zone = new Intl.DateTimeFormat("en-US", { timeZone: "America/Toronto", timeZoneName: "short" })
    .formatToParts(new Date(event.start * 1000)).find((part) => part.type === "timeZoneName")?.value;
  const game = event.source === "athletics";
  const action = past ? "View listing" : game ? "Open on Laurier Athletics" : event.source === "su" ? (paid ? `Get tickets · ${event.price}` : free ? "Register for free" : "Register") : `Open on ${site}`;

  const hostsBlock = (
    <section>
      <Label>Hosted by</Label>
      <ul className="flex flex-col gap-3">
        {hostNames.map((name, index) => (
          <li key={name}>
            <Link href={hostHref(index === 0 ? event.organizer : name)} className="group flex items-center gap-3">
              {index === 0 ? <HostLogo event={event} className="size-[30px]" />
                : <span className="flex size-[30px] items-center justify-center rounded-full bg-white/15 text-[13px] font-semibold text-white">{name.slice(0, 1)}</span>}
              <span className="truncate text-[16px] text-white/85 group-hover:text-white group-hover:underline">{name}</span>
            </Link>
          </li>
        ))}
      </ul>
    </section>
  );

  const tags = (
    <div className="flex flex-wrap gap-2">
      <Tag icon={<CategoryIcon className="size-4" />} label={category.title} />
      {event.topics.filter((topic) => topic.toLowerCase() !== category.title.toLowerCase()).slice(0, 4).map((topic) => <Tag key={topic} label={topic} />)}
      {past && <Tag label="Ended" />}
    </div>
  );

  return (
    <main className="relative mx-auto max-w-[1040px] px-5 pt-6 pb-32 md:px-8 md:pt-12 md:pb-20">
      <div className="grid gap-8 md:grid-cols-[360px_minmax(0,1fr)] md:gap-12">
        {/* Left: the poster, hosts and tags. */}
        <aside className="flex flex-col gap-7 md:sticky md:top-[80px] md:self-start">
          <div className="overflow-hidden rounded-[24px] bg-black/20 shadow-2xl ring-1 ring-white/10">
            {event.image && !game ? (
              // eslint-disable-next-line @next/next/no-img-element
              <img src={event.image} alt={`Poster for ${event.title}`} referrerPolicy="no-referrer" className="block max-h-[520px] w-full object-contain" />
            ) : (
              <EventPoster event={event} className="aspect-square w-full" eager />
            )}
          </div>
          <div className="hidden flex-col gap-7 md:flex">
            {hostsBlock}
            <section><Label>Tags</Label>{tags}</section>
          </div>
        </aside>

        {/* Right: what, when, where, the action, then the details. */}
        <div className="flex min-w-0 flex-col gap-[26px]">
          <div className="flex flex-col gap-5">
            <Link href={branchHref(event.source)} className="inline-flex w-fit items-center gap-2 rounded-full bg-black/30 py-1 pr-2.5 pl-1 text-[14px] text-white/70 ring-1 ring-white/15 backdrop-blur-md transition hover:bg-black/45">
              <BranchMark source={event.source} className="size-6 rounded-full" />
              <b className="font-semibold text-white">{BRANCH_PAGE[event.source]}</b>
              <ChevronRight className="size-4" />
            </Link>
            <h1 className="text-[32px] leading-[1.12] font-semibold tracking-[-0.01em] text-balance md:text-[44px]">{event.title}</h1>
            <Link href={hostHref(event.organizer)} className="flex items-center gap-3 md:hidden">
              <HostLogo event={event} className="size-[30px]" />
              <span className="min-w-0 truncate text-[16px] text-white/85">{hostNames.join(", ")}</span>
            </Link>
            <Fact icon={<CalendarDays className="size-[22px]" />} title={longDay(merged.start)}
              detail={`${timeRange(merged)}${merged.allDay || !zone ? "" : ` ${zone}`}`} />
            <Fact icon={online ? <Video className="size-[22px]" /> : <MapPin className="size-[22px]" />}
              title={merged.place || "Location to be announced"}
              detail={online ? "Online" : campusLine(merged)}
              href={merged.place && !online ? mapsLink(merged.place, event.campus) : undefined} />
          </div>

          {notice && <p className="rounded-[14px] bg-hawk-red/20 px-4 py-3 text-[15px] font-semibold">{notice}</p>}

          {/* The app's gold action and save button, inline on the page. */}
          <div className="flex gap-3">
            <PrimaryAction href={merged.url} icon={game ? <Trophy className="size-5" /> : <Ticket className="size-5" />} label={action} />
            <span className="flex size-14 shrink-0 items-center justify-center rounded-full bg-white/90 shadow-lg backdrop-blur-md [&_img]:h-5">
              <Bookmark event={event} tile={false} className="size-14" />
            </span>
          </div>

          <div className="flex gap-2.5">
            {!past && <QuickAction icon={<CalendarPlus className="size-5" />} label="Add to calendar" onClick={() => downloadICS(merged, merged.description)} />}
            {merged.place && !online && <QuickAction icon={<Navigation className="size-5" />} label="Directions" href={mapsLink(merged.place, event.campus)} />}
            <QuickAction icon={<Share className="size-5" />} label="Share" onClick={share} />
          </div>

          <div className="md:hidden">{tags}</div>

          <AboutCard title="About Event" loading={loading}
            text={merged.description || (game ? `${event.sport}: Laurier ${event.home ? "hosts" : "visits"} ${event.opponent}.` : `${event.organizer} hasn’t added a description. Open the listing on ${site} for details.`)} />

          <div className="md:hidden">{hostsBlock}</div>

          {more.length > 0 && (
            <section>
              <h2 className="mb-2 text-[17px] font-semibold">More from {event.organizer}</h2>
              <div className="flex flex-col gap-1">
                {more.map((other) => (
                  <Link key={other.id} href={`/event/${encodeURIComponent(other.id)}`}
                    className="flex items-center gap-3 rounded-[16px] p-2 transition hover:bg-white/[0.06]">
                    <EventPoster event={other} className="size-14 shrink-0 rounded-[18px]" />
                    <span className="min-w-0">
                      <span className="block truncate text-[15.5px] font-semibold">{other.title}</span>
                      <span className="block truncate text-[13px] text-white/60">{rowTime(other)}</span>
                    </span>
                  </Link>
                ))}
              </div>
            </section>
          )}

          <p className="flex items-start gap-2 text-[13px] text-white/55">
            <Info className="mt-0.5 size-3.5 shrink-0" />
            From {site} via {SOURCE_LABEL[event.source]}. Times and details can change; check the listing before you go.
          </p>
        </div>
      </div>
    </main>
  );
}

function Label({ children }: { children: React.ReactNode }) {
  return <h2 className="mb-3 border-b border-white/10 pb-2 text-[14px] font-semibold text-white/60">{children}</h2>;
}

function Missing() {
  return (
    <main className="mx-auto flex max-w-md flex-col items-center gap-2 px-6 py-28 text-center">
      <span className="text-[22px] font-semibold">This event is no longer listed</span>
      <span className="text-white/60">It may have ended or been taken off its calendar.</span>
      <Link href="/events" className="mt-4 rounded-full bg-gold px-5 py-2.5 font-bold text-ink">See what’s on</Link>
    </main>
  );
}
