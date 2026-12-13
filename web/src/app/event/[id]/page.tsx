import type { Metadata } from "next";
import { EventPage } from "@/components/EventPage";
import { getFeed } from "@/lib/feed";
import { longDay } from "@/lib/format";

export async function generateMetadata({ params }: { params: Promise<{ id: string }> }): Promise<Metadata> {
  const { id } = await params;
  const event = (await getFeed()).events.find((candidate) => candidate.id === decodeURIComponent(id));
  if (!event) return { title: "Event" };
  const description = `${longDay(event.start)} · ${event.place || event.campus} · ${event.organizer}`;
  return {
    title: event.title,
    description,
    openGraph: { title: event.title, description, images: event.image ? [event.image] : undefined },
  };
}

export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  return <EventPage id={decodeURIComponent(id)} />;
}
