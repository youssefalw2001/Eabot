"use client";

import { motion, useInView } from "motion/react";
import { useMemo, useRef } from "react";
import { SectionHead } from "@/components/ui/SectionHead";
import { Counter, FadeIn } from "@/components/ui/Motion";
import { PERFORMANCE } from "@/content/site";
import { seededRandom, smoothPath } from "@/lib/utils";

/* ==========================================================================
   Equity curve
   ========================================================================== */

const W = 1000;
const H = 300;

function useCurve(points = 90) {
  return useMemo(() => {
    const rand = seededRandom(770412);
    const values: number[] = [];
    let equity = 100;
    let peak = 100;

    for (let i = 0; i < points; i++) {
      // Positive drift with fat-ish tails and occasional clustered losses.
      const shock = rand() < 0.12 ? -(rand() * 3.4) : rand() * 2.1 - 0.45;
      equity = Math.max(equity * (1 + shock / 100), 60);
      peak = Math.max(peak, equity);
      values.push(equity);
    }

    const min = Math.min(...values);
    const max = Math.max(...values);
    const pad = 18;

    const coords = values.map((v, i) => ({
      x: (i / (points - 1)) * W,
      y: pad + (1 - (v - min) / (max - min || 1)) * (H - pad * 2),
    }));

    return { coords, path: smoothPath(coords, 0.4) };
  }, [points]);
}

function EquityCurve() {
  const ref = useRef<HTMLDivElement>(null);
  const inView = useInView(ref, { once: true, margin: "-18% 0px" });
  const { coords, path } = useCurve();
  const area = `${path} L ${W} ${H} L 0 ${H} Z`;
  const last = coords[coords.length - 1];

  return (
    <div ref={ref} className="panel relative overflow-hidden p-5 md:p-7">
      <div className="mb-5 flex flex-wrap items-center justify-between gap-3">
        <span className="font-mono text-[10px] tracking-[0.22em] text-gold/70 uppercase">
          Equity curve
        </span>
        <span className="font-mono text-[10px] tracking-[0.18em] text-bone-faint uppercase">
          cumulative · normalised
        </span>
      </div>

      <div className="relative">
        <svg
          viewBox={`0 0 ${W} ${H}`}
          className="h-56 w-full md:h-72"
          preserveAspectRatio="none"
          role="img"
          aria-label="Illustrative equity curve shape"
        >
          <defs>
            <linearGradient id="equity-area" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stopColor="#d9b45c" stopOpacity="0.28" />
              <stop offset="60%" stopColor="#d9b45c" stopOpacity="0.05" />
              <stop offset="100%" stopColor="#d9b45c" stopOpacity="0" />
            </linearGradient>
            <linearGradient id="equity-line" x1="0" y1="0" x2="1" y2="0">
              <stop offset="0%" stopColor="#7d5c1a" />
              <stop offset="55%" stopColor="#d9b45c" />
              <stop offset="100%" stopColor="#fdf6e3" />
            </linearGradient>
          </defs>

          {/* horizon lines */}
          {[0.25, 0.5, 0.75].map((t) => (
            <line
              key={t}
              x1="0"
              x2={W}
              y1={H * t}
              y2={H * t}
              stroke="#ece6d9"
              strokeOpacity="0.05"
              strokeWidth="1"
            />
          ))}

          <motion.path
            d={area}
            fill="url(#equity-area)"
            initial={{ opacity: 0 }}
            animate={inView ? { opacity: 1 } : {}}
            transition={{ duration: 1.4, delay: 1.1 }}
          />

          <motion.path
            d={path}
            fill="none"
            stroke="url(#equity-line)"
            strokeWidth="2.5"
            strokeLinecap="round"
            vectorEffect="non-scaling-stroke"
            initial={{ pathLength: 0 }}
            animate={inView ? { pathLength: 1 } : {}}
            transition={{ duration: 2.4, ease: [0.16, 1, 0.3, 1] }}
          />

          <motion.circle
            cx={last.x}
            cy={last.y}
            r="4"
            fill="#fdf6e3"
            initial={{ opacity: 0, scale: 0 }}
            animate={inView ? { opacity: 1, scale: 1 } : {}}
            transition={{ duration: 0.5, delay: 2.2 }}
          />
        </svg>

        {/* Honesty watermark — remove once real verified data is wired in. */}
        {PERFORMANCE.isPlaceholder && (
          <div className="pointer-events-none absolute inset-0 flex items-center justify-center">
            <span className="rotate-[-8deg] rounded border border-blood/40 bg-void/70 px-4 py-2 font-mono text-[10px] tracking-[0.3em] text-blood/90 uppercase backdrop-blur-sm md:text-xs">
              Sample shape · not real results
            </span>
          </div>
        )}
      </div>
    </div>
  );
}

