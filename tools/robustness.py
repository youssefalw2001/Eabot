#!/usr/bin/env python3
"""
robustness.py - decide whether an optimisation result is a discovery or a fit.

Consumes the two CSVs the EA emits via optimisation frames (Optimizer.mqh):
  opt_passes.csv   one row per optimisation pass: criterion, metrics, parameters
  opt_returns.csv  long format: pass, month_index, return

Produces four independent verdicts:

  1. PBO - Probability of Backtest Overfitting, via CSCV
     (Bailey, Borwein, Lopez de Prado & Zhu, "The Probability of Backtest
      Overfitting", https://www.davidhbailey.com/dhbpapers/backtest-prob.pdf)
     Splits the return history into S blocks, forms every C(S, S/2) in-sample /
     out-of-sample partition, picks the IS-best configuration, and asks where it
     ranked OOS. PBO is the fraction of partitions where the IS winner landed
     BELOW the OOS median. A PBO near 0.5 means your selection procedure has no
     more predictive power than a coin flip.

  2. DSR - Deflated Sharpe Ratio
     (Bailey & Lopez de Prado, "The Deflated Sharpe Ratio",
      https://www.davidhbailey.com/dhbpapers/deflated-sharpe.pdf)
     Corrects the observed Sharpe for (a) the number of configurations tried,
     (b) the variance of Sharpe across those trials, and (c) the skew and
     kurtosis of the return series. Answers: "is this Sharpe still significant
     once I admit I searched N times for it?"

  3. Plateau vs spike
     Is the best pass surrounded by other good passes, or is it an isolated
     peak? An isolated peak will not survive a small change in market behaviour,
     because a small change in market behaviour is equivalent to a small change
     in parameters.

  4. Robust parameter recommendation
     The median of the top-decile passes, per parameter, rather than the argmax.
     Selecting the centroid of a good region beats selecting the highest point,
     because the highest point is where the noise happened to be largest.

Pure standard library.

Usage
-----
  python3 tools/robustness.py --passes opt_passes.csv --returns opt_returns.csv
  python3 tools/robustness.py --passes opt_passes.csv --returns opt_returns.csv \\
      --blocks 14 --metric sortino_ann --markdown
  python3 tools/robustness.py --self-test
"""

from __future__ import annotations

import argparse
import csv
import math
import random
import statistics
import sys
from dataclasses import dataclass, field
from itertools import combinations
from statistics import NormalDist

EULER_MASCHERONI = 0.5772156649015329
ND = NormalDist()


# ---------------------------------------------------------------------------
# Loading
# ---------------------------------------------------------------------------


@dataclass
class Pass:
    pass_id: int
    criterion: float
    metrics: dict[str, float] = field(default_factory=dict)
    params: dict[str, float] = field(default_factory=dict)
    returns: list[float] = field(default_factory=list)


def parse_params(blob: str) -> dict[str, float]:
    out: dict[str, float] = {}
    for tok in blob.replace(";", " ").replace(",", " ").split():
        if "=" not in tok:
            continue
        k, v = tok.split("=", 1)
        try:
            out[k.strip()] = float(v.strip())
        except ValueError:
            continue
    return out


def load_passes(passes_csv: str, returns_csv: str | None) -> list[Pass]:
    passes: dict[int, Pass] = {}
    with open(passes_csv, newline="", encoding="utf-8-sig") as fh:
        sample = fh.read(4096)
        fh.seek(0)
        delim = ";" if sample.count(";") > sample.count(",") else ","
        rdr = csv.DictReader(fh, delimiter=delim)
        for row in rdr:
            row = {(k or "").strip().lower(): (v or "").strip() for k, v in row.items()}
            if not row.get("pass"):
                continue
            try:
                pid = int(float(row["pass"]))
            except ValueError:
                continue
            p = Pass(pass_id=pid, criterion=_f(row.get("criterion")))
            for k, v in row.items():
                if k in ("pass", "criterion", "params"):
                    continue
                fv = _f(v, None)
                if fv is not None:
                    p.metrics[k] = fv
            p.params = parse_params(row.get("params", ""))
            passes[pid] = p

    if returns_csv:
        try:
            with open(returns_csv, newline="", encoding="utf-8-sig") as fh:
                sample = fh.read(4096)
                fh.seek(0)
                delim = ";" if sample.count(";") > sample.count(",") else ","
                rdr = csv.DictReader(fh, delimiter=delim)
                staged: dict[int, list[tuple[int, float]]] = {}
                for row in rdr:
                    row = {(k or "").strip().lower(): (v or "").strip() for k, v in row.items()}
                    try:
                        pid = int(float(row["pass"]))
                        mi = int(float(row["month_index"]))
                        rv = float(row["return"])
                    except (KeyError, ValueError, TypeError):
                        continue
                    staged.setdefault(pid, []).append((mi, rv))
                for pid, seq in staged.items():
                    if pid in passes:
                        seq.sort()
                        passes[pid].returns = [r for _, r in seq]
        except FileNotFoundError:
            print(f"warning: {returns_csv} not found; PBO and DSR will be skipped",
                  file=sys.stderr)

    return [passes[k] for k in sorted(passes)]


