#!/usr/bin/env python3
"""
regimes.py - classify market regimes so you can PROVE your walk-forward windows
cover trending, ranging and high-volatility conditions.

THE PROBLEM THIS SOLVES
-----------------------
"I backtested 2015-2025, that's 10 years, it must be robust" is a common and
wrong claim. A decade can be dominated by one regime. EURUSD 2017-2019 is mostly
low-volatility range; March 2020 and 2022 are high-volatility trend. A trend
strategy validated only on the latter looks brilliant and dies on the former.

This script labels each month with a regime so you can state, explicitly, how
many months of each type your out-of-sample period actually contains.

METHOD (all on daily bars, all causal - no forward-looking windows)
  * Efficiency Ratio (Kaufman): |P_n - P_0| / sum|P_i - P_i-1| over the month.
    Near 1.0 = clean directional move; near 0.0 = chop. This is a purer
    trendiness measure than ADX because it is scale-free and has no smoothing lag.
  * Wilder ADX(14): trend strength, included because the EA itself gates on ADX,
    so the regime label and the EA's own filter speak the same language.
  * Realised volatility: annualised stdev of daily log returns, then expressed
    as a PERCENTILE against the whole history. Absolute vol thresholds do not
    transfer across symbols or decades; percentiles do.

LABELS
  HIGH_VOL   vol percentile >= 80                     (checked first: it dominates)
  TRENDING   ER >= 0.30 or ADX >= 25
  RANGING    ER <= 0.18 and ADX <= 20
  MIXED      everything else

Usage
-----
  python3 tools/regimes.py EURUSD_D1.csv
  python3 tools/regimes.py EURUSD_D1.csv --oos-from 2016-07-01
  python3 tools/regimes.py --self-test

Input: MT5 "Export bars" CSV. Both the tab/comma layouts are accepted:
  DATE,TIME,OPEN,HIGH,LOW,CLOSE,TICKVOL,VOL,SPREAD
  or  date,open,high,low,close
"""

from __future__ import annotations

import argparse
import csv
import math
import random
import statistics
import sys
from collections import defaultdict
from dataclasses import dataclass
from datetime import date, datetime

HIGH_VOL_PCTL = 80.0
TREND_ER = 0.30
TREND_ADX = 25.0
RANGE_ER = 0.18
RANGE_ADX = 20.0


@dataclass
class Bar:
    dt: date
    o: float
    h: float
    l: float
    c: float


def load_bars(path: str) -> list[Bar]:
    bars: list[Bar] = []
    with open(path, newline="", encoding="utf-8-sig") as fh:
        sample = fh.read(8192)
        fh.seek(0)
        delim = "\t" if "\t" in sample.splitlines()[0] else (
            ";" if sample.count(";") > sample.count(",") else ",")
        rdr = csv.reader(fh, delimiter=delim)
        rows = [r for r in rdr if r and any(c.strip() for c in r)]
    if not rows:
        raise SystemExit(f"{path}: empty")

    header = [c.strip().strip('<>').lower() for c in rows[0]]
    has_header = any(k in header for k in ("date", "open", "close"))
    start = 1 if has_header else 0

    if has_header:
        idx = {name: i for i, name in enumerate(header)}
        di = idx.get("date", 0)
        oi, hi, li, ci = (idx.get("open"), idx.get("high"), idx.get("low"), idx.get("close"))
        if None in (oi, hi, li, ci):
            raise SystemExit(f"{path}: need open/high/low/close columns, got {header}")
    else:
        di, oi, hi, li, ci = 0, 1, 2, 3, 4

    for r in rows[start:]:
        try:
            ds = r[di].strip().replace("/", ".").replace("-", ".")
            d = None
            for fmt in ("%Y.%m.%d", "%d.%m.%Y"):
                try:
                    d = datetime.strptime(ds, fmt).date()
                    break
                except ValueError:
                    continue
            if d is None:
                continue
            bars.append(Bar(d, float(r[oi]), float(r[hi]), float(r[li]), float(r[ci])))
        except (IndexError, ValueError):
            continue
    bars.sort(key=lambda b: b.dt)
    return bars


