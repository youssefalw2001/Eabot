"use client";

import { AnimatePresence, motion } from "motion/react";
import { useState } from "react";
import { SectionHead } from "@/components/ui/SectionHead";
import { FadeIn } from "@/components/ui/Motion";
import { GirihField } from "@/components/ui/Seal";
import { ENGINE, SPECS } from "@/content/site";
import { cn } from "@/lib/utils";

/* ==========================================================================
   The gauntlet — candidates enter the top, almost all are refused
   ========================================================================== */

/** Gate positions as a percentage down the pipeline. */
const GATES = [8, 24, 40, 56, 72, 88];

type Candidate = {
  id: number;
  /** Index of the gate that rejects it, or null if it survives all six. */
  failAt: number | null;
  delay: number;
  dx: number;
  duration: number;
};

const CANDIDATES: Candidate[] = [
  { id: 0, failAt: 0, delay: 0, dx: -46, duration: 3.4 },
  { id: 1, failAt: 2, delay: 0.9, dx: 52, duration: 4.2 },
  { id: 2, failAt: 1, delay: 1.7, dx: -58, duration: 3.6 },
  { id: 3, failAt: 4, delay: 2.5, dx: 44, duration: 5.0 },
  { id: 4, failAt: null, delay: 3.4, dx: 0, duration: 5.6 },
  { id: 5, failAt: 3, delay: 4.4, dx: -50, duration: 4.6 },
  { id: 6, failAt: 5, delay: 5.2, dx: 56, duration: 5.2 },
];

function Gauntlet({ activeGate }: { activeGate: number }) {
  return (
    <div className="panel relative h-[30rem] overflow-hidden p-6 md:h-[34rem]">
      <div className="mb-5 flex items-center justify-between">
        <span className="font-mono text-[10px] tracking-[0.22em] text-gold/70 uppercase">
          Signal gauntlet
        </span>
        <span className="font-mono text-[10px] tracking-[0.18em] text-bone-faint uppercase">
          live illustration
        </span>
      </div>

      <div className="relative h-[calc(100%-3.5rem)]">
        {/* Spine */}
        <div className="absolute top-0 bottom-0 left-1/2 w-px -translate-x-1/2 bg-gradient-to-b from-transparent via-bone/12 to-transparent" />

        {/* Gates */}
        {GATES.map((y, i) => (
          <div
            key={i}
            className="absolute left-1/2 flex w-full -translate-x-1/2 items-center gap-3"
            style={{ top: `${y}%` }}
          >
            <span
              className={cn(
                "h-px flex-1 transition-colors duration-500",
                activeGate === i ? "bg-gold/60" : "bg-bone/10",
              )}
            />
            <span
              className={cn(
                "font-mono text-[9px] tracking-[0.18em] transition-colors duration-500",
                activeGate === i ? "text-gold" : "text-bone-faint",
              )}
            >
              {ENGINE.layers[i].code}
            </span>
            <span
              className={cn(
                "h-px flex-1 transition-colors duration-500",
                activeGate === i ? "bg-gold/60" : "bg-bone/10",
              )}
            />
          </div>
        ))}

        {/* Candidates */}
        {CANDIDATES.map((c) => {
          const passes = c.failAt === null;
          const gateY = c.failAt === null ? 96 : GATES[c.failAt];

          return (
            <motion.span
              key={c.id}
              className={cn(
                "absolute left-1/2 h-2 w-2 -translate-x-1/2 rounded-full",
                passes ? "bg-gold" : "bg-blood",
              )}
              style={{
                boxShadow: passes
                  ? "0 0 14px 3px rgba(217,180,92,0.55)"
                  : "0 0 8px 1px rgba(226,80,74,0.4)",
              }}
              initial={{ opacity: 0 }}
              animate={
                passes
                  ? {
                      top: ["0%", `${gateY}%`, `${gateY}%`, `${gateY}%`],
                      x: [0, 0, 0, 0],
                      opacity: [0, 1, 1, 0],
                      scale: [0.5, 1, 2.1, 0],
                    }
                  : {
                      top: [
                        "0%",
                        `${gateY}%`,
                        `${gateY + 3}%`,
                        `${gateY + 7}%`,
                      ],
                      x: [0, 0, c.dx, c.dx * 1.4],
                      opacity: [0, 1, 1, 0],
                      scale: [0.5, 1, 0.9, 0.3],
                    }
              }
              transition={{
                duration: c.duration,
                times: passes ? [0, 0.78, 0.9, 1] : [0, 0.52, 0.66, 1],
                delay: c.delay,
                repeat: Infinity,
                repeatDelay: 2.4,
                ease: "linear",
              }}
            />
          );
        })}

        {/* Outcome */}
        <div className="absolute inset-x-6 bottom-0 flex items-center justify-between border-t border-gold/25 pt-3">
          <span className="flex items-center gap-2 font-mono text-[9px] tracking-[0.2em] text-gold uppercase">
            <svg
              viewBox="0 0 12 12"
              className="h-2.5 w-2.5"
              fill="none"
              stroke="currentColor"
              strokeWidth="1.4"
              aria-hidden
            >
              <path d="M6 1.5 V10.5 M2.5 7 L6 10.5 L9.5 7" />
            </svg>
            position opened
          </span>
          <span className="flex items-center gap-2 font-mono text-[9px] tracking-[0.2em] text-blood/70 uppercase">
            refused
            <svg
              viewBox="0 0 12 12"
              className="h-2.5 w-2.5"
              fill="none"
              stroke="currentColor"
              strokeWidth="1.4"
              aria-hidden
            >
              <path d="M1.5 6 H10.5 M8 3.5 L10.5 6 L8 8.5" />
            </svg>
          </span>
        </div>
      </div>
    </div>
  );
}

