# Apex Session Trend — MetaTrader 4/5 Expert Advisor

Session-gated, multi-confirmation trend-continuation EA with bounded equity compounding.

**Status, stated plainly:**

| item | status |
|---|---|
| MQL5 source | complete, **not compiled** (no MetaEditor on Linux — see [Compiling](#compiling)) |
| MQL4 source | complete, **not compiled** |
| DST / session arithmetic | **verified** — 280,466 checks vs IANA tzdata, 0 failures |
| metrics engine | **verified** — 8 test groups vs hand-computed values |
| regime classifier | **verified** — discriminates synthetic trend from synthetic range |
| backtest results | **none — the Strategy Tester needs Windows + broker tick data** |
| performance numbers in docs | arithmetic-from-assumptions and priors, **explicitly not backtests** |

Read [`docs/EXPECTATIONS.md`](docs/EXPECTATIONS.md) before forming any view on returns.

---

## What it does

1. Trades **only** during the London/NY overlap, with correct per-date DST handling for
   both exchanges independently.
2. Requires **two independent confirmations** — a higher-timeframe OLS trend slope plus
   ADX strength (directional), and an ATR percentile band plus ATR expansion ratio
   (volatility regime).
3. Enters on a **pullback to the fast EMA that then resumes**, not on a breakout, so the
   stop sits behind nearby structure and the payoff ratio is better for the same target.
4. Risks a fixed fraction of **current equity** per trade, bounded by four independent
   ceilings (lot, leverage, margin, aggregate risk).
5. **Halves size at −5% drawdown, quarters at −10%, halts at −18%**, restoring only at a
   new equity high.
6. Guarantees a **server-side stop on every position** — and closes any position it
   cannot protect.

Full rule-by-rule rationale: [`docs/STRATEGY.md`](docs/STRATEGY.md).

---

## Layout

```
MQL5/
  Experts/Apex/ApexSessionTrend.mq5   main EA: gate stack, event handlers, dashboard
  Include/Apex/
    Config.mqh        all inputs, enums, shared structs
    Log.mqh           level logging + gate-rejection histogram
    Clock.mqh         server->UTC, EU/US DST, exchange-local session windows
    Filters.mqh       trend regime, volatility regime, spread, news, entry geometry
    Risk.mqh          equity-% sizing, ceilings, DD tiers, cool-down, loss limits
    Execution.mqh     order send + retries, hard-stop enforcement, exit management
    Stats.mqh         Sharpe/Sortino/DD/streaks, monthly returns, custom criterion
    Optimizer.mqh     optimisation frames: capture every pass + its parameters
MQL4/
  Experts/Apex/ApexSessionTrend.mq4   single-file port (see parity notes in header)
tools/
  verify_clock.py     DST/session arithmetic vs IANA tzdata          [verification]
  report.py           metrics + bootstrap + Monte Carlo              [analysis]
  regimes.py          monthly regime classification                  [analysis]
  robustness.py       PBO/CSCV + Deflated Sharpe + plateau analysis   [anti-overfit]
  walkforward.py      walk-forward planner / runner / aggregator     [validation]
  gate_check.py       mechanical go/no-go, exit code = verdict       [decision]
  synth_trades.py     synthetic trade generator (arithmetic only)    [illustration]
  demo_optimization.py synthetic optimiser output, to learn the tools [illustration]
docs/
  STRATEGY.md         every rule and why it exists
  OPTIMIZATION.md     how to backtest and optimise without fooling yourself
  VALIDATION.md       the protocol — follow it in order
  EXPECTATIONS.md     realistic ranges, honestly labelled
presets/
  EURUSD_H1.set       starting parameters
```

---

## Installation

### MQL5

Copy into your terminal's data folder (**File → Open Data Folder** in MetaTrader):

```
<Data Folder>/MQL5/Experts/Apex/ApexSessionTrend.mq5
<Data Folder>/MQL5/Include/Apex/*.mqh
```

The include path matters — sources use `#include <Apex/Config.mqh>`, which resolves
relative to `MQL5/Include/`.

### MQL4

```
<Data Folder>/MQL4/Experts/Apex/ApexSessionTrend.mq4
```

Single file, no includes. For the news filter, place `apex_news.csv` in
`<Data Folder>/MQL4/Files/` with one event per line:

```
2026.08.12 12:30,3,USD,Nonfarm Payrolls
```

(datetime in **server** time, importance 1–3, currency, name)

---

## Compiling

There is no MetaEditor for Linux, so this code has not been compiled. Open each file in
MetaEditor and press **F7**. Expect to fix nothing structural, but do check:

- `Config.mqh` uses `input group "..."` (no semicolon — this is the documented form and
  requires build 2100+)
- `Trade/Trade.mqh`, `Trade/PositionInfo.mqh`, `Trade/SymbolInfo.mqh` are standard
  library headers present in every MT5 install
- MQL4 requires **build 600+** for `MqlDateTime`, `StringFormat`, `TimeGMT`,
  `INIT_SUCCEEDED`

If the compiler flags anything, the likely candidates are `StringFormat` width
specifiers on `long` (`%I64d`) and implicit `double`→`int` narrowing — both cosmetic.

---

## Quickstart

```bash
# 1. verify the tooling itself (all five must pass)
python3 tools/verify_clock.py
python3 tools/report.py     --self-test
python3 tools/regimes.py    --self-test
python3 tools/robustness.py --self-test
python3 tools/gate_check.py --self-test

# 2. learn the anti-overfitting tools with no MT5 needed
python3 tools/demo_optimization.py --out-dir /tmp/apexdemo
python3 tools/robustness.py --passes /tmp/apexdemo/opt_passes.csv \
                            --returns /tmp/apexdemo/opt_returns.csv --blocks 12

# 3. check your data actually contains multiple regimes
python3 tools/regimes.py EURUSD_D1.csv --oos-from 2019-01-01

# 4. plan the walk-forward windows  -> 17 windows, 8.5 years out-of-sample
python3 tools/walkforward.py plan --symbol EURUSD --period H1 \
    --from 2015-01-01 --to 2025-06-30 --is-months 18 --oos-months 6 --out wfa/

# 5. execute (Windows / Wine only). --common enables robust parameter selection
#    (top-decile median instead of argmax) and per-window PBO reporting
python3 tools/walkforward.py run --out wfa/ \
    --terminal "C:/Program Files/MetaTrader 5/terminal64.exe" \
    --common ".../MetaQuotes/Terminal/Common/Files/Apex" --selection robust

# 6. aggregate
python3 tools/walkforward.py aggregate --results wfa_results.csv

# 7. THE DECISION - mechanical, exit 0 = deploy path open, exit 1 = do not
python3 tools/gate_check.py --wfa wfa_results.csv \
    --trades trades_EURUSD_W07-OOS.csv \
    --passes wfa/W07_opt_passes.csv --returns wfa/W07_opt_returns.csv

# 8. deep analytics on any single run
python3 tools/report.py trades_EURUSD_W07-OOS.csv --deposit 10000 --mc 20000
```

The EA writes into `<Terminal>/Common/Files/Apex/`:
`wfa_results.csv`, `trades_<SYMBOL>_<TAG>.csv` (single passes), and
`opt_passes.csv` + `opt_returns.csv` (optimisation runs, via frames).

Read [`docs/OPTIMIZATION.md`](docs/OPTIMIZATION.md) before your first
optimisation. The one-line summary: **do not deploy the best-scoring pass.**

---

## Critical settings before any backtest

| input | set to | why |
|---|---|---|
| `InpTzMode` | `TZ_MANUAL_ALWAYS` | Auto-detection is unreliable in the tester. |
| `InpServerWinterGmtOff` | your broker's real winter offset (usually `2`) | Wrong value shifts every session window by an hour. |
| `InpServerDstRule` | `DST_EU` for EET brokers | |
| Tester model | **Every tick based on real ticks** | Anything else fabricates intrabar fills in your favour. |
| Commission | your broker's real rate | ~1,000 trades over 8 years; commission is not noise. |
| `InpUseCalendar` | `false` in the tester | Calendar data is usually unavailable there; the EA warns and disables it anyway. |

---

## Intended instruments and timeframe

Designed for **H1 on major FX pairs** (EURUSD, GBPUSD, USDJPY, AUDUSD). The
session filter assumes an instrument whose liquidity is genuinely concentrated in the
London/NY overlap.

Not suitable without redesign: crypto (24/7, no session structure), stock indices
(different session, gap behaviour the ATR stop does not price), anything below M15
(spread and slippage dominate the edge).

---

## Safety notes

- Start on **demo**. Then follow the ramp in `VALIDATION.md §8` — 0.10% → 0.25% → 0.50%.
- The EA persists its state (equity high-water mark, drawdown tier, cool-down timer) to
  `<Terminal>/Common/Files/Apex/`. **Do not delete these files** — doing so resets every
  protective limit.
- One EA instance per symbol per magic number. Two instances sharing a magic will
  miscount positions and corrupt each other's exposure arithmetic.
- The daily loss limit uses the **server** day, which is the boundary your broker's
  rollover and statement use.

---

## Licence and disclaimer

Provided as-is for research and education. Trading leveraged FX carries substantial
risk of loss. Nothing here is financial advice, and the absence of backtest results in
this repository is deliberate and disclosed — do not deploy capital against numbers you
have not generated yourself on your own broker's data.