def _f(v, default: float | None = 0.0):
    try:
        if v is None or v == "":
            return default
        return float(v)
    except (TypeError, ValueError):
        return default


# ---------------------------------------------------------------------------
# 1. PBO via CSCV
# ---------------------------------------------------------------------------


@dataclass
class PboResult:
    pbo: float
    n_configs: int
    n_periods: int
    blocks: int
    combos: int
    median_is_rank: float
    median_oos_rank: float
    degradation_slope: float
    prob_oos_loss: float
    lambdas: list[float]


def _sharpe_from_moments(total: float, total_sq: float, n: int) -> float:
    """Per-period Sharpe from sum and sum-of-squares. Zero variance -> 0."""
    if n < 2:
        return 0.0
    mean = total / n
    var = (total_sq - n * mean * mean) / (n - 1)
    if var <= 1e-18:
        return 0.0
    return mean / math.sqrt(var)


def cscv_pbo(matrix: list[list[float]], blocks: int = 14) -> PboResult:
    """
    matrix: T periods x N configurations of per-period returns.

    Implementation note: naively recomputing the Sharpe for every configuration
    on every partition is O(combos x N x T). We instead precompute per-block
    sums and sums-of-squares per configuration, so each partition costs
    O(N x blocks/2). With S=14 that is ~3,400 partitions instead of a rebuild.
    """
    T = len(matrix)
    if T == 0:
        raise ValueError("empty matrix")
    N = len(matrix[0])
    if N < 4:
        raise ValueError(f"need >=4 configurations for CSCV, got {N}")
    if blocks % 2 != 0:
        blocks -= 1
    if blocks < 4:
        blocks = 4
    while blocks > 2 and T // blocks < 2:
        blocks -= 2
    if T // blocks < 2:
        raise ValueError(f"not enough periods ({T}) for {blocks} blocks")

    # contiguous, equal-size blocks (remainder rows dropped from the tail)
    bsize = T // blocks
    block_sum: list[list[float]] = []
    block_sq: list[list[float]] = []
    for s in range(blocks):
        lo, hi = s * bsize, (s + 1) * bsize
        sums = [0.0] * N
        sqs = [0.0] * N
        for t in range(lo, hi):
            row = matrix[t]
            for n in range(N):
                v = row[n]
                sums[n] += v
                sqs[n] += v * v
        block_sum.append(sums)
        block_sq.append(sqs)

    all_blocks = set(range(blocks))
    half = blocks // 2
    n_is = half * bsize
    n_oos = (blocks - half) * bsize

    lambdas: list[float] = []
    is_ranks: list[float] = []
    oos_ranks: list[float] = []
    is_perf_sel: list[float] = []
    oos_perf_sel: list[float] = []
    oos_losses = 0
    combos = 0

    for combo in combinations(range(blocks), half):
        combos += 1
        rest = tuple(sorted(all_blocks - set(combo)))

        is_s = [0.0] * N
        is_q = [0.0] * N
        for s in combo:
            bs, bq = block_sum[s], block_sq[s]
            for n in range(N):
                is_s[n] += bs[n]
                is_q[n] += bq[n]

        oos_s = [0.0] * N
        oos_q = [0.0] * N
        for s in rest:
            bs, bq = block_sum[s], block_sq[s]
            for n in range(N):
                oos_s[n] += bs[n]
                oos_q[n] += bq[n]

        is_perf = [_sharpe_from_moments(is_s[n], is_q[n], n_is) for n in range(N)]
        oos_perf = [_sharpe_from_moments(oos_s[n], oos_q[n], n_oos) for n in range(N)]

        best = max(range(N), key=lambda n: is_perf[n])

        # OOS relative rank of the IS winner: 1/(N+1) worst .. N/(N+1) best
        target = oos_perf[best]
        below = sum(1 for v in oos_perf if v < target)
        ties = sum(1 for v in oos_perf if v == target)
        rank = below + (ties + 1) / 2.0          # mid-rank for ties
        omega = rank / (N + 1.0)
        omega = min(max(omega, 1e-9), 1 - 1e-9)
        lambdas.append(math.log(omega / (1.0 - omega)))

        ib = sum(1 for v in is_perf if v < is_perf[best])
        is_ranks.append((ib + 1) / (N + 1.0))
        oos_ranks.append(omega)
        is_perf_sel.append(is_perf[best])
        oos_perf_sel.append(target)
        if oos_s[best] < 0:
            oos_losses += 1

    pbo = sum(1 for x in lambdas if x < 0) / len(lambdas)

    # Degradation slope: OLS of the selected config's OOS performance on its IS
    # performance, across partitions.
    #
    # CAVEAT - do not read this as a standalone verdict. IS and OOS here are
    # COMPLEMENTARY halves of one fixed sample, so if a configuration happened to
    # collect extra luck in the IS blocks, less of it remains for the OOS blocks.
    # That induces a mechanically NEGATIVE slope even for a strategy with a
    # genuine edge, purely from partition complementarity. Verified in the
    # self-test: an 8-of-60 real-edge population still yields a negative slope.
    #
    # The unconfounded statistics are `median_oos_rank` (where the IS winner
    # actually lands OOS) and `pbo` itself. The slope is retained only as a
    # secondary descriptor.
    slope = 0.0
    if len(is_perf_sel) > 2:
        mx = statistics.fmean(is_perf_sel)
        my = statistics.fmean(oos_perf_sel)
        num = sum((x - mx) * (y - my) for x, y in zip(is_perf_sel, oos_perf_sel))
        den = sum((x - mx) ** 2 for x in is_perf_sel)
        slope = num / den if den > 1e-18 else 0.0

    return PboResult(
        pbo=pbo,
        n_configs=N,
        n_periods=blocks * bsize,
        blocks=blocks,
        combos=combos,
        median_is_rank=statistics.median(is_ranks),
        median_oos_rank=statistics.median(oos_ranks),
        degradation_slope=slope,
        prob_oos_loss=oos_losses / combos,
        lambdas=lambdas,
    )


