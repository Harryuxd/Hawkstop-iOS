"use client";

import { useEffect, useRef } from "react";
import { useApp } from "./AppState";
import { BUCKET, BucketDetail, EventDetail, MissingDetail } from "./EventDetail";

/** The pane beside the list on a wide screen, open only while an event or bucket item is chosen. */
export function DetailPane() {
  const { selection, byId } = useApp();
  const shown = selection;
  const scroller = useRef<HTMLDivElement>(null);
  const key = shown ? `${shown.kind}:${shown.id}` : "none";

  useEffect(() => { scroller.current?.scrollTo({ top: 0 }); }, [key]);

  let content: React.ReactNode = null;
  if (shown?.kind === "bucket") {
    const item = BUCKET.find((candidate) => candidate.id === shown.id);
    content = item ? <BucketDetail key={key} item={item} variant="pane" /> : <MissingDetail variant="pane" />;
  } else if (shown) {
    const event = byId.get(shown.id);
    content = event ? <EventDetail key={key} event={event} variant="pane" /> : <MissingDetail variant="pane" />;
  }

  if (!content) return null;
  return (
    <aside aria-label="Details"
      className="animate-in fade-in slide-in-from-right-4 fixed inset-0 z-50 overflow-hidden bg-night lg:sticky lg:top-[72px] lg:z-auto lg:h-[calc(100dvh-88px)] lg:rounded-[28px] lg:shadow-card">
      <div ref={scroller} className="relative h-full overflow-y-auto overscroll-contain scrollbar-none">
        {content}
      </div>
    </aside>
  );
}
