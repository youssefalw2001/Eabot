import type { NextConfig } from "next";

/**
 * GitHub Pages serves a project site from a sub-path
 * (https://<user>.github.io/Eabot/), so the prefix is injected at build time
 * via NEXT_PUBLIC_BASE_PATH. Leave it unset for local dev, Vercel, or a custom
 * domain served from the root.
 *
 * basePath is inlined into the client bundle at build time — changing it
 * requires a rebuild, not just a restart.
 */
const basePath = process.env.NEXT_PUBLIC_BASE_PATH ?? "";

const nextConfig: NextConfig = {
  // Emit a plain HTML/CSS/JS bundle to `out/`. The whole site is already
  // statically prerenderable: no server components doing dynamic work, no
  // route handlers, no middleware, no next/image.
  output: "export",

  // Emit `/ladder/index.html` rather than `/ladder.html`, which is what static
  // hosts like GitHub Pages resolve correctly for `/ladder/`.
  trailingSlash: true,

  // Harmless today (nothing uses next/image), but required the moment it does,
  // since there is no optimizer server in a static export.
  images: { unoptimized: true },

  ...(basePath ? { basePath, assetPrefix: basePath } : {}),

  // Allows a sandboxed headless browser to load dev assets over 127.0.0.1.
  allowedDevOrigins: ["127.0.0.1", "localhost"],
};

export default nextConfig;
