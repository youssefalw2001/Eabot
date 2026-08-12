"use client";

import {
  motion,
  useInView,
  useMotionTemplate,
  useMotionValue,
  useReducedMotion,
  useSpring,
  useTransform,
  type Variants,
} from "motion/react";
import {
  useEffect,
  useRef,
  useState,
  type ElementType,
  type ReactNode,
} from "react";
import { cn } from "@/lib/utils";

const EASE_EXPO = [0.16, 1, 0.3, 1] as const;

/* ------------------------------------------------------------------------- */
/* FadeIn — the workhorse                                                    */
/* ------------------------------------------------------------------------- */

export function FadeIn({
  children,
  className,
  delay = 0,
  y = 28,
  duration = 0.9,
  once = true,
  as: Tag = "div",
}: {
  children: ReactNode;
  className?: string;
  delay?: number;
  y?: number;
  duration?: number;
  once?: boolean;
  as?: ElementType;
}) {
  const MotionTag = motion[Tag as "div"] ?? motion.div;
  return (
    <MotionTag
      className={className}
      initial={{ opacity: 0, y }}
      whileInView={{ opacity: 1, y: 0 }}
      viewport={{ once, margin: "-12% 0px -12% 0px" }}
      transition={{ duration, delay, ease: EASE_EXPO }}
    >
      {children}
    </MotionTag>
  );
}

/* ------------------------------------------------------------------------- */
/* SplitText — per-character or per-word mask reveal                          */
/* ------------------------------------------------------------------------- */

export function SplitText({
  text,
  className,
  charClassName,
  by = "char",
  delay = 0,
  stagger = 0.026,
  duration = 1,
  once = true,
}: {
  text: string;
  className?: string;
  charClassName?: string;
  by?: "char" | "word";
  delay?: number;
  stagger?: number;
  duration?: number;
  once?: boolean;
}) {
  const reduce = useReducedMotion();
  const units = by === "char" ? Array.from(text) : text.split(" ");

  // Reduced motion: no split, no transforms — but keep any gradient styling
  // that would otherwise have lived on the individual characters.
  if (reduce)
    return <span className={cn(className, charClassName)}>{text}</span>;

  const container: Variants = {
    hidden: {},
    show: { transition: { staggerChildren: stagger, delayChildren: delay } },
  };
  const child: Variants = {
    hidden: { y: "115%", rotate: 4, opacity: 0 },
    show: {
      y: "0%",
      rotate: 0,
      opacity: 1,
      transition: { duration, ease: EASE_EXPO },
    },
  };

  return (
    <motion.span
      className={cn("inline-flex flex-wrap", className)}
      variants={container}
      initial="hidden"
      whileInView="show"
      viewport={{ once, margin: "-8% 0px -8% 0px" }}
      aria-label={text}
    >
      {units.map((unit, i) => (
        <span
          key={`${unit}-${i}`}
          className="inline-block overflow-hidden"
          style={{ paddingBottom: "0.08em", marginBottom: "-0.08em" }}
          aria-hidden
        >
          <motion.span
            variants={child}
            className={cn("inline-block will-change-transform", charClassName)}
          >
            {unit === " " ? "\u00A0" : unit}
            {by === "word" && i < units.length - 1 ? "\u00A0" : ""}
          </motion.span>
        </span>
      ))}
    </motion.span>
  );
}

/* ------------------------------------------------------------------------- */
/* Magnetic — cursor-attracted wrapper                                       */
/* ------------------------------------------------------------------------- */

export function Magnetic({
  children,
  className,
  strength = 0.34,
}: {
  children: ReactNode;
  className?: string;
  strength?: number;
}) {
  const ref = useRef<HTMLDivElement>(null);
  const reduce = useReducedMotion();
  const x = useSpring(0, { stiffness: 150, damping: 15, mass: 0.4 });
  const y = useSpring(0, { stiffness: 150, damping: 15, mass: 0.4 });

  return (
    <motion.div
      ref={ref}
      className={cn("inline-flex", className)}
      style={{ x, y }}
      onPointerMove={(e) => {
        if (reduce || !ref.current) return;
        const r = ref.current.getBoundingClientRect();
        x.set((e.clientX - (r.left + r.width / 2)) * strength);
        y.set((e.clientY - (r.top + r.height / 2)) * strength);
      }}
      onPointerLeave={() => {
        x.set(0);
        y.set(0);
      }}
    >
      {children}
    </motion.div>
  );
}