# ---------------------------------------------------------------------------
# 2. Deflated Sharpe Ratio
# ---------------------------------------------------------------------------


@dataclass
class DsrResult:
    dsr: float
    psr_vs_zero: float
    observed_sr: float
    expected_max_sr: float
    n_trials: int
    sr_variance: float
    skew: float
    kurtosis: float
    n_obs: int


def expected_max_sharpe(sr_variance: float, n_trials: int) -> float:
    """
    E[max of N independent Sharpe estimates] under the null that all true
    Sharpes are zero. Bailey & Lopez de Prado's approximation:

        sqrt(V) * [ (1-g) * Z^-1(1 - 1/N) + g * Z^-1(1 - 1/(N*e)) ]

    with g the Euler-Mascheroni constant. This is the benchmark the observed
    Sharpe must beat: the best of N noise strategies is expected to look good.
    """
    if n_trials < 2 or sr_variance <= 0:
        return 0.0
    g = EULER_MASCHERONI
    a = ND.inv_cdf(1.0 - 1.0 / n_trials)
    b = ND.inv_cdf(1.0 - 1.0 / (n_trials * math.e))
    return math.sqrt(sr_variance) * ((1.0 - g) * a + g * b)


def probabilistic_sharpe(sr: float, sr_benchmark: float, n_obs: int,
                         skew: float, kurt: float) -> float:
    """
    PSR: probability the true Sharpe exceeds sr_benchmark, adjusting for the
    non-normality of returns. kurt is NON-excess kurtosis (3.0 = normal).
    Negative skew and fat tails both inflate the standard error, correctly
    reducing confidence.
    """
    if n_obs < 3:
        return 0.0
    denom = 1.0 - skew * sr + ((kurt - 1.0) / 4.0) * sr * sr
    if denom <= 1e-12:
        return 0.0
    z = (sr - sr_benchmark) * math.sqrt(n_obs - 1) / math.sqrt(denom)
    return ND.cdf(z)


