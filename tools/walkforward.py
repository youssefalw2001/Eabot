#!/usr/bin/env python3
"""
walkforward.py - anchored/rolling walk-forward driver for the MT5 Strategy Tester.

WHY WALK-FORWARD AND NOT ONE BACKTEST
-------------------------------------
A single optimised backtest tells you the best parameters FOR THAT WINDOW. It
tells you nothing about whether those parameters would have been discoverable
in advance. Walk-forward answers the only question that matters:

    "If I had optimised on data up to date X, would the result have held on
     data after date X, repeatedly, across different market regimes?"

Protocol implemented here:
  for each window i:
      1. OPTIMISE on the in-sample (IS) span using the EA's custom criterion
         (Sortino-based, drawdown-gated - NOT net profit)
      2. take the best parameter set from the optimisation cache
      3. run ONE pass on the out-of-sample (OOS) span with those parameters
      4. record OOS metrics only
  aggregate: the OOS records concatenated form the walk-forward equity curve.

The walk-forward efficiency (WFE) = OOS annualised return / IS annualised
return. Below ~0.5 the parameters are not surviving the transition, which means
you are fitting noise. Above ~1.0 usually means the IS window was unusually
hard, not that you are a genius.

PLATFORM NOTE
-------------
The MT5 Strategy Tester only runs on Windows (native or Wine). This script
generates the .ini configs and invokes terminal64.exe. On Linux it will still
generate every config and the run manifest, so you can execute them on a
Windows box or a Wine prefix, then feed the resulting CSVs back into report.py.

Usage
-----
  # 1. plan the windows and emit configs (works anywhere)
  python3 tools/walkforward.py plan --symbol EURUSD --period H1 \
      --from 2015-01-01 --to 2025-06-30 --is-months 18 --oos-months 6 \
      --out wfa/

  # 2. execute (Windows / Wine only)
  python3 tools/walkforward.py run --out wfa/ \
      --terminal "C:/Program Files/MetaTrader 5/terminal64.exe"

  # 3. aggregate the OOS results the EA wrote to Common\Files\Apex\wfa_results.csv
  python3 tools/walkforward.py aggregate --results wfa_results.csv
"""

from __future__ import annotations

import argparse
import csv
import json
import os
import shutil
import subprocess
import sys
from dataclasses import dataclass, asdict
from datetime import date, datetime

# ---------------------------------------------------------------------------
# Parameters to optimise, mirroring MQL5/Include/Apex/Config.mqh.
# start;step;stop  -> the tester's optimisation range syntax
# Keep this list SMALL. Every extra dimension multiplies the number of passes
# and the amount of noise you can fit. Seven parameters over a 18-month window
# with ~150 trades is already close to the limit of what is defensible.
# ---------------------------------------------------------------------------
OPTIMISE = {
    "InpAdxMin":          (True,  "18.0", "2.0",  "26.0"),
    "InpHtfAdxMin":       (True,  "14.0", "2.0",  "22.0"),
    "InpAtrPctFloor":     (True,  "15.0", "5.0",  "35.0"),
    "InpAtrPctCeiling":   (True,  "85.0", "5.0",  "95.0"),
    "InpTpR":             (True,  "1.20", "0.20", "2.40"),
    "InpMinSlAtr":        (True,  "0.60", "0.20", "1.20"),
    "InpTrailAtrMult":    (True,  "1.50", "0.50", "3.00"),
}

