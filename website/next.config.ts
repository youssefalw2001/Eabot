import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  // Allows the sandboxed headless browser to load dev assets over 127.0.0.1.
  allowedDevOrigins: ["127.0.0.1", "localhost"],
};

export default nextConfig;