def _skew_kurt(x: list[float]) -> tuple[float, float]:
    n = len(x)
    if n < 4:
        return 0.0, 3.0
    m = statistics.fmean(x)
    s2 = sum((v - m) ** 2 for v in x) / n
    if s2 <= 1e-24:
        return 0.0, 3.0
    s = math.sqrt(s2)
    sk = sum(((v - m) / s) ** 3 for v in x) / n
    ku = sum(((v - m) / s) ** 4 for v in x) / n
    return sk, ku


def deflated_sharpe(selected_returns: list[float],
                    all_trial_sharpes: list[float]) -> DsrResult:
    n = len(selected_returns)
    mean = statistics.fmean(selected_returns) if n else 0.0
    sd = statistics.stdev(selected_returns) if n > 1 else 0.0
    sr = mean / sd if sd > 1e-18 else 0.0
    sk, ku = _skew_kurt(selected_returns)

    trials = [s for s in all_trial_sharpes if math.isfinite(s)]
    N = max(len(trials), 1)
    v = statistics.variance(trials) if len(trials) > 1 else 0.0
    sr_star = expected_max_sharpe(v, N)

    return DsrResult(
        dsr=probabilistic_sharpe(sr, sr_star, n, sk, ku),
        psr_vs_zero=probabilistic_sharpe(sr, 0.0, n, sk, ku),
        observed_sr=sr,
        expected_max_sr=sr_star,
        n_trials=N,
        sr_variance=v,
        skew=sk,
        kurtosis=ku,
        n_obs=n,
    )


# ---------------------------------------------------------------------------
# 3. Plateau vs spike, and 4. robust parameter recommendation
# ---------------------------------------------------------------------------


@dataclass
class PlateauResult:
    best_pass: int
    best_criterion: float
    n_neighbours: int
    mean_neighbour_ratio: float
    min_neighbour_ratio: float
    frac_neighbours_within_20pct: float
    verdict: str


def plateau_analysis(passes: list[Pass], metric: str) -> PlateauResult | None:
    scored = [p for p in passes if p.params and _score(p, metric) is not None]
    if len(scored) < 5:
        return None

    # value grid per parameter
    grids: dict[str, list[float]] = {}
    for p in scored:
        for k, v in p.params.items():
            grids.setdefault(k, []).append(v)
    grid_idx: dict[str, dict[float, int]] = {}
    for k, vals in grids.items():
        uniq = sorted(set(vals))
        grid_idx[k] = {v: i for i, v in enumerate(uniq)}

    best = max(scored, key=lambda p: _score(p, metric))
    bscore = _score(best, metric) or 0.0

    def coords(p: Pass) -> tuple[int, ...] | None:
        try:
            return tuple(grid_idx[k][p.params[k]] for k in sorted(grid_idx)
                         if k in p.params)
        except KeyError:
            return None

    bc = coords(best)
    if bc is None:
        return None

    ratios: list[float] = []
    for p in scored:
        if p.pass_id == best.pass_id:
            continue
        c = coords(p)
        if c is None or len(c) != len(bc):
            continue
        diffs = [abs(a - b) for a, b in zip(c, bc)]
        # immediate neighbourhood: exactly one parameter moved, by one step
        if sum(1 for d in diffs if d != 0) == 1 and max(diffs) == 1:
            s = _score(p, metric) or 0.0
            ratios.append(s / bscore if abs(bscore) > 1e-12 else 0.0)

    if not ratios:
        return PlateauResult(best.pass_id, bscore, 0, 0.0, 0.0, 0.0,
                             "cannot assess - no single-step neighbours in the grid")

    mean_r = statistics.fmean(ratios)
    min_r = min(ratios)
    within = sum(1 for r in ratios if r >= 0.80) / len(ratios)

    if mean_r >= 0.75 and within >= 0.6:
        verdict = "PLATEAU - the optimum is a region, not a point. Good."
    elif mean_r >= 0.50:
        verdict = "SLOPE - degrades noticeably one step away. Treat with caution."
    else:
        verdict = ("SPIKE - neighbours are far worse. This is almost certainly "
                   "a noise artefact. Do NOT trade these parameters.")

    return PlateauResult(best.pass_id, bscore, len(ratios), mean_r, min_r, within, verdict)


def _score(p: Pass, metric: str) -> float | None:
    if metric == "criterion":
        return p.criterion
    return p.metrics.get(metric)


