import type { Metadata } from "next";
import { CampusProfile } from "@/components/views/ProfileViews";
import { campusFromSlug, campusSummary } from "@/lib/pages";

export async function generateMetadata({ params }: { params: Promise<{ slug: string }> }): Promise<Metadata> {
  const name = campusFromSlug((await params).slug);
  return name ? { title: `Laurier ${name}`, description: campusSummary(name) } : { title: "Campus" };
}

export default async function Page({ params }: { params: Promise<{ slug: string }> }) {
  return <CampusProfile slug={(await params).slug} />;
}
