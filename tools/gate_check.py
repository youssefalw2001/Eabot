#!/usr/bin/env python3
"""
gate_check.py - mechanical go/no-go on the validation gates.

The point of this script is to remove human judgement from the deployment
decision. The gates in docs/VALIDATION.md are checked arithmetically and the
exit code is the verdict:

    exit 0  -> every gate passed
    exit 1  -> at least one gate failed; do not deploy
    exit 2  -> could not evaluate (missing input)

Decide the thresholds BEFORE you see the results. Then run this. If it fails,
the answer is not "trade it smaller" - the answer is that the statistics do not
support trading it at all.

Inputs (all optional except --wfa):
  --wfa       wfa_results.csv        aggregate walk-forward metrics per window
  --trades    trades_*.csv           per-trade export, for the bootstrap gate
  --passes    opt_passes.csv         optimisation frames, for PBO / DSR gates
  --returns   opt_returns.csv

Usage
-----
  python3 tools/gate_check.py --wfa wfa_results.csv
  python3 tools/gate_check.py --wfa wfa_results.csv --trades trades_EURUSD_OOS.csv \\
      --passes opt_passes.csv --returns opt_returns.csv
  python3 tools/gate_check.py --self-test
"""

from __future__ import annotations

import argparse
import csv
import math
import os
import random
import sys
from dataclasses import dataclass

# Thresholds. These mirror docs/VALIDATION.md section 4. Change them only with a
# written reason, and never after seeing the results you are about to judge.
GATES = {
    "min_profitable_window_frac": 0.60,
    "min_walk_forward_efficiency": 0.50,
    "min_aggregate_sortino": 1.00,
    "max_aggregate_dd_pct": 15.0,
    "max_worst_loss_streak": 15,
    "min_profit_factor": 1.20,
    "max_prob_edge_nonpositive": 0.10,
    "min_oos_trades": 200,
    "max_pbo": 0.40,
    "min_deflated_sharpe": 0.90,
}


@dataclass
class Gate:
    name: str
    value: float | None
    threshold: float
    direction: str  # "min" -> value must be >= threshold; "max" -> <=
    unit: str = ""
    note: str = ""

    @property
    def evaluated(self) -> bool:
        return self.value is not None

    @property
    def passed(self) -> bool | None:
        if self.value is None:
            return None
        return (self.value >= self.threshold if self.direction == "min"
                else self.value <= self.threshold)


def _f(row: dict, key: str, default: float = 0.0) -> float:
    try:
        v = row.get(key, "")
        return float(v) if v not in ("", None) else default
    except (TypeError, ValueError):
        return default


def load_rows(path: str) -> list[dict]:
    with open(path, newline="", encoding="utf-8-sig") as fh:
        sample = fh.read(4096)
        fh.seek(0)
        delim = ";" if sample.count(";") > sample.count(",") else ","
        return [{(k or "").strip().lower(): (v or "").strip()
                 for k, v in r.items()} for r in csv.DictReader(fh, delimiter=delim)]