/* ------------------------------------------------------------------------- */
/* Counter — odometer that counts when scrolled into view                    */
/* ------------------------------------------------------------------------- */

export function Counter({
  to,
  from = 0,
  duration = 1900,
  decimals = 0,
  prefix = "",
  suffix = "",
  className,
}: {
  to: number;
  from?: number;
  duration?: number;
  decimals?: number;
  prefix?: string;
  suffix?: string;
  className?: string;
}) {
  const ref = useRef<HTMLSpanElement>(null);
  const inView = useInView(ref, { once: true, margin: "-15% 0px" });
  const reduce = useReducedMotion();
  const [value, setValue] = useState(from);

  useEffect(() => {
    if (!inView) return;
    // Reduced motion collapses the duration to zero: the first frame lands on
    // the final value, so there is no separate code path to keep in sync.
    const dur = reduce ? 0 : duration;
    let raf = 0;
    const start = performance.now();
    const tick = (now: number) => {
      const t = dur <= 0 ? 1 : Math.min((now - start) / dur, 1);
      // easeOutExpo
      const eased = t === 1 ? 1 : 1 - Math.pow(2, -10 * t);
      setValue(from + (to - from) * eased);
      if (t < 1) raf = requestAnimationFrame(tick);
    };
    raf = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(raf);
  }, [inView, from, to, duration, reduce]);

  return (
    <span ref={ref} className={cn("tnum", className)}>
      {prefix}
      {value.toLocaleString("en-US", {
        minimumFractionDigits: decimals,
        maximumFractionDigits: decimals,
      })}
      {suffix}
    </span>
  );
}

/* ------------------------------------------------------------------------- */
/* TiltCard — 3D pointer tilt with a moving specular sheen                   */
/* ------------------------------------------------------------------------- */

export function TiltCard({
  children,
  className,
  max = 8,
}: {
  children: ReactNode;
  className?: string;
  max?: number;
}) {
  const ref = useRef<HTMLDivElement>(null);
  const reduce = useReducedMotion();
  const px = useMotionValue(0.5);
  const py = useMotionValue(0.5);
  const sx = useSpring(px, { stiffness: 220, damping: 26 });
  const sy = useSpring(py, { stiffness: 220, damping: 26 });

  const rotateY = useTransform(sx, [0, 1], [-max, max]);
  const rotateX = useTransform(sy, [0, 1], [max, -max]);
  const sheenX = useTransform(sx, [0, 1], [0, 100]);
  const sheenY = useTransform(sy, [0, 1], [0, 100]);
  const sheen = useMotionTemplate`radial-gradient(420px circle at ${sheenX}% ${sheenY}%, rgba(217,180,92,0.16), transparent 62%)`;

  return (
    <motion.div
      ref={ref}
      className={cn("relative [transform-style:preserve-3d]", className)}
      style={reduce ? undefined : { rotateX, rotateY, transformPerspective: 1000 }}
      onPointerMove={(e) => {
        if (reduce || !ref.current) return;
        const r = ref.current.getBoundingClientRect();
        px.set((e.clientX - r.left) / r.width);
        py.set((e.clientY - r.top) / r.height);
      }}
      onPointerLeave={() => {
        px.set(0.5);
        py.set(0.5);
      }}
    >
      {children}
      {!reduce && (
        <motion.div
          aria-hidden
          className="pointer-events-none absolute inset-0 rounded-[inherit] opacity-0 transition-opacity duration-500 group-hover:opacity-100"
          style={{ background: sheen }}
        />
      )}
    </motion.div>
  );
}

/* ------------------------------------------------------------------------- */
/* Parallax — subtle scroll-linked translate                                 */
/* ------------------------------------------------------------------------- */

export function ScrollProgressRail() {
  const [progress, setProgress] = useState(0);

  useEffect(() => {
    const onScroll = () => {
      const max = document.documentElement.scrollHeight - window.innerHeight;
      setProgress(max > 0 ? window.scrollY / max : 0);
    };
    onScroll();
    window.addEventListener("scroll", onScroll, { passive: true });
    window.addEventListener("resize", onScroll);
    return () => {
      window.removeEventListener("scroll", onScroll);
      window.removeEventListener("resize", onScroll);
    };
  }, []);

  return (
    <div
      aria-hidden
      className="fixed top-0 left-0 z-[9997] h-px w-full bg-transparent"
    >
      <div
        className="h-full origin-left bg-gradient-to-r from-gold-700 via-gold to-gold-100"
        style={{ transform: `scaleX(${progress})` }}
      />
    </div>
  );
}
