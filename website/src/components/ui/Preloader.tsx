"use client";

import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import { useEffect, useState } from "react";
import { StarSeal } from "./Seal";
import { BRAND } from "@/content/site";

const EASE = [0.87, 0, 0.13, 1] as const;
const DURATION = 2100;

/**
 * Entry sequence: counter climbs, seal resolves, curtain splits.
 * Shown once per browser session so it never becomes annoying.
 */
export function Preloader() {
  const reduce = useReducedMotion();
  const [active, setActive] = useState(true);
  const [count, setCount] = useState(0);

  useEffect(() => {
    // Storage throws in some privacy modes and in sandboxed frames — never let
    // that take the whole page down with it.
    let seen: string | null = null;
    try {
      seen = sessionStorage.getItem("risq-intro");
    } catch {
      seen = null;
    }

    if (seen || reduce) {
      // Justified setState-in-effect: the server cannot know whether this
      // session has already seen the intro, so the overlay must be rendered
      // during SSR and then dismissed once sessionStorage is readable. There is
      // no derivable alternative that avoids a flash of unstyled content.
      // eslint-disable-next-line react-hooks/set-state-in-effect
      setActive(false);
      return;
    }

    document.body.style.overflow = "hidden";
    const start = performance.now();
    let raf = 0;
    let done = false;

    const finish = () => {
      if (done) return;
      done = true;
      setCount(100);
      try {
        sessionStorage.setItem("risq-intro", "1");
      } catch {
        /* non-fatal */
      }
      window.setTimeout(() => {
        setActive(false);
        document.body.style.overflow = "";
        window.scrollTo(0, 0);
      }, 320);
    };

    const tick = (now: number) => {
      const t = Math.min((now - start) / DURATION, 1);
      const eased = 1 - Math.pow(1 - t, 3);
      setCount(Math.round(eased * 100));
      if (t < 1) raf = requestAnimationFrame(tick);
      else finish();
    };
    raf = requestAnimationFrame(tick);

    // Safety net: rAF is throttled to a standstill in background tabs, which
    // would otherwise leave a visitor staring at a frozen 0%.
    const failsafe = window.setTimeout(finish, DURATION + 1200);

    return () => {
      cancelAnimationFrame(raf);
      window.clearTimeout(failsafe);
      document.body.style.overflow = "";
    };
  }, [reduce]);

  return (
    <AnimatePresence>
      {active && (
        <motion.div
          className="fixed inset-0 z-[10000] flex items-center justify-center overflow-hidden bg-void"
          exit={{ opacity: 1 }}
          transition={{ duration: 1.1 }}
        >
          {/* Curtain halves */}
          <motion.div
            className="absolute inset-x-0 top-0 h-1/2 border-b border-gold/10 bg-void"
            exit={{ y: "-101%" }}
            transition={{ duration: 1.05, ease: EASE }}
          />
          <motion.div
            className="absolute inset-x-0 bottom-0 h-1/2 border-t border-gold/10 bg-void"
            exit={{ y: "101%" }}
            transition={{ duration: 1.05, ease: EASE }}
          />

          {/* Centre lockup */}
          <motion.div
            className="relative z-10 flex flex-col items-center gap-8"
            exit={{ opacity: 0, scale: 0.94, filter: "blur(6px)" }}
            transition={{ duration: 0.5, ease: EASE }}
          >
            <div className="relative">
              <StarSeal className="h-28 w-28 text-gold/80" strokeWidth={0.8} />
              <motion.div
                className="absolute inset-0 rounded-full bg-gold/10 blur-2xl"
                animate={{ opacity: [0.2, 0.55, 0.2] }}
                transition={{ duration: 2.4, repeat: Infinity }}
              />
            </div>

            <div className="flex flex-col items-center gap-3">
              <span className="font-arabic text-3xl text-gold-200/90">
                {BRAND.arabic}
              </span>
              <div className="h-px w-24 overflow-hidden bg-bone/10">
                <motion.div
                  className="h-full bg-gold"
                  initial={{ scaleX: 0 }}
                  animate={{ scaleX: count / 100 }}
                  style={{ originX: 0 }}
                  transition={{ ease: "linear", duration: 0.1 }}
                />
              </div>
              <span className="font-mono text-[10px] tracking-[0.4em] text-bone-faint uppercase">
                Loading provision
              </span>
            </div>
          </motion.div>

          {/* Counter */}
          <div className="absolute right-6 bottom-6 z-10 flex items-end gap-1 md:right-12 md:bottom-10">
            <span className="tnum font-display text-6xl leading-none text-bone md:text-8xl">
              {count}
            </span>
            <span className="mb-2 font-mono text-xs text-gold">%</span>
          </div>
        </motion.div>
      )}
    </AnimatePresence>
  );
}
