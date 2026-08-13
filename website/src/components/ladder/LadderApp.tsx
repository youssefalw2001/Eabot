"use client";

import { motion } from "motion/react";
import { useState } from "react";
import { Button } from "@/components/ui/Button";
import { Divider, GirihField, StarSeal } from "@/components/ui/Seal";
import { Counter, FadeIn, SplitText } from "@/components/ui/Motion";
import { ProgressRing } from "./ProgressRing";
import { RungPanel } from "./RungPanel";
import { Celebration } from "./Celebration";
import { useLadder } from "@/hooks/useLadder";
import { MAX_XP, RUNGS } from "@/content/ladder";
import { formatMoney } from "@/lib/utils";
import { cn } from "@/lib/utils";

const EASE = [0.16, 1, 0.3, 1] as const;

/* ------------------------------------------------------------------------- */
/* Rung rail                                                                 */
/* ------------------------------------------------------------------------- */

function RungRail({
  perRung,
  selected,
  currentIndex,
  unlockedThrough,
  onSelect,
}: {
  perRung: ReturnType<typeof useLadder>["perRung"];
  selected: number;
  currentIndex: number;
  unlockedThrough: number;
  onSelect: (i: number) => void;
}) {
  return (
    <div className="hide-scrollbar -mx-5 flex gap-2.5 overflow-x-auto px-5 pb-2 lg:mx-0 lg:flex-col lg:overflow-visible lg:px-0">
      {perRung.map(({ rung, done, total, complete, progress }, i) => {
        const locked = i > unlockedThrough;
        const isCurrent = i === currentIndex && !complete;
        const isSelected = i === selected;

        return (
          <button
            key={rung.id}
            type="button"
            onClick={() => onSelect(i)}
            data-cursor={locked ? "Locked" : `Rung ${rung.index}`}
            className={cn(
              "group relative flex min-w-[13rem] shrink-0 items-center gap-4 rounded-xl border p-4 text-left transition-all duration-500 lg:min-w-0",
              isSelected
                ? "border-gold/50 bg-gold/8"
                : "border-bone/8 bg-bone/2 hover:border-gold/25 hover:bg-bone/4",
              locked && "opacity-50",
            )}
          >
            {/* current-rung pulse */}
            {isCurrent && (
              <motion.span
                className="absolute -left-px top-1/2 h-8 w-[2px] -translate-y-1/2 rounded-full bg-gold"
                animate={{ opacity: [0.4, 1, 0.4] }}
                transition={{ duration: 2.2, repeat: Infinity }}
              />
            )}

            <ProgressRing
              value={progress}
              size={44}
              stroke={3}
              tone={complete ? "barakah" : "gold"}
            >
              {complete ? (
                <svg
                  viewBox="0 0 16 16"
                  className="h-3.5 w-3.5 text-barakah-300"
                  fill="none"
                  stroke="currentColor"
                  strokeWidth="2.2"
                  strokeLinecap="round"
                >
                  <path d="M3 8.5 L6.5 12 L13 4.5" />
                </svg>
              ) : locked ? (
                <svg
                  viewBox="0 0 16 16"
                  className="h-3.5 w-3.5 text-bone-faint"
                  fill="none"
                  stroke="currentColor"
                  strokeWidth="1.4"
                >
                  <rect x="3.5" y="7" width="9" height="6.5" rx="1.4" />
                  <path d="M5.8 7V5.2a2.2 2.2 0 0 1 4.4 0V7" />
                </svg>
              ) : (
                <span className="tnum font-mono text-[10px] text-bone-dim">
                  {done}/{total}
                </span>
              )}
            </ProgressRing>

            <div className="flex min-w-0 flex-col gap-0.5">
              <span className="font-mono text-[8.5px] tracking-[0.2em] text-gold/60 uppercase">
                Rung {rung.index}
              </span>
              <span
                className={cn(
                  "truncate text-[13.5px] transition-colors duration-500",
                  isSelected ? "text-bone" : "text-bone-dim",
                )}
              >
                {rung.title}
              </span>
              <span className="tnum font-mono text-[9px] text-bone-faint">
                {rung.profitTarget === 0
                  ? "setup gate"
                  : formatMoney(rung.profitTarget, { compact: true })}
              </span>
            </div>
          </button>
        );
      })}
    </div>
  );
}

