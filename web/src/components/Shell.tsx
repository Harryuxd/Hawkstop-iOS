"use client";

import { usePathname } from "next/navigation";
import { AppStateProvider, useApp } from "./AppState";
import { DetailPane } from "./DetailPane";
import { BottomTabs, TopBar } from "./TopBar";
import type { WebFeed } from "@/lib/types";

/** The app's purple header, then the list beside its always-open detail pane. The event page stands alone. */
export function Shell({ feed, children }: { feed: WebFeed; children: React.ReactNode }) {
  const pathname = usePathname();
  const fullPage = pathname.startsWith("/event/");
  return (
    <AppStateProvider feed={feed}>
      {fullPage ? children : (
        <>
          <TopBar />
          <Split>{children}</Split>
          <BottomTabs />
        </>
      )}
    </AppStateProvider>
  );
}

/** The list alone, or the list with the chosen item beside it. */
function Split({ children }: { children: React.ReactNode }) {
  const { selection } = useApp();
  return (
    <main className={`relative mx-auto -mt-6 grid max-w-[1440px] gap-6 px-5 pb-28 md:px-8 md:pb-12 ${selection ? "lg:grid-cols-[minmax(0,1fr)_420px] xl:grid-cols-[minmax(0,1fr)_470px]" : ""}`}>
      <section className="min-w-0">{children}</section>
      <DetailPane />
    </main>
  );
}
