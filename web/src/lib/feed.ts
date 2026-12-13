import "server-only";
import { connection } from "next/server";
import type { WebFeed } from "./types";

const API = process.env.HAWKSTOP_API ?? "https://api.wluhawkstop.ca";
const STOCK = /\/assets\/img\/patterns\//;
const EMPTY: WebFeed = { generatedAt: 0, sources: { su: false, laurier: false, athletics: false }, events: [] };

/** The merged Laurier feed. The Worker keeps it in KV and refreshes it every 15 minutes, so this is one fast read. */
export async function getFeed(): Promise<WebFeed> {
  await connection();
  try {
    const response = await fetch(`${API}/v1/web/feed`, { cache: "no-store", headers: { accept: "application/json" } });
    if (!response.ok) throw new Error(`feed ${response.status}`);
    const feed = (await response.json()) as WebFeed;
    if (!Array.isArray(feed?.events)) return EMPTY;
    // Rubric's stock patterns aren't posters; the app shows its own placeholder for those (the Worker drops them too,
    // but a feed cached before that change can still carry them).
    for (const event of feed.events) if (event.image && STOCK.test(event.image)) event.image = null;
    return feed;
  } catch (error) {
    console.error(`Hawkstop feed failed: ${error}`);
    return EMPTY;
  }
}
