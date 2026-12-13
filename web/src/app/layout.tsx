import type { Metadata, Viewport } from "next";
import localFont from "next/font/local";
import { Suspense } from "react";
import { Shell } from "@/components/Shell";
import { getFeed } from "@/lib/feed";
import "./globals.css";

/** The app's face (BrandFont.swift): Allo in the four weights it uses. */
const allo = localFont({
  src: [
    { path: "../fonts/Allo-Regular.woff2", weight: "400", style: "normal" },
    { path: "../fonts/Allo-Medium.ttf", weight: "500", style: "normal" },
    { path: "../fonts/Allo-SemiBold.ttf", weight: "600", style: "normal" },
    { path: "../fonts/Allo-Bold.woff2", weight: "700", style: "normal" },
  ],
  variable: "--font-allo",
  display: "swap",
});

export const metadata: Metadata = {
  metadataBase: new URL("https://wluhawkstop.ca"),
  title: { default: "Hawkstop · Laurier events", template: "%s · Hawkstop" },
  description: "Every Laurier event in one place: Students’ Union clubs, university events and Golden Hawks games, for Waterloo and Brantford.",
  openGraph: {
    type: "website",
    siteName: "Hawkstop",
    title: "Hawkstop · Laurier events",
    description: "Clubs, campus events and Golden Hawks games at Laurier, in one place.",
  },
};

export const viewport: Viewport = { themeColor: "#330072", colorScheme: "light", viewportFit: "cover" };

export default async function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="en" className={allo.variable}>
      <body className="min-h-dvh bg-background font-sans text-foreground">
        <Suspense fallback={<Loading />}>
          <Feed>{children}</Feed>
        </Suspense>
      </body>
    </html>
  );
}

function Loading() {
  return (
    <div className="flex min-h-dvh items-center justify-center bg-laurier" aria-label="Loading">
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src="/brand/laurier-hawk.svg" alt="" className="h-14 w-auto animate-pulse" />
    </div>
  );
}

async function Feed({ children }: { children: React.ReactNode }) {
  const feed = await getFeed();
  return <Shell feed={feed}>{children}</Shell>;
}
