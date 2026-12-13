import type { Metadata } from "next";
import { BucketView } from "@/components/views/BucketView";

export const metadata: Metadata = { title: "Bucket list" };

export default function Page() {
  return <BucketView />;
}
