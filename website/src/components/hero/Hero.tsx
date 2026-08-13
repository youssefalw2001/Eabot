"use client";

import dynamic from "next/dynamic";
import { motion, useScroll, useTransform } from "motion/react";
import { useRef } from "react";
import { ButtonLink } from "@/components/ui/Button";
import { SplitText } from "@/components/ui/Motion";
import { GirihField, StarSeal } from "@/components/ui/Seal";
import { Ticker } from "@/components/ui/Ticker";
import { useQuality } from "@/hooks/useQuality";
import { BRAND, HERO } from "@/content/site";

const HeroScene = dynamic(() => import("./HeroScene"), { ssr: false });

export function Hero() {
  const quality = useQuality();
  const ref = useRef<HTMLElement>(null);
  const { scrollYProgress } = useScroll({
    target: ref,
    offset: ["start start", "end start"],
  });

  const sceneY = useTransform(scrollYProgress, [0, 1], ["0%", "22%"]);
  const sceneScale = useTransform(scrollYProgress, [0, 1], [1, 1.18]);
  const copyY = useTransform(scrollYProgress, [0, 1], ["0%", "-38%"]);
  const copyOpacity = useTransform(scrollYProgress, [0, 0.65], [1, 0]);
  const glowOpacity = useTransform(scrollYProgress, [0, 0.8], [1, 0.15]);

  return (
    <section
      ref={ref}
      className="relative isolate flex min-h-[100svh] flex-col justify-between overflow-hidden pt-28 pb-0"
    >
      {/* --- Background layers -------------------------------------------
          `isolate` on the section is load-bearing: without a stacking context
          here, this layer would paint behind the opaque <body> background. */}
      <div className="pointer-events-none absolute inset-0 z-0">
        <div className="grid-veil absolute inset-0 opacity-60" />
        <GirihField className="text-gold" opacity={0.06} size={180} />

        {/* radial bloom behind the core */}
        <motion.div
          style={{ opacity: glowOpacity }}
          className="absolute top-1/2 left-1/2 h-[42rem] w-[42rem] -translate-x-1/2 -translate-y-1/2 rounded-full bg-[radial-gradient(circle,rgba(217,180,92,0.16),rgba(16,185,129,0.05)_42%,transparent_70%)] blur-2xl"
        />

        {/* WebGL core */}
        <motion.div
          style={{ y: sceneY, scale: sceneScale }}
          className="absolute inset-0"
        >
          {quality !== null && quality > 0 ? (
            <HeroScene quality={quality} />
          ) : (
            /* Fallback for no-WebGL / reduced-motion: the seal, still and calm */
            <div className="flex h-full items-center justify-center">
              <StarSeal
                className="h-[26rem] w-[26rem] text-gold/45"
                animate={false}
                strokeWidth={0.7}
              />
            </div>
          )}
        </motion.div>

        {/* Legibility scrim — only needed below md, where the core sits
            directly behind the headline instead of beside it. */}
        <div className="absolute inset-0 bg-gradient-to-b from-transparent via-void/70 to-void/92 md:hidden" />

        <div className="vignette" />
      </div>

      {/* --- Instrument-panel corner meta -------------------------------- */}
      <div className="container-risq pointer-events-none absolute inset-x-0 top-24 hidden justify-between font-mono text-[10px] tracking-[0.22em] text-bone-faint uppercase lg:flex">
        <div className="flex flex-col gap-1.5">
          <span className="text-gold/80">{HERO.eyebrow}</span>
          <span>Hard stop on every position</span>
        </div>
        <div className="flex flex-col items-end gap-1.5 text-right">
          <span>
            <span className="font-arabic text-base text-gold-200">
              {BRAND.arabic}
            </span>
            <span className="ml-2">/ {BRAND.translit}</span>
          </span>
          <span>Provision — earned, not gambled</span>
        </div>
      </div>

      {/* --- Copy -------------------------------------------------------- */}
      <motion.div
        style={{ y: copyY, opacity: copyOpacity }}
        className="container-risq relative z-10 flex flex-1 flex-col justify-center py-16"
      >
        <div className="max-w-5xl">
          <motion.div
            initial={{ opacity: 0, y: 14 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ delay: 0.15, duration: 0.9, ease: [0.16, 1, 0.3, 1] }}
            className="mb-7 flex items-center gap-3 lg:hidden"
          >
            <span className="h-px w-8 bg-gold/50" />
            <span className="eyebrow">{HERO.eyebrow}</span>
          </motion.div>

          {/*
            Gradient classes go on the animated character itself, never on an
            ancestor: a transformed child is composited into its own layer and a
            parent's `background-clip: text` cannot paint into it.
          */}
          <h1 className="font-display text-[clamp(3.2rem,11vw,9.5rem)] leading-[0.86] tracking-[-0.03em]">
            <span className="block">
              <SplitText
                text={HERO.lineOne}
                delay={0.25}
                stagger={0.03}
                charClassName="text-bone-gradient"
              />
            </span>
            <span className="block italic">
              <SplitText
                text={HERO.lineTwo}
                delay={0.4}
                stagger={0.028}
                charClassName="text-foil"
              />
            </span>
            <span className="block">
              <SplitText
                text={HERO.lineThree}
                delay={0.62}
                stagger={0.026}
                charClassName="text-bone-gradient"
              />
            </span>
          </h1>

          <motion.p
            initial={{ opacity: 0, y: 18 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ delay: 1.0, duration: 1, ease: [0.16, 1, 0.3, 1] }}
            className="mt-9 max-w-2xl text-[0.95rem] leading-relaxed text-bone-dim md:text-base"
          >
            {HERO.sub}
          </motion.p>

          <motion.div
            initial={{ opacity: 0, y: 18 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ delay: 1.15, duration: 1, ease: [0.16, 1, 0.3, 1] }}
            className="mt-11 flex flex-wrap items-center gap-4"
          >
            <ButtonLink
              href={HERO.ctaPrimary.href}
              size="lg"
              cursor="Climb"
            >
              {HERO.ctaPrimary.label}
            </ButtonLink>
            <ButtonLink
              href={HERO.ctaSecondary.href}
              variant="ghost"
              size="lg"
              arrow={false}
              cursor="Inspect"
            >
              {HERO.ctaSecondary.label}
            </ButtonLink>
          </motion.div>
        </div>
      </motion.div>

      {/* --- Footer rail -------------------------------------------------- */}
      <div className="relative z-10 border-t border-bone/8 bg-void/45 backdrop-blur-sm">
        <div className="flex items-center gap-6 py-5">
          <span className="hidden shrink-0 pl-6 font-mono text-[10px] tracking-[0.24em] text-blood/80 uppercase md:block xl:pl-16">
            What we refuse
          </span>
          <Ticker items={HERO.ticker} className="flex-1" />
        </div>
      </div>

      {/* --- Scroll hint -------------------------------------------------- */}
      <motion.div
        style={{ opacity: copyOpacity }}
        className="pointer-events-none absolute bottom-28 left-1/2 hidden -translate-x-1/2 flex-col items-center gap-2 md:flex"
      >
        <span className="font-mono text-[9px] tracking-[0.3em] text-bone-faint uppercase">
          Scroll
        </span>
        <span className="relative h-12 w-px overflow-hidden bg-bone/12">
          <motion.span
            className="absolute inset-x-0 top-0 h-4 bg-gold"
            animate={{ y: [-16, 48] }}
            transition={{ duration: 2.2, repeat: Infinity, ease: "easeInOut" }}
          />
        </span>
      </motion.div>
    </section>
  );
}
