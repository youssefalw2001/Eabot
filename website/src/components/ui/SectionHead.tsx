"use client";

import { SplitText } from "./Motion";
import { cn } from "@/lib/utils";

/**
 * Shared section header: numbered eyebrow, split-reveal heading, optional sub.
 */
export function SectionHead({
  eyebrow,
  heading,
  sub,
  index,
  align = "left",
  className,
  headingClassName,
}: {
  eyebrow: string;
  heading: string;
  sub?: string;
  index?: string;
  align?: "left" | "center";
  className?: string;
  headingClassName?: string;
}) {
  const centered = align === "center";

  return (
    <div
      className={cn(
        "flex flex-col gap-6",
        centered && "items-center text-center",
        className,
      )}
    >
      <div className="flex items-center gap-3">
        {index && (
          <span className="font-mono text-[10px] text-gold/50">{index}</span>
        )}
        <span className="h-px w-8 bg-gold/40" />
        <span className="eyebrow">{eyebrow}</span>
      </div>

      <h2
        className={cn(
          "font-display text-[clamp(2.1rem,5.2vw,4.4rem)] leading-[0.98] tracking-[-0.025em]",
          headingClassName,
        )}
      >
        <SplitText
          text={heading}
          by="word"
          stagger={0.045}
          charClassName="text-bone-gradient"
        />
      </h2>

      {sub && (
        <p
          className={cn(
            "max-w-2xl text-sm leading-relaxed text-bone-dim md:text-[0.95rem]",
            centered && "mx-auto",
          )}
        >
          {sub}
        </p>
      )}
    </div>
  );
}