/* ==========================================================================
   Layer list
   ========================================================================== */

function LayerRow({
  layer,
  index,
  active,
  onActivate,
}: {
  layer: (typeof ENGINE.layers)[number];
  index: number;
  active: boolean;
  onActivate: () => void;
}) {
  return (
    <FadeIn delay={index * 0.05} y={18}>
      <button
        type="button"
        onClick={onActivate}
        onMouseEnter={onActivate}
        onFocus={onActivate}
        aria-expanded={active}
        className="group w-full border-b border-bone/8 py-6 text-left transition-colors duration-500 hover:border-gold/25"
      >
        <div className="flex items-baseline gap-5">
          <span
            className={cn(
              "font-mono text-[11px] transition-colors duration-500",
              active ? "text-gold" : "text-bone-faint",
            )}
          >
            {layer.n}
          </span>

          <div className="flex-1">
            <div className="flex flex-wrap items-baseline justify-between gap-x-4 gap-y-1">
              <h3
                className={cn(
                  "font-display text-xl transition-colors duration-500 md:text-2xl",
                  active ? "text-bone" : "text-bone-dim",
                )}
              >
                {layer.title}
              </h3>
              <span
                className={cn(
                  "font-mono text-[9px] tracking-[0.18em] uppercase transition-colors duration-500",
                  active ? "text-gold/90" : "text-bone-faint/70",
                )}
              >
                {layer.metric}
              </span>
            </div>

            <AnimatePresence initial={false}>
              {active && (
                <motion.div
                  initial={{ height: 0, opacity: 0 }}
                  animate={{ height: "auto", opacity: 1 }}
                  exit={{ height: 0, opacity: 0 }}
                  transition={{ duration: 0.55, ease: [0.16, 1, 0.3, 1] }}
                  className="overflow-hidden"
                >
                  <p className="max-w-xl pt-3 text-[13px] leading-relaxed text-bone-dim">
                    {layer.body}
                  </p>
                </motion.div>
              )}
            </AnimatePresence>
          </div>
        </div>
      </button>
    </FadeIn>
  );
}

/* ==========================================================================

   ========================================================================== */

export function Engine() {
  const [active, setActive] = useState(0);

  return (
    <section
      id="engine"
      className="relative isolate overflow-hidden border-t border-bone/8 bg-obsidian/40 py-28 md:py-40"
    >
      <GirihField className="text-barakah" opacity={0.03} size={200} />

      <div className="container-risq relative">
        <SectionHead
          eyebrow={ENGINE.eyebrow}
          heading={ENGINE.heading}
          sub={ENGINE.sub}
          index="02"
        />

        <div className="mt-16 grid gap-12 md:mt-24 lg:grid-cols-[1.15fr_0.85fr] lg:gap-16">
          <div>
            {ENGINE.layers.map((layer, i) => (
              <LayerRow
                key={layer.code}
                layer={layer}
                index={i}
                active={active === i}
                onActivate={() => setActive(i)}
              />
            ))}
          </div>

          <div className="lg:sticky lg:top-28 lg:self-start">
            <Gauntlet activeGate={active} />
            <p className="mt-4 text-[11px] leading-relaxed text-bone-faint">
              A schematic, not a live feed. It illustrates the engine&apos;s
              defining behaviour: the overwhelming majority of candidate setups
              are discarded before any capital is committed.
            </p>
          </div>
        </div>

        {/* --- Spec sheet -------------------------------------------------- */}
        <FadeIn className="mt-24 md:mt-32">
          <div className="mb-6 flex items-center gap-3">
            <span className="h-px w-8 bg-gold/40" />
            <span className="eyebrow">Specification</span>
          </div>
          <dl className="grid grid-cols-1 gap-px overflow-hidden rounded-xl border border-bone/8 bg-bone/5 sm:grid-cols-2 lg:grid-cols-5">
            {SPECS.map((spec) => (
              <div
                key={spec.k}
                className="group flex flex-col gap-2 bg-void p-5 transition-colors duration-500 hover:bg-carbon"
              >
                <dt className="font-mono text-[9px] tracking-[0.2em] text-bone-faint uppercase">
                  {spec.k}
                </dt>
                <dd className="text-sm leading-snug text-bone transition-colors duration-500 group-hover:text-gold-200">
                  {spec.v}
                </dd>
              </div>
            ))}
          </dl>
        </FadeIn>
      </div>
    </section>
  );
}
