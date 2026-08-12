import type { Metadata, Viewport } from "next";
import { Amiri, Geist, Geist_Mono, Instrument_Serif } from "next/font/google";
import "./globals.css";
import { SmoothScroll } from "@/components/providers/SmoothScroll";
import { Cursor } from "@/components/ui/Cursor";
import { Preloader } from "@/components/ui/Preloader";
import { ScrollProgressRail } from "@/components/ui/Motion";
import { Nav } from "@/components/layout/Nav";
import { Footer } from "@/components/layout/Footer";
import { BRAND } from "@/content/site";

const geistSans = Geist({ variable: "--font-geist-sans", subsets: ["latin"] });
const geistMono = Geist_Mono({ variable: "--font-geist-mono", subsets: ["latin"] });
const instrument = Instrument_Serif({
  variable: "--font-instrument",
  subsets: ["latin"],
  weight: "400",
  style: ["normal", "italic"],
});
const amiri = Amiri({
  variable: "--font-amiri",
  subsets: ["arabic"],
  weight: ["400", "700"],
});

export const metadata: Metadata = {
  title: {
    default: `${BRAND.name} — ${BRAND.tagline}`,
    template: `%s — ${BRAND.name}`,
  },
  description:
    "RISQ is a hand-built MT4/MT5 execution engine for swap-free accounts — no martingale, no grid, no hype. It ships with The Ladder: an eight-rung system that takes you from your first $1,000 withdrawn to your hundredth.",
  keywords: [
    "MT5 EA",
    "MT4 expert advisor",
    "swap-free trading",
    "Islamic account EA",
    "halal trading bot",
    "risk managed EA",
    "prop firm EA",
  ],
  openGraph: {
    title: `${BRAND.name} — ${BRAND.tagline}`,
    description:
      "Built on discipline, not luck. A hand-written MT4/MT5 engine plus an eight-rung ladder from your first $1,000 to your hundredth.",
    type: "website",
  },
  robots: { index: true, follow: true },
};

export const viewport: Viewport = {
  themeColor: "#04050a",
  colorScheme: "dark",
};

export default function RootLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return (
    <html
      lang="en"
      className={`${geistSans.variable} ${geistMono.variable} ${instrument.variable} ${amiri.variable} antialiased`}
    >
      <body className="min-h-screen bg-void">
        <SmoothScroll>
          <Preloader />
          <Cursor />
          <ScrollProgressRail />
          <div className="grain-overlay" />
          <Nav />
          <main>{children}</main>
          <Footer />
        </SmoothScroll>
      </body>
    </html>
  );
}