def evaluate(wfa_path: str, trades_path: str | None,
             passes_path: str | None, returns_path: str | None,
             seed: int) -> tuple[list[Gate], dict]:
    rows = load_rows(wfa_path)
    oos = [r for r in rows if str(r.get("tag", "")).upper().endswith("-OOS")]
    ins = [r for r in rows if str(r.get("tag", "")).upper().endswith("-IS")]
    if not oos:
        # No tag convention present: treat every row as out-of-sample and warn.
        oos = rows

    n = len(oos)
    profitable = sum(1 for r in oos if _f(r, "net_profit") > 0)
    total_trades = sum(int(_f(r, "trades")) for r in oos)
    worst_streak = max((int(_f(r, "worst_loss_streak")) for r in oos), default=0)
    worst_dd = max((_f(r, "max_dd_closed_pct") for r in oos), default=0.0)

    gross_p = sum(max(_f(r, "net_profit"), 0.0) for r in oos)
    gross_l = sum(min(_f(r, "net_profit"), 0.0) for r in oos)
    # Window-level PF is a proxy; prefer the trade-level PF when available.
    pf_windows = gross_p / abs(gross_l) if gross_l else float("inf")

    sortinos = [_f(r, "sortino_ann") for r in oos if _f(r, "trades") > 0]
    agg_sortino = sum(sortinos) / len(sortinos) if sortinos else None

    wfe = None
    if ins and oos:
        is_cagr = sum(_f(r, "cagr_pct") for r in ins) / len(ins)
        oos_cagr = sum(_f(r, "cagr_pct") for r in oos) / len(oos)
        if abs(is_cagr) > 1e-9:
            wfe = oos_cagr / is_cagr

    extras: dict = {
        "oos_windows": n,
        "profitable_windows": profitable,
        "total_oos_trades": total_trades,
        "pf_windows": pf_windows,
    }

    # ---- trade-level gates via report.py
    prob_nonpos = None
    pf_trades = None
    if trades_path and os.path.exists(trades_path):
        try:
            sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
            import report as rp
            trades = rp.load_trades(trades_path)
            if trades:
                m = rp.compute(trades, 10000.0)
                pf_trades = m.profit_factor
                sim = rp.simulate(trades, 10000.0, 10000, m.years, 25.0,
                                  random.Random(seed))
                neg = sum(1 for e in sim.expectancies if e <= 0)
                prob_nonpos = neg / len(sim.expectancies)
                extras["trade_level_pf"] = pf_trades
                extras["mc_p95_dd"] = rp.percentile(sim.dd_pcts, 0.95)
                extras["mc_p99_dd"] = rp.percentile(sim.dd_pcts, 0.99)
                extras["realised_dd"] = m.max_dd_pct
                extras["worst_streak_trades"] = m.worst_loss_streak
        except Exception as exc:  # noqa: BLE001
            print(f"warning: trade-level gates unavailable: {exc}", file=sys.stderr)

    # ---- overfitting gates via robustness.py
    pbo = dsr = None
    if passes_path and os.path.exists(passes_path):
        try:
            sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
            import robustness as rb
            passes = rb.load_passes(passes_path,
                                    returns_path if returns_path and
                                    os.path.exists(returns_path) else None)
            matrix, kept = rb.build_matrix(passes)
            if matrix and len(matrix[0]) >= 4:
                r = rb.cscv_pbo(matrix, blocks=12)
                pbo = r.pbo
                extras["pbo_configs"] = r.n_configs
                extras["median_oos_rank"] = r.median_oos_rank
            if kept:
                best = max(kept, key=lambda p: p.criterion)
                srs = []
                for p in kept:
                    if len(p.returns) > 1:
                        mu = sum(p.returns) / len(p.returns)
                        var = sum((x - mu) ** 2 for x in p.returns) / (len(p.returns) - 1)
                        srs.append(mu / math.sqrt(var) if var > 1e-18 else 0.0)
                d = rb.deflated_sharpe(best.returns, srs)
                dsr = d.dsr
                extras["dsr_trials"] = d.n_trials
        except Exception as exc:  # noqa: BLE001
            print(f"warning: overfitting gates unavailable: {exc}", file=sys.stderr)

    gates = [
        Gate("profitable OOS windows", profitable / n if n else None,
             GATES["min_profitable_window_frac"], "min", "frac",
             f"{profitable}/{n}"),
        Gate("walk-forward efficiency", wfe,
             GATES["min_walk_forward_efficiency"], "min", "ratio",
             "needs both -IS and -OOS rows"),
        Gate("aggregate OOS Sortino", agg_sortino,
             GATES["min_aggregate_sortino"], "min", "", "mean across windows"),
        Gate("worst window drawdown", worst_dd if n else None,
             GATES["max_aggregate_dd_pct"], "max", "%", "at the tested risk %"),
        Gate("worst losing streak", float(worst_streak) if n else None,
             float(GATES["max_worst_loss_streak"]), "max", "trades", ""),
        Gate("profit factor", pf_trades if pf_trades is not None else
             (pf_windows if n else None),
             GATES["min_profit_factor"], "min", "",
             "trade-level" if pf_trades is not None else "window-level proxy"),
        Gate("P(expectancy <= 0)", prob_nonpos,
             GATES["max_prob_edge_nonpositive"], "max", "frac",
             "bootstrap; needs --trades"),
        Gate("OOS trades", float(total_trades) if n else None,
             float(GATES["min_oos_trades"]), "min", "", ""),
        Gate("PBO (overfitting)", pbo,
             GATES["max_pbo"], "max", "", "CSCV; needs --passes/--returns"),
        Gate("Deflated Sharpe", dsr,
             GATES["min_deflated_sharpe"], "min", "",
             "needs --passes/--returns"),
    ]
    return gates, extras