# Held FIXED across all windows. Risk controls must never be optimised: they are
# a risk policy, not a parameter. Optimising a stop-loss ceiling or a daily loss
# limit means letting the fitter choose how much it is allowed to lose you.
FIXED = {
    "InpRiskPercent": "0.50",
    "InpMaxRiskPercentHardCap": "1.00",
    "InpMaxAggregateRiskPct": "1.50",
    "InpMaxLotAbsolute": "5.00",
    "InpMaxEffectiveLeverage": "10.0",
    "InpMaxMarginUtilPct": "20.0",
    "InpDailyMaxLossPct": "2.0",
    "InpWeeklyMaxLossPct": "5.0",
    "InpDdTier1Pct": "5.0",
    "InpDdTier2Pct": "10.0",
    "InpDdHaltPct": "18.0",
    "InpCoolDownLossCount": "3",
    "InpCoolDownHours": "24",
    "InpSessionMode": "0",     # London/NY overlap
    "InpSessionExit": "2",     # flatten at EOD
    "InpServerWinterGmtOff": "2",
    "InpServerDstRule": "1",   # EU
    "InpTzMode": "1",          # MANUAL_ALWAYS: required inside the tester
    "InpUseCalendar": "false",
    "InpMaxSpreadPoints": "25.0",
}


@dataclass
class Window:
    idx: int
    is_from: str
    is_to: str
    oos_from: str
    oos_to: str
    tag: str


def month_add(d: date, months: int) -> date:
    y = d.year + (d.month - 1 + months) // 12
    m = (d.month - 1 + months) % 12 + 1
    day = min(
        d.day,
        [31, 29 if y % 4 == 0 and (y % 100 != 0 or y % 400 == 0) else 28,
         31, 30, 31, 30, 31, 31, 30, 31, 30, 31][m - 1],
    )
    return date(y, m, day)


def plan_windows(start: date, end: date, is_months: int, oos_months: int,
                 anchored: bool) -> list[Window]:
    """
    anchored=False -> rolling: the IS window slides, always is_months long.
    anchored=True  -> anchored: IS always starts at 'start' and grows.
    Rolling is the stricter test (it forgets old regimes); anchored is closer to
    how you would actually retrain. Run both.
    """
    windows: list[Window] = []
    i = 0
    is_start = start
    while True:
        is_end = month_add(is_start if not anchored else start, is_months + (i * oos_months if anchored else 0))
        if anchored:
            is_end = month_add(start, is_months + i * oos_months)
            cur_is_start = start
        else:
            cur_is_start = month_add(start, i * oos_months)
            is_end = month_add(cur_is_start, is_months)
        oos_end = month_add(is_end, oos_months)
        if oos_end > end:
            break
        i += 1
        windows.append(
            Window(
                idx=i,
                is_from=cur_is_start.isoformat(),
                is_to=is_end.isoformat(),
                oos_from=is_end.isoformat(),
                oos_to=oos_end.isoformat(),
                tag=f"W{i:02d}",
            )
        )
    return windows


def ini_text(*, expert: str, symbol: str, period: str, d_from: str, d_to: str,
             deposit: float, leverage: int, model: int, optimise: int,
             criterion: int, report: str, tag: str, params: dict[str, str],
             opt_ranges: dict[str, tuple[bool, str, str, str]] | None) -> str:
    """
    Build a Strategy Tester .ini. Model 4 = every tick based on real ticks,
    which is the only model worth trusting for an intraday EA. Optimisation
    criterion 6 = custom (our OnTester), which is the whole point of having
    written one.
    """
    lines = [
        "[Tester]",
        f"Expert={expert}",
        f"Symbol={symbol}",
        f"Period={period}",
        "Login=",
        f"Model={model}",
        "ExecutionMode=0",
        f"Optimization={optimise}",
        f"OptimizationCriterion={criterion}",
        f"FromDate={d_from.replace('-', '.')}",
        f"ToDate={d_to.replace('-', '.')}",
        "ForwardMode=0",
        f"Deposit={deposit:.0f}",
        "Currency=USD",
        "ProfitInPips=0",
        f"Leverage={leverage}",
        "Visual=0",
        f"Report={report}",
        "ReplaceReport=1",
        "ShutdownTerminal=1",
        "",
        "[TesterInputs]",
    ]
    for k, v in params.items():
        lines.append(f"{k}={v}")
    lines.append(f"InpRunTag={tag}")
    if opt_ranges:
        for k, (enabled, start, step, stop) in opt_ranges.items():
            # value||start||step||stop||enable
            lines.append(f"{k}={start}||{start}||{step}||{stop}||{'Y' if enabled else 'N'}")
    return "\n".join(lines) + "\n"