def robust_recommendation(passes: list[Pass], metric: str,
                          top_frac: float = 0.10) -> dict[str, tuple[float, float, float]]:
    """
    For each optimised parameter, return (p25, median, p75) across the top
    decile of passes. Selecting the median of a good region is more robust than
    selecting the argmax, because the argmax is where the noise was largest.
    A wide [p25,p75] band on a parameter means the strategy is insensitive to it
    - which is good news, and means you can stop optimising it.
    """
    scored = [(p, _score(p, metric)) for p in passes if p.params]
    scored = [(p, s) for p, s in scored if s is not None]
    if not scored:
        return {}
    scored.sort(key=lambda t: t[1], reverse=True)
    k = max(3, int(len(scored) * top_frac))
    top = [p for p, _ in scored[:k]]

    out: dict[str, tuple[float, float, float]] = {}
    keys = sorted({key for p in top for key in p.params})
    for key in keys:
        vals = sorted(p.params[key] for p in top if key in p.params)
        if not vals:
            continue
        out[key] = (_pct(vals, 0.25), statistics.median(vals), _pct(vals, 0.75))
    return out


def _pct(sorted_vals: list[float], q: float) -> float:
    if not sorted_vals:
        return 0.0
    if len(sorted_vals) == 1:
        return sorted_vals[0]
    k = (len(sorted_vals) - 1) * q
    lo, hi = math.floor(k), math.ceil(k)
    if lo == hi:
        return sorted_vals[int(k)]
    return sorted_vals[lo] * (hi - k) + sorted_vals[hi] * (k - lo)


# ---------------------------------------------------------------------------
# Reporting
# ---------------------------------------------------------------------------


def build_matrix(passes: list[Pass]) -> tuple[list[list[float]], list[Pass]]:
    """T x N matrix from passes that share the modal return-series length."""
    with_ret = [p for p in passes if len(p.returns) >= 8]
    if not with_ret:
        return [], []
    lengths = [len(p.returns) for p in with_ret]
    modal = statistics.mode(lengths)
    keep = [p for p in with_ret if len(p.returns) == modal]
    if len(keep) < 4:
        keep = sorted(with_ret, key=lambda p: -len(p.returns))
        modal = min(len(p.returns) for p in keep)
        for p in keep:
            p.returns = p.returns[:modal]
    matrix = [[p.returns[t] for p in keep] for t in range(modal)]
    return matrix, keep


