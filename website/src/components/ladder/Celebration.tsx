"use client";

import confetti from "canvas-confetti";
import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import { useEffect } from "react";
import { Button } from "@/components/ui/Button";
import { StarSeal } from "@/components/ui/Seal";
import { RUNGS, type Rung } from "@/content/ladder";
import { formatMoney } from "@/lib/utils";

const GOLD = ["#d9b45c", "#fdf6e3", "#c69a3c", "#f0d494", "#6ee7b7"];
const EASE = [0.16, 1, 0.3, 1] as const;

export function Celebration({
  rung,
  onClose,
}: {
  rung: Rung | null;
  onClose: () => void;
}) {
  const reduce = useReducedMotion();

  useEffect(() => {
    if (!rung || reduce) return;

    const burst = (originX: number, delay: number) =>
      window.setTimeout(() => {
        confetti({
          particleCount: 70,
          spread: 78,
          startVelocity: 42,
          decay: 0.91,
          scalar: 0.9,
          origin: { x: originX, y: 0.62 },
          colors: GOLD,
          disableForReducedMotion: true,
        });
      }, delay);

    const timers = [burst(0.3, 120), burst(0.7, 260), burst(0.5, 460)];
    return () => timers.forEach(clearTimeout);
  }, [rung, reduce]);

  // Escape to dismiss.
  useEffect(() => {
    if (!rung) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") onClose();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [rung, onClose]);

  const next = rung ? RUNGS[rung.index + 1] : undefined;

  return (
    <AnimatePresence>
      {rung && (
        <motion.div
          className="fixed inset-0 z-[9996] flex items-center justify-center p-5"
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
          transition={{ duration: 0.4 }}
          role="dialog"
          aria-modal="true"
          aria-label={`Rung ${rung.index} cleared`}
        >
          <button
            type="button"
            aria-label="Close"
            onClick={onClose}
            className="absolute inset-0 bg-void/85 backdrop-blur-md"
          />

          <motion.div
            initial={{ opacity: 0, scale: 0.92, y: 24 }}
            animate={{ opacity: 1, scale: 1, y: 0 }}
            exit={{ opacity: 0, scale: 0.96, y: 12 }}
            transition={{ duration: 0.7, ease: EASE }}
            className="panel glow-gold relative w-full max-w-lg overflow-hidden p-9 text-center"
          >
            {/* rotating halo */}
            <motion.div
              className="pointer-events-none absolute -top-24 left-1/2 -translate-x-1/2"
              animate={reduce ? undefined : { rotate: 360 }}
              transition={{ duration: 40, repeat: Infinity, ease: "linear" }}
            >
              <StarSeal
                className="h-72 w-72 text-gold/12"
                animate={false}
                strokeWidth={0.6}
              />
            </motion.div>

            <div className="relative flex flex-col items-center gap-5">
              <motion.span
                initial={{ scale: 0, rotate: -40 }}
                animate={{ scale: 1, rotate: 0 }}
                transition={{ delay: 0.15, duration: 0.9, ease: EASE }}
                className="pt-3 pb-1 font-arabic text-6xl leading-[1.5] text-gold-100"
              >
                {rung.arabic}
              </motion.span>

              <div className="flex flex-col gap-2">
                <span className="font-mono text-[10px] tracking-[0.3em] text-gold uppercase">
                  Rung {rung.index} cleared
                </span>
                <h2 className="font-display text-4xl leading-tight text-bone">
                  {rung.title}
                </h2>
              </div>

              <div className="my-1 h-px w-24 bg-gradient-to-r from-transparent via-gold to-transparent" />

              <div className="flex flex-col gap-1">
                <span className="font-mono text-[9px] tracking-[0.24em] text-bone-faint uppercase">
                  Unlocked
                </span>
                <span className="font-display text-2xl text-foil">
                  {rung.unlock}
                </span>
              </div>

              {next ? (
                <div className="mt-3 w-full rounded-lg border border-bone/10 bg-bone/3 p-4">
                  <span className="font-mono text-[9px] tracking-[0.2em] text-bone-faint uppercase">
                    Next — rung {next.index}
                  </span>
                  <p className="mt-1.5 text-sm text-bone">
                    {next.title}
                    {next.profitTarget > 0 && (
                      <span className="text-bone-dim">
                        {" "}
                        · {formatMoney(next.profitTarget)} cumulative
                      </span>
                    )}
                  </p>
                  <p className="mt-2 text-[11.5px] leading-relaxed text-bone-dim">
                    {next.promise}
                  </p>
                </div>
              ) : (
                <p className="mt-3 text-sm leading-relaxed text-gold-200 italic">
                  The ladder is finished. Now go build one for somebody else.
                </p>
              )}

              <Button onClick={onClose} className="mt-4" arrow>
                {next ? "Keep climbing" : "Alhamdulillah"}
              </Button>
            </div>
          </motion.div>
        </motion.div>
      )}
    </AnimatePresence>
  );
}
