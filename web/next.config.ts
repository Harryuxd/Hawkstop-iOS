import type { NextConfig } from "next";
import { initOpenNextCloudflareForDev } from "@opennextjs/cloudflare";

/** The hawkstop-notify Worker: event feed, share-link pages and the iOS app-site association. */
const API = process.env.HAWKSTOP_API ?? "https://api.wluhawkstop.ca";

const nextConfig: NextConfig = {
  poweredByHeader: false,
  // Sports was removed in favour of laurierathletics.com; old links land on Events.
  async redirects() {
    return [{ source: "/sports", destination: "/events", permanent: false }];
  },
  async rewrites() {
    return [
      { source: "/v1/:path*", destination: `${API}/v1/:path*` },
      { source: "/e/:id", destination: `${API}/e/:id` },
      { source: "/.well-known/apple-app-site-association", destination: `${API}/.well-known/apple-app-site-association` },
      { source: "/apple-app-site-association", destination: `${API}/apple-app-site-association` },
    ];
  },
};

export default nextConfig;

initOpenNextCloudflareForDev();