def cmd_plan(args: argparse.Namespace) -> int:
    start = datetime.strptime(args.date_from, "%Y-%m-%d").date()
    end = datetime.strptime(args.date_to, "%Y-%m-%d").date()
    os.makedirs(args.out, exist_ok=True)

    windows = plan_windows(start, end, args.is_months, args.oos_months, args.anchored)
    if not windows:
        print("No windows fit in the requested span. Widen --from/--to or shorten IS/OOS.",
              file=sys.stderr)
        return 2

    manifest = {
        "symbol": args.symbol,
        "period": args.period,
        "expert": args.expert,
        "deposit": args.deposit,
        "leverage": args.leverage,
        "model": args.model,
        "anchored": args.anchored,
        "is_months": args.is_months,
        "oos_months": args.oos_months,
        "windows": [asdict(w) for w in windows],
        "optimise": {k: list(v) for k, v in OPTIMISE.items()},
        "fixed": FIXED,
    }

    for w in windows:
        # in-sample optimisation pass
        p = dict(FIXED)
        with open(os.path.join(args.out, f"{w.tag}_IS.ini"), "w", encoding="utf-8") as fh:
            fh.write(ini_text(
                expert=args.expert, symbol=args.symbol, period=args.period,
                d_from=w.is_from, d_to=w.is_to, deposit=args.deposit,
                leverage=args.leverage, model=args.model,
                optimise=1,        # 1 = slow complete algorithm
                criterion=6,       # 6 = custom max (OnTester)
                report=f"{w.tag}_IS", tag=f"{w.tag}-IS", params=p,
                opt_ranges=OPTIMISE))
        # out-of-sample single pass; parameters get filled in by 'run'
        with open(os.path.join(args.out, f"{w.tag}_OOS.ini.template"), "w", encoding="utf-8") as fh:
            fh.write(ini_text(
                expert=args.expert, symbol=args.symbol, period=args.period,
                d_from=w.oos_from, d_to=w.oos_to, deposit=args.deposit,
                leverage=args.leverage, model=args.model,
                optimise=0, criterion=6,
                report=f"{w.tag}_OOS", tag=f"{w.tag}-OOS", params=p,
                opt_ranges=None))

    with open(os.path.join(args.out, "manifest.json"), "w", encoding="utf-8") as fh:
        json.dump(manifest, fh, indent=2)

    print(f"Planned {len(windows)} walk-forward windows "
          f"({'anchored' if args.anchored else 'rolling'}), "
          f"IS {args.is_months}m / OOS {args.oos_months}m")
    print(f"{'tag':<6} {'IS from':<12} {'IS to':<12} {'OOS from':<12} {'OOS to':<12}")
    print("-" * 60)
    for w in windows:
        print(f"{w.tag:<6} {w.is_from:<12} {w.is_to:<12} {w.oos_from:<12} {w.oos_to:<12}")
    print("-" * 60)
    oos_total = len(windows) * args.oos_months
    print(f"Total out-of-sample coverage: {oos_total} months "
          f"({oos_total/12.0:.1f} years) across {len(windows)} independent transitions.")
    print(f"Configs written to {args.out}/")
    print("\nNext: run on Windows/Wine ->")
    print(f'  python3 tools/walkforward.py run --out {args.out} '
          f'--terminal "C:/Program Files/MetaTrader 5/terminal64.exe"')
    return 0


