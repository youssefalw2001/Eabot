#!/usr/bin/env python3
"""
report.py - authoritative performance analytics for Apex Session Trend.

Consumes the per-trade CSV the EA writes (Stats.mqh -> WriteTradeCsv, landing in
<Terminal>/Common/Files/Apex/trades_<SYMBOL>_<TAG>.csv) and produces:

  * point metrics : net, PF, expectancy, win rate, payoff, max DD, Sharpe,
                    Sortino, Ulcer, CAGR, recovery factor, worst streak
  * bootstrap CIs : resample trades with replacement -> confidence interval on
                    expectancy and CAGR. This answers "how much of this result
                    is luck?" which a single backtest number cannot.
  * Monte Carlo   : reshuffle trade ORDER many times -> distribution of max
                    drawdown and terminal equity. Drawdown depends heavily on
                    the sequence of wins and losses, and the one sequence
                    history happened to produce is not the worst you will see.
  * streak stats  : observed vs analytically expected worst losing streak

Pure standard library, so it runs anywhere.

Usage
-----
  python3 tools/report.py trades_EURUSD_IS1.csv
  python3 tools/report.py trades.csv --deposit 10000 --mc 20000 --seed 7
  python3 tools/report.py trades.csv --markdown > docs/results_IS1.md
  python3 tools/report.py --self-test        # verify the metric engine

CSV schema expected (header required):
  position_id,open_time,close_time,dir,volume,net
"""

from __future__ import annotations

import argparse
import csv
import math
import random
import statistics
import sys
from dataclasses import dataclass, field
from datetime import datetime, timedelta

TRADING_DAYS_PER_YEAR = 252


# ---------------------------------------------------------------------------
# Data loading
# ---------------------------------------------------------------------------


@dataclass
class Trade:
    close_time: datetime
    net: float
    direction: int = 0
    volume: float = 0.0


def _parse_dt(s: str) -> datetime:
    s = s.strip()
    for fmt in (
        "%Y.%m.%d %H:%M:%S",
        "%Y.%m.%d %H:%M",
        "%Y-%m-%d %H:%M:%S",
        "%Y-%m-%d %H:%M",
        "%Y.%m.%d",
        "%Y-%m-%d",
    ):
        try:
            return datetime.strptime(s, fmt)
        except ValueError:
            continue
    raise ValueError(f"unrecognised datetime: {s!r}")


def load_trades(path: str) -> list[Trade]:
    trades: list[Trade] = []
    with open(path, newline="", encoding="utf-8-sig") as fh:
        sample = fh.read(4096)
        fh.seek(0)
        delim = ";" if sample.count(";") > sample.count(",") else ","
        reader = csv.DictReader(fh, delimiter=delim)
        if reader.fieldnames is None:
            raise SystemExit(f"{path}: empty file")
        cols = {c.strip().lower(): c for c in reader.fieldnames}
        if "net" not in cols:
            raise SystemExit(
                f"{path}: no 'net' column. Found: {reader.fieldnames}. "
                "Expected the EA's trades_*.csv schema."
            )
        for row in reader:
            raw_net = (row.get(cols["net"]) or "").strip()
            if not raw_net:
                continue
            try:
                net = float(raw_net)
            except ValueError:
                continue
            ct = datetime(1970, 1, 1)
            if "close_time" in cols and row.get(cols["close_time"]):
                try:
                    ct = _parse_dt(row[cols["close_time"]])
                except ValueError:
                    pass
            d = 0
            if "dir" in cols and row.get(cols["dir"]):
                try:
                    d = int(float(row[cols["dir"]]))
                except ValueError:
                    d = 0
            v = 0.0
            if "volume" in cols and row.get(cols["volume"]):
                try:
                    v = float(row[cols["volume"]])
                except ValueError:
                    v = 0.0
            trades.append(Trade(close_time=ct, net=net, direction=d, volume=v))
    trades.sort(key=lambda t: t.close_time)
    return trades


# ---------------------------------------------------------------------------
# Core metrics
# ---------------------------------------------------------------------------