def wilder_adx(bars: list[Bar], period: int = 14) -> list[float]:
    """Wilder's ADX. Returns a list aligned with bars (NaN-free, 0.0 during warm-up)."""
    n = len(bars)
    out = [0.0] * n
    if n < period * 2 + 2:
        return out

    tr_s = dm_p_s = dm_m_s = 0.0
    dxs: list[float] = []
    adx = 0.0
    for i in range(1, n):
        h, l, pc = bars[i].h, bars[i].l, bars[i - 1].c
        ph, pl = bars[i - 1].h, bars[i - 1].l
        tr = max(h - l, abs(h - pc), abs(l - pc))
        up = h - ph
        dn = pl - l
        dm_p = up if (up > dn and up > 0) else 0.0
        dm_m = dn if (dn > up and dn > 0) else 0.0

        if i <= period:
            tr_s += tr
            dm_p_s += dm_p
            dm_m_s += dm_m
            if i == period and tr_s > 0:
                di_p = 100.0 * dm_p_s / tr_s
                di_m = 100.0 * dm_m_s / tr_s
                s = di_p + di_m
                dxs.append(100.0 * abs(di_p - di_m) / s if s > 0 else 0.0)
            continue

        # Wilder smoothing
        tr_s = tr_s - tr_s / period + tr
        dm_p_s = dm_p_s - dm_p_s / period + dm_p
        dm_m_s = dm_m_s - dm_m_s / period + dm_m
        if tr_s <= 0:
            continue
        di_p = 100.0 * dm_p_s / tr_s
        di_m = 100.0 * dm_m_s / tr_s
        s = di_p + di_m
        dx = 100.0 * abs(di_p - di_m) / s if s > 0 else 0.0
        dxs.append(dx)

        if len(dxs) == period:
            adx = statistics.fmean(dxs)
        elif len(dxs) > period:
            adx = (adx * (period - 1) + dx) / period
        out[i] = adx
    return out


def efficiency_ratio(closes: list[float]) -> float:
    if len(closes) < 3:
        return 0.0
    net = abs(closes[-1] - closes[0])
    path = sum(abs(closes[i] - closes[i - 1]) for i in range(1, len(closes)))
    return net / path if path > 0 else 0.0


def realised_vol(closes: list[float]) -> float:
    if len(closes) < 3:
        return 0.0
    rets = [math.log(closes[i] / closes[i - 1])
            for i in range(1, len(closes)) if closes[i - 1] > 0 and closes[i] > 0]
    if len(rets) < 2:
        return 0.0
    return statistics.stdev(rets) * math.sqrt(252.0) * 100.0


def percentile_of(value: float, population: list[float]) -> float:
    if not population:
        return 50.0
    below = sum(1 for v in population if v <= value)
    return 100.0 * below / len(population)


@dataclass
class MonthStat:
    ym: str
    bars: int
    er: float
    adx: float
    vol: float
    vol_pctl: float
    label: str
    ret_pct: float


def classify(er: float, adx: float, vol_pctl: float) -> str:
    if vol_pctl >= HIGH_VOL_PCTL:
        return "HIGH_VOL"
    if er >= TREND_ER or adx >= TREND_ADX:
        return "TRENDING"
    if er <= RANGE_ER and adx <= RANGE_ADX:
        return "RANGING"
    return "MIXED"


def analyse(bars: list[Bar]) -> list[MonthStat]:
    if len(bars) < 60:
        return []
    adx_series = wilder_adx(bars)
    by_month: dict[str, list[int]] = defaultdict(list)
    for i, b in enumerate(bars):
        by_month[f"{b.dt.year:04d}-{b.dt.month:02d}"].append(i)

    # first pass: raw vol per month, to build the percentile population
    raw: list[tuple[str, list[int], float, float, float, float]] = []
    vols: list[float] = []
    for ym in sorted(by_month):
        idxs = by_month[ym]
        if len(idxs) < 10:
            continue
        closes = [bars[i].c for i in idxs]
        er = efficiency_ratio(closes)
        adx = statistics.fmean([adx_series[i] for i in idxs if adx_series[i] > 0] or [0.0])
        vol = realised_vol(closes)
        ret = 100.0 * (closes[-1] / closes[0] - 1.0) if closes[0] else 0.0
        raw.append((ym, idxs, er, adx, vol, ret))
        vols.append(vol)

    out: list[MonthStat] = []
    for ym, idxs, er, adx, vol, ret in raw:
        p = percentile_of(vol, vols)
        out.append(MonthStat(ym, len(idxs), er, adx, vol, p, classify(er, adx, p), ret))
    return out


