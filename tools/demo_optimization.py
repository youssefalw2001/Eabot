#!/usr/bin/env python3
"""
demo_optimization.py - generate a synthetic optimisation result in the exact
format Optimizer.mqh emits, so the analysis pipeline can be exercised and
understood before you have any MT5 output.

WHAT IT SIMULATES
-----------------
A grid search over 4 parameters where a GENUINE but WEAK edge exists: the true
monthly mean return is a smooth hill over parameter space, peaking at
    InpAdxMin = 21, InpTpR = 1.7, InpMinSlAtr = 0.8, InpTrailAtrMult = 2.2
with the true edge ranging from 0.35% to 0.65% per month against 2.6% monthly
volatility.

That is deliberately realistic: a real but thin edge, buried in noise. Run
robustness.py on the output and you will see:

  * PBO is HIGH - picking the argmax is worse than a coin flip, even though the
    edge is real, because the noise is large relative to the signal
  * the best pass looks like a SPIKE
  * BUT the median of the top decile recovers the true optimum almost exactly

This is the single most useful thing to internalise about optimisation: the
argmax is where the noise was most favourable; the centroid of the good region
is where the signal is.

Usage
-----
  python3 tools/demo_optimization.py --out-dir /tmp/apexdemo
  python3 tools/robustness.py --passes /tmp/apexdemo/opt_passes.csv \\
                              --returns /tmp/apexdemo/opt_returns.csv --blocks 12

  # to see the failure mode with NO edge at all:
  python3 tools/demo_optimization.py --out-dir /tmp/apexnull --edge 0.0
"""

from __future__ import annotations

import argparse
import csv
import itertools
import math
import os
import random

PASS_HEADER = [
    "pass", "criterion", "trades", "net_profit", "cagr_pct", "profit_factor",
    "expectancy", "win_rate_pct", "payoff", "largest_loss", "max_dd_closed_pct",
    "max_dd_equity_pct", "worst_loss_streak", "worst_streak_money", "sharpe_ann",
    "sortino_ann", "ulcer", "recovery_factor", "trades_per_week", "years", "params",
]

# true optimum of the synthetic surface
TRUE_OPT = {"InpAdxMin": 21.0, "InpTpR": 1.7, "InpMinSlAtr": 0.8, "InpTrailAtrMult": 2.2}

GRID = {
    "InpAdxMin": [18, 20, 22, 24],
    "InpTpR": [1.2, 1.4, 1.6, 1.8, 2.0],
    "InpMinSlAtr": [0.6, 0.8, 1.0],
    "InpTrailAtrMult": [1.5, 2.0, 2.5, 3.0],
}
SCALE = {"InpAdxMin": 3.0, "InpTpR": 0.4, "InpMinSlAtr": 0.2, "InpTrailAtrMult": 0.7}
WEIGHT = {"InpAdxMin": 0.35, "InpTpR": 0.35, "InpMinSlAtr": 0.20, "InpTrailAtrMult": 0.15}


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[1],
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--months", type=int, default=96)
    ap.add_argument("--base-edge", type=float, default=0.0035,
                    help="monthly mean return away from the optimum")
    ap.add_argument("--edge", type=float, default=0.0030,
                    help="additional monthly mean return AT the optimum "
                         "(set 0 to simulate a strategy with no edge at all)")
    ap.add_argument("--vol", type=float, default=0.026, help="monthly stdev")
    ap.add_argument("--deposit", type=float, default=10000.0)
    ap.add_argument("--seed", type=int, default=99)
    args = ap.parse_args()

    os.makedirs(args.out_dir, exist_ok=True)
    rng = random.Random(args.seed)
    T = args.months

    keys = list(GRID)
    pass_rows: list[list] = []
    ret_rows: list[tuple[int, int, float]] = []

    for pid, combo in enumerate(itertools.product(*(GRID[k] for k in keys))):
        params = dict(zip(keys, combo))

        # smooth hill in parameter space
        exponent = -sum(
            WEIGHT[k] * ((params[k] - TRUE_OPT[k]) / SCALE[k]) ** 2 for k in keys
        )
        mu = args.base_edge + args.edge * math.exp(exponent)

        r = [rng.gauss(mu, args.vol) for _ in range(T)]

        m = sum(r) / T
        sd = math.sqrt(sum((x - m) ** 2 for x in r) / (T - 1)) if T > 1 else 0.0
        sharpe_ann = (m / sd) * math.sqrt(12) if sd > 0 else 0.0
        dn = [x for x in r if x < 0]
        dsd = math.sqrt(sum(x * x for x in dn) / T) if dn else 0.0
        sortino_ann = (m / dsd) * math.sqrt(12) if dsd > 0 else 0.0

        eq = args.deposit
        peak = eq
        dd = 0.0
        sq = 0.0
        for x in r:
            eq *= 1.0 + x
            peak = max(peak, eq)
            d = 100.0 * (peak - eq) / peak if peak > 0 else 0.0
            dd = max(dd, d)
            sq += d * d
        ulcer = math.sqrt(sq / T)

        # same shape as Stats.mqh :: CustomCriterion()
        trades = 150
        criterion = (max(sortino_ann, 0.0)
                     * math.sqrt(min(trades, 500) / 100.0)
                     * max(0.0, 1.0 - dd / 25.0))

        net = eq - args.deposit
        years = T / 12.0
        cagr = 100.0 * ((eq / args.deposit) ** (1.0 / years) - 1.0) if eq > 0 else 0.0

        pass_rows.append([
            pid, round(criterion, 6), trades, round(net, 2), round(cagr, 4),
            1.32, round(net / trades, 4), 42.0, 1.85, -160.0,
            round(dd, 4), round(dd * 1.2, 4), 10, -600.0,
            round(sharpe_ann, 5), round(sortino_ann, 5), round(ulcer, 4),
            round(net / max(dd / 100.0 * peak, 1.0), 4), 2.4, round(years, 4),
            " ".join(f"{k}={params[k]}" for k in keys),
        ])
        for i, x in enumerate(r):
            ret_rows.append((pid, i, round(x, 8)))

    p_path = os.path.join(args.out_dir, "opt_passes.csv")
    r_path = os.path.join(args.out_dir, "opt_returns.csv")
    with open(p_path, "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(PASS_HEADER)
        w.writerows(pass_rows)
    with open(r_path, "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["pass", "month_index", "return"])
        w.writerows(ret_rows)

    best = max(pass_rows, key=lambda r: r[1])
    print(f"wrote {len(pass_rows)} synthetic passes x {T} months")
    print(f"  {p_path}")
    print(f"  {r_path}")
    print()
    print(f"true optimum of the surface : "
          + ", ".join(f"{k}={TRUE_OPT[k]}" for k in keys))
    print(f"argmax pass (#{best[0]})        : {best[20]}")
    print(f"  <- note how far the argmax can sit from the truth when the edge is thin")
    print()
    print("Now run:")
    print(f"  python3 tools/robustness.py --passes {p_path} \\")
    print(f"                              --returns {r_path} --blocks 12")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