@dataclass
class Metrics:
    trades: int = 0
    net: float = 0.0
    gross_profit: float = 0.0
    gross_loss: float = 0.0
    profit_factor: float = 0.0
    expectancy: float = 0.0
    win_rate: float = 0.0
    avg_win: float = 0.0
    avg_loss: float = 0.0
    payoff: float = 0.0
    largest_loss: float = 0.0
    largest_win: float = 0.0
    max_dd_pct: float = 0.0
    max_dd_money: float = 0.0
    sharpe: float = 0.0
    sortino: float = 0.0
    ulcer: float = 0.0
    cagr: float = 0.0
    recovery_factor: float = 0.0
    worst_loss_streak: int = 0
    worst_streak_money: float = 0.0
    best_win_streak: int = 0
    years: float = 0.0
    deposit: float = 0.0
    final_equity: float = 0.0
    trades_per_week: float = 0.0
    equity_curve: list[float] = field(default_factory=list)


def max_drawdown(curve: list[float]) -> tuple[float, float, float]:
    """Return (max_dd_pct, max_dd_money, ulcer_index) for an equity curve."""
    peak = curve[0] if curve else 0.0
    dd_pct = dd_money = 0.0
    sq = 0.0
    for eq in curve:
        peak = max(peak, eq)
        m = peak - eq
        p = 100.0 * m / peak if peak > 0 else 0.0
        dd_money = max(dd_money, m)
        dd_pct = max(dd_pct, p)
        sq += p * p
    ulcer = math.sqrt(sq / len(curve)) if curve else 0.0
    return dd_pct, dd_money, ulcer


def streaks(nets: list[float]) -> tuple[int, float, int]:
    worst_l = cur_l = best_w = cur_w = 0
    worst_money = cur_money = 0.0
    for n in nets:
        if n < 0:
            cur_l += 1
            cur_money += n
            cur_w = 0
            worst_l = max(worst_l, cur_l)
            worst_money = min(worst_money, cur_money)
        else:
            cur_w += 1
            cur_l = 0
            cur_money = 0.0
            best_w = max(best_w, cur_w)
    return worst_l, worst_money, best_w


def daily_returns(trades: list[Trade], deposit: float) -> list[float]:
    """
    Bucket P/L into calendar days, drop weekends, express each day as a return
    on the equity at the START of that day. Zero-return weekdays are KEPT:
    dropping them inflates Sharpe by shrinking the denominator.
    """
    if not trades:
        return []
    first = trades[0].close_time.date()
    last = trades[-1].close_time.date()
    buckets: dict[str, float] = {}
    for t in trades:
        buckets[t.close_time.date().isoformat()] = (
            buckets.get(t.close_time.date().isoformat(), 0.0) + t.net
        )

    rets: list[float] = []
    running = deposit
    d = first
    while d <= last:
        pnl = buckets.get(d.isoformat(), 0.0)
        if d.weekday() < 5:  # Mon-Fri
            rets.append(pnl / running if running > 0 else 0.0)
        running += pnl
        d += timedelta(days=1)
    return rets


def compute(trades: list[Trade], deposit: float) -> Metrics:
    m = Metrics(trades=len(trades), deposit=deposit)
    if not trades:
        return m

    nets = [t.net for t in trades]
    m.net = sum(nets)
    wins = [n for n in nets if n >= 0]
    losses = [n for n in nets if n < 0]
    m.gross_profit = sum(wins)
    m.gross_loss = sum(losses)
    m.win_rate = 100.0 * len(wins) / len(nets)
    m.avg_win = statistics.fmean(wins) if wins else 0.0
    m.avg_loss = statistics.fmean(losses) if losses else 0.0
    m.payoff = m.avg_win / abs(m.avg_loss) if m.avg_loss else 0.0
    m.expectancy = m.net / len(nets)
    m.profit_factor = m.gross_profit / abs(m.gross_loss) if m.gross_loss else float("inf")
    m.largest_loss = min(nets)
    m.largest_win = max(nets)
    m.final_equity = deposit + m.net

    eq = deposit
    curve = [deposit]
    for n in nets:
        eq += n
        curve.append(eq)
    m.equity_curve = curve
    m.max_dd_pct, m.max_dd_money, m.ulcer = max_drawdown(curve)
    m.recovery_factor = m.net / m.max_dd_money if m.max_dd_money > 0 else float("inf")

    m.worst_loss_streak, m.worst_streak_money, m.best_win_streak = streaks(nets)

    span_days = (trades[-1].close_time - trades[0].close_time).days + 1
    m.years = span_days / 365.25
    m.trades_per_week = len(nets) / (span_days / 7.0) if span_days else 0.0
    if m.years > 0.05 and deposit > 0 and m.final_equity > 0:
        m.cagr = 100.0 * ((m.final_equity / deposit) ** (1.0 / m.years) - 1.0)

    rets = daily_returns(trades, deposit)
    if len(rets) >= 10:
        mu = statistics.fmean(rets)
        sd = statistics.stdev(rets) if len(rets) > 1 else 0.0
        downside = [r for r in rets if r < 0]
        dsd = math.sqrt(sum(r * r for r in downside) / len(rets)) if downside else 0.0
        ann = math.sqrt(TRADING_DAYS_PER_YEAR)
        m.sharpe = mu / sd * ann if sd > 1e-15 else 0.0
        m.sortino = mu / dsd * ann if dsd > 1e-15 else 0.0
    return m


