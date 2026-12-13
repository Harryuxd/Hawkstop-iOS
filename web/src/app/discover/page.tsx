import type { Metadata } from "next";
import { DiscoverView } from "@/components/views/DiscoverView";

export const metadata: Metadata = { title: "Discover" };

export default function Page() {
  return <DiscoverView />;
}
