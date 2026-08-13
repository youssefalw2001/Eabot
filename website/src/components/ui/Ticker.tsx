"use client";

import { StarSeal } from "./Seal";
import { cn } from "@/lib/utils";

/**
 * Infinite marquee. The track is duplicated and translated -50%, so the loop
 * is seamless regardless of content width.
 */
export function Ticker({
  items,
  className,
  slow = false,
  reverse = false,
}: {
  items: string[];
  className?: string;
  slow?: boolean;
  reverse?: boolean;
}) {
  const track = [...items, ...items];

  return (
    <div className={cn("mask-fade-x relative overflow-hidden", className)}>
      <div
        className={cn(
          "flex w-max items-center gap-8",
          slow ? "animate-marquee-slow" : "animate-marquee",
        )}
        style={reverse ? { animationDirection: "reverse" } : undefined}
      >
        {track.map((item, i) => (
          <span key={`${item}-${i}`} className="flex items-center gap-8">
            <span className="font-display text-2xl whitespace-nowrap text-bone-dim/70 md:text-3xl">
              {item}
            </span>
            <StarSeal
              className="h-3 w-3 shrink-0 text-gold/50"
              animate={false}
              strokeWidth={1.4}
            />
          </span>
        ))}
      </div>
    </div>
  );
}