# ---------------------------------------------------------------------------
# Bootstrap + Monte Carlo
# ---------------------------------------------------------------------------


def percentile(sorted_vals: list[float], q: float) -> float:
    if not sorted_vals:
        return 0.0
    if len(sorted_vals) == 1:
        return sorted_vals[0]
    k = (len(sorted_vals) - 1) * q
    lo = math.floor(k)
    hi = math.ceil(k)
    if lo == hi:
        return sorted_vals[int(k)]
    return sorted_vals[lo] * (hi - k) + sorted_vals[hi] * (k - lo)


@dataclass
class Simulation:
    dd_pcts: list[float]
    finals: list[float]
    expectancies: list[float]
    cagrs: list[float]
    ruin_prob: float
    n: int


def simulate(
    trades: list[Trade],
    deposit: float,
    iterations: int,
    years: float,
    ruin_dd_pct: float,
    rng: random.Random,
) -> Simulation:
    """
    Two resamplings in one pass:
      * ORDER shuffle (permutation)  -> drawdown distribution. Same trades,
        different sequence. Isolates path risk from edge quality.
      * WITH-REPLACEMENT resample    -> expectancy / CAGR confidence interval.
        Isolates sampling error in the edge estimate itself.
    """
    nets = [t.net for t in trades]
    n = len(nets)
    dd_pcts: list[float] = []
    finals: list[float] = []
    expectancies: list[float] = []
    cagrs: list[float] = []
    ruined = 0

    for _ in range(iterations):
        # path risk: permutation
        perm = nets[:]
        rng.shuffle(perm)
        eq = deposit
        peak = deposit
        worst = 0.0
        for x in perm:
            eq += x
            peak = max(peak, eq)
            if peak > 0:
                worst = max(worst, 100.0 * (peak - eq) / peak)
        dd_pcts.append(worst)
        finals.append(eq)
        if worst >= ruin_dd_pct:
            ruined += 1

        # edge uncertainty: bootstrap with replacement
        boot = [nets[rng.randrange(n)] for _ in range(n)]
        tot = sum(boot)
        expectancies.append(tot / n)
        if years > 0.05 and deposit > 0 and deposit + tot > 0:
            cagrs.append(100.0 * (((deposit + tot) / deposit) ** (1.0 / years) - 1.0))

    return Simulation(
        dd_pcts=sorted(dd_pcts),
        finals=sorted(finals),
        expectancies=sorted(expectancies),
        cagrs=sorted(cagrs),
        ruin_prob=100.0 * ruined / iterations,
        n=iterations,
    )


def expected_worst_streak(n_trades: int, win_rate_pct: float) -> float:
    """
    Analytic expectation of the longest losing run in n Bernoulli trials.
    Standard approximation: E[L] ~ log_{1/q}(n * p), q = loss prob.
    Included so you can tell "unlucky" apart from "the model changed".
    """
    p = win_rate_pct / 100.0
    q = 1.0 - p
    if q <= 0 or q >= 1 or n_trades < 2:
        return 0.0
    return math.log(n_trades * p) / math.log(1.0 / q) if p > 0 else float(n_trades)


