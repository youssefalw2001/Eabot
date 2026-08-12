"use client";

import { motion, useScroll, useTransform, type MotionValue } from "motion/react";
import { useRef } from "react";
import { SectionHead } from "@/components/ui/SectionHead";
import { GirihField, StarSeal } from "@/components/ui/Seal";
import { FadeIn } from "@/components/ui/Motion";
import { MANIFESTO } from "@/content/site";

/* ------------------------------------------------------------------------- */
/* Scroll-lit passage                                                        */
/* ------------------------------------------------------------------------- */

function Word({
  word,
  index,
  total,
  progress,
}: {
  word: string;
  index: number;
  total: number;
  progress: MotionValue<number>;
}) {
  // Each word owns a slice of the scroll, with a soft overlap so the sentence
  // reads as a sweep of light rather than a row of switches.
  const start = index / total;
  const end = start + 1.6 / total;

  const opacity = useTransform(progress, [start, end], [0.14, 1]);
  const y = useTransform(progress, [start, end], [6, 0]);
  const blur = useTransform(progress, [start, end], [3, 0]);
  const filter = useTransform(blur, (b) => `blur(${b}px)`);

  return (
    <motion.span
      style={{ opacity, y, filter }}
      className="mr-[0.28em] inline-block"
    >
      {word}
    </motion.span>
  );
}

function Passage() {
  const ref = useRef<HTMLDivElement>(null);
  const { scrollYProgress } = useScroll({
    target: ref,
    offset: ["start 0.85", "end 0.45"],
  });

  const words = MANIFESTO.passage.split(" ");

  return (
    <div ref={ref} className="relative">
      <p className="max-w-5xl font-display text-[clamp(1.6rem,3.6vw,3.1rem)] leading-[1.22] tracking-[-0.015em] text-bone">
        {words.map((word, i) => (
          <Word
            key={`${word}-${i}`}
            word={word}
            index={i}
            total={words.length}
            progress={scrollYProgress}
          />
        ))}
      </p>
    </div>
  );
}

/* ------------------------------------------------------------------------- */
/* Pillars                                                                   */
/* ------------------------------------------------------------------------- */

function Pillar({
  pillar,
  index,
}: {
  pillar: (typeof MANIFESTO.pillars)[number];
  index: number;
}) {
  const forbidden = index < 3;

  return (
    <FadeIn delay={index * 0.08} className="group relative">
      <div className="panel edge-lit relative h-full overflow-hidden p-7 transition-colors duration-700 hover:border-gold/35">
        {/* hover wash */}
        <div className="pointer-events-none absolute inset-0 bg-gradient-to-br from-gold/6 to-transparent opacity-0 transition-opacity duration-700 group-hover:opacity-100" />

        <div className="relative flex h-full flex-col gap-5">
          <div className="flex items-start justify-between gap-4">
            <div className="relative">
              <span
                className={`font-arabic text-4xl ${forbidden ? "text-blood/80" : "text-barakah-300/90"}`}
              >
                {pillar.arabic}
              </span>
              {forbidden && (
                <motion.span
                  aria-hidden
                  className="absolute top-1/2 -left-1 h-[2px] bg-blood/70"
                  initial={{ width: 0 }}
                  whileInView={{ width: "calc(100% + 0.5rem)" }}
                  viewport={{ once: true }}
                  transition={{
                    duration: 0.7,
                    delay: 0.35 + index * 0.08,
                    ease: [0.16, 1, 0.3, 1],
                  }}
                />
              )}
            </div>
            <span className="font-mono text-[10px] tracking-[0.2em] text-bone-faint uppercase">
              {pillar.translit}
            </span>
          </div>

          <h3 className="font-display text-2xl leading-tight text-bone">
            {pillar.title}
          </h3>

          <p className="text-[13px] leading-relaxed text-bone-dim">
            {pillar.body}
          </p>

          <span className="mt-auto h-px w-full origin-left scale-x-0 bg-gradient-to-r from-gold/60 to-transparent transition-transform duration-700 ease-[cubic-bezier(0.16,1,0.3,1)] group-hover:scale-x-100" />
        </div>
      </div>
    </FadeIn>
  );
}

/* ------------------------------------------------------------------------- */

export function Manifesto() {
  return (
    <section
      id="manifesto"
      className="relative isolate overflow-hidden border-t border-bone/8 py-28 md:py-40"
    >
      <GirihField className="text-gold" opacity={0.04} size={140} />
      <div className="pointer-events-none absolute top-0 left-1/2 h-[30rem] w-[60rem] -translate-x-1/2 rounded-full bg-[radial-gradient(ellipse,rgba(226,80,74,0.05),transparent_70%)] blur-3xl" />

      <div className="container-risq relative">
        <SectionHead
          eyebrow={MANIFESTO.eyebrow}
          heading={MANIFESTO.heading}
          index="01"
        />

        <div className="mt-16 md:mt-24">
          <Passage />
        </div>

        {/* Signature line */}
        <FadeIn className="mt-14 flex items-center gap-4">
          <StarSeal className="h-5 w-5 shrink-0 text-gold/60" animate={false} strokeWidth={1.2} />
          <span className="font-mono text-[10px] tracking-[0.24em] text-bone-faint uppercase">
            The builder — not a marketing department
          </span>
        </FadeIn>

        <div className="mt-20 grid gap-5 md:mt-28 md:grid-cols-2 xl:grid-cols-4">
          {MANIFESTO.pillars.map((pillar, i) => (
            <Pillar key={pillar.translit} pillar={pillar} index={i} />
          ))}
        </div>
      </div>
    </section>
  );
}
