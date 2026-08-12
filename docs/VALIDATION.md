# Validation protocol

The purpose of this document is to make it **hard to fool yourself**. Follow it in
order. Do not skip to step 6.

---

## 0. Data quality — before anything else

| requirement | why |
|---|---|
| Real tick data (`Model=4`, "Every tick based on real ticks") | Tick-model backtests on an intraday EA with ATR stops are fiction. Bar-interpolated models cannot tell you whether the stop or the target was hit first inside a bar, and they resolve that ambiguity **in your favour**. |
| ≥ 8 years of history | You need multiple regimes (§2), and 2–3 years is one regime with extra steps. |
| Real spread, not fixed | Fixed-spread backtests hide the rollover and news widening the EA is specifically designed to avoid. |
| Commission configured to match your broker | An EA taking ~2.4 trades/week over 8 years is ~1,000 trades. At $7/lot round turn, commission is not a rounding error. |
| Verify tick data completeness | MT5's history quality indicator must be ~100%. Gaps silently remove the volatile periods that matter most. |
| Set `InpTzMode = TZ_MANUAL_ALWAYS` and the broker's real winter GMT offset | Auto-detection is unreliable inside the tester (see STRATEGY.md §1c). Getting this wrong shifts every session window by an hour. |

Run once with `InpLogLevel = LOG_DEBUG` on a short span and **read the journal**.
Confirm the session map printed at init matches the table in STRATEGY.md §1c for that
date, and confirm the rejection histogram is dominated by `outside_session` rather
than by a data-availability reason like `data_ema_fast`.

---

## 1. Verify the mechanics before measuring performance

```bash
python3 tools/verify_clock.py     # DST + session arithmetic vs IANA tzdata
python3 tools/report.py     --self-test
python3 tools/regimes.py    --self-test
python3 tools/robustness.py --self-test
python3 tools/gate_check.py --self-test
```

All five must pass. They currently do:

- `verify_clock.py` — 280,466 hourly DST checks + 8,346 session-window checks, 0 failures
- `report.py` — 8 metric test groups against hand-computed values
- `regimes.py` — efficiency ratio, Wilder ADX, classifier truth table, end-to-end
- `robustness.py` — 8 groups; CSCV discriminates noise (PBO 0.65) from a real
  edge (PBO 0.00), and the Deflated Sharpe correctly collapses from 1.000 to
  0.000 for identical returns as the trial count goes from 3 to 5,000
- `gate_check.py` — 4 groups: passing set, failing set, WFE arithmetic, gate
  direction semantics

Then confirm on a single short backtest that:

- no position ever appears in the journal without a stop (search for `AUDIT:` and
  `no_stop_emergency` — both should be absent, and if present, that is a broker
  behaviour you need to understand before proceeding)
- no trade opens outside the expected UTC window
- realised risk per trade, logged on every entry, matches `InpRiskPercent` to within
  one lot step

---

## 2. Establish regime coverage — do this *before* optimising

Export daily bars for your symbol and run:

```bash
python3 tools/regimes.py EURUSD_D1.csv --oos-from 2019-01-01
```

Output labels every month `TRENDING` / `RANGING` / `HIGH_VOL` / `MIXED`, summarises the
mix for the full span and the OOS span, and warns if any target regime has fewer than
3 months. It also prints the longest contiguous single-regime runs, which become your
stress windows in §5.

**Acceptance gate:** the out-of-sample span must contain **≥ 6 months of each** of
TRENDING, RANGING and HIGH_VOL. If it does not, extend the history. A strategy
validated on a span that happens to exclude ranging markets has not been validated.

---

## 3. Walk-forward analysis

```bash
python3 tools/walkforward.py plan \
    --symbol EURUSD --period H1 \
    --from 2015-01-01 --to 2025-06-30 \
    --is-months 18 --oos-months 6 --out wfa/
```

With those settings you get **17 windows and 8.5 years of out-of-sample coverage across
17 independent parameter transitions**. Run both rolling (default) and `--anchored`.

Then, on Windows or Wine:

```bash
python3 tools/walkforward.py run --out wfa/ \
    --terminal "C:/Program Files/MetaTrader 5/terminal64.exe"
python3 tools/walkforward.py aggregate --results wfa_results.csv
```

### What gets optimised, and what must never be

**Optimised** (7 parameters, `OPTIMISE` in `walkforward.py`): `InpAdxMin`,
`InpHtfAdxMin`, `InpAtrPctFloor`, `InpAtrPctCeiling`, `InpTpR`, `InpMinSlAtr`,
`InpTrailAtrMult`.

**Held fixed** (`FIXED` in `walkforward.py`): every risk control — risk %, all four
ceilings, daily/weekly limits, drawdown tiers, cool-down.

> Risk limits are a **policy**, not a parameter. Optimising a daily loss limit means
> letting a curve-fitter decide how much it is allowed to lose you. It will choose a
> large number, because in-sample the drawdowns already happened and survived.

Seven parameters is already near the defensible limit for an 18-month window
containing ~150 trades. Each added dimension multiplies both runtime and the amount of
noise you can fit.

### The optimisation objective

`Stats.mqh :: CustomCriterion()`, selected via `OptimizationCriterion=6`:

```
score = max(Sortino_annual, 0)
      × sqrt(min(trades, 500)/100)      ← statistical mass
      × (1 − maxDD / InpTesterMaxDdPct)  ← drawdown penalty
      × (winRate > 85% ? 0.5 : 1.0)      ← absurd-win-rate penalty
score = 0 if maxDD ≥ 25% or netProfit ≤ 0
```