# ---------------------------------------------------------------------------
# Rendering
# ---------------------------------------------------------------------------


def render(m: Metrics, sim: Simulation | None, markdown: bool, label: str) -> str:
    inf = lambda v: "inf" if v == float("inf") else f"{v:.3f}"
    L: list[str] = []
    h1, h2 = ("## ", "### ") if markdown else ("", "")
    rule = "" if markdown else "-" * 66

    L.append(f"{h1}Apex Session Trend - performance report{(' - ' + label) if label else ''}")
    L.append("")
    L.append(f"{h2}Point estimates")
    L.append("")
    if markdown:
        L.append("| metric | value |")
        L.append("|---|---|")
    rows = [
        ("trades", f"{m.trades}"),
        ("span", f"{m.years:.2f} years ({m.trades_per_week:.2f} trades/week)"),
        ("initial deposit", f"{m.deposit:,.2f}"),
        ("final equity", f"{m.final_equity:,.2f}"),
        ("net profit", f"{m.net:,.2f}"),
        ("CAGR", f"{m.cagr:.2f}%"),
        ("profit factor", inf(m.profit_factor)),
        ("expectancy / trade", f"{m.expectancy:,.2f}"),
        ("win rate", f"{m.win_rate:.2f}%"),
        ("payoff (avgW/avgL)", f"{m.payoff:.3f}"),
        ("avg win / avg loss", f"{m.avg_win:,.2f} / {m.avg_loss:,.2f}"),
        ("largest win / loss", f"{m.largest_win:,.2f} / {m.largest_loss:,.2f}"),
        ("**max drawdown**", f"**{m.max_dd_pct:.2f}%** ({m.max_dd_money:,.2f})"),
        ("**Sharpe (daily, ann.)**", f"**{m.sharpe:.3f}**"),
        ("**Sortino (daily, ann.)**", f"**{m.sortino:.3f}**"),
        ("Ulcer index", f"{m.ulcer:.3f}"),
        ("recovery factor", inf(m.recovery_factor)),
        ("**worst losing streak**", f"**{m.worst_loss_streak} trades** ({m.worst_streak_money:,.2f})"),
        ("best winning streak", f"{m.best_win_streak} trades"),
    ]
    exp_streak = expected_worst_streak(m.trades, m.win_rate)
    rows.append(("expected worst streak (theory)", f"{exp_streak:.1f} trades"))

    for k, v in rows:
        if markdown:
            L.append(f"| {k} | {v} |")
        else:
            L.append(f"  {k.replace('**',''):<32} {v.replace('**','')}")
    if not markdown:
        L.append(rule)

    if sim is None:
        return "\n".join(L)

    L.append("")
    L.append(f"{h2}Monte Carlo - path risk ({sim.n:,} trade-order permutations)")
    L.append("")
    L.append(
        "Same trades, resequenced. The realised drawdown is one draw from this "
        "distribution, not a bound."
    )
    L.append("")
    L.append(
        "CAVEAT: permutation of realised money P/L preserves the sum, so final "
        "equity is identical"
    )
    L.append(
        "across paths. This isolates path risk but UNDERSTATES it under "
        "compounding, where an"
    )
    L.append(
        "early losing cluster shrinks all later position sizes. Treat the p95/p99 "
        "drawdown as a"
    )
    L.append("floor, not a ceiling.")
    L.append("")
    if markdown:
        L.append("| percentile | max drawdown | final equity |")
        L.append("|---|---|---|")
    for q, lbl in ((0.05, "p5 (lucky)"), (0.50, "p50 (median)"), (0.90, "p90"), (0.95, "p95"), (0.99, "p99 (bad)")):
        dd = percentile(sim.dd_pcts, q)
        fe = percentile(sim.finals, q)
        if markdown:
            L.append(f"| {lbl} | {dd:.2f}% | {fe:,.2f} |")
        else:
            L.append(f"  {lbl:<16} maxDD {dd:6.2f}%    final {fe:>14,.2f}")
    L.append("")
    L.append(f"  worst observed in simulation : {sim.dd_pcts[-1]:.2f}%")
    L.append(f"  P(drawdown >= ruin threshold): {sim.ruin_prob:.2f}%")

    L.append("")
    L.append(f"{h2}Bootstrap - edge uncertainty ({sim.n:,} resamples with replacement)")
    L.append("")
    if markdown:
        L.append("| quantity | p5 | p50 | p95 |")
        L.append("|---|---|---|---|")
        L.append(
            f"| expectancy/trade | {percentile(sim.expectancies,0.05):,.2f} "
            f"| {percentile(sim.expectancies,0.50):,.2f} "
            f"| {percentile(sim.expectancies,0.95):,.2f} |"
        )
        if sim.cagrs:
            L.append(
                f"| CAGR | {percentile(sim.cagrs,0.05):.2f}% "
                f"| {percentile(sim.cagrs,0.50):.2f}% "
                f"| {percentile(sim.cagrs,0.95):.2f}% |"
            )
    else:
        L.append(
            f"  expectancy/trade  p5 {percentile(sim.expectancies,0.05):,.2f} | "
            f"p50 {percentile(sim.expectancies,0.50):,.2f} | "
            f"p95 {percentile(sim.expectancies,0.95):,.2f}"
        )
        if sim.cagrs:
            L.append(
                f"  CAGR              p5 {percentile(sim.cagrs,0.05):.2f}% | "
                f"p50 {percentile(sim.cagrs,0.50):.2f}% | "
                f"p95 {percentile(sim.cagrs,0.95):.2f}%"
            )
    neg = sum(1 for e in sim.expectancies if e <= 0)
    L.append("")
    L.append(
        f"  P(expectancy <= 0 under resampling): {100.0*neg/len(sim.expectancies):.2f}%"
    )
    L.append(
        "  Read this as: the probability that an edge this size is indistinguishable"
    )
    L.append("  from noise given the sample. Above ~10% means you need more trades.")
    if not markdown:
        L.append(rule)
    return "\n".join(L)


