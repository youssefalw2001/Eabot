import type { Metadata } from "next";
import Link from "next/link";
import { Divider, StarSeal } from "@/components/ui/Seal";
import { RISK_DISCLOSURE, BRAND } from "@/content/site";

export const metadata: Metadata = {
  title: "Risk disclosure",
  description:
    "Full risk disclosure for RISQ — a software Expert Advisor for MetaTrader. Trading leveraged instruments carries a high level of risk.",
  robots: { index: true, follow: true },
};

export default function RiskDisclosurePage() {
  return (
    <section className="relative isolate overflow-hidden pt-36 pb-32 md:pt-44">
      <div className="pointer-events-none absolute -top-32 left-1/2 h-96 w-[46rem] -translate-x-1/2 rounded-full bg-[radial-gradient(ellipse,rgba(226,80,74,0.07),transparent_70%)] blur-3xl" />

      <div className="container-risq relative max-w-4xl">
        <div className="flex items-center gap-3">
          <span className="h-px w-8 bg-blood/50" />
          <span className="font-mono text-[11px] tracking-[0.28em] text-blood uppercase">
            Read this properly
          </span>
        </div>

        <h1 className="mt-6 font-display text-[clamp(2.4rem,6vw,4.5rem)] leading-[0.98] tracking-[-0.03em] text-bone">
          {RISK_DISCLOSURE.heading}
        </h1>

        <p className="mt-5 font-mono text-[10px] tracking-[0.2em] text-bone-faint uppercase">
          {RISK_DISCLOSURE.updated}
        </p>

        <Divider className="my-12" />

        <div className="flex flex-col gap-7">
          {RISK_DISCLOSURE.paragraphs.map((p, i) => (
            <div key={i} className="flex gap-5">
              <span className="mt-1.5 font-mono text-[10px] text-gold/50">
                {String(i + 1).padStart(2, "0")}
              </span>
              <p className="flex-1 text-[14px] leading-relaxed text-bone-dim">
                {p}
              </p>
            </div>
          ))}
        </div>

        <div className="mt-14 rounded-xl border border-blood/25 bg-blood-deep/20 p-7">
          <div className="flex items-start gap-4">
            <StarSeal
              className="mt-1 h-5 w-5 shrink-0 text-blood/70"
              animate={false}
              strokeWidth={1.2}
            />
            <div className="flex flex-col gap-3">
              <span className="font-mono text-[10px] tracking-[0.22em] text-blood uppercase">
                In one sentence
              </span>
              <p className="text-[14px] leading-relaxed text-bone">
                You can lose money — possibly all of it. {BRAND.name} is a tool
                that helps you control risk; it does not remove risk, and no
                honest person will ever tell you otherwise.
              </p>
            </div>
          </div>
        </div>

        <div className="mt-12 flex flex-wrap gap-6 border-t border-bone/8 pt-8">
          <Link
            href="/"
            className="group flex items-center gap-2 font-mono text-[10px] tracking-[0.2em] text-bone-dim uppercase transition-colors hover:text-gold"
          >
            <span className="h-px w-4 bg-gold transition-all duration-500 group-hover:w-7" />
            Back to {BRAND.name}
          </Link>
          <Link
            href="/ladder"
            className="group flex items-center gap-2 font-mono text-[10px] tracking-[0.2em] text-bone-dim uppercase transition-colors hover:text-gold"
          >
            <span className="h-px w-4 bg-gold transition-all duration-500 group-hover:w-7" />
            The Ladder
          </Link>
        </div>
      </div>
    </section>
  );
}
