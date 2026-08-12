"use client";

import { SectionHead } from "@/components/ui/SectionHead";
import { FadeIn, TiltCard } from "@/components/ui/Motion";
import { ButtonLink } from "@/components/ui/Button";
import { StarSeal } from "@/components/ui/Seal";
import { PRICING } from "@/content/site";
import { cn } from "@/lib/utils";

export function Pricing() {
  return (
    <section
      id="access"
      className="relative isolate overflow-hidden border-t border-bone/8 bg-obsidian/40 py-28 md:py-40"
    >
      <div className="pointer-events-none absolute top-1/3 left-1/2 h-[30rem] w-[60rem] -translate-x-1/2 rounded-full bg-[radial-gradient(ellipse,rgba(217,180,92,0.07),transparent_70%)] blur-3xl" />

      <div className="container-risq relative">
        <SectionHead
          eyebrow={PRICING.eyebrow}
          heading={PRICING.heading}
          sub={PRICING.sub}
          index="06"
          align="center"
        />

        <div className="mt-16 grid gap-5 md:mt-24 lg:grid-cols-3">
          {PRICING.tiers.map((tier, i) => (
            <FadeIn key={tier.id} delay={i * 0.09} className="group h-full">
              <TiltCard max={5} className="h-full">
                <div
                  className={cn(
                    "relative flex h-full flex-col gap-7 overflow-hidden rounded-2xl border p-7 transition-colors duration-700 md:p-8",
                    tier.featured
                      ? "border-gold/45 bg-gradient-to-b from-gold/10 via-carbon to-void glow-gold"
                      : "border-bone/10 bg-gradient-to-b from-carbon to-void hover:border-gold/30",
                  )}
                >
                  {tier.featured && (
                    <>
                      <StarSeal className="pointer-events-none absolute -top-10 -right-10 h-40 w-40 text-gold/10" />
                      <span className="absolute top-0 right-7 rounded-b-md border-x border-b border-gold/40 bg-gold/15 px-3 py-1 font-mono text-[9px] tracking-[0.2em] text-gold uppercase">
                        most climb this
                      </span>
                    </>
                  )}

                  <div className="flex flex-col gap-2">
                    <div className="flex items-baseline gap-3">
                      <h3 className="font-display text-3xl text-bone">
                        {tier.name}
                      </h3>
                      <span className="font-arabic text-xl text-gold/70">
                        {tier.arabic}
                      </span>
                    </div>
                    <p className="text-[12.5px] leading-relaxed text-bone-dim">
                      {tier.pitch}
                    </p>
                  </div>

                  <div className="flex items-end gap-2">
                    <span className="font-display text-5xl text-foil">
                      {tier.price}
                    </span>
                    <span className="mb-2 font-mono text-[10px] tracking-[0.16em] text-bone-faint uppercase">
                      {tier.period}
                    </span>
                  </div>

                  <ul className="flex flex-col gap-3">
                    {tier.features.map((f) => (
                      <li
                        key={f}
                        className="flex items-start gap-3 text-[12.5px] leading-snug text-bone-dim"
                      >
                        <StarSeal
                          className="mt-0.5 h-3 w-3 shrink-0 text-gold/70"
                          animate={false}
                          strokeWidth={1.6}
                        />
                        {f}
                      </li>
                    ))}
                  </ul>

                  <div className="mt-auto pt-2">
                    <ButtonLink
                      href={`mailto:salam@risq.trade?subject=RISQ%20${tier.name}%20access`}
                      variant={tier.featured ? "gold" : "ghost"}
                      className="w-full"
                      magnetic={false}
                    >
                      {tier.cta}
                    </ButtonLink>
                  </div>
                </div>
              </TiltCard>
            </FadeIn>
          ))}
        </div>

        <FadeIn className="mt-8 text-center">
          <p className="font-mono text-[10px] tracking-[0.18em] text-blood/80 uppercase">
            {PRICING.note}
          </p>
        </FadeIn>
      </div>
    </section>
  );
}
