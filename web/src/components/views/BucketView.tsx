"use client";

import { useEffect, useMemo, useState } from "react";
import { BookOpen, Check, Circle, Flag, PersonStanding, Search, Users, Utensils, type LucideIcon } from "lucide-react";
import { useApp } from "../AppState";
import { BUCKET } from "../EventDetail";
import { CampusPicker } from "../TopBar";
import { Input } from "@/components/ui/input";
import { cn } from "@/lib/utils";
import type { BucketItem } from "@/lib/types";

/** The app's bucket categories (BucketSheetView.faIcon) with their tints. */
const CATEGORIES: { name: string; icon: LucideIcon; color: string }[] = [
  { name: "Athletics", icon: PersonStanding, color: "#EE2737" },
  { name: "Social & Fun", icon: Users, color: "#0082E0" },
  { name: "Academics", icon: BookOpen, color: "#A05EB5" },
  { name: "Food & Drink", icon: Utensils, color: "#E87722" },
  { name: "Milestone", icon: Flag, color: "#8F993E" },
];

type Show = "all" | "todo" | "done";

/** The app's Bucket tab: progress on purple, then "Campus experiences" as photo cards by category. */
export function BucketView() {
  const { campus, done, selection, setFallback } = useApp();
  const [show, setShow] = useState<Show>("all");
  const [category, setCategory] = useState<string | null>(null);
  const [search, setSearch] = useState("");

  const onCampus = useMemo(() => BUCKET.filter((item) => campus === "All" || item.campus === "All" || item.campus === campus), [campus]);
  const words = search.trim().toLowerCase().split(/\s+/).filter(Boolean);
  const list = onCampus.filter((item) =>
    (category === null || item.category === category)
    && (show === "all" || (show === "done") === done.has(item.id))
    && words.every((word) => `${item.title} ${item.description}`.toLowerCase().includes(word)));
  const completed = onCampus.filter((item) => done.has(item.id)).length;
  const points = onCampus.filter((item) => done.has(item.id)).reduce((sum, item) => sum + item.points, 0);

  useEffect(() => { setFallback(list[0] ? { kind: "bucket", id: list[0].id } : null); }, [list[0]?.id, setFallback]); // eslint-disable-line react-hooks/exhaustive-deps
  const selected = selection?.kind === "bucket" ? selection.id : undefined;

  return (
    <>
      <section className="rounded-[28px] bg-laurier px-5 pt-4 pb-10 text-white shadow-card">
        <div className="flex items-center justify-between gap-3">
          <div className="flex items-center gap-3">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src={`/brand/campus-${campus === "Brantford" ? "brantford" : "waterloo"}.jpg`} alt="" className="size-14 rounded-[14px] object-cover" />
            <div>
              <CampusPicker className="-ml-2" />
            </div>
          </div>
          <span className="rounded-full bg-white/12 px-4 py-2 text-[15px] font-semibold">{points} pts</span>
        </div>
        <p className="mt-4 text-[17px] font-semibold">{completed} of {onCampus.length} experienced</p>
        <div className="mt-2.5 h-[18px] rounded-full bg-white/15 p-[3px]">
          <div className="h-full min-w-3 rounded-full bg-gold transition-all" style={{ width: `${(completed / Math.max(onCampus.length, 1)) * 100}%` }} />
        </div>
      </section>

      <section className="-mt-6 rounded-[28px] bg-card px-4 pt-6 pb-6 shadow-card md:px-6">
        <h2 className="mb-4 text-center text-[24px] font-medium text-ink">Campus experiences</h2>
        <label className="relative block">
          <Search className="pointer-events-none absolute top-1/2 left-4 size-5 -translate-y-1/2 text-meta" />
          <Input value={search} onChange={(e) => setSearch(e.target.value)} placeholder="Search Laurier experiences"
            className="h-12 rounded-[14px] pl-12 text-[16px] md:text-[16px]" />
        </label>
        <div className="-mx-4 mt-3 flex gap-2.5 overflow-x-auto px-4 pb-1 scrollbar-none md:-mx-6 md:px-6">
          {(["todo", "done"] as const).map((value) => (
            <Chip key={value} on={show === value} onClick={() => setShow(show === value ? "all" : value)}>{value === "todo" ? "To Do" : "Done"}</Chip>
          ))}
          {CATEGORIES.map(({ name, icon: Icon, color }) => (
            <Chip key={name} on={category === name} onClick={() => setCategory(category === name ? null : name)}>
              <Icon className="size-[17px]" style={{ color: category === name ? "#fff" : color }} strokeWidth={2.2} />{name}
            </Chip>
          ))}
        </div>

        {list.length === 0 ? <p className="py-16 text-center text-meta">Nothing here. Try another filter.</p> : CATEGORIES.map(({ name }) => {
          const items = list.filter((item) => item.category === name);
          if (items.length === 0) return null;
          const total = onCampus.filter((item) => item.category === name);
          return (
            <section key={name} className="mt-7">
              <div className="mb-3 flex items-center justify-between">
                <h3 className="text-[22px] font-semibold text-ink">{name}</h3>
                <span className="rounded-full bg-muted px-3 py-1 text-[15px] font-semibold text-meta">
                  {total.filter((item) => done.has(item.id)).length}/{total.length}
                </span>
              </div>
              <div className="grid grid-cols-2 gap-3">
                {items.map((item, index) => <ExperienceCard key={item.id} item={item} large={index === 0} active={item.id === selected} />)}
              </div>
            </section>
          );
        })}
      </section>
    </>
  );
}

