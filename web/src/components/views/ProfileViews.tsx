"use client";

import Link from "next/link";
import { useMemo } from "react";
import { useApp } from "../AppState";
import { ProfilePage } from "../ProfilePage";
import { campusFromSlug, mainBranch, slugify } from "@/lib/pages";
import type { Source } from "@/lib/types";

function NotFound({ what }: { what: string }) {
  return (
    <div className="flex flex-col items-center gap-2 py-28 text-center">
      <span className="text-[22px] font-semibold text-ink">No {what} by that name</span>
      <span className="text-meta">It may have stopped posting events, or the link is wrong.</span>
      <Link href="/discover" className="mt-4 rounded-full bg-laurier px-5 py-2.5 font-semibold text-white">Back to Discover</Link>
    </div>
  );
}

export function CampusProfile({ slug }: { slug: string }) {
  const { feed } = useApp();
  const name = campusFromSlug(slug);
  const events = useMemo(() => feed.events.filter((event) => event.campus === name), [feed.events, name]);
  if (!name) return <NotFound what="campus" />;
  return <ProfilePage profile={{ kind: "campus", name }} events={events} />;
}

export function BranchProfile({ slug }: { slug: string }) {
  const { feed } = useApp();
  const source = (["su", "laurier", "athletics"] as Source[]).find((value) => value === slug);
  const events = useMemo(() => feed.events.filter((event) => event.source === source), [feed.events, source]);
  if (!source) return <NotFound what="campus branch" />;
  return <ProfilePage profile={{ kind: "branch", source }} events={events} />;
}

export function HostProfile({ slug }: { slug: string }) {
  const { feed } = useApp();
  const events = useMemo(() => feed.events.filter((event) => event.organizer && slugify(event.organizer) === slug), [feed.events, slug]);
  const sample = events.find((event) => event.organizerLogo) ?? events[0];
  if (!sample) return <NotFound what="organizer" />;
  return <ProfilePage profile={{ kind: "host", name: sample.organizer, branch: mainBranch(events), sample }} events={events} />;
}
