# Realistic performance expectations

## Read this first — the honest status of these numbers

**No backtest has been run.** The MetaTrader Strategy Tester requires Windows and
broker tick data; neither is available in the environment where this code was written.
The code did not compile here either — there is no MetaEditor on Linux.

So this document contains **three kinds of numbers, clearly separated**, and none of
them is a backtest result:

| type | what it is | how much to trust it |
|---|---|---|
| **A. Arithmetic** | Given assumed win rate and payoff, what the compounding, drawdown and streak arithmetic necessarily produces. Computed by `tools/synth_trades.py` + `tools/report.py`. | High — it is arithmetic. But it **assumes** the edge, so it says nothing about whether the edge exists. |
| **B. Priors** | Ranges this *class* of strategy tends to produce, from published practitioner consensus. | Low. Orientation only. |
| **C. Gates** | Thresholds the strategy must clear on real out-of-sample data before you risk money. | These are the ones that matter. |

Anyone quoting a single expected return for an unbacktested FX strategy is guessing.
The purpose of this document is to give you the *shape* of the distribution and the
thresholds to test against, so that when you do run the validation you can tell a
pass from a failure.

---

## A. Arithmetic — what the design implies, given assumptions

Method: 12 independent synthetic trade sequences per scenario, 3 years each,
~2.4 trades/week, 0.5% equity risk per trade, the EA's actual drawdown de-risking
tiers applied, 4% of R as round-trip cost, 2% chance a loss exceeds 1R
(gap/slippage). Each sequence then run through 3,000 Monte-Carlo order permutations.

Reproduce with:

```bash
python3 tools/synth_trades.py --out /tmp/s.csv --win-rate 42 --payoff 1.90 --seed 7
python3 tools/report.py /tmp/s.csv --deposit 10000 --mc 20000
```

### Scenario table

| | **Pessimistic** | **Typical** | **Optimistic** |
|---|---|---|---|
| assumed win rate | 38% | 42% | 46% |
| assumed payoff | 1.55 | 1.90 | 2.10 |
| *break-even payoff at that win rate* | *1.63* | *1.38* | *1.17* |
| CAGR (min / median / max) | −2.7% / **−1.0%** / +13.1% | +8.6% / **+15.9%** / +34.0% | +21.9% / **+33.9%** / +60.8% |
| realised max DD (min/med/max) | 5.4% / **10.1%** / 12.6% | 4.7% / **5.9%** / 9.4% | 3.5% / **5.1%** / 7.6% |
| Monte-Carlo p95 max DD | 10.4% / **13.1%** / 16.9% | 8.8% / **11.9%** / 14.1% | 7.9% / **10.2%** / 12.3% |
| worst losing streak | 8 / **11** / 16 | 8 / **10** / 14 | 6 / **8** / 13 |
| profit factor | 0.81 / **0.96** / 1.39 | 1.27 / **1.40** / 1.84 | 1.59 / **1.80** / 2.59 |
| Sharpe (daily, annualised) | −0.9 / **−0.2** / 1.6 | 1.2 / **1.7** / 3.0 | 2.2 / **2.8** / 4.3 |
| P(expectancy ≤ 0) on bootstrap | **63%** | 0.13% | 0.00% |

### The three things this table actually tells you

**1. The pessimistic case is not "lower returns". It is a losing system.**
At a 38% win rate the break-even payoff is 1.63. The assumed 1.55 is *below* it, so
median CAGR is **−1.0%** and the bootstrap says there is a 63% chance the true
expectancy is ≤ 0. This is not a pessimistic scenario in the ordinary sense — it is
what a 4-percentage-point win-rate shortfall does to a system whose payoff is only
~15% above break-even. The margin between the typical and pessimistic cases is thin,
and that thinness is a property of *all* pullback-trend systems, not a flaw in this one.

**2. Realised drawdown systematically understates the drawdown you will experience.**
In every scenario the Monte-Carlo p95 is roughly **double** the realised maximum. The
single historical sequence of wins and losses is one draw. Budget for p95, and note
that even p95 is a **floor**: the permutation test holds money P/L fixed, so it cannot
capture how an early losing cluster shrinks all subsequent position sizes under
compounding.

**3. Losing streaks are longer than intuition suggests.**
Even the optimistic case has a median worst streak of 8 and a maximum of 13. At a 42%
win rate over 400 trades, the *theoretically expected* longest losing run is ~8.5
trades. **Eleven consecutive losses is normal, not a malfunction.** If you have not
pre-committed to sitting through it, you will intervene at the worst moment. This is
also exactly why the cool-down rule exists at 3 losses — not to prevent the streak, but
to force a pause for reassessment inside it.