/* ------------------------------------------------------------------------- */
/* Header                                                                    */
/* ------------------------------------------------------------------------- */

function StatusBar({
  ladder,
  onReset,
}: {
  ladder: ReturnType<typeof useLadder>;
  onReset: () => void;
}) {
  const { rank, xp, overall, rungsDone, tasksDone, totalTasks, state } = ladder;
  const xpPct = Math.min(xp / MAX_XP, 1);

  return (
    <div className="panel relative overflow-hidden p-6 md:p-8">
      <GirihField className="text-gold" opacity={0.05} size={120} />

      <div className="relative grid gap-8 lg:grid-cols-[auto_1fr_auto] lg:items-center">
        {/* Overall ring */}
        <div className="flex items-center gap-5">
          <ProgressRing value={overall} size={96} stroke={5}>
            <span className="tnum font-display text-2xl text-bone">
              <Counter to={Math.round(overall * 100)} suffix="%" />
            </span>
            <span className="font-mono text-[8px] tracking-[0.2em] text-bone-faint uppercase">
              climbed
            </span>
          </ProgressRing>

          <div className="flex flex-col gap-1">
            <span className="font-mono text-[9px] tracking-[0.22em] text-bone-faint uppercase">
              Rank
            </span>
            <span className="font-display text-2xl leading-tight text-bone">
              {rank.current.name}
            </span>
            <span className="font-arabic text-lg text-gold/70">
              {rank.current.arabic}
            </span>
          </div>
        </div>

        {/* XP */}
        <div className="flex flex-col gap-3">
          <div className="flex items-baseline justify-between gap-4">
            <span className="font-mono text-[9px] tracking-[0.22em] text-bone-faint uppercase">
              Experience
            </span>
            <span className="tnum font-mono text-[10px] text-gold">
              {xp.toLocaleString()} / {MAX_XP.toLocaleString()} XP
            </span>
          </div>

          <div className="relative h-2 overflow-hidden rounded-full bg-bone/8">
            <motion.div
              className="absolute inset-y-0 left-0 rounded-full bg-gradient-to-r from-gold-700 via-gold to-gold-100"
              initial={{ width: 0 }}
              animate={{ width: `${xpPct * 100}%` }}
              transition={{ duration: 1, ease: EASE }}
            />
            <motion.div
              className="absolute inset-y-0 w-16 bg-gradient-to-r from-transparent via-white/35 to-transparent"
              animate={{ x: ["-4rem", "26rem"] }}
              transition={{ duration: 3.4, repeat: Infinity, ease: "easeInOut" }}
            />
          </div>

          {rank.next && (
            <span className="font-mono text-[9.5px] text-bone-faint">
              {(rank.next.at - xp).toLocaleString()} XP to{" "}
              <span className="text-bone-dim">{rank.next.name}</span>
            </span>
          )}
        </div>

        {/* Counters */}
        <div className="flex gap-8">
          {[
            { k: "Rungs", v: `${rungsDone}/${RUNGS.length}` },
            { k: "Tasks", v: `${tasksDone}/${totalTasks}` },
            {
              k: "Streak",
              v: state.streak > 0 ? `${state.streak}d` : "—",
            },
          ].map((s) => (
            <div key={s.k} className="flex flex-col gap-1">
              <span className="font-mono text-[9px] tracking-[0.2em] text-bone-faint uppercase">
                {s.k}
              </span>
              <span className="tnum font-display text-2xl text-bone">
                {s.v}
              </span>
            </div>
          ))}
        </div>
      </div>

      <div className="relative mt-7 flex flex-wrap items-center justify-between gap-4 border-t border-bone/8 pt-5">
        <p className="max-w-lg text-[11px] leading-relaxed text-bone-faint">
          Progress is stored in this browser and nowhere else. No account, no
          email, no server — which also means clearing your browser data clears
          your ladder.
        </p>
        <button
          type="button"
          onClick={onReset}
          className="font-mono text-[9.5px] tracking-[0.2em] text-bone-faint uppercase transition-colors hover:text-blood"
        >
          Reset progress
        </button>
      </div>
    </div>
  );
}

