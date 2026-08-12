# How to backtest and optimise this EA properly

This is the operational answer to "how do we get the best parameters". Short
version: **do not select the best-scoring pass.** The rest of this document
explains why, and what to do instead.

*Sources are cited inline. Content from external sources is paraphrased for
licensing compliance.*

---

## Part 1 — Data, before anything else

No amount of statistical care rescues bad data.

### Tick model

MT5 offers several modelling modes. Only one is acceptable for this EA.

Per the [MetaTrader 5 Strategy Tester documentation](https://www.metatrader5.com/en/automated-trading/strategy-tester),
"Every tick" is the mode intended for maximum accuracy, with the most realistic
simulated conditions, while 1-minute OHLC exists as a faster compromise. MT5
additionally offers **"Every tick based on real ticks"**, which
[replays the broker's actual recorded ticks](https://algorush.com/trading-guides/optimization-and-backtesting-metatrader/importing-high-quality-tick-data-on-metatrader-4-and-5/)
and is the most accurate option available — MT4 has no equivalent. The
[MQL5 article on testing with real ticks](https://www.mql5.com/it/articles/2612)
makes the trade-off explicit: real ticks are the most accurate and also the
slowest, and a strategy's sensitivity to the chosen model is itself diagnostic.

**Rule: `Model=4` (every tick based on real ticks) for every result you intend to
believe.** Use faster models only for smoke-testing that the EA runs at all.

Why this matters specifically for *this* EA: it places an ATR-scaled stop and a
1.6R target, so many trades have both levels inside the same bar's range. A
bar-interpolated model must guess which was hit first, and it guesses
optimistically. That single assumption can turn a losing system into a winner
on paper.

### Verification checklist

| check | how | why |
|---|---|---|
| history quality ~100% | the bar at the top of the tester's chart | gaps silently delete the volatile periods that matter most |
| real (variable) spread | do not enable a fixed spread | fixed spread hides the rollover and news widening this EA is built to dodge |
| commission set to your broker's rate | tester symbol settings | ~2.4 trades/week over 8 years ≈ 1,000 trades; commission is not noise |
| swap enabled | symbol settings | the EA flattens at EOD by default, but partial holds still accrue |
| ≥ 8 years | see `regimes.py` below | you need multiple regimes, not multiple years of one regime |

### Sanity run

Run once, short span, `InpLogLevel = LOG_DEBUG`, and confirm in the journal:

- the session map printed at init matches `docs/STRATEGY.md §1c` for that date
- the rejection histogram is dominated by `outside_session`, **not** by a
  data-availability reason like `data_ema_fast` (that means indicator warm-up is
  eating your sample)
- zero occurrences of `AUDIT:` or `no_stop_emergency`
- logged risk per entry matches `InpRiskPercent` to within one lot step

---

## Part 2 — The one setting people get wrong

```
InpTzMode = TZ_MANUAL_ALWAYS
InpServerWinterGmtOff = <your broker's real winter offset, usually 2>
InpServerDstRule = DST_EU
```

`TimeGMT()` returns true UTC when running live, but inside the Strategy Tester it
is derived from the local PC timezone. Auto-detection is therefore unreliable in
backtests. Get this wrong and every session window shifts by an hour — the
backtest will still "work", it will just be testing a different strategy than
the one you deploy.

Symptom to watch for later: realised trades-per-week diverging sharply from
backtest on the demo forward test.

---

## Part 3 — Prove your data contains multiple regimes

```bash
python3 tools/regimes.py EURUSD_D1.csv --oos-from 2019-01-01
```

Labels every month TRENDING / RANGING / HIGH_VOL / MIXED using a causal
efficiency ratio, Wilder ADX, and a volatility percentile. Warns when a target
regime has fewer than 3 months, and prints the longest contiguous single-regime
runs for use as stress windows.

**Gate: ≥ 6 months of each of TRENDING, RANGING, HIGH_VOL in the out-of-sample
span.** "Ten years of data" is not the same as "ten years of varied data".

---

## Part 4 — What to optimise, and what must never be optimised

`tools/walkforward.py` encodes this as two dicts.

**`OPTIMISE` — 7 parameters:** `InpAdxMin`, `InpHtfAdxMin`, `InpAtrPctFloor`,
`InpAtrPctCeiling`, `InpTpR`, `InpMinSlAtr`, `InpTrailAtrMult`.

**`FIXED` — every risk control:** risk %, all four ceilings, daily/weekly loss
limits, drawdown tiers, cool-down, session mode.

> Risk limits are a **policy**, not a parameter. Optimising a daily loss limit
> means asking a curve-fitter how much it is allowed to lose you. It will answer
> "a lot", because in-sample those drawdowns already happened and were survived.

### The dimensionality budget

This is not a stylistic preference; it is the core finding of the backtest
overfitting literature. Bailey, Borwein, López de Prado and Zhu show in
[*The Probability of Backtest Overfitting*](https://www.davidhbailey.com/dhbpapers/backtest-prob.pdf)
that the more configurations you try relative to the amount of data, the higher
the chance your best result is overfit — and their related
[survey of overfitting tools](https://www.davidhbailey.com/dhbpapers/overfit-tools-at.pdf)
notes the basic multiple-testing consequence that roughly 1 in 20 variations will
be declared effective by chance alone at a 5% threshold. The
[Royal Statistical Society summary](https://academic.oup.com/jrssig/article/18/6/22/7038278)
frames it as selection bias under multiple testing: too many model variations
tried against too little data.

Practical consequence for an 18-month in-sample window with ~150 trades:

| optimised params | grid size (5 steps each) | verdict |
|---|---|---|
| 3 | 125 | comfortable |
| 5 | 3,125 | acceptable |
| 7 | 78,125 | at the limit — use genetic, and check PBO |
| 10+ | 9.7M | you are fitting noise; the result is meaningless |

If you want to optimise more parameters, you need more data, not more CPU.

---

## Part 5 — Capture every pass, not just the winner

`MQL5/Include/Apex/Optimizer.mqh` uses the
[optimisation frames API](https://www.mql5.com/en/docs/optimization_frames).
The mechanism: the EA calls `FrameAdd` inside `OnTester` on the testing agent,
and the terminal receives a `TesterPass` event for each frame, handled in
`OnTesterPass` via `FrameNext` plus
[`FrameInputs`](https://www.mql5.com/en/docs/optimization_frames/frameinputs) to
recover that pass's parameter values.

Two reasons this matters:

1. **Correctness.** `OnTester` runs on the *agent*. Writing a shared CSV from
   there means N local agents appending concurrently to one file. The frames
   documentation also notes that MQL5 Cloud Network agents must not write to
   disk, and that exceeding the limit voids the result while still billing for
   the compute. (The original version of this EA had exactly this bug; it is
   fixed — `Stats.mqh` now guards its file writes with
   `MQLInfoInteger(MQL_OPTIMIZATION)`.)
2. **Analysis.** The winner alone cannot tell you whether it sits on a plateau or
   a spike, how many trials were run, or how the in-sample winner would have
   ranked out of sample. All three require the full population.

Output, in `<Terminal>/Common/Files/Apex/`:

| file | contents |
|---|---|
| `opt_passes.csv` | one row per pass: criterion, 18 metrics, parameter values |
| `opt_returns.csv` | long format: `pass, month_index, return` |

Monthly (not daily) returns, because at 2–4 trades/week a daily series is mostly
structural zeros, which distorts both the Sharpe and the skew/kurtosis estimates.

---

## Part 6 — The objective function

`Stats.mqh :: CustomCriterion()`, selected with `OptimizationCriterion=6`:

```
score = max(Sortino_annual, 0)
      × sqrt(min(trades, 500) / 100)       ← statistical mass
      × (1 − maxDD / InpTesterMaxDdPct)    ← drawdown penalty
      × (winRate > 85% ? 0.5 : 1.0)        ← absurd-win-rate penalty
score = 0  if maxDD ≥ 25%  or  netProfit ≤ 0
```

- **Not net profit.** Maximising net profit selects the single luckiest pass.
- **Sortino, not Sharpe.** A trend system's returns are right-skewed; penalising
  upside deviation understates it.
- **Trade-count term.** Without it, the optimiser prefers a 12-trade pass with a
  4.0 Sortino, which is noise.

---

## Part 7 — Robust selection: the actual answer

After each in-sample optimisation, run:

```bash
python3 tools/robustness.py --passes opt_passes.csv --returns opt_returns.csv --blocks 12
```

Four independent verdicts:

### 7.1 PBO — Probability of Backtest Overfitting (CSCV)

Splits the monthly history into S blocks, forms all C(S, S/2) in-sample /
out-of-sample partitions, picks the IS-best configuration, and records where it
ranked OOS. **PBO is the fraction of partitions in which the in-sample winner
landed below the out-of-sample median.** PBO ≈ 0.5 means your selection procedure
is a coin flip. (Method from
[Bailey, Borwein, López de Prado & Zhu](https://www.davidhbailey.com/dhbpapers/backtest-prob.pdf).)

Verified discrimination in `--self-test`: PBO = 0.65 on pure noise, 0.00 on a
population containing a real edge; median OOS rank 0.43 vs 0.90.

> **Note on one metric:** the IS→OOS "degradation slope" this tool also prints is
> **confounded** and must not be read alone. Because IS and OOS are complementary
> halves of one fixed sample, a config that collected extra luck in-sample has
> less left out-of-sample — producing a negative slope even for a genuine edge.
> The self-test confirms this. Use `pbo` and `median_oos_rank`.

### 7.2 Deflated Sharpe Ratio

Corrects the observed Sharpe for the number of configurations tried, the variance
of Sharpe across those trials, and the skew/kurtosis of returns. From
[Bailey & López de Prado](https://www.davidhbailey.com/dhbpapers/deflated-sharpe.pdf).

The intuition, and the reason it is indispensable: for identical return series,
the tool reports **DSR = 1.000 after 3 trials and DSR = 0.000 after 5,000
trials.** The returns did not change. What changed is how hard you searched. A
Sharpe of 1.5 found on the first try is a discovery; the same Sharpe found after
78,125 passes is the expected maximum of noise.

### 7.3 Plateau vs spike

Compares the winner against its single-step neighbours in the parameter grid.

- **PLATEAU** (mean neighbour ≥ 75% of best): the optimum is a region. Good.
- **SLOPE**: degrades noticeably one step away. Caution.
- **SPIKE**: neighbours far worse. A noise artefact — do not trade it.

The reasoning: a small change in market behaviour is functionally equivalent to a
small change in parameters. If one grid step destroys the result, so will a
normal shift in market conditions.

### 7.4 Robust recommendation — use this, not the argmax

The tool reports, for each parameter, the **p25 / median / p75 across the top
decile of passes**. Deploy the **median**.

`tools/walkforward.py` now does this automatically: `--selection robust` (the
default) carries the top-decile median into the out-of-sample window;
`--selection argmax` reproduces the conventional (and worse) behaviour.

**Demonstration you can run yourself:**

```bash
python3 tools/demo_optimization.py --out-dir /tmp/apexdemo
python3 tools/robustness.py --passes /tmp/apexdemo/opt_passes.csv \
                            --returns /tmp/apexdemo/opt_returns.csv --blocks 12
```

This generates a 240-config grid over a surface with a **genuine but weak** edge,
true optimum at `AdxMin=21, TpR=1.7, MinSlAtr=0.8, TrailAtrMult=2.2`. Results:

- PBO = **0.716** → selecting the argmax is worse than a coin flip
- the winner reads **SPIKE**
- the top-decile median recovers **22 / 1.6 / 0.8 / 2.0** — essentially the truth

Both facts are true simultaneously: the edge is real, *and* the argmax is
untrustworthy. That is the normal situation in FX, not an edge case.

A useful side effect: when a parameter's [p25, p75] band is wide, the strategy is
**insensitive** to it. The tool flags this. Fix those parameters at their default
and remove them from the search — that is how you buy back dimensionality budget.

---

## Part 8 — Full command sequence

```bash
# 0. verify the tooling itself
python3 tools/verify_clock.py
python3 tools/report.py     --self-test
python3 tools/regimes.py    --self-test
python3 tools/robustness.py --self-test
python3 tools/gate_check.py --self-test

# 1. prove regime coverage
python3 tools/regimes.py EURUSD_D1.csv --oos-from 2019-01-01

# 2. plan windows -> 17 windows, 8.5 years OOS
python3 tools/walkforward.py plan --symbol EURUSD --period H1 \
    --from 2015-01-01 --to 2025-06-30 --is-months 18 --oos-months 6 --out wfa/
python3 tools/walkforward.py plan --anchored ... --out wfa_anchored/   # run both

# 3. execute (Windows / Wine). --common enables robust selection + per-window PBO
python3 tools/walkforward.py run --out wfa/ \
    --terminal "C:/Program Files/MetaTrader 5/terminal64.exe" \
    --common "C:/Users/<you>/AppData/Roaming/MetaQuotes/Terminal/Common/Files/Apex" \
    --selection robust

# 4. per-window overfitting diagnostics (snapshots are saved as wfa/W01_opt_passes.csv)
python3 tools/robustness.py --passes wfa/W07_opt_passes.csv \
                            --returns wfa/W07_opt_returns.csv

# 5. aggregate
python3 tools/walkforward.py aggregate --results wfa_results.csv

# 6. THE DECISION - mechanical, no judgement
python3 tools/gate_check.py --wfa wfa_results.csv \
    --trades trades_EURUSD_W07-OOS.csv \
    --passes wfa/W07_opt_passes.csv --returns wfa/W07_opt_returns.csv
# exit 0 = deploy path open, exit 1 = do not deploy

# 7. deep analytics on any single run
python3 tools/report.py trades_EURUSD_W07-OOS.csv --deposit 10000 --mc 20000
```

`gate_check.py` exits non-zero on failure, so it drops straight into CI or a
pre-deployment hook.

---

## Part 9 — Compute strategy

| stage | mode | why |
|---|---|---|
| smoke test | 1-min OHLC, 1 year | confirm it runs and trades at all |
| coarse search | real ticks, genetic (`Optimization=2`), wide steps | locate the region |
| fine search | real ticks, complete (`Optimization=1`), narrow steps around the region | map the surface so plateau analysis is meaningful |
| validation | real ticks, single pass (`Optimization=0`) | one run, robust params |

Plateau analysis needs a reasonably dense grid — genetic optimisation samples
sparsely and unevenly, so run the *fine* stage as a complete search over a
narrow range. That is the run whose frames you feed to `robustness.py`.

Note the trade-off: a wider in-sample window gives more trades and lower PBO, but
fewer walk-forward windows. 18 months IS / 6 months OOS over 10 years is a
reasonable balance at this trade frequency. Do not drop below ~120 in-sample
trades per window.

---

## Part 10 — Ways to fool yourself, in order of frequency

| # | mistake | detection |
|---|---|---|
| 1 | selecting the argmax | `robustness.py` PBO + plateau verdict |
| 2 | bar-interpolated tick model | re-run with `Model=4`; if results collapse, the earlier ones were fiction |
| 3 | no commission / fixed spread | tester settings; PF drops by 0.1–0.3 when corrected |
| 4 | optimising risk parameters | they are in `FIXED` for a reason — keep them there |
| 5 | too many parameters | dimensionality table in Part 4; DSR collapses as N grows |
| 6 | reading bar 0 | never happens here by construction (all filters read index ≥ 1) |
| 7 | wrong server timezone in tester | trades-per-week mismatch on the demo forward test |
| 8 | re-running the holdout after a failure | that converts the holdout into training data — you get one shot |
| 9 | "10 years so it's robust" | `regimes.py` regime-count warning |
| 10 | judging by net profit | the criterion is Sortino-based and drawdown-gated |

---

## Part 11 — What "best" actually means here

Not the highest CAGR. The parameter set that is:

1. on a **plateau**, not a spike;
2. drawn from a search with **PBO ≤ 0.40**;
3. carrying a **Deflated Sharpe ≥ 0.90** after correcting for trial count;
4. profitable in **≥ 60% of out-of-sample windows**;
5. still passing on a **holdout period never touched by optimisation**;
6. the **median of the top decile**, not the argmax.

A parameter set with a lower backtest CAGR that satisfies all six is strictly
better than a higher-CAGR set that satisfies four. The first will roughly repeat
live; the second is a number about the past.

### An illustration of why the gate check is mechanical

The worked example in this repo's demo passes **8 of 10 gates** — profitable
windows, Sortino, drawdown, streak, profit factor, bootstrap, trade count, and
Deflated Sharpe — and still **fails**, on walk-forward efficiency (0.27) and PBO
(0.72). Read the eight, and you deploy. Read all ten, and you do not.

That is precisely why the thresholds are written down in advance and checked by a
script that returns an exit code.
