/** Mirrors `WebEvent` in Backend/notify-worker/src/web.ts. */
export type Source = "su" | "laurier" | "athletics";

export type WebEvent = {
  id: string;
  source: Source;
  title: string;
  /** Seconds since the epoch. */
  start: number;
  end: number | null;
  allDay: boolean;
  place: string;
  campus: string;
  organizer: string;
  organizerLogo: string | null;
  image: string | null;
  price: string;
  description: string;
  topics: string[];
  url: string;
  sport?: string;
  opponent?: string;
  home?: boolean;
  result?: { outcome: string; us: string; them: string; note: string } | null;
};

export type WebFeed = { generatedAt: number; sources: Record<Source, boolean>; events: WebEvent[] };

/** What the Worker adds for a Students' Union event when its pane opens. */
export type RubricDetail = {
  id: string;
  description: string;
  place: string;
  end: number | null;
  hosts: string[];
  status: string;
  url: string;
  location: { lat: number; lng: number } | null;
};

export type BucketItem = {
  id: number;
  title: string;
  description: string;
  year: 1 | 2 | 3 | 4;
  campus: "All" | "Waterloo" | "Brantford";
  category: string;
  points: number;
  tips: string | null;
  url: string | null;
  /** The app's photo for the item (public/bucket/<photo>.jpg), with the stand-in it shows on the Brantford campus. */
  photo: string;
  photoBrantford: string;
  credit: string;
};

export type Campus = "All" | "Waterloo" | "Brantford";