/* ------------------------------------------------------------------------- */
/* Capital setup                                                             */
/* ------------------------------------------------------------------------- */

function CapitalSetup({
  capital,
  onChange,
}: {
  capital: number;
  onChange: (v: number) => void;
}) {
  const pct = ((capital - 200) / (50000 - 200)) * 100;

  return (
    <div className="panel-solid flex flex-col gap-4 p-6">
      <div className="flex items-baseline justify-between gap-4">
        <span className="font-mono text-[10px] tracking-[0.22em] text-gold/70 uppercase">
          Your starting capital
        </span>
        <span className="tnum font-display text-2xl text-bone">
          {formatMoney(capital)}
        </span>
      </div>

      <input
        type="range"
        min={200}
        max={50000}
        step={100}
        value={capital}
        onChange={(e) => onChange(Number(e.target.value))}
        aria-label="Starting capital"
        className="risq-range"
        style={{ ["--range-pct" as string]: `${pct}%` }}
      />

      <p className="text-[11.5px] leading-relaxed text-bone-dim">
        Used only to translate each rung&apos;s risk percentage into a real
        dollar figure, so &ldquo;0.5% per trade&rdquo; stops being abstract. It
        never leaves your browser.
      </p>
    </div>
  );
}

/* ------------------------------------------------------------------------- */

