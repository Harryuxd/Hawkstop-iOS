"use client";

import { createContext, useCallback, useContext, useEffect, useMemo, useState } from "react";
import { usePathname, useRouter, useSearchParams } from "next/navigation";
import type { Campus, WebEvent, WebFeed } from "@/lib/types";

type Selection = { kind: "event"; id: string } | { kind: "bucket"; id: number } | null;

type AppState = {
  feed: WebFeed;
  /** Events on the chosen campus that match the search, soonest first. */
  events: WebEvent[];
  byId: Map<string, WebEvent>;
  campus: Campus;
  setCampus: (campus: Campus) => void;
  query: string;
  setQuery: (query: string) => void;
  /** What the URL asks the pane to show (`?event=` or `?item=`). */
  selection: Selection;
  /** What each view would show beside its list when nothing is chosen. */
  fallback: Selection;
  setFallback: (selection: Selection) => void;
  openEvent: (id: string) => void;
  openBucket: (id: number) => void;
  closeDetail: () => void;
  done: Set<number>;
  toggleDone: (id: number) => void;
  /** Bookmarked events, kept in this browser like the app's saves. */
  saved: Set<string>;
  toggleSaved: (id: string) => void;
  toast: (message: string) => void;
};

const Context = createContext<AppState | null>(null);
const CAMPUS_KEY = "hawkstop.campus";
const BUCKET_KEY = "hawkstop.bucket.done";
const SAVED_KEY = "hawkstop.saved";

export function useApp(): AppState {
  const value = useContext(Context);
  if (!value) throw new Error("useApp needs AppStateProvider");
  return value;
}

export function AppStateProvider({ feed, children }: { feed: WebFeed; children: React.ReactNode }) {
  const router = useRouter();
  const pathname = usePathname();
  const params = useSearchParams();
  const [campus, setCampusState] = useState<Campus>("All");
  const [query, setQuery] = useState("");
  const [fallback, setFallback] = useState<Selection>(null);
  const [done, setDone] = useState<Set<number>>(() => new Set());
  const [message, setMessage] = useState<string | null>(null);
  const [saved, setSaved] = useState<Set<string>>(() => new Set());

  useEffect(() => {
    const stored = localStorage.getItem(CAMPUS_KEY);
    if (stored === "Waterloo" || stored === "Brantford") setCampusState(stored);
    try {
      const ids = JSON.parse(localStorage.getItem(BUCKET_KEY) ?? "[]");
      if (Array.isArray(ids)) setDone(new Set(ids.filter(Number.isInteger)));
      const savedIds = JSON.parse(localStorage.getItem(SAVED_KEY) ?? "[]");
      if (Array.isArray(savedIds)) setSaved(new Set(savedIds.filter((id) => typeof id === "string")));
    } catch {}
  }, []);

  const setCampus = useCallback((value: Campus) => {
    setCampusState(value);
    localStorage.setItem(CAMPUS_KEY, value);
  }, []);

  const toggleDone = useCallback((id: number) => {
    setDone((current) => {
      const next = new Set(current);
      if (next.has(id)) next.delete(id); else next.add(id);
      localStorage.setItem(BUCKET_KEY, JSON.stringify([...next]));
      return next;
    });
  }, []);

  const toggleSaved = useCallback((id: string) => {
    setSaved((current) => {
      const next = new Set(current);
      if (next.has(id)) next.delete(id); else next.add(id);
      localStorage.setItem(SAVED_KEY, JSON.stringify([...next]));
      return next;
    });
  }, []);

  const byId = useMemo(() => new Map(feed.events.map((event) => [event.id, event])), [feed]);

  const events = useMemo(() => {
    const words = query.trim().toLowerCase().split(/\s+/).filter(Boolean);
    return feed.events.filter((event) => {
      if (campus !== "All" && event.campus && !event.campus.toLowerCase().includes(campus.toLowerCase())) return false;
      if (words.length === 0) return true;
      const haystack = `${event.title} ${event.organizer} ${event.place} ${event.topics.join(" ")} ${event.sport ?? ""} ${event.opponent ?? ""}`.toLowerCase();
      return words.every((word) => haystack.includes(word));
    });
  }, [feed, campus, query]);

  const eventParam = params.get("event");
  const itemParam = Number(params.get("item"));
  const selection: Selection = eventParam ? { kind: "event", id: eventParam }
    : Number.isInteger(itemParam) && itemParam > 0 ? { kind: "bucket", id: itemParam } : null;

  const open = useCallback((key: string, value: string) => {
    const next = new URLSearchParams();
    next.set(key, value);
    router.push(`${pathname}?${next.toString()}`, { scroll: false });
  }, [pathname, router]);

  const closeDetail = useCallback(() => router.push(pathname, { scroll: false }), [pathname, router]);
  // Beside the list on a wide screen (clicking the open one again closes it); on a phone, the full event page.
  const openEvent = useCallback((id: string) => {
    if (window.matchMedia("(max-width: 1023px)").matches) router.push(`/event/${encodeURIComponent(id)}`);
    else if (eventParam === id) closeDetail();
    else open("event", id);
  }, [open, router, eventParam, closeDetail]);
  const openBucket = useCallback((id: number) => (itemParam === id ? closeDetail() : open("item", String(id))), [open, itemParam, closeDetail]);

  const toast = useCallback((text: string) => {
    setMessage(text);
    window.setTimeout(() => setMessage((current) => (current === text ? null : current)), 2200);
  }, []);

  const value = useMemo<AppState>(() => ({
    feed, events, byId, campus, setCampus, query, setQuery, selection, fallback, setFallback,
    openEvent, openBucket, closeDetail, done, toggleDone, saved, toggleSaved, toast,
  }), [feed, events, byId, campus, setCampus, query, selection?.kind, selection?.id, fallback, openEvent, openBucket, closeDetail, done, toggleDone, saved, toggleSaved, toast]); // eslint-disable-line react-hooks/exhaustive-deps

  return (
    <Context.Provider value={value}>
      {children}
      <div role="status" aria-live="polite"
        className={`pointer-events-none fixed bottom-6 left-1/2 z-50 -translate-x-1/2 rounded-full bg-ink px-4 py-2.5 text-sm font-semibold text-white shadow-lg transition-all duration-200 ${message ? "translate-y-0 opacity-100" : "translate-y-3 opacity-0"}`}>
        {message}
      </div>
    </Context.Provider>
  );
}
