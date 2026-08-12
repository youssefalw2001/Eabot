"use client";

import Link from "next/link";
import { motion, useScroll, useTransform } from "motion/react";
import { useRef } from "react";
import { Divider, GirihField, StarSeal } from "@/components/ui/Seal";
import { ButtonLink } from "@/components/ui/Button";
import { BRAND, FOOTER } from "@/content/site";

export function Footer() {
  const ref = useRef<HTMLElement>(null);
  const { scrollYProgress } = useScroll({
    target: ref,
    offset: ["start end", "end end"],
  });
  const wordmarkY = useTransform(scrollYProgress, [0, 1], ["18%", "0%"]);
  const sealRotate = useTransform(scrollYProgress, [0, 1], [-40, 20]);

  return (
    <footer
      ref={ref}
      className="relative overflow-hidden border-t border-bone/8 bg-void pt-24"
    >
      <GirihField className="text-gold" opacity={0.05} size={150} />
      <div className="pointer-events-none absolute -top-40 left-1/2 h-96 w-[46rem] -translate-x-1/2 rounded-full bg-[radial-gradient(ellipse,rgba(217,180,92,0.1),transparent_70%)] blur-2xl" />

      <div className="container-risq relative">
        {/* --- CTA ------------------------------------------------------- */}
        <div className="flex flex-col items-center gap-8 text-center">
          <motion.div style={{ rotate: sealRotate }}>
            <StarSeal className="h-16 w-16 text-gold/70" animate={false} strokeWidth={0.9} />
          </motion.div>
          <h2 className="max-w-3xl font-display text-[clamp(2rem,5vw,3.8rem)] leading-[1.02] tracking-[-0.02em] text-bone">
            Stop looking for a signal.
            <br />
            <span className="text-foil italic">Start climbing a ladder.</span>
          </h2>
          <p className="max-w-xl text-sm leading-relaxed text-bone-dim">
            Rung zero costs nothing but two weeks of patience. If you cannot do
            that, no engine on earth will save your account — and we would
            rather tell you that now.
          </p>
          <div className="flex flex-wrap items-center justify-center gap-4">
            <ButtonLink href="/ladder" size="lg" cursor="Begin">
              Open the Ladder
            </ButtonLink>
            <ButtonLink href="/#access" variant="ghost" size="lg" arrow={false}>
              See access tiers
            </ButtonLink>
          </div>
        </div>

        <Divider className="my-16" />

        {/* --- Columns --------------------------------------------------- */}
        <div className="grid gap-12 md:grid-cols-2 lg:grid-cols-4">
          <div className="flex flex-col gap-4">
            <span className="font-arabic text-3xl text-gold-200/90">
              {BRAND.arabic}
            </span>
            <p className="max-w-xs text-xs leading-relaxed text-bone-faint">
              <span className="text-bone-dim italic">{BRAND.translit}</span> —{" "}
              {BRAND.meaning}
            </p>
          </div>

          {FOOTER.columns.map((col) => (
            <div key={col.title} className="flex flex-col gap-4">
              <span className="font-mono text-[10px] tracking-[0.26em] text-gold/70 uppercase">
                {col.title}
              </span>
              <ul className="flex flex-col gap-2.5">
                {col.links.map((l) => (
                  <li key={l.href}>
                    <Link
                      href={l.href}
                      className="group inline-flex items-center gap-2 text-sm text-bone-dim transition-colors hover:text-gold"
                    >
                      <span className="h-px w-0 bg-gold transition-all duration-500 group-hover:w-3" />
                      {l.label}
                    </Link>
                  </li>
                ))}
              </ul>
            </div>
          ))}

          <div className="flex flex-col gap-4">
            <span className="font-mono text-[10px] tracking-[0.26em] text-gold/70 uppercase">
              Contact
            </span>
            <a
              href={`mailto:${BRAND.email}`}
              className="text-sm text-bone-dim transition-colors hover:text-gold"
            >
              {BRAND.email}
            </a>
            <p className="mt-2 text-xs leading-relaxed text-bone-faint">
              A human answers. Usually within a day, sometimes two — because
              there is no support team, only the person who built it.
            </p>
          </div>
        </div>

        {/* --- Dua ------------------------------------------------------- */}
        <div className="mt-16 flex flex-col items-center gap-2 border-t border-bone/8 pt-10 text-center">
          <span className="font-arabic text-2xl text-gold-200/80">
            {FOOTER.dua}
          </span>
          <span className="font-mono text-[10px] tracking-[0.16em] text-bone-faint">
            {FOOTER.duaTranslit}
          </span>
        </div>

        {/* --- Risk strip ------------------------------------------------ */}
        <div className="mt-10 rounded-lg border border-blood/20 bg-blood-deep/25 p-5">
          <p className="text-[11px] leading-relaxed text-bone-dim">
            <strong className="text-blood/90">Risk warning:</strong> trading
            leveraged instruments carries a high level of risk and you can lose
            some or all of your capital. RISQ is software, not a managed account
            and not a promise of profit. Nothing here is financial, tax, legal or
            religious advice.{" "}
            <Link
              href="/risk-disclosure"
              className="text-gold underline decoration-gold/40 underline-offset-4 hover:decoration-gold"
            >
              Read the full risk disclosure
            </Link>
            .
          </p>
        </div>
      </div>

      {/* --- Giant wordmark ------------------------------------------------ */}
      <div className="mask-fade-y relative mt-16 overflow-hidden">
        <motion.div style={{ y: wordmarkY }} className="flex justify-center">
          <span className="font-display text-[clamp(5rem,23vw,20rem)] leading-[0.78] tracking-[-0.04em] text-bone/6 select-none">
            RISQ
          </span>
        </motion.div>
      </div>

      <div className="container-risq flex flex-col items-center justify-between gap-3 border-t border-bone/8 py-6 font-mono text-[10px] tracking-[0.18em] text-bone-faint uppercase md:flex-row">
        <span>
          © {new Date().getFullYear()} {BRAND.name}
        </span>
        <span>Built by hand · not by committee</span>
        <Link href="/risk-disclosure" className="hover:text-gold">
          Risk disclosure
        </Link>
      </div>
    </footer>
  );
}
