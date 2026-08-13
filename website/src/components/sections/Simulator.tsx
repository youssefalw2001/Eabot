"use client";

import { motion } from "motion/react";
import { useMemo, useState } from "react";
import { SectionHead } from "@/components/ui/SectionHead";
import { FadeIn } from "@/components/ui/Motion";
import { RUNGS } from "@/content/ladder";
import { formatMoney, smoothPath } from "@/lib/utils";

const W = 1000;
const H = 320;
const MONTHS = 60;

/* ------------------------------------------------------------------------- */

function Slider({
  label,
  value,
  min,
  max,
  step,
  suffix,
  onChange,
  hint,
}: {
  label: string;
  value: number;
  min: number;
  max: number;
  step: number;
  suffix: string;
  onChange: (v: number) => void;
  hint?: string;
}) {
  const pct = ((value - min) / (max - min)) * 100;

  return (
    <div className="flex flex-col gap-3">
      <div className="flex items-baseline justify-between gap-4">
        <label className="font-mono text-[10px] tracking-[0.18em] text-bone-dim uppercase">
          {label}
        </label>
        <span className="tnum font-display text-xl text-gold-100">
          {suffix === "$" ? formatMoney(value) : `${value}${suffix}`}
        </span>
      </div>

      <input
        type="range"
        min={min}
        max={max}
        step={step}
        value={value}
        onChange={(e) => onChange(Number(e.target.value))}
        aria-label={label}
        className="risq-range"
        style={{ ["--range-pct" as string]: `${pct}%` }}
      />

      {hint && (
        <span className="text-[10.5px] leading-relaxed text-bone-faint">
          {hint}
        </span>
      )}
    </div>
  );
}

/* ------------------------------------------------------------------------- */