def cmd_run(args: argparse.Namespace) -> int:
    with open(os.path.join(args.out, "manifest.json"), encoding="utf-8") as fh:
        manifest = json.load(fh)
    if not os.path.exists(args.terminal):
        print(f"terminal not found: {args.terminal}", file=sys.stderr)
        print("The MT5 Strategy Tester requires Windows (native or Wine).", file=sys.stderr)
        return 2

    for w in manifest["windows"]:
        tag = w["tag"]
        ini = os.path.abspath(os.path.join(args.out, f"{tag}_IS.ini"))
        print(f"[{tag}] optimising IS {w['is_from']} -> {w['is_to']} ...")
        rc = subprocess.call([args.terminal, f"/config:{ini}"])
        if rc != 0:
            print(f"[{tag}] optimisation returned {rc}", file=sys.stderr)

        best = read_best_params(args.out, tag, manifest,
                                common_dir=args.common, selection=args.selection)
        if best is None:
            print(f"[{tag}] no optimisation result found; skipping OOS", file=sys.stderr)
            continue
        print(f"[{tag}] selected IS params ({args.selection}): {best}")

        tmpl = os.path.join(args.out, f"{tag}_OOS.ini.template")
        with open(tmpl, encoding="utf-8") as fh:
            text = fh.read()
        for k, v in best.items():
            text += f"{k}={v}\n"
        oos_ini = os.path.abspath(os.path.join(args.out, f"{tag}_OOS.ini"))
        with open(oos_ini, "w", encoding="utf-8") as fh:
            fh.write(text)

        print(f"[{tag}] validating OOS {w['oos_from']} -> {w['oos_to']} ...")
        subprocess.call([args.terminal, f"/config:{oos_ini}"])
    print("\nDone. Aggregate with:")
    print("  python3 tools/walkforward.py aggregate --results wfa_results.csv")
    return 0


def read_best_params(out_dir: str, tag: str, manifest: dict,
                     common_dir: str | None = None,
                     selection: str = "robust") -> dict[str, str] | None:
    """
    Select the parameter set to carry into the out-of-sample window.

    Two sources, in preference order:

      1. opt_passes.csv / opt_returns.csv, written by Optimizer.mqh via
         optimisation frames. This is strongly preferred, because it contains
         EVERY pass, which lets us pick the ROBUST parameter set - the median of
         the top decile - instead of the argmax.

      2. The tester's XML optimisation report (argmax only). Fallback.

    Why 'robust' is the default selection mode:
        The argmax of an optimisation is, by construction, the point where the
        noise was most favourable. With a weak-but-real edge, the argmax is
        close to a coin flip out of sample (measurable: tools/robustness.py
        reports PBO), while the centroid of the good region recovers the true
        optimum. Selecting the argmax is the single most common cause of
        walk-forward results that look fine in-sample and die live.
    """
    keys = list(manifest["optimise"].keys())

    if common_dir:
        passes_csv = os.path.join(common_dir, "opt_passes.csv")
        returns_csv = os.path.join(common_dir, "opt_returns.csv")
        if os.path.exists(passes_csv):
            # snapshot so the next window's optimisation cannot overwrite it
            snap_p = os.path.join(out_dir, f"{tag}_opt_passes.csv")
            snap_r = os.path.join(out_dir, f"{tag}_opt_returns.csv")
            try:
                shutil.copy2(passes_csv, snap_p)
                if os.path.exists(returns_csv):
                    shutil.copy2(returns_csv, snap_r)
            except OSError as exc:
                print(f"  warning: could not snapshot frame CSVs: {exc}", file=sys.stderr)

            params = _select_from_frames(snap_p, snap_r, keys, selection)
            if params:
                return params

    for name in (f"{tag}_IS.xml", f"{tag}_IS.htm", f"{tag}_IS.html"):
        path = os.path.join(out_dir, name)
        if os.path.exists(path):
            print("  note: falling back to the XML report (argmax selection). "
                  "Frame CSVs are preferred - check Optimizer.mqh ran.",
                  file=sys.stderr)
            params = _parse_xml_best(path, keys)
            if params:
                return params
    return None