# ---------------------------------------------------------------------------
# Self-test: verify the metric engine against hand-computable cases
# ---------------------------------------------------------------------------


def self_test() -> int:
    failures: list[str] = []

    def check(name: str, got: float, want: float, tol: float = 1e-6) -> None:
        if abs(got - want) > tol:
            failures.append(f"  {name}: got {got!r}, want {want!r}")

    # Case 1: hand-computable set
    nets = [100.0, -50.0, -50.0, 200.0, -25.0]
    trades = [
        Trade(close_time=datetime(2024, 1, 1) + timedelta(days=i), net=n)
        for i, n in enumerate(nets)
    ]
    m = compute(trades, 1000.0)
    check("net", m.net, 175.0)
    check("gross_profit", m.gross_profit, 300.0)
    check("gross_loss", m.gross_loss, -125.0)
    check("profit_factor", m.profit_factor, 300.0 / 125.0)
    check("expectancy", m.expectancy, 35.0)
    check("win_rate", m.win_rate, 40.0)
    check("largest_loss", m.largest_loss, -50.0)
    # equity: 1000,1100,1050,1000,1200,1175 -> peak 1100 then trough 1000 => 100/1100
    check("max_dd_money", m.max_dd_money, 100.0)
    check("max_dd_pct", m.max_dd_pct, 100.0 / 1100.0 * 100.0)
    check("worst_loss_streak", float(m.worst_loss_streak), 2.0)
    check("worst_streak_money", m.worst_streak_money, -100.0)
    check("best_win_streak", float(m.best_win_streak), 1.0)

    # Case 2: all winners -> infinite PF, zero drawdown, zero downside dev
    trades2 = [
        Trade(close_time=datetime(2024, 1, 1) + timedelta(days=i), net=10.0)
        for i in range(30)
    ]
    m2 = compute(trades2, 1000.0)
    check("all-win dd", m2.max_dd_pct, 0.0)
    check("all-win rate", m2.win_rate, 100.0)
    if m2.profit_factor != float("inf"):
        failures.append("  all-win profit_factor should be inf")
    check("all-win sortino", m2.sortino, 0.0)  # no downside deviation -> 0 by convention

    # Case 3: streak detection on a crafted sequence
    seq = [-1, -1, -1, -1, 5, -1, -1, 5]
    w, money, bw = streaks([float(x) for x in seq])
    check("streak len", float(w), 4.0)
    check("streak money", money, -4.0)
    check("best win streak", float(bw), 1.0)

    # Case 4: max_drawdown on a known curve
    dd, money, ulcer = max_drawdown([100.0, 120.0, 90.0, 110.0, 60.0])
    check("dd pct", dd, 50.0)  # 120 -> 60
    check("dd money", money, 60.0)

    # Case 5: Sharpe sanity - constant positive daily return => infinite-ish
    # (zero variance) must not raise and must return 0 by our guard.
    flat = [
        Trade(close_time=datetime(2024, 1, 1) + timedelta(days=i), net=1.0)
        for i in range(40)
    ]
    mf = compute(flat, 1000.0)
    if not math.isfinite(mf.sharpe):
        failures.append("  flat-return Sharpe must be finite")

    # Case 6: percentile helper
    vals = [float(i) for i in range(101)]
    check("p50", percentile(vals, 0.50), 50.0)
    check("p95", percentile(vals, 0.95), 95.0)
    check("p0", percentile(vals, 0.0), 0.0)

    # Case 7: Monte Carlo invariants - permutation preserves final equity
    rng = random.Random(42)
    sim = simulate(trades, 1000.0, 500, m.years, 25.0, rng)
    if len(set(round(f, 6) for f in sim.finals)) != 1:
        failures.append("  permutation must not change final equity")
    check("mc final equity", sim.finals[0], 1175.0, tol=1e-9)
    # drawdown from permutation must be >= the realised one somewhere
    if sim.dd_pcts[-1] < m.max_dd_pct - 1e-9:
        failures.append("  worst simulated DD should be >= realised DD")

    # Case 8: expected worst streak monotonic in loss rate
    a = expected_worst_streak(200, 60.0)
    b = expected_worst_streak(200, 40.0)
    if not b > a:
        failures.append("  expected streak must grow as win rate falls")

    print("report.py self-test")
    print("-" * 66)
    if failures:
        print(f"FAIL - {len(failures)} assertion(s):")
        for f in failures:
            print(f)
        return 1
    print("PASS - 8 test groups, all metric assertions hold")
    print(f"  sample: net {m.net:.2f}, PF {m.profit_factor:.3f}, "
          f"maxDD {m.max_dd_pct:.3f}%, worst streak {m.worst_loss_streak}")
    print(f"  MC invariant: all {len(sim.finals)} permutations end at "
          f"{sim.finals[0]:.2f}; worst path DD {sim.dd_pcts[-1]:.2f}% "
          f"vs realised {m.max_dd_pct:.2f}%")
    return 0