def report(stats: list[MonthStat], oos_from: str | None) -> None:
    print("=" * 92)
    print("MONTHLY REGIME CLASSIFICATION")
    print("=" * 92)
    print(f"{'month':<9} {'bars':>5} {'ER':>6} {'ADX':>6} {'vol%':>7} {'volP':>6} "
          f"{'ret%':>8}  {'regime':<10}")
    print("-" * 92)
    for s in stats:
        print(f"{s.ym:<9} {s.bars:>5} {s.er:>6.3f} {s.adx:>6.1f} {s.vol:>7.2f} "
              f"{s.vol_pctl:>6.0f} {s.ret_pct:>8.2f}  {s.label:<10}")
    print("-" * 92)

    def summarise(subset: list[MonthStat], title: str) -> None:
        if not subset:
            return
        counts: dict[str, int] = defaultdict(int)
        for s in subset:
            counts[s.label] += 1
        total = len(subset)
        print(f"\n{title} ({total} months, {total/12.0:.1f} years)")
        for lbl in ("TRENDING", "RANGING", "HIGH_VOL", "MIXED"):
            c = counts.get(lbl, 0)
            bar = "#" * int(40 * c / total)
            print(f"  {lbl:<10} {c:>4} months ({100.0*c/total:>5.1f}%)  {bar}")
        missing = [l for l in ("TRENDING", "RANGING", "HIGH_VOL") if counts.get(l, 0) < 3]
        if missing:
            print(f"  WARNING: under-represented regimes (<3 months): {', '.join(missing)}")
            print("  Your validation does NOT cover these conditions. Extend the span.")
        else:
            print("  All three target regimes are represented with >=3 months each.")

    summarise(stats, "FULL SPAN")
    if oos_from:
        summarise([s for s in stats if s.ym >= oos_from[:7]],
                  f"OUT-OF-SAMPLE SPAN (from {oos_from})")

    print("\nSuggested single-regime stress windows (contiguous runs of one label):")
    runs: list[tuple[str, str, str, int]] = []
    if stats:
        cur_lbl, start_ym, count = stats[0].label, stats[0].ym, 1
        for s in stats[1:]:
            if s.label == cur_lbl:
                count += 1
            else:
                runs.append((cur_lbl, start_ym, s.ym, count))
                cur_lbl, start_ym, count = s.label, s.ym, 1
        runs.append((cur_lbl, start_ym, stats[-1].ym, count))
    for lbl in ("TRENDING", "RANGING", "HIGH_VOL"):
        best = sorted([r for r in runs if r[0] == lbl], key=lambda r: -r[3])[:2]
        for lbl2, a, b, c in best:
            print(f"  {lbl2:<10} {a} -> {b}  ({c} months)")
    print("=" * 92)


# ---------------------------------------------------------------------------
def _synth(kind: str, n: int, seed: int) -> list[Bar]:
    """Generate a synthetic daily series with a known regime."""
    rng = random.Random(seed)
    px = 1.1000
    bars: list[Bar] = []
    d = date(2020, 1, 1)
    for i in range(n):
        if kind == "trend":
            drift, sigma = 0.0011, 0.0022
        elif kind == "range":
            drift, sigma = 0.0, 0.0030
        else:  # highvol
            drift, sigma = 0.0006, 0.0130
        if kind == "range":
            # Ornstein-Uhlenbeck pull toward 1.1000. The coefficient sets the
            # mean-reversion half-life: ln(2)/0.25 ~ 2.8 days, so the series is
            # genuinely range-bound WITHIN a calendar month. A weaker pull (say
            # 0.06, half-life ~11 days) is indistinguishable from a random walk
            # over a 21-bar month and is not a valid "ranging" fixture.
            drift = -0.25 * (px - 1.1000)
        step = drift + rng.gauss(0.0, sigma)
        o = px
        px = max(0.2, px * (1.0 + step) if kind != "range" else px + step)
        rngbar = abs(rng.gauss(0.0, sigma)) * px + abs(px - o)
        h = max(o, px) + rngbar * 0.5
        l = min(o, px) - rngbar * 0.5
        bars.append(Bar(d, o, h, l, px))
        d = date.fromordinal(d.toordinal() + 1)
    return bars