def _select_from_frames(passes_csv: str, returns_csv: str, keys: list[str],
                        selection: str) -> dict[str, str] | None:
    """Delegate to robustness.py so there is exactly one implementation."""
    try:
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import robustness as rb
    except ImportError as exc:
        print(f"  cannot import robustness.py: {exc}", file=sys.stderr)
        return None

    try:
        passes = rb.load_passes(passes_csv, returns_csv if os.path.exists(returns_csv) else None)
    except OSError as exc:
        print(f"  cannot read {passes_csv}: {exc}", file=sys.stderr)
        return None
    if not passes:
        return None

    # Report the overfitting diagnostics for this window inline, so a bad
    # window is visible immediately rather than only in the final aggregate.
    matrix, kept = rb.build_matrix(passes)
    if matrix and len(matrix[0]) >= 4:
        try:
            r = rb.cscv_pbo(matrix, blocks=12)
            flag = "OK" if r.pbo <= 0.40 else "HIGH-OVERFIT-RISK"
            print(f"  PBO={r.pbo:.3f} medianOOSrank={r.median_oos_rank:.3f} "
                  f"configs={r.n_configs} [{flag}]")
        except ValueError as exc:
            print(f"  PBO unavailable: {exc}")

    pl = rb.plateau_analysis(passes, "criterion")
    if pl:
        print(f"  surface: {pl.verdict.split(' - ')[0]} "
              f"(mean neighbour ratio {pl.mean_neighbour_ratio:.2f})")

    if selection == "argmax":
        best = max(passes, key=lambda p: p.criterion)
        return {k: _fmt(v) for k, v in best.params.items() if k in keys}

    rec = rb.robust_recommendation(passes, "criterion", top_frac=0.10)
    if not rec:
        return None
    out = {k: _fmt(v[1]) for k, v in rec.items() if k in keys}
    return out or None


def _fmt(v: float) -> str:
    return str(int(v)) if abs(v - round(v)) < 1e-9 and abs(v) < 1e15 else f"{v:.6g}"


def _parse_xml_best(path: str, keys: list[str]) -> dict[str, str] | None:
    """
    MT5 writes the optimisation report as a SpreadsheetML/XML table whose rows
    are sorted with the best result first when the custom criterion is used.
    We read the header row, find the parameter columns, and take row 1.
    """
    try:
        import xml.etree.ElementTree as ET

        tree = ET.parse(path)
        rows = []
        for row in tree.iter():
            if row.tag.endswith("Row"):
                cells = []
                for cell in row:
                    txt = "".join(cell.itertext()).strip()
                    cells.append(txt)
                if cells:
                    rows.append(cells)
        if len(rows) < 2:
            return None
        header = rows[0]
        idx = {h: i for i, h in enumerate(header)}
        best = rows[1]
        out: dict[str, str] = {}
        for k in keys:
            if k in idx and idx[k] < len(best):
                out[k] = best[idx[k]]
        return out or None
    except Exception as exc:  # noqa: BLE001
        print(f"could not parse {path}: {exc}", file=sys.stderr)
        return None


