"use client";

import { useState } from "react";
import {
  Briefcase, Building2, Gamepad2, GraduationCap, HeartPulse, Laptop, Music, Palette, PersonStanding, Shield, Users,
  type LucideIcon,
} from "lucide-react";
import { cn } from "@/lib/utils";
import { initials } from "@/lib/format";
import type { WebEvent } from "@/lib/types";

/**
 * The app's `EventPoster`: the event's own image; a matchup for a Golden Hawks game; otherwise the
 * `PosterPlaceholder` — the Students’ Union logo on SU blue for its events, the gold Laurier leaf on purple for the rest.
 */
export function EventPoster({ event, className, eager = false, fit = "cover" }: {
  event: WebEvent; className?: string; eager?: boolean; fit?: "cover" | "contain";
}) {
  const [failed, setFailed] = useState(false);
  const image = event.source !== "athletics" && event.image && !failed ? event.image : null;
  return (
    <div className={cn("relative overflow-hidden", className)}>
      {image ? (
        // Posters come from many hosts (Rubric, events.wlu.ca, SIDEARM), so they load directly.
        // eslint-disable-next-line @next/next/no-img-element
        <img src={image} alt="" loading={eager ? "eager" : "lazy"} decoding="async" referrerPolicy="no-referrer"
          onError={() => setFailed(true)}
          className={cn("absolute inset-0 size-full", fit === "contain" ? "object-contain" : "object-cover")} />
      ) : event.source === "athletics" ? (
        <MatchupPoster event={event} />
      ) : (
        <PosterPlaceholder studentsUnion={event.source === "su"} />
      )}
    </div>
  );
}

export function PosterPlaceholder({ studentsUnion }: { studentsUnion: boolean }) {
  return (
    <div aria-hidden="true" className={cn("absolute inset-0 flex items-center justify-center @container",
      studentsUnion ? "bg-su" : "bg-laurier")}>
      {studentsUnion ? (
        // eslint-disable-next-line @next/next/no-img-element
        <img src="/brand/su-poster.svg" alt="" className="max-h-[84%] w-[84%] object-contain" />
      ) : (
        // The leaf is a template image; the app tints it Laurier gold.
        <span className="size-[52%] bg-gold" style={{ mask: "url(/brand/laurier-leaf.png) center / contain no-repeat" }} />
      )}
    </div>
  );
}

/** `AthleticsMatchupPoster`: Laurier vs the opponent on a purple-to-black wash. */
function MatchupPoster({ event }: { event: WebEvent }) {
  return (
    <div aria-hidden="true" className="@container absolute inset-0 flex flex-col items-center justify-center gap-[5cqmin] bg-linear-to-br from-laurier to-black">
      <div className="flex items-center gap-[8cqmin]">
        <TeamLogo src="/brand/laurier-hawk.svg" name="Laurier" className="size-[32cqmin]" bare />
        <span className="text-[12cqmin] font-bold text-white/70">vs</span>
        <TeamLogo src={event.image} name={event.opponent ?? ""} className="size-[32cqmin]" />
      </div>
      {event.sport && <span className="hidden px-3 text-center text-[clamp(11px,6cqmin,17px)] font-semibold text-white @[150px]:block">{event.sport}</span>}
    </div>
  );
}

/** `RemoteTeamLogo`: a club or team mark in a white circle, a shield when there is none. */
export function TeamLogo({ src, name, className, bare = false }: { src: string | null; name: string; className?: string; bare?: boolean }) {
  const [failed, setFailed] = useState(false);
  if (bare && src) {
    // eslint-disable-next-line @next/next/no-img-element
    return <img src={src} alt="" className={cn("object-contain", className)} />;
  }
  return (
    <span className={cn("flex shrink-0 items-center justify-center overflow-hidden rounded-full bg-white", className)}>
      {src && !failed
        // eslint-disable-next-line @next/next/no-img-element
        ? <img src={src} alt="" loading="lazy" referrerPolicy="no-referrer" onError={() => setFailed(true)} className="size-full object-contain p-[12%]" />
        : name ? <span className="text-[0.7em] font-bold text-meta">{initials(name)}</span>
          : <Shield className="size-1/2 fill-meta/30 text-meta/40" />}
    </span>
  );
}

/** `HostLogos`: the organizer's logo in a circle, or the Laurier leaf on gold for the university's own events. */
export function HostLogo({ event, className }: { event: WebEvent; className?: string }) {
  const [failed, setFailed] = useState(false);
  if (event.organizerLogo && !failed) {
    return (
      // eslint-disable-next-line @next/next/no-img-element
      <img src={event.organizerLogo} alt="" loading="lazy" referrerPolicy="no-referrer" onError={() => setFailed(true)}
        className={cn("shrink-0 rounded-full bg-white object-contain", className)} />
    );
  }
  return (
    <span aria-hidden="true" className={cn("flex shrink-0 items-center justify-center rounded-full",
      event.source === "su" ? "bg-su" : "bg-gold", className)}>
      {event.source === "su" ? (
        // eslint-disable-next-line @next/next/no-img-element
        <img src="/brand/su-poster.svg" alt="" className="w-[86%] object-contain" />
      ) : (
        // The leaf in Laurier purple, as the app draws it on gold.
        <span className="size-[62%] bg-laurier" style={{ mask: "url(/brand/laurier-leaf.png) center / contain no-repeat" }} />
      )}
    </span>
  );
}

export const CATEGORY_ICON: Record<string, LucideIcon> = {
  academic: GraduationCap, arts: Palette, athletics: PersonStanding, social: Users, workshops: Briefcase,
  hobbies: Gamepad2, campus: Building2, music: Music, technology: Laptop, wellness: HeartPulse,
};
