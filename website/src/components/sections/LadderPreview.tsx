"use client";

import { AnimatePresence, motion } from "motion/react";
import { useState } from "react";
import { SectionHead } from "@/components/ui/SectionHead";
import { FadeIn } from "@/components/ui/Motion";
import { ButtonLink } from "@/components/ui/Button";
import { GirihField } from "@/components/ui/Seal";
import { RUNGS } from "@/content/ladder";
import { formatMoney } from "@/lib/utils";
import { cn } from "@/lib/utils";

const EASE = [0.16, 1, 0.3, 1] as const;

export function LadderPreview() {
  const [selected, setSelected] = useState(1);
  const rung = RUNGS[selected];

  return (
    <section
      id="ladder"
      className="relative isolate overflow-hidden border-t border-bone/8 bg-obsidian/50 py-28 md:py-40"
    >
      <GirihField className="text-gold" opacity={0.028} size={190} />
      <div className="pointer-events-none absolute bottom-0 left-1/2 h-[26rem] w-[52rem] -translate-x-1/2 rounded-full bg-[radial-gradient(ellipse,rgba(16,185,129,0.07),transparent_70%)] blur-3xl" />

      <div className="container-risq relative">
        <SectionHead
          eyebrow="The Ladder"
          heading="Every other EA sells you a file."
          sub="RISQ ships with a staircase. Eight rungs, each with its own risk ceiling, its own withdrawal rule, and its own discipline to master before the next one unlocks. Milestones are measured in money you actually took out — not in a balance on a screen you never touched."
          index="04"
        />

        {/* --- Staircase --------------------------------------------------- */}
        <FadeIn className="mt-16 md:mt-24" y={40}>
          <div className="relative">
            {/* Peak marker */}
            <div className="mb-4 flex items-end justify-between">
              <span className="font-mono text-[10px] tracking-[0.2em] text-bone-faint uppercase">
                Cumulative realised profit
              </span>
              <span className="font-display text-2xl text-foil">$100,000</span>
            </div>

            <div className="relative flex h-[19rem] items-end gap-1.5 md:h-[24rem] md:gap-2.5">
              {/* baseline */}
              <div className="absolute inset-x-0 bottom-0 h-px bg-bone/12" />

              {RUNGS.map((r, i) => {
                const height = ((i + 1) / RUNGS.length) * 100;
                const isActive = selected === i;

                return (
                  <button
                    key={r.id}
                    type="button"
                    onClick={() => setSelected(i)}
                    onMouseEnter={() => setSelected(i)}
                    onFocus={() => setSelected(i)}
                    aria-label={`Rung ${r.index}: ${r.title}`}
                    data-cursor={`Rung ${r.index}`}
                    className="group relative flex h-full flex-1 flex-col justify-end"
                  >
                    {/* target label */}
                    <span
                      className={cn(
                        "mb-2 text-center font-mono text-[9px] tracking-[0.1em] transition-colors duration-500 md:text-[10px]",
                        isActive ? "text-gold" : "text-bone-faint",
                      )}
                    >
                      {r.profitTarget === 0
                        ? "setup"
                        : formatMoney(r.profitTarget, { compact: true })}
                    </span>

                    <motion.div
                      initial={{ height: 0, opacity: 0 }}
                      whileInView={{ height: `${height}%`, opacity: 1 }}
                      viewport={{ once: true, margin: "-10% 0px" }}
                      transition={{
                        duration: 1.1,
                        delay: i * 0.09,
                        ease: EASE,
                      }}
                      className={cn(
                        "relative w-full overflow-hidden rounded-t-md border-t transition-colors duration-500",
                        isActive
                          ? "border-gold bg-gradient-to-t from-gold/8 via-gold/16 to-gold/32"
                          : "border-bone/20 bg-gradient-to-t from-bone/2 to-bone/8 group-hover:border-gold/50",
                      )}
                    >
                      {/* rising sheen on the active step */}
                      {isActive && (
                        <motion.span
                          className="absolute inset-x-0 h-16 bg-gradient-to-t from-transparent via-gold/25 to-transparent"
                          animate={{ y: ["110%", "-110%"] }}
                          transition={{
                            duration: 2.6,
                            repeat: Infinity,
                            ease: "easeInOut",
                          }}
                        />
                      )}

                    </motion.div>

                    {/* index + name, below the step so short bars stay legible */}
                    <span
                      className={cn(
                        "mt-2.5 text-center font-mono text-[9px] transition-colors duration-500",
                        isActive ? "text-gold" : "text-bone-faint/60",
                      )}
                    >
                      {r.index}
                    </span>
                    <span
                      className={cn(
                        "mt-1 truncate text-center font-mono text-[8px] tracking-[0.12em] uppercase transition-colors duration-500 md:text-[9px]",
                        isActive ? "text-gold-100" : "text-bone-dim/70",
                      )}
                    >
                      {r.translit}
                    </span>
                  </button>
                );
              })}
            </div>
          </div>
        </FadeIn>

        {/* --- Selected rung detail ---------------------------------------- */}
        <div className="mt-10 min-h-[19rem] md:min-h-[15rem]">
          <AnimatePresence mode="wait">
            <motion.div
              key={rung.id}
              initial={{ opacity: 0, y: 16 }}
              animate={{ opacity: 1, y: 0 }}
              exit={{ opacity: 0, y: -12 }}
              transition={{ duration: 0.45, ease: EASE }}
              className="panel grid gap-8 p-7 md:grid-cols-[1.3fr_1fr] md:p-9"
            >
              <div className="flex flex-col gap-4">
                <div className="flex flex-wrap items-center gap-4">
                  <span className="font-arabic text-3xl text-gold-200">
                    {rung.arabic}
                  </span>
                  <div className="flex flex-col">
                    <span className="font-mono text-[9px] tracking-[0.22em] text-gold/70 uppercase">
                      Rung {rung.index} · {rung.translit}
                    </span>
                    <h3 className="font-display text-2xl text-bone md:text-3xl">
                      {rung.title}
                    </h3>
                  </div>
                </div>

                <p className="text-sm leading-relaxed text-gold-200/90 italic">
                  {rung.promise}
                </p>
                <p className="text-[13px] leading-relaxed text-bone-dim">
                  {rung.body}
                </p>
              </div>

              <div className="flex flex-col gap-3">
                {[
                  { k: "Risk per trade", v: rung.params.riskPerTrade },
                  { k: "Daily loss cap", v: rung.params.maxDailyLoss },
                  { k: "Equity floor", v: rung.params.equityFloor },
                  { k: "Withdrawal", v: rung.withdrawal.rule },
                  {
                    k: rung.discipline.virtue,
                    v: rung.discipline.rule,
                  },
                ].map((row) => (
                  <div
                    key={row.k}
                    className="flex flex-col gap-1 border-b border-bone/8 pb-3 last:border-0"
                  >
                    <span className="font-mono text-[9px] tracking-[0.18em] text-bone-faint uppercase">
                      {row.k}
                    </span>
                    <span className="text-[12.5px] leading-snug text-bone">
                      {row.v}
                    </span>
                  </div>
                ))}
              </div>
            </motion.div>
          </AnimatePresence>
        </div>

        <FadeIn className="mt-10 flex flex-wrap items-center gap-5">
          <ButtonLink href="/ladder" size="lg" cursor="Open">
            Open the full tracker
          </ButtonLink>
          <p className="max-w-sm text-[11px] leading-relaxed text-bone-faint">
            Free, no signup. Your progress saves in your own browser — we never
            see it, because we never collect it.
          </p>
        </FadeIn>
      </div>
    </section>
  );
}