def render(gates: list[Gate], extras: dict) -> int:
    print("=" * 84)
    print("ACCEPTANCE GATE CHECK - docs/VALIDATION.md section 4")
    print("=" * 84)
    print(f"{'gate':<26} {'value':>12} {'':>3} {'threshold':>12}  {'result':<10} note")
    print("-" * 84)

    failed = 0
    skipped = 0
    for g in gates:
        arrow = ">=" if g.direction == "min" else "<="
        if not g.evaluated:
            skipped += 1
            print(f"{g.name:<26} {'n/a':>12} {arrow:>3} {g.threshold:>12.3f}  "
                  f"{'SKIPPED':<10} {g.note}")
            continue
        ok = g.passed
        if not ok:
            failed += 1
        val = "inf" if g.value == float("inf") else f"{g.value:.3f}"
        print(f"{g.name:<26} {val:>12} {arrow:>3} {g.threshold:>12.3f}  "
              f"{'PASS' if ok else 'FAIL':<10} {g.note}")
    print("-" * 84)

    if extras:
        print("context:")
        for k in ("oos_windows", "total_oos_trades", "pbo_configs", "dsr_trials",
                  "median_oos_rank", "realised_dd", "mc_p95_dd", "mc_p99_dd",
                  "worst_streak_trades"):
            if k in extras:
                v = extras[k]
                print(f"  {k:<24} {v if not isinstance(v, float) else f'{v:.3f}'}")
        if "mc_p99_dd" in extras:
            print()
            print(f"  KILL CRITERION: stop trading if live drawdown exceeds the "
                  f"Monte-Carlo p99 of {extras['mc_p99_dd']:.2f}%")
        if "worst_streak_trades" in extras:
            print(f"  KILL CRITERION: stop trading if the live losing streak exceeds "
                  f"{extras['worst_streak_trades'] + 3} trades")
    print("=" * 84)

    if failed:
        print(f"VERDICT: FAIL - {failed} gate(s) failed. DO NOT DEPLOY.")
        print()
        print("The correct responses are: reduce the optimised parameter count,")
        print("lengthen the in-sample window, widen the data span, or abandon the")
        print("strategy. 'Trade it smaller' is not one of them - a negative")
        print("expectancy scaled down is still a negative expectancy.")
        return 1
    if skipped:
        print(f"VERDICT: PASS on {len(gates)-skipped} gate(s), {skipped} SKIPPED.")
        print("A pass with skipped gates is provisional. Supply --trades, --passes")
        print("and --returns for the full check before committing capital.")
        return 0
    print("VERDICT: PASS - every gate cleared.")
    print("Next: the untouched 12-month holdout (VALIDATION.md section 6), then the")
    print("demo forward test (section 7), then the risk ramp (section 8).")
    return 0