Why not net profit: maximising net profit selects for the single luckiest parameter set
and is the fastest route to a curve-fit. Why Sortino rather than Sharpe: a trend
system's returns are right-skewed, and penalising upside deviation understates it. Why
the trade-count term: a set with 12 trades and a 4.0 Sortino is noise, and without this
term the optimiser prefers it.

---

## 4. Acceptance gates

Run the aggregate step. **All of these must hold, on out-of-sample data only:**

| gate | threshold | rationale |
|---|---|---|
| profitable OOS windows | ≥ 60% | Below this the parameters are not transferring. |
| walk-forward efficiency (mean OOS CAGR / mean IS CAGR) | ≥ 0.50 | Below 0.5 you are fitting noise. WFE > 1.0 usually means the IS window was unusually hard, not that you are gifted. |
| aggregate OOS Sortino | ≥ 1.0 | |
| aggregate OOS max drawdown | ≤ 15% at 0.5% risk | If it exceeds this at 0.5%, it is not a strategy you can scale. |
| worst OOS losing streak | ≤ 15 trades | Also compare to the theoretical expectation `report.py` prints — a streak far above theory suggests a regime the filters miss, not bad luck. |
| profit factor | ≥ 1.20 | Below this, spread/commission assumptions dominate the result. |
| `P(expectancy ≤ 0)` from bootstrap | ≤ 10% | Printed by `report.py`. Above 10% means the sample cannot distinguish your edge from noise. |
| trades | ≥ 200 OOS | Fewer and none of the above statistics mean anything. |
| **PBO (CSCV)** | **≤ 0.40** | Probability of Backtest Overfitting. Near 0.5 means your parameter selection has no more predictive power than a coin flip. See `docs/OPTIMIZATION.md §7.1`. |
| **Deflated Sharpe Ratio** | **≥ 0.90** | The observed Sharpe corrected for the number of configurations searched. A Sharpe of 1.5 after 3 trials is a discovery; after 78,000 trials it is the expected maximum of noise. See `§7.2`. |
| **parameter surface** | **PLATEAU** | The winner must be surrounded by other good passes. A SPIKE verdict is a noise artefact. See `§7.3`. |

**Any single failure means do not trade it.** Not "trade it smaller".

### Check them mechanically, not by eye

```bash
python3 tools/gate_check.py --wfa wfa_results.csv \
    --trades trades_EURUSD_W07-OOS.csv \
    --passes wfa/W07_opt_passes.csv --returns wfa/W07_opt_returns.csv
```

Exit code 0 = every gate cleared; 1 = do not deploy; 2 = could not evaluate.
Gates that cannot be computed from the supplied inputs are reported as SKIPPED,
and a pass with skipped gates is explicitly provisional.

**Why mechanical:** the worked example shipped with this repo passes **8 of 10
gates** — profitable windows, Sortino, drawdown, streak, profit factor,
bootstrap, trade count and Deflated Sharpe — and still fails, on walk-forward
efficiency (0.27) and PBO (0.72). Reading eight of them and calling it good is
exactly the failure mode this script exists to prevent.

---

## 5. Single-regime stress tests

Using the contiguous runs `regimes.py` identified, run the **final fixed parameter
set** (not re-optimised) separately on:

1. the longest `TRENDING` run — expect the best results; this is the design case
2. the longest `RANGING` run — expect losses; the acceptance criterion is that the
   drawdown stays inside budget, not that it profits
3. the longest `HIGH_VOL` run — the volatility ceiling and shock guard should reduce
   trade frequency sharply. **If frequency does not drop, the filters are not working.**
4. a specific crisis window: 2020-02-20 → 2020-04-30

For each, check the rejection histogram. In the high-volatility window `vol_too_high`
and `shock_cooldown` should be prominent. If they are not, the ATR ceiling is set too
loose to ever bind.

---

## 6. Out-of-sample period never touched by optimisation

Reserve the most recent **12 months** and do not run it until everything above passes.
Run it once, with the final parameters. If it fails, you do not get to re-optimise and
re-run — that converts your holdout into training data. Extend the history and start
again.

---

## 7. Forward test on a demo account

Minimum **3 months** or **50 trades**, whichever is longer, on a live demo fed by the
same broker you will trade.

Compare against backtest expectations:

| metric | acceptable divergence |
|---|---|
| average slippage | within 2× of assumption; the EA logs the running average |
| trades per week | within 30% of backtest — a large gap usually means a timezone or session error |
| average spread at entry | within 50% of backtest median |
| win rate | within one standard error |

The trades-per-week check catches the single most common deployment bug: a broker whose
server offset differs from the one used in the backtest, silently shifting every
session window.

---

## 8. Live deployment ramp

| stage | risk % | advance when |
|---|---|---|
| 1 | 0.10% | 20 trades, no execution anomalies, no `AUDIT:` lines in the journal |
| 2 | 0.25% | 50 trades, drawdown within 1.5× of Monte-Carlo p50 |
| 3 | 0.50% | 100 trades, all acceptance gates still holding on live data |

Never begin at target risk. The first 20 live trades are testing your *infrastructure*
— broker behaviour, VPS uptime, DST handling, fill quality — not the strategy.

---

## 9. Kill criteria — decide these now, in writing

Stop trading and re-validate if **any** occur:

- live drawdown exceeds the Monte-Carlo **p99** from `report.py`
- live losing streak exceeds the backtest worst streak by more than 3 trades
- 60 trades with realised expectancy below the bootstrap **p5**
- average slippage exceeds 2× the backtest assumption for 20+ consecutive fills
- `AuditStops()` fires (a naked position was detected) more than twice
- realised trades-per-week diverges >50% from backtest for a full month

Writing these down before deployment is the point. Deciding them during a drawdown is
how people talk themselves into holding a broken system.
