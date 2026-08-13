"use client";

import { AnimatePresence, motion } from "motion/react";
import { StarSeal } from "@/components/ui/Seal";
import { ProgressRing } from "./ProgressRing";
import { parseRiskPercent, taskKey } from "@/hooks/useLadder";
import type { Rung } from "@/content/ladder";
import { formatMoney } from "@/lib/utils";
import { cn } from "@/lib/utils";

const EASE = [0.16, 1, 0.3, 1] as const;

/* ------------------------------------------------------------------------- */
/* Task row                                                                  */
/* ------------------------------------------------------------------------- */

function TaskRow({
  task,
  index,
  checked,
  locked,
  onToggle,
}: {
  task: Rung["tasks"][number];
  index: number;
  checked: boolean;
  locked: boolean;
  onToggle: () => void;
}) {
  return (
    <motion.li
      initial={{ opacity: 0, y: 12 }}
      animate={{ opacity: 1, y: 0 }}
      transition={{ delay: index * 0.05, duration: 0.5, ease: EASE }}
      className="risq-task border-b border-bone/8 last:border-0"
    >
      <button
        type="button"
        onClick={onToggle}
        disabled={locked}
        aria-pressed={checked}
        className={cn(
          "group flex w-full items-start gap-4 py-5 text-left transition-opacity",
          locked && "cursor-not-allowed opacity-45",
        )}
      >
        <motion.span
          className="risq-check mt-0.5"
          data-checked={checked}
          whileTap={locked ? undefined : { scale: 0.86 }}
          animate={checked ? { scale: [1, 1.18, 1] } : { scale: 1 }}
          transition={{ duration: 0.4, ease: EASE }}
        >
          <svg viewBox="0 0 16 16" aria-hidden>
            <path d="M3 8.5 L6.5 12 L13 4.5" />
          </svg>
        </motion.span>

        <div className="flex-1">
          <span
            className={cn(
              "block text-[14px] leading-snug transition-colors duration-500",
              checked ? "text-bone-faint line-through" : "text-bone",
            )}
          >
            {task.label}
          </span>
          <span className="mt-1.5 block text-[12px] leading-relaxed text-bone-dim">
            {task.detail}
          </span>
        </div>

        <span className="mt-1 font-mono text-[9px] text-bone-faint/60">
          {String(index + 1).padStart(2, "0")}
        </span>
      </button>
    </motion.li>
  );
}

/* ------------------------------------------------------------------------- */
/* Withdrawal split bar                                                      */
/* ------------------------------------------------------------------------- */

function SplitBar({ rung }: { rung: Rung }) {
  const segments = [
    {
      label: "Compounded",
      value: rung.withdrawal.reinvest,
      className: "bg-gold",
    },
    {
      label: "Withdrawn",
      value: rung.withdrawal.cashOut,
      className: "bg-barakah",
    },
    {
      label: "Sadaqah",
      value: rung.withdrawal.sadaqah,
      className: "bg-bone/50",
    },
  ].filter((s) => s.value > 0);

  if (segments.length === 0) return null;

  return (
    <div className="flex flex-col gap-3">
      <span className="font-mono text-[9px] tracking-[0.2em] text-bone-faint uppercase">
        Where each dollar of profit goes
      </span>

      <div className="flex h-2.5 overflow-hidden rounded-full bg-bone/8">
        {segments.map((s, i) => (
          <motion.div
            key={s.label}
            className={s.className}
            initial={{ width: 0 }}
            animate={{ width: `${s.value}%` }}
            transition={{ duration: 0.8, delay: 0.1 + i * 0.1, ease: EASE }}
          />
        ))}
      </div>

      <div className="flex flex-wrap gap-x-5 gap-y-1.5">
        {segments.map((s) => (
          <span
            key={s.label}
            className="flex items-center gap-2 font-mono text-[9.5px] tracking-[0.12em] text-bone-dim uppercase"
          >
            <span className={cn("h-2 w-2 rounded-full", s.className)} />
            {s.label} {s.value}%
          </span>
        ))}
      </div>
    </div>
  );
}