/* ==========================================================================
   Stats
   ========================================================================== */

function StatCard({
  stat,
  index,
}: {
  stat: (typeof PERFORMANCE.stats)[number];
  index: number;
}) {
  const empty = PERFORMANCE.isPlaceholder || !stat.value;

  return (
    <FadeIn delay={index * 0.07}>
      <div
        className={
          empty
            ? "flex h-full flex-col justify-between gap-4 rounded-xl border border-dashed border-bone/15 p-6"
            : "panel edge-lit flex h-full flex-col justify-between gap-4 p-6"
        }
      >
        <span className="font-mono text-[9px] tracking-[0.2em] text-bone-faint uppercase">
          {stat.label}
        </span>

        {empty ? (
          <div className="flex flex-col gap-1">
            <span className="font-display text-4xl text-bone-faint/50">—</span>
            <span className="font-mono text-[9px] tracking-[0.14em] text-blood/70 uppercase">
              awaiting verified data
            </span>
          </div>
        ) : (
          <span className="font-display text-4xl text-bone md:text-5xl">
            <Counter
              to={stat.value}
              decimals={"decimals" in stat ? (stat.decimals as number) : 0}
              suffix={stat.suffix}
            />
          </span>
        )}
      </div>
    </FadeIn>
  );
}

/* ==========================================================================

   ========================================================================== */

export function Evidence() {
  return (
    <section
      id="evidence"
      className="relative isolate overflow-hidden border-t border-bone/8 py-28 md:py-40"
    >
      <div className="pointer-events-none absolute inset-x-0 top-0 h-px bg-gradient-to-r from-transparent via-gold/25 to-transparent" />

      <div className="container-risq relative">
        <SectionHead
          eyebrow="Evidence"
          heading="Proof, or it did not happen."
          sub="Screenshots are worthless — they can be faked in a minute by anyone with a demo account and a crop tool. The only performance data worth showing is data a third party recorded on your behalf, which you cannot edit. That is what belongs here."
          index="03"
        />

        <div className="mt-16 grid gap-6 md:mt-24 lg:grid-cols-[1.4fr_1fr]">
          <EquityCurve />

          <div className="grid grid-cols-2 gap-4">
            {PERFORMANCE.stats.map((stat, i) => (
              <StatCard key={stat.label} stat={stat} index={i} />
            ))}
          </div>
        </div>

        {/* --- Verification -------------------------------------------------- */}
        <FadeIn className="mt-8">
          <div className="panel-solid flex flex-col gap-6 p-7 md:flex-row md:items-center md:justify-between">
            <div className="flex flex-col gap-2">
              <span className="font-mono text-[10px] tracking-[0.22em] text-gold uppercase">
                Independent verification
              </span>
              <p className="max-w-lg text-[13px] leading-relaxed text-bone-dim">
                Every figure above should be checkable by you, on a service we
                do not control, before you spend a penny. Do not take our word
                for it — that is the entire point.
              </p>
            </div>

            <div className="flex flex-col gap-2.5">
              {PERFORMANCE.verifyLinks.map((link) => (
                <a
                  key={link.label}
                  href={link.href}
                  className="group flex items-center justify-between gap-6 rounded-lg border border-bone/10 px-4 py-3 transition-colors duration-500 hover:border-gold/40 hover:bg-gold/5"
                >
                  <span className="font-mono text-[10px] tracking-[0.16em] text-bone-dim uppercase transition-colors group-hover:text-bone">
                    {link.label}
                  </span>
                  <svg
                    viewBox="0 0 12 12"
                    className="h-3 w-3 shrink-0 text-gold transition-transform duration-500 group-hover:translate-x-0.5 group-hover:-translate-y-0.5"
                    fill="none"
                    stroke="currentColor"
                    strokeWidth="1.4"
                  >
                    <path d="M2 10 L10 2 M4.5 2 H10 V7.5" />
                  </svg>
                </a>
              ))}
            </div>
          </div>
        </FadeIn>

        {PERFORMANCE.isPlaceholder && (
          <FadeIn className="mt-6">
            <div className="rounded-lg border border-blood/25 bg-blood-deep/20 p-5">
              <p className="text-[11px] leading-relaxed text-bone-dim">
                <strong className="text-blood/90">
                  Placeholder notice (visible to you, and to visitors):
                </strong>{" "}
                {PERFORMANCE.disclaimer}
              </p>
            </div>
          </FadeIn>
        )}
      </div>
    </section>
  );
}