def self_test() -> int:
    failures: list[str] = []

    # ER must be ~1 for a straight line and ~0 for a zigzag
    line = [1.0 + 0.01 * i for i in range(50)]
    zig = [1.0 + (0.01 if i % 2 else -0.01) for i in range(50)]
    if efficiency_ratio(line) < 0.99:
        failures.append(f"  ER of a straight line should be ~1, got {efficiency_ratio(line):.3f}")
    if efficiency_ratio(zig) > 0.05:
        failures.append(f"  ER of a zigzag should be ~0, got {efficiency_ratio(zig):.3f}")

    # ADX must be higher on a trend than on chop
    trend_bars = _synth("trend", 400, 1)
    range_bars = _synth("range", 400, 2)
    adx_t = statistics.fmean([v for v in wilder_adx(trend_bars)[40:] if v > 0])
    adx_r = statistics.fmean([v for v in wilder_adx(range_bars)[40:] if v > 0])
    if not adx_t > adx_r:
        failures.append(f"  ADX(trend)={adx_t:.1f} must exceed ADX(range)={adx_r:.1f}")

    # classifier truth table
    if classify(0.5, 30, 50) != "TRENDING":
        failures.append("  strong ER+ADX must be TRENDING")
    if classify(0.05, 12, 50) != "RANGING":
        failures.append("  low ER+ADX must be RANGING")
    if classify(0.5, 30, 95) != "HIGH_VOL":
        failures.append("  high vol must dominate the label")
    if classify(0.22, 22, 50) != "MIXED":
        failures.append("  middling values must be MIXED")

    # end-to-end: a synthetic trend series should classify mostly TRENDING
    st = analyse(_synth("trend", 600, 3))
    trending = sum(1 for s in st if s.label == "TRENDING")
    if st and trending / len(st) < 0.5:
        failures.append(f"  synthetic trend classified TRENDING in only "
                        f"{trending}/{len(st)} months")

    # a mean-reverting series should classify mostly RANGING or MIXED, not TRENDING
    sr = analyse(_synth("range", 600, 4))
    tr_r = sum(1 for s in sr if s.label == "TRENDING")
    if sr and tr_r / len(sr) > 0.35:
        failures.append(f"  synthetic range classified TRENDING in "
                        f"{tr_r}/{len(sr)} months (too many)")

    print("regimes.py self-test")
    print("-" * 66)
    if failures:
        print(f"FAIL - {len(failures)} assertion(s):")
        for f in failures:
            print(f)
        return 1
    print("PASS - efficiency ratio, Wilder ADX, classifier table, and end-to-end")
    print(f"  ADX mean: synthetic trend {adx_t:.1f} vs synthetic range {adx_r:.1f}")
    print(f"  synthetic trend  -> TRENDING in {trending}/{len(st)} months")
    print(f"  synthetic range  -> TRENDING in only {tr_r}/{len(sr)} months")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="Monthly market-regime classification")
    ap.add_argument("csv", nargs="?", help="daily OHLC CSV (MT5 export)")
    ap.add_argument("--oos-from", help="start of the out-of-sample span, YYYY-MM-DD")
    ap.add_argument("--self-test", action="store_true")
    args = ap.parse_args()

    if args.self_test:
        return self_test()
    if not args.csv:
        ap.error("provide a CSV path, or --self-test")

    bars = load_bars(args.csv)
    if len(bars) < 60:
        print(f"{args.csv}: need at least 60 daily bars, got {len(bars)}", file=sys.stderr)
        return 2
    stats = analyse(bars)
    if not stats:
        print("could not classify - check the input granularity is DAILY", file=sys.stderr)
        return 2
    report(stats, args.oos_from)
    return 0


if __name__ == "__main__":
    sys.exit(main())