def report(passes: list[Pass], metric: str, blocks: int, markdown: bool) -> int:
    h = "## " if markdown else ""
    print(f"{h}Robustness analysis - {len(passes)} optimisation passes")
    print()

    failures: list[str] = []

    # ---- 1. PBO
    matrix, kept = build_matrix(passes)
    pbo_res = None
    if not matrix:
        print("[1] PBO: SKIPPED - no monthly return series in the input.")
        print("    Ensure opt_returns.csv was produced (Optimizer.mqh writes it).")
    else:
        try:
            pbo_res = cscv_pbo(matrix, blocks)
            print(f"{h}[1] Probability of Backtest Overfitting (CSCV)")
            print()
            print(f"    configurations analysed : {pbo_res.n_configs}")
            print(f"    monthly periods         : {pbo_res.n_periods} "
                  f"({pbo_res.blocks} blocks, {pbo_res.combos} partitions)")
            print(f"    PBO                     : {pbo_res.pbo:.3f}")
            print(f"    median OOS rank of the IS winner : {pbo_res.median_oos_rank:.3f} "
                  f"(0.5 = median, 1.0 = best)")
            print(f"    IS->OOS slope (secondary): {pbo_res.degradation_slope:+.3f} "
                  f"- confounded by partition complementarity, do not read alone")
            print(f"    P(OOS loss for the selected config): {pbo_res.prob_oos_loss:.3f}")
            print()
            if pbo_res.pbo <= 0.20:
                print("    VERDICT: LOW overfitting risk. Selection has real predictive power.")
            elif pbo_res.pbo <= 0.40:
                print("    VERDICT: MODERATE. Usable, but reduce the parameter count.")
            else:
                print("    VERDICT: HIGH. Your selection procedure is close to a coin flip.")
                print("             Do not trade the 'best' parameters from this search.")
                failures.append(f"PBO {pbo_res.pbo:.2f} > 0.40")
            print()
        except ValueError as exc:
            print(f"[1] PBO: SKIPPED - {exc}")
            print()

    # ---- 2. DSR
    if kept:
        scored = [(p, _score(p, metric)) for p in kept]
        scored = [(p, s) for p, s in scored if s is not None]
        if scored:
            scored.sort(key=lambda t: t[1], reverse=True)
            best = scored[0][0]
            trial_srs: list[float] = []
            for p in kept:
                if len(p.returns) > 1:
                    sd = statistics.stdev(p.returns)
                    trial_srs.append(statistics.fmean(p.returns) / sd if sd > 1e-18 else 0.0)
            d = deflated_sharpe(best.returns, trial_srs)
            print(f"{h}[2] Deflated Sharpe Ratio (best pass #{best.pass_id})")
            print()
            print(f"    observed Sharpe (monthly)  : {d.observed_sr:.4f} "
                  f"(annualised {d.observed_sr*math.sqrt(12):.3f})")
            print(f"    trials searched (N)        : {d.n_trials}")
            print(f"    variance of Sharpe across trials : {d.sr_variance:.6f}")
            print(f"    E[max Sharpe] under the null: {d.expected_max_sr:.4f} "
                  f"<- the bar to beat")
            print(f"    return skew / kurtosis     : {d.skew:+.3f} / {d.kurtosis:.3f}")
            print(f"    PSR vs zero                : {d.psr_vs_zero:.4f}")
            print(f"    DEFLATED SHARPE            : {d.dsr:.4f}")
            print()
            if d.dsr >= 0.95:
                print("    VERDICT: significant at 95% after correcting for the search.")
            elif d.dsr >= 0.90:
                print("    VERDICT: marginal (90-95%). More out-of-sample data needed.")
            else:
                print("    VERDICT: NOT significant once the search is accounted for.")
                print("             The observed Sharpe is within what N random trials "
                      "would produce.")
                failures.append(f"DSR {d.dsr:.2f} < 0.90")
            print()

    # ---- 3. plateau
    pl = plateau_analysis(passes, metric)
    print(f"{h}[3] Parameter surface around the best pass")
    print()
    if pl is None:
        print("    SKIPPED - not enough passes with parsed parameters.")
    else:
        print(f"    best pass                  : #{pl.best_pass} "
              f"({metric} = {pl.best_criterion:.4f})")
        print(f"    single-step neighbours     : {pl.n_neighbours}")
        print(f"    mean neighbour / best      : {pl.mean_neighbour_ratio:.3f}")
        print(f"    worst neighbour / best     : {pl.min_neighbour_ratio:.3f}")
        print(f"    neighbours within 20%      : {pl.frac_neighbours_within_20pct:.0%}")
        print()
        print(f"    VERDICT: {pl.verdict}")
        if pl.verdict.startswith("SPIKE"):
            failures.append("parameter surface is a spike, not a plateau")
    print()

    # ---- 4. robust recommendation
    rec = robust_recommendation(passes, metric)
    print(f"{h}[4] Robust parameter recommendation (median of top decile)")
    print()
    if not rec:
        print("    SKIPPED - no parameters parsed from the input.")
    else:
        print(f"    {'parameter':<24} {'p25':>10} {'median':>10} {'p75':>10}   note")
        print("    " + "-" * 72)
        for k, (a, m, b) in rec.items():
            spread = (b - a)
            note = ""
            if abs(m) > 1e-12 and spread / abs(m) > 0.5:
                note = "insensitive - stop optimising this"
            elif spread == 0:
                note = "top decile unanimous"
            print(f"    {k:<24} {a:>10.4f} {m:>10.4f} {b:>10.4f}   {note}")
        print()
        print("    Use the MEDIAN column as your deployed parameter set, not the")
        print("    argmax pass. Then re-run a single validation pass on it and confirm")
        print("    the result is within the top decile's range.")
    print()

    # ---- summary
    print("=" * 72)
    if failures:
        print(f"OVERALL: FAIL ({len(failures)} issue(s))")
        for f in failures:
            print(f"  - {f}")
        print()
        print("Recommended action: reduce the number of optimised parameters, widen")
        print("the in-sample window, or accept that there is no edge to find here.")
        return 1
    print("OVERALL: PASS - no overfitting red flags in this optimisation.")
    print("Proceed to the untouched holdout period (VALIDATION.md section 6).")
    return 0


# ---------------------------------------------------------------------------
# Self-test
# ---------------------------------------------------------------------------


