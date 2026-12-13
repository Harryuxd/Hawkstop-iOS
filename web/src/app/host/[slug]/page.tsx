import type { Metadata } from "next";
import { HostProfile } from "@/components/views/ProfileViews";
import { getFeed } from "@/lib/feed";
import { slugify } from "@/lib/pages";

export async function generateMetadata({ params }: { params: Promise<{ slug: string }> }): Promise<Metadata> {
  const { slug } = await params;
  const event = (await getFeed()).events.find((candidate) => candidate.organizer && slugify(candidate.organizer) === slug);
  return event ? { title: event.organizer, description: `Upcoming events from ${event.organizer} on Hawkstop.` } : { title: "Organizer" };
}

export default async function Page({ params }: { params: Promise<{ slug: string }> }) {
  return <HostProfile slug={(await params).slug} />;
}
