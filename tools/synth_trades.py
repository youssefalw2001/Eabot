#!/usr/bin/env python3
"""
synth_trades.py - generate a SYNTHETIC trade series in the EA's CSV schema.

PURPOSE AND LIMITS
------------------
This is NOT a backtest and produces NO evidence about whether the strategy
works. It exists for exactly two reasons:

  1. To exercise tools/report.py end to end before you have real MT5 output.
  2. To let you see, BEFORE committing capital, what a given (win rate, payoff,
     risk %, frequency) combination implies for drawdown and streaks. That is a
     pure arithmetic question and does not depend on any market data.

Use it to answer "if the EA performs as designed, what does the ride feel like?"
Never quote its numbers as strategy performance.

The trade-level model:
  * risk per trade = risk_pct of running equity (compounding, as the EA does)
  * outcome ~ Bernoulli(win_rate)
  * win  -> +payoff * R, with a lognormal spread to mimic partial closes and
            trailing exits producing a range of R multiples rather than a
            constant +1.6R
  * loss -> -1R, occasionally worse (slippage / gap through the stop)
  * costs -> spread+commission modelled as a fixed fraction of R

Usage:
  python3 tools/synth_trades.py --out /tmp/synth.csv --seed 1
  python3 tools/report.py /tmp/synth.csv --deposit 10000 --label "SYNTHETIC"
"""

from __future__ import annotations

import argparse
import csv
import random
from datetime import datetime, timedelta


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--deposit", type=float, default=10000.0)
    ap.add_argument("--risk-pct", type=float, default=0.5)
    ap.add_argument("--win-rate", type=float, default=42.0)
    ap.add_argument("--payoff", type=float, default=1.90,
                    help="mean R multiple of a winner")
    ap.add_argument("--trades-per-week", type=float, default=2.5)
    ap.add_argument("--years", type=float, default=3.0)
    ap.add_argument("--cost-r", type=float, default=0.04,
                    help="round-trip cost as a fraction of R")
    ap.add_argument("--gap-prob", type=float, default=0.02,
                    help="probability a loss exceeds 1R (gap/slippage)")
    ap.add_argument("--seed", type=int, default=1)
    # drawdown de-risking, mirroring the EA's tiers
    ap.add_argument("--derisk", action="store_true", default=True)
    ap.add_argument("--no-derisk", dest="derisk", action="store_false")
    args = ap.parse_args()

    rng = random.Random(args.seed)
    n = int(args.trades_per_week * 52.0 * args.years)

    equity = args.deposit
    hwm = equity
    factor = 1.0
    t = datetime(2022, 1, 3, 13, 30)

    rows = []
    for _ in range(n):
        # advance the clock by a realistic inter-trade gap on weekdays only
        gap_days = max(1, int(rng.expovariate(args.trades_per_week / 7.0)))
        t += timedelta(days=gap_days, hours=rng.randint(-2, 3))
        while t.weekday() >= 5:
            t += timedelta(days=1)

        # the EA's latching de-risk tiers
        if args.derisk:
            dd = 100.0 * (hwm - equity) / hwm if hwm > 0 else 0.0
            tier = 1.0
            if dd >= 10.0:
                tier = 0.25
            elif dd >= 5.0:
                tier = 0.50
            factor = min(factor, tier)

        r_money = equity * (args.risk_pct / 100.0) * factor

        if rng.random() * 100.0 < args.win_rate:
            # winners spread around the mean payoff
            mult = rng.lognormvariate(0.0, 0.45) * args.payoff
            mult = min(mult, 8.0)
            net = r_money * (mult - args.cost_r)
            direction = 1
        else:
            over = 1.0
            if rng.random() < args.gap_prob:
                over = 1.0 + abs(rng.gauss(0.6, 0.4))
            net = -r_money * (over + args.cost_r)
            direction = -1

        equity += net
        if equity > hwm:
            hwm = equity
            factor = 1.0  # restore only at a new high, as the EA does
        if equity <= 0:
            break

        rows.append(
            {
                "position_id": len(rows) + 1,
                "open_time": (t - timedelta(hours=6)).strftime("%Y.%m.%d %H:%M:%S"),
                "close_time": t.strftime("%Y.%m.%d %H:%M:%S"),
                "dir": direction,
                "volume": round(r_money / 500.0, 2),
                "net": round(net, 2),
            }
        )

    with open(args.out, "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(
            fh, fieldnames=["position_id", "open_time", "close_time", "dir", "volume", "net"]
        )
        w.writeheader()
        w.writerows(rows)

    print(f"wrote {len(rows)} SYNTHETIC trades to {args.out}")
    print("REMINDER: synthetic. Not evidence of edge. Use for arithmetic only.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