export function LadderApp() {
  const ladder = useLadder();
  /**
   * `null` means "follow my progress automatically". Once the visitor picks a
   * rung themselves we respect that. Deriving it this way avoids an effect that
   * would otherwise fight the loaded state on mount.
   */
  const [picked, setPicked] = useState<number | null>(null);
  const [confirmReset, setConfirmReset] = useState(false);
  const selected = picked ?? ladder.currentIndex;
  const setSelected = setPicked;

  if (!ladder.ready) {
    return (
      <div className="container-risq flex min-h-[60vh] items-center justify-center">
        <div className="flex flex-col items-center gap-4">
          <StarSeal className="h-14 w-14 text-gold/40" />
          <span className="font-mono text-[10px] tracking-[0.3em] text-bone-faint uppercase">
            Loading your ladder
          </span>
        </div>
      </div>
    );
  }

  const active = ladder.perRung[selected];
  const locked = selected > ladder.unlockedThrough;

  return (
    <>
      <section className="relative isolate overflow-hidden pt-32 pb-16 md:pt-40">
        <GirihField className="text-gold" opacity={0.04} size={170} />
        <div className="pointer-events-none absolute -top-32 left-1/2 h-[28rem] w-[52rem] -translate-x-1/2 rounded-full bg-[radial-gradient(ellipse,rgba(217,180,92,0.1),transparent_70%)] blur-3xl" />

        <div className="container-risq relative">
          <div className="flex flex-col gap-5">
            <div className="flex items-center gap-3">
              <span className="h-px w-8 bg-gold/40" />
              <span className="eyebrow">The RISQ Ladder</span>
            </div>

            <h1 className="max-w-4xl font-display text-[clamp(2.4rem,6.5vw,5rem)] leading-[0.95] tracking-[-0.03em]">
              <SplitText
                text="From your first thousand to your hundredth."
                by="word"
                stagger={0.05}
                charClassName="text-bone-gradient"
              />
            </h1>

            <p className="max-w-2xl text-sm leading-relaxed text-bone-dim md:text-[0.95rem]">
              Eight rungs. Forty tasks. Each rung has a hard risk ceiling, a
              withdrawal rule and one discipline to master. Rungs unlock in
              order and you cannot skip — because skipping is the thing that
              kills accounts.
            </p>
          </div>

          <Divider className="my-12" />

          <StatusBar
            ladder={ladder}
            onReset={() => setConfirmReset(true)}
          />
        </div>
      </section>

      <section className="relative pb-32">
        <div className="container-risq">
          <div className="grid gap-8 lg:grid-cols-[19rem_1fr] lg:gap-10">
            <div className="flex flex-col gap-5 lg:sticky lg:top-28 lg:self-start">
              <RungRail
                perRung={ladder.perRung}
                selected={selected}
                currentIndex={ladder.currentIndex}
                unlockedThrough={ladder.unlockedThrough}
                onSelect={setSelected}
              />
              <CapitalSetup
                capital={ladder.state.capital}
                onChange={ladder.setCapital}
              />
            </div>

            <RungPanel
              rung={active.rung}
              tasks={ladder.state.tasks}
              locked={locked}
              capital={ladder.state.capital}
              done={active.done}
              onToggle={(taskId) => ladder.toggleTask(active.rung.id, taskId)}
            />
          </div>

          {/* --- Full map ---------------------------------------------------- */}
          <FadeIn className="mt-20">
            <div className="mb-6 flex items-center gap-3">
              <span className="h-px w-8 bg-gold/40" />
              <span className="eyebrow">The whole climb</span>
            </div>

            <div className="grid gap-px overflow-hidden rounded-xl border border-bone/8 bg-bone/5 sm:grid-cols-2 lg:grid-cols-4">
              {ladder.perRung.map(({ rung, done, total, complete }, i) => (
                <button
                  key={rung.id}
                  type="button"
                  onClick={() => setSelected(i)}
                  className={cn(
                    "flex flex-col gap-3 bg-void p-5 text-left transition-colors duration-500 hover:bg-carbon",
                    i > ladder.unlockedThrough && "opacity-45",
                  )}
                >
                  <div className="flex items-center justify-between gap-3">
                    <span className="font-arabic text-2xl text-gold-200/80">
                      {rung.arabic}
                    </span>
                    <span
                      className={cn(
                        "tnum font-mono text-[9px] tracking-[0.14em] uppercase",
                        complete ? "text-barakah-300" : "text-bone-faint",
                      )}
                    >
                      {done}/{total}
                    </span>
                  </div>
                  <span className="text-[13px] leading-snug text-bone">
                    {rung.title}
                  </span>
                  <span className="tnum font-mono text-[9.5px] text-bone-faint">
                    {rung.profitTarget === 0
                      ? "setup gate"
                      : formatMoney(rung.profitTarget)}
                  </span>
                  <div className="mt-1 h-px w-full bg-bone/8">
                    <motion.div
                      className={cn(
                        "h-full",
                        complete ? "bg-barakah" : "bg-gold",
                      )}
                      initial={{ width: 0 }}
                      whileInView={{ width: `${(done / total) * 100}%` }}
                      viewport={{ once: true }}
                      transition={{ duration: 0.9, delay: i * 0.05 }}
                    />
                  </div>
                </button>
              ))}
            </div>
          </FadeIn>
        </div>
      </section>

      <Celebration
        rung={ladder.celebrating}
        onClose={ladder.dismissCelebration}
      />

      {/* --- Reset confirmation ------------------------------------------- */}
      {confirmReset && (
        <div className="fixed inset-0 z-[9996] flex items-center justify-center p-5">
          <button
            type="button"
            aria-label="Cancel"
            onClick={() => setConfirmReset(false)}
            className="absolute inset-0 bg-void/85 backdrop-blur-md"
          />
          <motion.div
            initial={{ opacity: 0, scale: 0.95 }}
            animate={{ opacity: 1, scale: 1 }}
            transition={{ duration: 0.4, ease: EASE }}
            className="panel relative w-full max-w-md p-8"
          >
            <h2 className="font-display text-2xl text-bone">
              Wipe your ladder?
            </h2>
            <p className="mt-3 text-[13px] leading-relaxed text-bone-dim">
              Every ticked task, your rank and your streak will be cleared. Your
              starting capital setting is kept. This cannot be undone.
            </p>
            <div className="mt-7 flex flex-wrap gap-3">
              <Button
                variant="ghost"
                onClick={() => {
                  ladder.reset();
                  setSelected(0);
                  setConfirmReset(false);
                }}
              >
                Yes, reset
              </Button>
              <Button variant="quiet" onClick={() => setConfirmReset(false)}>
                Keep my progress
              </Button>
            </div>
          </motion.div>
        </div>
      )}
    </>
  );
}
