"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { useEffect, useRef } from "react";
import { CalendarDays, ChevronDown, Compass, House, Search } from "lucide-react";
import { useApp } from "./AppState";
import { DropdownMenu, DropdownMenuContent, DropdownMenuRadioGroup, DropdownMenuRadioItem, DropdownMenuTrigger } from "@/components/ui/dropdown-menu";
import { cn } from "@/lib/utils";
import type { Campus } from "@/lib/types";

const TABS = [
  { href: "/events", label: "Events", icon: House },
  { href: "/discover", label: "Discover", icon: Compass },
  { href: "/calendar", label: "Calendar", icon: CalendarDays },
  { href: "/bucket", label: "Bucket", icon: null },
] as const;

const CAMPUS_LABEL: Record<Campus, string> = { All: "All campuses", Waterloo: "Waterloo", Brantford: "Brantford" };

function useSection() {
  const pathname = usePathname();
  const top = pathname === "/" ? "/events" : `/${pathname.split("/")[1]}`;
  // Campus, branch and organizer pages are reached from Discover.
  return ["/campus", "/branch", "/host"].includes(top) ? "/discover" : top;
}

/** The campus switcher from the app's header: "Current Campus" over the campus name. */
export function CampusPicker({ className }: { className?: string }) {
  const { campus, setCampus } = useApp();
  return (
    <DropdownMenu>
      <DropdownMenuTrigger className={cn("flex flex-col items-start rounded-xl px-2 py-1 text-left leading-tight outline-none hover:bg-white/10 focus-visible:ring-2 focus-visible:ring-white/50", className)}>
        <span className="flex items-center gap-1 text-[13px] font-semibold text-white/70">Current Campus <ChevronDown className="size-3.5" /></span>
        <span className="text-[15px] font-semibold text-white">{CAMPUS_LABEL[campus]}</span>
      </DropdownMenuTrigger>
      <DropdownMenuContent align="end" className="min-w-44">
        <DropdownMenuRadioGroup value={campus} onValueChange={(value) => setCampus(value as Campus)}>
          {(Object.keys(CAMPUS_LABEL) as Campus[]).map((name) => (
            <DropdownMenuRadioItem key={name} value={name}>{CAMPUS_LABEL[name]}</DropdownMenuRadioItem>
          ))}
        </DropdownMenuRadioGroup>
      </DropdownMenuContent>
    </DropdownMenu>
  );
}

/** `curve` adds the purple skirt under the bar; `clear` drops the purple so the page behind shows through (event pages). */
export function TopBar({ curve = true, clear = false }: { curve?: boolean; clear?: boolean }) {
  const section = useSection();
  const { query, setQuery } = useApp();
  const input = useRef<HTMLInputElement>(null);

  useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      const target = event.target as HTMLElement;
      if (event.key === "/" && !/INPUT|TEXTAREA/.test(target.tagName)) { event.preventDefault(); input.current?.focus(); }
      if (event.key === "Escape" && target === input.current) { setQuery(""); input.current?.blur(); }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [setQuery]);

  return (
    <>
      <header className={cn("sticky top-0 z-40", clear ? "bg-black/20 backdrop-blur-xl" : "bg-laurier")}>
        <div className="mx-auto flex h-14 max-w-[1440px] items-center gap-4 px-5 md:px-8">
          <Link href="/events" aria-label="Hawkstop, Laurier events" className="flex shrink-0 items-center gap-2.5">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            {/* The app icon; scaled a touch inside its rounded mask so the artwork's gold edge doesn't show. */}
            <span className="block size-9 overflow-hidden rounded-[10px] shadow-sm ring-1 ring-white/20">
              <img src="/brand/app-icon.png" alt="" className="size-full scale-[1.06] object-cover" />
            </span>
          </Link>
          <nav aria-label="Sections" className="ml-4 hidden gap-1 md:flex">
            {TABS.map((tab) => (
              <Link key={tab.href} href={tab.href} aria-current={section === tab.href ? "page" : undefined}
                className={cn("rounded-full px-3.5 py-2 text-[15px] font-semibold transition",
                  section === tab.href ? "bg-white text-laurier" : "text-white/75 hover:bg-white/10 hover:text-white")}>
                {tab.label}
              </Link>
            ))}
          </nav>
          <label className="ml-auto flex h-10 min-w-0 flex-1 items-center gap-3 rounded-full bg-white/12 px-4 text-white md:max-w-[340px] focus-within:bg-white/20">
            <Search className="size-[18px] shrink-0" strokeWidth={2.5} />
            <input ref={input} type="search" value={query} onChange={(e) => setQuery(e.target.value)}
              placeholder="Search events, clubs, venues" autoComplete="off" aria-label="Search events"
              className="min-w-0 flex-1 bg-transparent text-[16px] text-white outline-none placeholder:text-white/60" />
            <kbd className="hidden rounded-md bg-white/15 px-1.5 text-xs text-white/70 lg:block">/</kbd>
          </label>
          <CampusPicker className="hidden sm:flex" />
        </div>
      </header>
      {/* The header's curved lower edge; each page's first row sits over it. */}
      {curve && <div aria-hidden="true" className="h-10 rounded-b-[32px] bg-laurier" />}
    </>
  );
}

/** The app's tab bar, for phones. */
export function BottomTabs() {
  const section = useSection();
  return (
    <nav aria-label="Sections" className="fixed inset-x-0 bottom-0 z-40 flex border-t border-white/10 bg-black/95 pb-[env(safe-area-inset-bottom)] backdrop-blur md:hidden">
      {TABS.map((tab) => {
        const on = section === tab.href;
        const Icon = tab.icon;
        return (
          <Link key={tab.href} href={tab.href} aria-current={on ? "page" : undefined}
            className={cn("flex flex-1 flex-col items-center gap-1 pt-2.5 pb-2 text-[11px] font-semibold", on ? "text-white" : "text-white/45")}>
            {Icon ? <Icon className="size-6" fill={on ? "currentColor" : "none"} strokeWidth={on ? 1.5 : 2} />
              : (
                <span className={cn("size-6 bg-current")} style={{ mask: "url(/brand/bucket.png) center / contain no-repeat" }} />
              )}
            {tab.label}
          </Link>
        );
      })}
    </nav>
  );
}
