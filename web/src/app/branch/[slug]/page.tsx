import type { Metadata } from "next";
import { BranchProfile } from "@/components/views/ProfileViews";
import { BRANCHES } from "@/lib/pages";
import type { Source } from "@/lib/types";

export async function generateMetadata({ params }: { params: Promise<{ slug: string }> }): Promise<Metadata> {
  const branch = BRANCHES[(await params).slug as Source];
  return branch ? { title: branch.title, description: branch.summary } : { title: "Campus branch" };
}

export default async function Page({ params }: { params: Promise<{ slug: string }> }) {
  return <BranchProfile slug={(await params).slug} />;
}