function Chip({ on, onClick, children }: { on: boolean; onClick: () => void; children: React.ReactNode }) {
  return (
    <button type="button" aria-pressed={on} onClick={onClick}
      className={cn("flex h-[37px] shrink-0 items-center gap-2 rounded-full border px-4 text-[15px] font-medium transition",
        on ? "border-ink bg-ink text-white" : "border-border bg-white text-ink hover:bg-muted")}>
      {children}
    </button>
  );
}

/** A photo card from the app's bucket list: points in the corner, then category, title and (on the big one) the description. */
function ExperienceCard({ item, large, active }: { item: BucketItem; large: boolean; active: boolean }) {
  const { campus, done, toggleDone, openBucket, toast } = useApp();
  const checked = done.has(item.id);
  const photo = `/bucket/${campus === "Brantford" ? item.photoBrantford : item.photo}.jpg`;
  return (
    <div className={cn("relative", large && "col-span-2")}>
      <button type="button" onClick={() => openBucket(item.id)} aria-current={active || undefined}
        className={cn("relative block w-full overflow-hidden rounded-[24px] text-left outline-none focus-visible:ring-3 focus-visible:ring-ring/50",
          large ? "h-[340px] md:h-[400px]" : "h-[260px]", active && "ring-3 ring-laurier-light ring-offset-2")}>
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src={photo} alt="" loading="lazy" className={cn("absolute inset-0 size-full object-cover transition", checked && "grayscale-[0.6]")} />
        <span className="absolute inset-0 bg-linear-to-t from-black/80 via-black/25 to-transparent" />
        <span className="absolute inset-x-0 bottom-0 flex flex-col gap-1 p-4 md:p-5">
          <span className="text-[15px] text-white/85">{item.category}</span>
          <span className={cn("font-bold text-white", large ? "text-[30px] leading-tight" : "line-clamp-3 text-[18px] leading-snug")}>{item.title}</span>
          {large && <span className="line-clamp-2 text-[16px] text-white/85">{item.description}</span>}
        </span>
      </button>
      <button type="button" role="checkbox" aria-checked={checked} aria-label={`Mark “${item.title}” experienced`}
        onClick={() => { toggleDone(item.id); toast(checked ? "Marked as not done" : `+${item.points} pts · experienced`); }}
        className={cn("absolute top-3 right-3 flex h-9 items-center gap-1.5 rounded-full border-[1.5px] px-3 text-[15px] font-bold backdrop-blur-sm transition",
          checked ? "border-gold bg-gold text-ink" : "border-white/80 bg-black/20 text-white hover:bg-black/35")}>
        {checked ? <Check className="size-4" strokeWidth={3} /> : <Circle className="size-3.5" strokeWidth={2.5} />}
        {item.points} pts
      </button>
    </div>
  );
}