def self_test() -> int:
    import tempfile

    failures: list[str] = []
    hdr = ["tag", "from", "to", "trades", "net_profit", "cagr_pct", "profit_factor",
           "max_dd_closed_pct", "sortino_ann", "worst_loss_streak"]

    def write(path: str, rows: list[list]) -> None:
        with open(path, "w", newline="", encoding="utf-8") as fh:
            w = csv.writer(fh)
            w.writerow(hdr)
            w.writerows(rows)

    with tempfile.TemporaryDirectory() as td:
        # --- a clearly passing set: 5/5 windows profitable, good stats
        good = os.path.join(td, "good.csv")
        rows = []
        for i in range(5):
            rows.append([f"W{i:02d}-IS", "2020-01-01", "2021-06-30", 150, 2000,
                         14.0, 1.4, 8.0, 1.5, 8])
            rows.append([f"W{i:02d}-OOS", "2021-07-01", "2021-12-31", 60, 700,
                         11.0, 1.35, 9.0, 1.4, 9])
        write(good, rows)
        g, x = evaluate(good, None, None, None, 1)
        by = {t.name: t for t in g}
        if by["profitable OOS windows"].passed is not True:
            failures.append("  good set: profitable-window gate should pass")
        if by["walk-forward efficiency"].value is None:
            failures.append("  good set: WFE should be computable from IS+OOS rows")
        elif abs(by["walk-forward efficiency"].value - 11.0 / 14.0) > 1e-6:
            failures.append(f"  good set: WFE math wrong, got "
                            f"{by['walk-forward efficiency'].value}")
        if by["OOS trades"].value != 300.0:
            failures.append(f"  good set: OOS trades should be 300, got "
                            f"{by['OOS trades'].value}")

        # --- a clearly failing set: mostly losing windows, huge DD, long streak
        bad = os.path.join(td, "bad.csv")
        rows = []
        for i in range(5):
            rows.append([f"W{i:02d}-IS", "2020-01-01", "2021-06-30", 150, 4000,
                         30.0, 1.9, 6.0, 2.6, 6])
            net = 400 if i == 0 else -600
            rows.append([f"W{i:02d}-OOS", "2021-07-01", "2021-12-31", 20, net,
                         -8.0, 0.8, 22.0, -0.4, 19])
        write(bad, rows)
        g2, _ = evaluate(bad, None, None, None, 1)
        by2 = {t.name: t for t in g2}
        for name in ("profitable OOS windows", "worst window drawdown",
                     "worst losing streak", "aggregate OOS Sortino", "OOS trades"):
            if by2[name].passed is not False:
                failures.append(f"  bad set: gate '{name}' should FAIL "
                                f"(value {by2[name].value})")
        if by2["walk-forward efficiency"].passed is not False:
            failures.append("  bad set: negative OOS CAGR must fail the WFE gate")

        # --- direction semantics
        gmin = Gate("x", 1.0, 2.0, "min")
        gmax = Gate("y", 1.0, 2.0, "max")
        if gmin.passed is not False or gmax.passed is not True:
            failures.append("  Gate direction semantics are inverted")
        if Gate("z", None, 1.0, "min").passed is not None:
            failures.append("  unevaluated gate must report None, not a boolean")

    print("gate_check.py self-test")
    print("-" * 70)
    if failures:
        print(f"FAIL - {len(failures)} assertion(s):")
        for f in failures:
            print(f)
        return 1
    print("PASS - 4 test groups: passing set, failing set, WFE arithmetic,")
    print("       gate direction semantics")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="Mechanical go/no-go on the validation gates")
    ap.add_argument("--wfa", help="wfa_results.csv")
    ap.add_argument("--trades", help="per-trade CSV, enables the bootstrap gate")
    ap.add_argument("--passes", help="opt_passes.csv, enables PBO/DSR gates")
    ap.add_argument("--returns", help="opt_returns.csv")
    ap.add_argument("--seed", type=int, default=12345)
    ap.add_argument("--self-test", action="store_true")
    args = ap.parse_args()

    if args.self_test:
        return self_test()
    if not args.wfa:
        ap.error("provide --wfa, or --self-test")
    if not os.path.exists(args.wfa):
        print(f"{args.wfa}: not found", file=sys.stderr)
        return 2

    gates, extras = evaluate(args.wfa, args.trades, args.passes, args.returns, args.seed)
    return render(gates, extras)


if __name__ == "__main__":
    sys.exit(main())