### Sensitivity: the payoff ratio is the whole ballgame

Holding win rate at 42% and 0.5% risk:

| payoff | vs break-even (1.38) | outcome |
|---|---|---|
| 1.30 | −6% | losing system |
| 1.40 | +1% | roughly break-even after costs |
| 1.60 | +16% | marginal, ~6–9% CAGR |
| 1.90 | +38% | the "typical" column |
| 2.20 | +59% | the "optimistic" column |

A 0.3 change in payoff moves you from break-even to a viable system. That is why the
exit structure (§4 of STRATEGY.md) gets more design attention than the entry filters,
and why `InpTpR`, `InpMinSlAtr` and `InpTrailAtrMult` are the parameters worth
optimising.

---

## B. Priors — what this strategy class typically achieves

Orientation only. Treat as low-confidence.

A single-symbol, session-filtered, trend-continuation FX system risking 0.5% per trade,
after realistic spread and commission, that survives honest walk-forward validation,
typically lands in these ranges:

| metric | typical range |
|---|---|
| CAGR | 8–20% |
| max drawdown | 8–18% |
| Sharpe (daily, annualised) | 0.5–1.2 |
| Sortino | 0.8–1.8 |
| profit factor | 1.15–1.45 |
| win rate | 38–48% |
| trades per week | 1.5–4 |
| worst losing streak | 8–15 |

Note the gap between this table and section A: **section A's Sharpe values (1.2–3.0)
are unrealistically high** because the synthetic generator draws independent trades
from a stationary distribution. Real markets deliver serially correlated losses and
non-stationary edges, which is precisely what section A cannot model. Where the two
tables disagree, believe section B.

**If your backtest materially exceeds section B — a Sharpe above 2, a CAGR above 40%,
a drawdown under 5% — the most likely explanation is a bug or a curve-fit, not a
discovery.** In order of likelihood: look-ahead bias from reading bar 0; unrealistic
fills in a bar-interpolated tick model; missing commission; a session filter accidentally
capturing a timezone artefact; over-optimisation across too many parameters.

---

## C. Gates — the numbers that decide whether this trades

From `docs/VALIDATION.md §4`. Measured on out-of-sample data only, all must hold:

| gate | threshold |
|---|---|
| profitable OOS windows | ≥ 60% |
| walk-forward efficiency | ≥ 0.50 |
| aggregate OOS Sortino | ≥ 1.0 |
| aggregate OOS max drawdown | ≤ 15% at 0.5% risk |
| worst OOS losing streak | ≤ 15 trades |
| profit factor | ≥ 1.20 |
| P(expectancy ≤ 0) from bootstrap | ≤ 10% |
| OOS trades | ≥ 200 |

---

## What "survives real market conditions" means concretely

The design assumption is **not** that the EA is profitable in all conditions. It is not.
The assumption is:

- **In trending regimes** it makes money. This is the design case.
- **In ranging regimes** it loses slowly. The ADX floor, the ATR percentile floor and
  the pullback-structure requirement keep frequency low; the daily loss limit and the
  drawdown tiers cap the bleed.
- **In high-volatility regimes** it mostly stands aside. The ATR percentile ceiling, the
  ATR-ratio ceiling and the shock-bar guard suppress entries, and the ATR-scaled stop
  automatically shrinks position size when it does trade.
- **In a crisis gap** it takes a loss larger than 1R, because a stop cannot be filled
  in a vacuum. This is unavoidable in any strategy holding directional risk. It is
  bounded by: the 1% per-trade cap, the 1.5% aggregate cap, the 10× leverage ceiling,
  the EOD flatten (no overnight exposure) and the Friday flatten (no weekend exposure).
  Those five rules exist specifically so that the worst realistic gap is survivable
  rather than terminal.

A strategy that claims to profit in all three regimes is either not being measured
honestly or has been fitted to a sample where all three happened to cooperate.

---

## Expected experience in the first year, typical case

Assuming the typical column holds, 0.5% risk, ~125 trades in a year:

- roughly **3–5 months will be losing months**
- you will see at least one **8–12 trade losing streak**
- you will spend a meaningful fraction of the year in a **4–8% drawdown**
- the drawdown de-risk tier will engage (equity −5% from high) **at least once**,
  halving your size until a new equity high — meaning the recovery will feel slower
  than the drawdown did
- the cool-down will trigger **1–3 times**, pausing you for 24 hours each

None of that indicates failure. All of it is inside the design envelope. The kill
criteria in `VALIDATION.md §9` define failure — nothing else does.