/* ------------------------------------------------------------------------- */

export function RungPanel({
  rung,
  tasks,
  locked,
  capital,
  done,
  onToggle,
}: {
  rung: Rung;
  tasks: Record<string, boolean>;
  locked: boolean;
  capital: number;
  done: number;
  onToggle: (taskId: string) => void;
}) {
  const riskPct = parseRiskPercent(rung.params.riskPerTrade);
  const riskDollars = riskPct !== null ? (capital * riskPct) / 100 : null;

  return (
    <AnimatePresence mode="wait">
      <motion.div
        key={rung.id}
        initial={{ opacity: 0, y: 18 }}
        animate={{ opacity: 1, y: 0 }}
        exit={{ opacity: 0, y: -12 }}
        transition={{ duration: 0.45, ease: EASE }}
        className="flex flex-col gap-8"
      >
        {/* --- Header ---------------------------------------------------- */}
        <div className="panel relative overflow-hidden p-7 md:p-9">
          <StarSeal
            className="pointer-events-none absolute -top-16 -right-16 h-56 w-56 text-gold/8"
            animate={!locked}
          />

          <div className="relative flex flex-col gap-7">
            <div className="flex flex-wrap items-start justify-between gap-6">
              <div className="flex items-center gap-5">
                <span className="font-arabic text-5xl text-gold-200">
                  {rung.arabic}
                </span>
                <div className="flex flex-col gap-1">
                  <span className="font-mono text-[9px] tracking-[0.24em] text-gold/70 uppercase">
                    Rung {rung.index} · {rung.translit} · {rung.meaning}
                  </span>
                  <h2 className="font-display text-3xl leading-tight text-bone md:text-4xl">
                    {rung.title}
                  </h2>
                </div>
              </div>

              <ProgressRing
                value={done / rung.tasks.length}
                size={78}
                tone={done === rung.tasks.length ? "barakah" : "gold"}
              >
                <span className="tnum font-display text-lg text-bone">
                  {done}/{rung.tasks.length}
                </span>
              </ProgressRing>
            </div>

            <div className="flex flex-col gap-3">
              <p className="text-[15px] leading-relaxed text-gold-200 italic">
                {rung.promise}
              </p>
              <p className="max-w-3xl text-[13.5px] leading-relaxed text-bone-dim">
                {rung.body}
              </p>
            </div>

            {/* target + timing */}
            <div className="flex flex-wrap gap-x-10 gap-y-4 border-t border-bone/8 pt-6">
              <div className="flex flex-col gap-1">
                <span className="font-mono text-[9px] tracking-[0.2em] text-bone-faint uppercase">
                  Cumulative target
                </span>
                <span className="tnum font-display text-2xl text-foil">
                  {rung.profitTarget === 0
                    ? "Setup only"
                    : formatMoney(rung.profitTarget)}
                </span>
              </div>
              <div className="flex flex-col gap-1">
                <span className="font-mono text-[9px] tracking-[0.2em] text-bone-faint uppercase">
                  Typical time here
                </span>
                <span className="font-display text-2xl text-bone">
                  {rung.estWeeks[0]}–{rung.estWeeks[1]} weeks
                </span>
              </div>
              {riskDollars !== null && (
                <div className="flex flex-col gap-1">
                  <span className="font-mono text-[9px] tracking-[0.2em] text-bone-faint uppercase">
                    At {formatMoney(capital)}, {riskPct}% is
                  </span>
                  <span className="tnum font-display text-2xl text-barakah-300">
                    {formatMoney(riskDollars)} / trade
                  </span>
                </div>
              )}
            </div>
          </div>
        </div>

        {/* --- Locked notice --------------------------------------------- */}
        {locked && (
          <div className="flex items-start gap-4 rounded-xl border border-blood/25 bg-blood-deep/20 p-5">
            <svg
              viewBox="0 0 16 16"
              className="mt-0.5 h-4 w-4 shrink-0 text-blood"
              fill="none"
              stroke="currentColor"
              strokeWidth="1.3"
            >
              <rect x="3" y="7" width="10" height="7" rx="1.5" />
              <path d="M5.5 7V5a2.5 2.5 0 0 1 5 0v2" />
            </svg>
            <p className="text-[12.5px] leading-relaxed text-bone-dim">
              <strong className="text-blood/90">This rung is locked.</strong>{" "}
              Finish every task on the rungs below it first. The lock is the
              product — skipping stages is precisely how accounts die, and this
              is the one place we will not let you do it.
            </p>
          </div>
        )}

        {/* --- Parameters + discipline ------------------------------------ */}
        <div className="grid gap-5 lg:grid-cols-2">
          <div className="panel-solid flex flex-col gap-5 p-6">
            <span className="font-mono text-[10px] tracking-[0.22em] text-gold/70 uppercase">
              Hard parameters
            </span>
            <dl className="flex flex-col gap-3.5">
              {[
                ["Risk per trade", rung.params.riskPerTrade],
                ["Max daily loss", rung.params.maxDailyLoss],
                ["Max open risk", rung.params.maxOpenRisk],
                ["Equity floor", rung.params.equityFloor],
              ].map(([k, v]) => (
                <div
                  key={k}
                  className="flex items-baseline justify-between gap-4 border-b border-bone/8 pb-3 last:border-0 last:pb-0"
                >
                  <dt className="font-mono text-[9.5px] tracking-[0.16em] text-bone-faint uppercase">
                    {k}
                  </dt>
                  <dd className="text-right text-[12.5px] text-bone">{v}</dd>
                </div>
              ))}
            </dl>

            <div className="border-t border-bone/8 pt-5">
              <SplitBar rung={rung} />
            </div>

            <p className="text-[11.5px] leading-relaxed text-bone-dim">
              {rung.withdrawal.rule}
            </p>
          </div>

          <div className="panel-solid flex flex-col gap-5 p-6">
            <span className="font-mono text-[10px] tracking-[0.22em] text-gold/70 uppercase">
              The discipline rep
            </span>

            <div className="flex items-center gap-4">
              <span className="font-arabic text-4xl text-barakah-300/90">
                {rung.discipline.arabicVirtue}
              </span>
              <span className="font-display text-xl text-bone">
                {rung.discipline.virtue}
              </span>
            </div>

            <p className="text-[13px] leading-relaxed text-bone-dim">
              {rung.discipline.rule}
            </p>

            <div className="mt-auto flex items-center gap-3 rounded-lg border border-gold/20 bg-gold/5 p-4">
              <StarSeal
                className="h-4 w-4 shrink-0 text-gold"
                animate={false}
                strokeWidth={1.5}
              />
              <div className="flex flex-col">
                <span className="font-mono text-[9px] tracking-[0.2em] text-bone-faint uppercase">
                  Clearing this rung unlocks
                </span>
                <span className="text-[13px] text-gold-100">{rung.unlock}</span>
              </div>
            </div>
          </div>
        </div>

        {/* --- Tasks ------------------------------------------------------ */}
        <div className="panel p-7 md:p-8">
          <div className="mb-2 flex items-baseline justify-between gap-4">
            <span className="font-mono text-[10px] tracking-[0.22em] text-gold/70 uppercase">
              Checklist
            </span>
            <span className="font-mono text-[9px] tracking-[0.16em] text-bone-faint uppercase">
              saved in your browser only
            </span>
          </div>

          <ul className="flex flex-col">
            {rung.tasks.map((task, i) => (
              <TaskRow
                key={task.id}
                task={task}
                index={i}
                checked={Boolean(tasks[taskKey(rung.id, task.id)])}
                locked={locked}
                onToggle={() => onToggle(task.id)}
              />
            ))}
          </ul>
        </div>
      </motion.div>
    </AnimatePresence>
  );
}