# ---------------------------------------------------------------------------


def main() -> int:
    ap = argparse.ArgumentParser(description="Apex EA performance analytics")
    ap.add_argument("csv", nargs="?", help="per-trade CSV from the EA")
    ap.add_argument("--deposit", type=float, default=10000.0, help="initial deposit")
    ap.add_argument("--mc", type=int, default=10000, help="Monte Carlo iterations (0 = off)")
    ap.add_argument("--seed", type=int, default=12345, help="RNG seed for reproducibility")
    ap.add_argument("--ruin-dd", type=float, default=25.0,
                    help="drawdown %% treated as 'ruin' for the probability estimate")
    ap.add_argument("--markdown", action="store_true", help="emit markdown")
    ap.add_argument("--label", default="", help="report label")
    ap.add_argument("--self-test", action="store_true", help="verify the metric engine")
    args = ap.parse_args()

    if args.self_test:
        return self_test()
    if not args.csv:
        ap.error("provide a CSV path, or --self-test")

    trades = load_trades(args.csv)
    if not trades:
        print(f"{args.csv}: no trades found", file=sys.stderr)
        return 2

    m = compute(trades, args.deposit)
    sim = None
    if args.mc > 0:
        sim = simulate(trades, args.deposit, args.mc, m.years, args.ruin_dd,
                       random.Random(args.seed))
    print(render(m, sim, args.markdown, args.label))
    return 0


if __name__ == "__main__":
    sys.exit(main())