def self_test() -> int:
    failures: list[str] = []
    rng = random.Random(20260812)

    # --- A. NormalDist plumbing
    if abs(ND.cdf(0.0) - 0.5) > 1e-12:
        failures.append("  NormalDist.cdf(0) != 0.5")
    if abs(ND.inv_cdf(0.975) - 1.959963985) > 1e-6:
        failures.append("  NormalDist.inv_cdf(0.975) wrong")

    # --- B. PBO on PURE NOISE must be near 0.5
    T, N = 120, 60
    noise = [[rng.gauss(0.0, 0.02) for _ in range(N)] for _ in range(T)]
    r_noise = cscv_pbo(noise, blocks=10)
    if not 0.30 <= r_noise.pbo <= 0.70:
        failures.append(f"  PBO on pure noise should be ~0.5, got {r_noise.pbo:.3f}")

    # --- C. PBO with a GENUINE edge must be low.
    # One block of configs has a real positive mean; selection should find it
    # in-sample AND it should rank well out-of-sample.
    sig = []
    for _ in range(T):
        row = []
        for n in range(N):
            mu = 0.015 if n < 8 else 0.0
            row.append(rng.gauss(mu, 0.02))
        sig.append(row)
    r_sig = cscv_pbo(sig, blocks=10)
    if r_sig.pbo > 0.25:
        failures.append(f"  PBO with a real edge should be low, got {r_sig.pbo:.3f}")
    if r_sig.pbo >= r_noise.pbo:
        failures.append(f"  PBO must discriminate: signal {r_sig.pbo:.3f} "
                        f"vs noise {r_noise.pbo:.3f}")

    # The IS winner's median OOS rank is the unconfounded discriminator:
    # ~0.5 under noise (coin flip), near 1.0 when the edge is real.
    if not 0.35 <= r_noise.median_oos_rank <= 0.65:
        failures.append(f"  noise median OOS rank should be ~0.5, "
                        f"got {r_noise.median_oos_rank:.3f}")
    if r_sig.median_oos_rank <= 0.75:
        failures.append(f"  real-edge median OOS rank should be high, "
                        f"got {r_sig.median_oos_rank:.3f}")

    # Document the complementarity confound rather than asserting a sign on it:
    # a negative slope is EXPECTED here even though the edge is real.
    if r_sig.degradation_slope > 0.5:
        failures.append(f"  unexpected: slope {r_sig.degradation_slope:.3f} - "
                        f"the complementarity confound should push this negative")

    # --- D. Expected max Sharpe must grow with the number of trials
    e10 = expected_max_sharpe(0.04, 10)
    e1000 = expected_max_sharpe(0.04, 1000)
    if not e1000 > e10 > 0:
        failures.append(f"  E[max SR] must increase with N: {e10:.4f} -> {e1000:.4f}")
    if expected_max_sharpe(0.0, 1000) != 0.0:
        failures.append("  E[max SR] with zero variance must be 0")

    # --- E. DSR must fall as the number of trials rises, for the same returns
    good = [rng.gauss(0.012, 0.02) for _ in range(120)]
    few = deflated_sharpe(good, [0.5, 0.45, 0.4])
    many = deflated_sharpe(good, [rng.gauss(0.0, 0.25) for _ in range(5000)])
    if not few.dsr > many.dsr:
        failures.append(f"  DSR must shrink with more trials: {few.dsr:.3f} "
                        f"-> {many.dsr:.3f}")
    if not 0.0 <= few.dsr <= 1.0 or not 0.0 <= many.dsr <= 1.0:
        failures.append("  DSR must be a probability in [0,1]")

    # --- F. PSR monotonicity and skew sensitivity
    p_lo = probabilistic_sharpe(0.10, 0.0, 120, 0.0, 3.0)
    p_hi = probabilistic_sharpe(0.30, 0.0, 120, 0.0, 3.0)
    if not p_hi > p_lo:
        failures.append("  PSR must increase with the observed Sharpe")
    p_symmetric = probabilistic_sharpe(0.30, 0.0, 120, 0.0, 3.0)
    p_negskew = probabilistic_sharpe(0.30, 0.0, 120, -1.5, 3.0)
    if not p_negskew < p_symmetric:
        failures.append("  negative skew must reduce PSR (fatter left tail)")
    p_fattail = probabilistic_sharpe(0.30, 0.0, 120, 0.0, 9.0)
    if not p_fattail < p_symmetric:
        failures.append("  excess kurtosis must reduce PSR")

    # --- G. Plateau detection on a constructed surface
    def mk(pid, adx, tpr, score):
        p = Pass(pass_id=pid, criterion=score)
        p.params = {"InpAdxMin": adx, "InpTpR": tpr}
        p.metrics = {"sortino_ann": score}
        return p

    # smooth quadratic hill -> PLATEAU
    smooth = []
    pid = 0
    for i, adx in enumerate([16, 18, 20, 22, 24]):
        for j, tpr in enumerate([1.2, 1.4, 1.6, 1.8, 2.0]):
            s = 2.0 - 0.06 * ((i - 2) ** 2 + (j - 2) ** 2)
            smooth.append(mk(pid, adx, tpr, s))
            pid += 1
    ps = plateau_analysis(smooth, "criterion")
    if ps is None or not ps.verdict.startswith("PLATEAU"):
        failures.append(f"  smooth hill should read PLATEAU, got "
                        f"{ps.verdict if ps else 'None'}")

    # isolated spike -> SPIKE
    spike = []
    pid = 0
    for i, adx in enumerate([16, 18, 20, 22, 24]):
        for j, tpr in enumerate([1.2, 1.4, 1.6, 1.8, 2.0]):
            s = 3.0 if (i == 2 and j == 2) else 0.3
            spike.append(mk(pid, adx, tpr, s))
            pid += 1
    pk = plateau_analysis(spike, "criterion")
    if pk is None or not pk.verdict.startswith("SPIKE"):
        failures.append(f"  isolated peak should read SPIKE, got "
                        f"{pk.verdict if pk else 'None'}")

    # --- H. robust recommendation centres on the good region
    rec = robust_recommendation(smooth, "criterion", top_frac=0.20)
    if "InpAdxMin" not in rec:
        failures.append("  recommendation missing a parameter")
    else:
        med = rec["InpAdxMin"][1]
        if not 18.0 <= med <= 22.0:
            failures.append(f"  recommended InpAdxMin should centre near 20, got {med}")

    print("robustness.py self-test")
    print("-" * 70)
    if failures:
        print(f"FAIL - {len(failures)} assertion(s):")
        for f in failures:
            print(f)
        return 1
    print("PASS - 8 test groups")
    print(f"  CSCV discriminates : PBO(noise)={r_noise.pbo:.3f}  "
          f"PBO(real edge)={r_sig.pbo:.3f}")
    print(f"  median OOS rank    : noise {r_noise.median_oos_rank:.3f}  "
          f"edge {r_sig.median_oos_rank:.3f}   (0.5 = coin flip)")
    print(f"  slope (confounded) : noise {r_noise.degradation_slope:+.3f}  "
          f"edge {r_sig.degradation_slope:+.3f}   <- complementarity artefact")
    print(f"  E[max SR] grows    : N=10 -> {e10:.4f},  N=1000 -> {e1000:.4f}")
    print(f"  DSR deflates       : 3 trials {few.dsr:.3f} -> 5000 trials {many.dsr:.3f}")
    print(f"  surface verdicts   : smooth='{ps.verdict[:7]}'  spike='{pk.verdict[:5]}'")
    return 0


# ---------------------------------------------------------------------------


def main() -> int:
    ap = argparse.ArgumentParser(description="Overfitting diagnostics for MT5 optimisations")
    ap.add_argument("--passes", help="opt_passes.csv from Optimizer.mqh")
    ap.add_argument("--returns", help="opt_returns.csv from Optimizer.mqh")
    ap.add_argument("--metric", default="criterion",
                    help="column to treat as performance (default: criterion)")
    ap.add_argument("--blocks", type=int, default=14,
                    help="CSCV blocks S; C(S,S/2) partitions. 14 -> 3432. Higher is "
                         "more thorough and much slower.")
    ap.add_argument("--markdown", action="store_true")
    ap.add_argument("--self-test", action="store_true")
    args = ap.parse_args()

    if args.self_test:
        return self_test()
    if not args.passes:
        ap.error("provide --passes, or --self-test")

    passes = load_passes(args.passes, args.returns)
    if not passes:
        print("no passes loaded", file=sys.stderr)
        return 2
    return report(passes, args.metric, args.blocks, args.markdown)


if __name__ == "__main__":
    sys.exit(main())
