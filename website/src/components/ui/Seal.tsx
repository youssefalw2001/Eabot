"use client";

import { motion } from "motion/react";
import { useId } from "react";
import { cn } from "@/lib/utils";

/** Builds an n-pointed star path (alternating outer/inner radii). */
function starPath(points: number, outer: number, inner: number, cx = 50, cy = 50) {
  const step = Math.PI / points;
  let d = "";
  for (let i = 0; i < points * 2; i++) {
    const r = i % 2 === 0 ? outer : inner;
    const a = i * step - Math.PI / 2;
    const x = cx + Math.cos(a) * r;
    const y = cy + Math.sin(a) * r;
    d += `${i === 0 ? "M" : "L"} ${x.toFixed(3)} ${y.toFixed(3)} `;
  }
  return d + "Z";
}

/** Regular polygon path. */
function polyPath(sides: number, r: number, rotate = 0, cx = 50, cy = 50) {
  let d = "";
  for (let i = 0; i < sides; i++) {
    const a = (i / sides) * Math.PI * 2 - Math.PI / 2 + rotate;
    const x = cx + Math.cos(a) * r;
    const y = cy + Math.sin(a) * r;
    d += `${i === 0 ? "M" : "L"} ${x.toFixed(3)} ${y.toFixed(3)} `;
  }
  return d + "Z";
}

/**
 * The RISQ seal — an eight-point khatim star inside concentric geometry.
 * Eight points: the classic Islamic star of order and completeness.
 */
export function StarSeal({
  className,
  animate = true,
  strokeWidth = 0.5,
}: {
  className?: string;
  animate?: boolean;
  strokeWidth?: number;
}) {
  return (
    <svg
      viewBox="0 0 100 100"
      className={cn("overflow-visible", className)}
      fill="none"
      aria-hidden
    >
      <g
        stroke="currentColor"
        strokeWidth={strokeWidth}
        strokeLinejoin="round"
        vectorEffect="non-scaling-stroke"
      >
        <motion.g
          animate={animate ? { rotate: 360 } : undefined}
          transition={{ duration: 90, repeat: Infinity, ease: "linear" }}
          style={{ originX: "50%", originY: "50%" }}
        >
          <circle cx="50" cy="50" r="47" opacity="0.28" />
          <circle cx="50" cy="50" r="41" opacity="0.16" />
          <path d={polyPath(8, 41, 0)} opacity="0.3" />
          <path d={polyPath(8, 41, Math.PI / 8)} opacity="0.3" />
        </motion.g>

        <motion.g
          animate={animate ? { rotate: -360 } : undefined}
          transition={{ duration: 60, repeat: Infinity, ease: "linear" }}
          style={{ originX: "50%", originY: "50%" }}
        >
          <path d={starPath(8, 34, 15)} opacity="0.95" />
          <path d={polyPath(4, 20, 0)} opacity="0.4" />
          <path d={polyPath(4, 20, Math.PI / 4)} opacity="0.4" />
        </motion.g>

        <motion.g
          animate={animate ? { rotate: 360 } : undefined}
          transition={{ duration: 34, repeat: Infinity, ease: "linear" }}
          style={{ originX: "50%", originY: "50%" }}
        >
          <path d={starPath(8, 13, 5.5)} opacity="0.75" />
        </motion.g>

        <circle cx="50" cy="50" r="2" fill="currentColor" stroke="none" opacity="0.9" />
      </g>
    </svg>
  );
}

/** Compact wordmark lockup. */
export function Wordmark({ className }: { className?: string }) {
  return (
    <span className={cn("flex items-center gap-2.5", className)}>
      <StarSeal className="h-7 w-7 text-gold" strokeWidth={0.9} />
      <span className="font-display text-2xl leading-none tracking-[0.12em] text-bone">
        RISQ
      </span>
    </span>
  );
}

/**
 * Tiling girih lattice — the quiet texture under every dark section.
 */
export function GirihField({
  className,
  opacity = 0.18,
  size = 120,
}: {
  className?: string;
  opacity?: number;
  size?: number;
}) {
  const id = useId().replace(/:/g, "");
  return (
    <svg
      className={cn("pointer-events-none absolute inset-0 h-full w-full", className)}
      aria-hidden
      style={{ opacity }}
    >
      <defs>
        <pattern
          id={`girih-${id}`}
          width={size}
          height={size}
          patternUnits="userSpaceOnUse"
          patternTransform="rotate(0)"
        >
          <g
            fill="none"
            stroke="currentColor"
            strokeWidth="0.6"
            transform={`scale(${size / 100})`}
          >
            <path d={starPath(8, 30, 13)} />
            <path d={polyPath(8, 30, Math.PI / 8)} opacity="0.5" />
            {/* corner quarter-stars complete the tile across edges */}
            <path d={starPath(8, 14, 6, 0, 0)} opacity="0.6" />
            <path d={starPath(8, 14, 6, 100, 0)} opacity="0.6" />
            <path d={starPath(8, 14, 6, 0, 100)} opacity="0.6" />
            <path d={starPath(8, 14, 6, 100, 100)} opacity="0.6" />
            <line x1="0" y1="50" x2="20" y2="50" opacity="0.35" />
            <line x1="80" y1="50" x2="100" y2="50" opacity="0.35" />
            <line x1="50" y1="0" x2="50" y2="20" opacity="0.35" />
            <line x1="50" y1="80" x2="50" y2="100" opacity="0.35" />
          </g>
        </pattern>
      </defs>
      <rect width="100%" height="100%" fill={`url(#girih-${id})`} />
    </svg>
  );
}

/** Thin ornamental divider with a centre star. */
export function Divider({ className }: { className?: string }) {
  return (
    <div className={cn("flex items-center gap-4", className)}>
      <span className="h-px flex-1 bg-gradient-to-r from-transparent via-gold/30 to-gold/40" />
      <StarSeal className="h-4 w-4 shrink-0 text-gold/70" animate={false} strokeWidth={1.1} />
      <span className="h-px flex-1 bg-gradient-to-l from-transparent via-gold/30 to-gold/40" />
    </div>
  );
}