export function Simulator() {
  const [capital, setCapital] = useState(2000);
  const [monthly, setMonthly] = useState(4);
  const [withdraw, setWithdraw] = useState(30);

  const model = useMemo(() => {
    let balance = capital;
    let taken = 0;
    const balances: number[] = [];
    const withdrawn: number[] = [];
    const milestones: Array<{ rung: number; month: number; label: string }> = [];
    let nextRung = 1;

    for (let m = 0; m < MONTHS; m++) {
      const profit = balance * (monthly / 100);
      const out = profit * (withdraw / 100);
      taken += out;
      balance += profit - out;
      balances.push(balance);
      withdrawn.push(taken);

      while (
        nextRung < RUNGS.length &&
        taken >= RUNGS[nextRung].profitTarget
      ) {
        milestones.push({
          rung: RUNGS[nextRung].index,
          month: m + 1,
          label: RUNGS[nextRung].title,
        });
        nextRung++;
      }
    }

    const max = Math.max(...balances, ...withdrawn, 1);
    const toPoints = (arr: number[]) =>
      arr.map((v, i) => ({
        x: (i / (MONTHS - 1)) * W,
        y: H - 14 - (v / max) * (H - 34),
      }));

    return {
      balancePath: smoothPath(toPoints(balances), 0.35),
      withdrawnPath: smoothPath(toPoints(withdrawn), 0.35),
      finalBalance: balances[MONTHS - 1],
      finalWithdrawn: taken,
      milestones,
    };
  }, [capital, monthly, withdraw]);

  return (
    <section className="relative isolate overflow-hidden border-t border-bone/8 py-28 md:py-40">
      <div className="container-risq relative">
        <SectionHead
          eyebrow="The Arithmetic"
          heading="Watch what withdrawing does."
          sub="Most people over-estimate what one month does and wildly under-estimate what thirty-six do. Move the sliders and watch the two lines separate — the gold line is what compounds, the green line is what actually reached your hand."
          index="05"
        />

        <div className="mt-16 grid gap-8 md:mt-24 lg:grid-cols-[0.8fr_1.2fr]">
          {/* --- Controls -------------------------------------------------- */}
          <FadeIn className="panel flex flex-col gap-8 p-7">
            <Slider
              label="Starting capital"
              value={capital}
              min={200}
              max={50000}
              step={100}
              suffix="$"
              onChange={setCapital}
              hint="Only money whose loss would not change how you eat this month."
            />
            <Slider
              label="Assumed monthly return"
              value={monthly}
              min={1}
              max={12}
              step={0.5}
              suffix="%"
              onChange={setMonthly}
              hint="An assumption you are choosing, not a figure we are promising. Real months are lumpy — some are negative."
            />
            <Slider
              label="Withdrawn each month"
              value={withdraw}
              min={0}
              max={70}
              step={5}
              suffix="%"
              onChange={setWithdraw}
              hint="Percentage of each month's profit taken out. The Ladder raises this deliberately as you climb."
            />

            <div className="grid grid-cols-2 gap-4 border-t border-bone/8 pt-6">
              <div className="flex flex-col gap-1">
                <span className="font-mono text-[9px] tracking-[0.18em] text-bone-faint uppercase">
                  Balance @ 60mo
                </span>
                <span className="tnum font-display text-2xl text-gold">
                  {formatMoney(model.finalBalance, { compact: true })}
                </span>
              </div>
              <div className="flex flex-col gap-1">
                <span className="font-mono text-[9px] tracking-[0.18em] text-bone-faint uppercase">
                  Cash withdrawn
                </span>
                <span className="tnum font-display text-2xl text-barakah-300">
                  {formatMoney(model.finalWithdrawn, { compact: true })}
                </span>
              </div>
            </div>
          </FadeIn>

          {/* --- Chart ----------------------------------------------------- */}
          <FadeIn delay={0.1} className="flex flex-col gap-6">
            <div className="panel p-5 md:p-7">
              <div className="mb-5 flex flex-wrap items-center gap-5">
                <span className="flex items-center gap-2 font-mono text-[10px] tracking-[0.16em] text-bone-dim uppercase">
                  <span className="h-2 w-2 rounded-full bg-gold" />
                  Account balance
                </span>
                <span className="flex items-center gap-2 font-mono text-[10px] tracking-[0.16em] text-bone-dim uppercase">
                  <span className="h-2 w-2 rounded-full bg-barakah-300" />
                  Cumulative withdrawn
                </span>
                <span className="ml-auto font-mono text-[10px] text-bone-faint">
                  60 months
                </span>
              </div>

              <svg
                viewBox={`0 0 ${W} ${H}`}
                className="h-60 w-full md:h-72"
                preserveAspectRatio="none"
                role="img"
                aria-label="Projection of balance versus cumulative withdrawals"
              >
                <defs>
                  <linearGradient id="sim-gold" x1="0" y1="0" x2="0" y2="1">
                    <stop offset="0%" stopColor="#d9b45c" stopOpacity="0.22" />
                    <stop offset="100%" stopColor="#d9b45c" stopOpacity="0" />
                  </linearGradient>
                </defs>

                {[0.25, 0.5, 0.75].map((t) => (
                  <line
                    key={t}
                    x1="0"
                    x2={W}
                    y1={H * t}
                    y2={H * t}
                    stroke="#ece6d9"
                    strokeOpacity="0.05"
                  />
                ))}

                <motion.path
                  d={`${model.balancePath} L ${W} ${H} L 0 ${H} Z`}
                  fill="url(#sim-gold)"
                  animate={{ d: `${model.balancePath} L ${W} ${H} L 0 ${H} Z` }}
                  transition={{ duration: 0.45, ease: "easeOut" }}
                />
                <motion.path
                  d={model.balancePath}
                  fill="none"
                  stroke="#d9b45c"
                  strokeWidth="2.5"
                  vectorEffect="non-scaling-stroke"
                  animate={{ d: model.balancePath }}
                  transition={{ duration: 0.45, ease: "easeOut" }}
                />
                <motion.path
                  d={model.withdrawnPath}
                  fill="none"
                  stroke="#6ee7b7"
                  strokeWidth="2"
                  strokeDasharray="5 5"
                  vectorEffect="non-scaling-stroke"
                  animate={{ d: model.withdrawnPath }}
                  transition={{ duration: 0.45, ease: "easeOut" }}
                />
              </svg>
            </div>

            {/* --- Milestone timeline ------------------------------------- */}
            <div className="panel-solid p-6">
              <span className="font-mono text-[10px] tracking-[0.22em] text-gold/70 uppercase">
                Rungs cleared, on these assumptions
              </span>

              {model.milestones.length === 0 ? (
                <p className="mt-4 text-[12.5px] leading-relaxed text-bone-dim">
                  On these settings you would not clear rung one inside five
                  years. That is not a reason to raise your risk — it is a reason
                  to be honest about the capital you are starting with.
                </p>
              ) : (
                <div className="mt-4 hide-scrollbar flex gap-3 overflow-x-auto pb-1">
                  {model.milestones.map((m) => (
                    <motion.div
                      key={m.rung}
                      initial={{ opacity: 0, scale: 0.9 }}
                      animate={{ opacity: 1, scale: 1 }}
                      transition={{ duration: 0.35 }}
                      className="flex min-w-[8.5rem] shrink-0 flex-col gap-1 rounded-lg border border-gold/20 bg-gold/5 p-3"
                    >
                      <span className="font-mono text-[9px] tracking-[0.16em] text-gold uppercase">
                        Rung {m.rung}
                      </span>
                      <span className="text-[12px] leading-tight text-bone">
                        {m.label}
                      </span>
                      <span className="tnum mt-1 font-display text-lg text-bone-dim">
                        month {m.month}
                      </span>
                    </motion.div>
                  ))}
                </div>
              )}
            </div>

            <div className="rounded-lg border border-blood/20 bg-blood-deep/20 p-5">
              <p className="text-[11px] leading-relaxed text-bone-dim">
                <strong className="text-blood/90">This is arithmetic, not a forecast.</strong>{" "}
                It compounds a constant monthly rate that you selected. No
                strategy on earth returns a constant monthly rate — real equity
                curves have losing months, drawdowns and flat periods. Use this
                to understand the <em>shape</em> of compounding and the cost of
                withdrawing, never as a prediction of your results.
              </p>
            </div>
          </FadeIn>
        </div>
      </div>
    </section>
  );
}
