"use client";

import { useEffect, useState } from "react";
import {
  AnimatePresence,
  motion,
  useMotionValue,
  useReducedMotion,
  useSpring,
} from "motion/react";
import { useMediaQuery, useMounted } from "@/hooks/useQuality";

/**
 * Custom cursor: a gold ring that lags behind a precise dot, expands over
 * interactive elements and can carry a label via `data-cursor="Label"`.
 * Only engages on fine-pointer devices, never under reduced-motion.
 */
export function Cursor() {
  const reduce = useReducedMotion();
  const fine = useMediaQuery("(hover: hover) and (pointer: fine)");
  const mounted = useMounted();
  const enabled = mounted && fine && !reduce;

  const [variant, setVariant] = useState<"default" | "hover" | "label">("default");
  const [label, setLabel] = useState("");
  const [visible, setVisible] = useState(false);

  const x = useMotionValue(-100);
  const y = useMotionValue(-100);
  const ringX = useSpring(x, { stiffness: 320, damping: 30, mass: 0.45 });
  const ringY = useSpring(y, { stiffness: 320, damping: 30, mass: 0.45 });

  useEffect(() => {
    if (!enabled) return;

    document.documentElement.classList.add("risq-cursor");

    const onMove = (e: PointerEvent) => {
      x.set(e.clientX);
      y.set(e.clientY);
      setVisible(true);

      const target = (e.target as HTMLElement | null)?.closest?.(
        "[data-cursor], a, button, input, select, textarea, [role='button']",
      ) as HTMLElement | null;

      if (!target) {
        setVariant("default");
        setLabel("");
        return;
      }
      const custom = target.getAttribute("data-cursor");
      if (custom) {
        setLabel(custom);
        setVariant("label");
      } else {
        setLabel("");
        setVariant("hover");
      }
    };

    const onLeave = () => setVisible(false);

    window.addEventListener("pointermove", onMove, { passive: true });
    document.addEventListener("pointerleave", onLeave);
    return () => {
      window.removeEventListener("pointermove", onMove);
      document.removeEventListener("pointerleave", onLeave);
      document.documentElement.classList.remove("risq-cursor");
    };
  }, [enabled, x, y]);

  if (!enabled) return null;

  const ringSize = variant === "label" ? 76 : variant === "hover" ? 52 : 30;

  return (
    <div
      aria-hidden
      className="pointer-events-none fixed inset-0 z-[9999] hidden md:block"
      style={{ opacity: visible ? 1 : 0, transition: "opacity 220ms ease" }}
    >
      {/* Trailing ring */}
      <motion.div
        className="absolute top-0 left-0 flex items-center justify-center rounded-full border border-gold/70"
        style={{
          x: ringX,
          y: ringY,
          translateX: "-50%",
          translateY: "-50%",
          mixBlendMode: "difference",
        }}
        animate={{
          width: ringSize,
          height: ringSize,
          backgroundColor:
            variant === "label" ? "rgba(217,180,92,0.92)" : "rgba(217,180,92,0)",
        }}
        transition={{ type: "spring", stiffness: 260, damping: 24 }}
      >
        <AnimatePresence>
          {variant === "label" && (
            <motion.span
              key={label}
              initial={{ opacity: 0, scale: 0.6 }}
              animate={{ opacity: 1, scale: 1 }}
              exit={{ opacity: 0, scale: 0.6 }}
              transition={{ duration: 0.18 }}
              className="px-1 text-center font-mono text-[9px] leading-tight tracking-[0.14em] text-void uppercase"
            >
              {label}
            </motion.span>
          )}
        </AnimatePresence>
      </motion.div>

      {/* Precise dot */}
      <motion.div
        className="absolute top-0 left-0 h-1 w-1 rounded-full bg-gold-100"
        style={{ x, y, translateX: "-50%", translateY: "-50%" }}
        animate={{ opacity: variant === "label" ? 0 : 1 }}
      />
    </div>
  );
}