def cmd_aggregate(args: argparse.Namespace) -> int:
    rows = []
    with open(args.results, newline="", encoding="utf-8-sig") as fh:
        for r in csv.DictReader(fh):
            rows.append(r)
    if not rows:
        print("no rows", file=sys.stderr)
        return 2

    def f(r: dict, k: str, d: float = 0.0) -> float:
        try:
            return float(r.get(k, "") or d)
        except ValueError:
            return d

    is_rows = [r for r in rows if str(r.get("tag", "")).endswith("-IS")]
    oos_rows = [r for r in rows if str(r.get("tag", "")).endswith("-OOS")]

    print("=" * 96)
    print("WALK-FORWARD AGGREGATE - out-of-sample windows only")
    print("=" * 96)
    hdr = (f"{'tag':<10} {'from':<11} {'to':<11} {'trades':>7} {'net':>11} "
           f"{'maxDD%':>8} {'sharpe':>7} {'sortino':>8} {'streak':>7}")
    print(hdr)
    print("-" * 96)
    tot_net = 0.0
    worst_dd = 0.0
    worst_streak = 0
    tot_trades = 0
    profitable = 0
    for r in sorted(oos_rows, key=lambda x: x.get("from", "")):
        net = f(r, "net_profit")
        dd = f(r, "max_dd_closed_pct")
        st = int(f(r, "worst_loss_streak"))
        tr = int(f(r, "trades"))
        tot_net += net
        tot_trades += tr
        worst_dd = max(worst_dd, dd)
        worst_streak = max(worst_streak, st)
        if net > 0:
            profitable += 1
        print(f"{r.get('tag',''):<10} {r.get('from',''):<11} {r.get('to',''):<11} "
              f"{tr:>7} {net:>11,.2f} {dd:>8.2f} {f(r,'sharpe_ann'):>7.2f} "
              f"{f(r,'sortino_ann'):>8.2f} {st:>7}")
    print("-" * 96)
    n = len(oos_rows)
    print(f"OOS windows            : {n}")
    print(f"profitable windows     : {profitable}/{n} ({100.0*profitable/max(n,1):.0f}%)")
    print(f"aggregate OOS net      : {tot_net:,.2f} over {tot_trades} trades")
    print(f"worst single-window DD : {worst_dd:.2f}%")
    print(f"worst losing streak    : {worst_streak} trades")

    if is_rows and oos_rows:
        is_ret = sum(f(r, "cagr_pct") for r in is_rows) / len(is_rows)
        oos_ret = sum(f(r, "cagr_pct") for r in oos_rows) / len(oos_rows)
        wfe = (oos_ret / is_ret) if is_ret else 0.0
        print(f"mean IS CAGR           : {is_ret:.2f}%")
        print(f"mean OOS CAGR          : {oos_ret:.2f}%")
        print(f"walk-forward efficiency: {wfe:.2f}")
        verdict = ("parameters are not transferring - you are fitting noise"
                   if wfe < 0.5 else
                   "acceptable degradation" if wfe < 0.9 else
                   "OOS >= IS; check the IS window was not unusually hard")
        print(f"verdict                : {verdict}")
    print("=" * 96)
    print("Rule of thumb: fewer than ~60% profitable OOS windows, or WFE < 0.5,")
    print("means do not trade it - regardless of how good the aggregate looks.")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[1],
                                formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)

    p = sub.add_parser("plan", help="emit walk-forward window configs")
    p.add_argument("--symbol", default="EURUSD")
    p.add_argument("--period", default="H1")
    p.add_argument("--expert", default="Apex/ApexSessionTrend.ex5")
    p.add_argument("--from", dest="date_from", required=True)
    p.add_argument("--to", dest="date_to", required=True)
    p.add_argument("--is-months", type=int, default=18)
    p.add_argument("--oos-months", type=int, default=6)
    p.add_argument("--deposit", type=float, default=10000.0)
    p.add_argument("--leverage", type=int, default=30)
    p.add_argument("--model", type=int, default=4,
                   help="4 = every tick based on real ticks (use this)")
    p.add_argument("--anchored", action="store_true",
                   help="anchored IS (grows) instead of rolling")
    p.add_argument("--out", default="wfa")
    p.set_defaults(func=cmd_plan)

    r = sub.add_parser("run", help="execute the planned windows (Windows/Wine)")
    r.add_argument("--out", default="wfa")
    r.add_argument("--terminal", required=True)
    r.add_argument("--common",
                   help="path to <Terminal>/Common/Files/Apex, where Optimizer.mqh "
                        "writes opt_passes.csv and opt_returns.csv. Strongly "
                        "recommended: enables robust parameter selection and "
                        "per-window PBO reporting.")
    r.add_argument("--selection", choices=("robust", "argmax"), default="robust",
                   help="robust = median of the top decile (default, recommended); "
                        "argmax = highest-scoring pass (what most people do, and "
                        "the main cause of walk-forward failure)")
    r.set_defaults(func=cmd_run)

    a = sub.add_parser("aggregate", help="aggregate the EA's wfa_results.csv")
    a.add_argument("--results", required=True)
    a.set_defaults(func=cmd_aggregate)

    args = ap.parse_args()
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
