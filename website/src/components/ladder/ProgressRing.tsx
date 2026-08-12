"use client";

import { motion } from "motion/react";
import { cn } from "@/lib/utils";

/**
 * Animated progress ring. `value` is 0–1.
 */
export function ProgressRing({
  value,
  size = 88,
  stroke = 4,
  className,
  children,
  tone = "gold",
}: {
  value: number;
  size?: number;
  stroke?: number;
  className?: string;
  children?: React.ReactNode;
  tone?: "gold" | "barakah";
}) {
  const r = (size - stroke) / 2;
  const c = 2 * Math.PI * r;
  const color = tone === "gold" ? "#d9b45c" : "#6ee7b7";

  return (
    <div
      className={cn("relative shrink-0", className)}
      style={{ width: size, height: size }}
    >
      <svg width={size} height={size} className="-rotate-90">
        <circle
          cx={size / 2}
          cy={size / 2}
          r={r}
          fill="none"
          stroke="#ece6d9"
          strokeOpacity={0.1}
          strokeWidth={stroke}
        />
        <motion.circle
          cx={size / 2}
          cy={size / 2}
          r={r}
          fill="none"
          stroke={color}
          strokeWidth={stroke}
          strokeLinecap="round"
          strokeDasharray={c}
          initial={{ strokeDashoffset: c }}
          animate={{ strokeDashoffset: c * (1 - value) }}
          transition={{ duration: 0.9, ease: [0.16, 1, 0.3, 1] }}
          style={{
            filter: `drop-shadow(0 0 6px ${color}66)`,
          }}
        />
      </svg>
      {children && (
        <div className="absolute inset-0 flex flex-col items-center justify-center">
          {children}
        </div>
      )}
    </div>
  );
}
