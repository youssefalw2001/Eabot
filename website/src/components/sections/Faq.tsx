"use client";

import { AnimatePresence, motion } from "motion/react";
import { useState } from "react";
import { SectionHead } from "@/components/ui/SectionHead";
import { FadeIn } from "@/components/ui/Motion";
import { FAQ } from "@/content/site";
import { cn } from "@/lib/utils";

const EASE = [0.16, 1, 0.3, 1] as const;

function Row({
  item,
  index,
  open,
  onToggle,
}: {
  item: (typeof FAQ)[number];
  index: number;
  open: boolean;
  onToggle: () => void;
}) {
  return (
    <FadeIn delay={index * 0.04} y={16}>
      <div
        className={cn(
          "border-b border-bone/8 transition-colors duration-500",
          open && "border-gold/25",
        )}
      >
        <button
          type="button"
          onClick={onToggle}
          aria-expanded={open}
          className="group flex w-full items-start gap-5 py-6 text-left"
        >
          <span
            className={cn(
              "mt-1.5 font-mono text-[10px] transition-colors duration-500",
              open ? "text-gold" : "text-bone-faint",
            )}
          >
            {String(index + 1).padStart(2, "0")}
          </span>

          <span
            className={cn(
              "flex-1 font-display text-xl leading-snug transition-colors duration-500 md:text-2xl",
              open ? "text-bone" : "text-bone-dim group-hover:text-bone",
            )}
          >
            {item.q}
          </span>

          {/* plus → minus */}
          <span className="relative mt-2 block h-3 w-3 shrink-0">
            <span
              className={cn(
                "absolute top-1/2 left-0 h-px w-full -translate-y-1/2 transition-colors duration-500",
                open ? "bg-gold" : "bg-bone-dim group-hover:bg-gold",
              )}
            />
            <span
              className={cn(
                "absolute top-0 left-1/2 h-full w-px -translate-x-1/2 transition-all duration-500",
                open
                  ? "rotate-90 bg-gold opacity-0"
                  : "bg-bone-dim group-hover:bg-gold",
              )}
            />
          </span>
        </button>

        <AnimatePresence initial={false}>
          {open && (
            <motion.div
              initial={{ height: 0, opacity: 0 }}
              animate={{ height: "auto", opacity: 1 }}
              exit={{ height: 0, opacity: 0 }}
              transition={{ duration: 0.5, ease: EASE }}
              className="overflow-hidden"
            >
              <p className="max-w-3xl pb-7 pl-10 text-[13.5px] leading-relaxed text-bone-dim">
                {item.a}
              </p>
            </motion.div>
          )}
        </AnimatePresence>
      </div>
    </FadeIn>
  );
}

export function Faq() {
  const [open, setOpen] = useState<number | null>(0);

  return (
    <section
      id="faq"
      className="relative isolate overflow-hidden border-t border-bone/8 py-28 md:py-40"
    >
      <div className="container-risq relative">
        <div className="grid gap-14 lg:grid-cols-[0.75fr_1.25fr] lg:gap-20">
          <div className="lg:sticky lg:top-28 lg:self-start">
            <SectionHead
              eyebrow="Straight answers"
              heading="The questions we refuse to dodge."
              index="07"
            />
            <p className="mt-7 max-w-sm text-[13px] leading-relaxed text-bone-faint">
              If an answer below sounds less exciting than what another vendor
              told you, that is the answer being honest rather than the answer
              being worse.
            </p>
          </div>

          <div>
            {FAQ.map((item, i) => (
              <Row
                key={item.q}
                item={item}
                index={i}
                open={open === i}
                onToggle={() => setOpen(open === i ? null : i)}
              />
            ))}
          </div>
        </div>
      </div>
    </section>
  );
}
