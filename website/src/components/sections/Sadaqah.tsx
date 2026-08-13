"use client";

import { motion } from "motion/react";
import { FadeIn, SplitText } from "@/components/ui/Motion";
import { StarSeal } from "@/components/ui/Seal";
import { SADAQAH } from "@/content/site";

export function Sadaqah() {
  return (
    <section className="relative isolate overflow-hidden border-t border-bone/8 py-28 md:py-36">
      {/* emerald wash — the only section that leans green */}
      <div className="pointer-events-none absolute inset-0 bg-[radial-gradient(ellipse_60%_50%_at_50%_50%,rgba(16,185,129,0.08),transparent_70%)]" />

      <div className="container-risq relative">
        <div className="grid gap-14 lg:grid-cols-[0.9fr_1.1fr] lg:items-center">
          {/* --- Numeral ---------------------------------------------------- */}
          <FadeIn className="flex flex-col items-center gap-6 lg:items-start">
            <div className="relative flex items-center justify-center">
              <motion.div
                animate={{ rotate: 360 }}
                transition={{ duration: 120, repeat: Infinity, ease: "linear" }}
                className="absolute"
              >
                <StarSeal
                  className="h-64 w-64 text-barakah/25"
                  animate={false}
                  strokeWidth={0.6}
                />
              </motion.div>
              <div className="relative flex flex-col items-center">
                <span className="font-display text-[7rem] leading-none text-foil md:text-[9rem]">
                  2.5
                </span>
                <span className="font-mono text-xs tracking-[0.4em] text-barakah-300 uppercase">
                  percent
                </span>
              </div>
            </div>

            <span className="font-arabic text-4xl text-barakah-300/90">
              {SADAQAH.arabic}
            </span>
          </FadeIn>

          {/* --- Copy ------------------------------------------------------- */}
          <div className="flex flex-col gap-7">
            <div className="flex items-center gap-3">
              <span className="h-px w-8 bg-barakah/50" />
              <span className="font-mono text-[11px] tracking-[0.28em] text-barakah-300 uppercase">
                {SADAQAH.eyebrow}
              </span>
            </div>

            <h2 className="font-display text-[clamp(2rem,4.6vw,3.6rem)] leading-[1.02] tracking-[-0.02em] text-bone">
              <SplitText
                text={SADAQAH.heading}
                by="word"
                stagger={0.05}
                charClassName="text-bone-gradient"
              />
            </h2>

            <FadeIn delay={0.15}>
              <p className="max-w-xl text-sm leading-relaxed text-bone-dim md:text-[0.95rem]">
                {SADAQAH.body}
              </p>
            </FadeIn>

            <ul className="flex flex-col gap-4 border-t border-bone/8 pt-7">
              {SADAQAH.points.map((point, i) => (
                <FadeIn key={point} delay={0.2 + i * 0.08} y={16}>
                  <li className="flex items-start gap-4">
                    <span className="mt-1.5 font-mono text-[9px] text-barakah-300">
                      0{i + 1}
                    </span>
                    <span className="text-[13px] leading-relaxed text-bone-dim">
                      {point}
                    </span>
                  </li>
                </FadeIn>
              ))}
            </ul>
          </div>
        </div>
      </div>
    </section>
  );
}
