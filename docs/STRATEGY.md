# Apex Session Trend — every rule and why it exists

Cross-reference: each rule below cites the file and function that implements it.

---

## 0. Design thesis

The EA does not predict. Every component is a filter on **when to act** or a rule on
**how much to risk**. The profit engine is:

```
expectancy = P(win) × avg_win − P(loss) × avg_loss
```

The filters raise `P(win)` marginally. The exit structure raises `avg_win / avg_loss`
materially. The sizing rules ensure a bad run cannot end the account before the
expectancy has time to express itself.

**Break-even payoff ratio for a given win rate is `(1−p)/p`:**

| win rate | payoff needed to break even |
|---|---|
| 35% | 1.86 |
| 40% | 1.50 |
| 42% | 1.38 |
| 45% | 1.22 |
| 50% | 1.00 |

This table is the single most important thing in this document. A pullback-entry
trend system with a 1.6R target and a trailing exit typically lands at 40–45% win
rate. If your realised payoff is not comfortably above the corresponding row, you
have no edge and no amount of position-sizing cleverness will create one.

---

## 1. Core strategy — two confirmed edges plus a session gate

### 1a. Trend / momentum filter
`Filters.mqh :: TrendDirection()`

Four conditions, all on **closed bars only**:

| condition | default | why |
|---|---|---|
| HTF EMA(50) OLS slope, normalised by HTF ATR | `≥ ±0.04` ATR/bar | Slope measured by **ordinary least squares over 8 bars**, not `EMA[1] − EMA[2]`. A two-point difference is dominated by single-bar noise; an OLS fit over 8 bars estimates the actual gradient. Dividing by ATR makes the threshold portable across symbols and volatility regimes — 0.04 means "the mean advances 4% of a typical bar's range per bar". |
| HTF close vs HTF EMA | above for longs | Slope alone can be positive while price is below the mean (a bounce inside a downtrend). Requiring both removes that case. |
| HTF ADX(14) | `≥ 18` | Slope says *which way*, ADX says *whether it is a trend at all*. ADX is directionless, so it is a legitimate independent confirmation rather than a second look at the same information. |
| Entry-TF ADX(14) rising, `+DI > −DI`, EMA20 > EMA50 | on | Alignment across two timeframes. `InpRequireAdxRising` demands ADX(1) > ADX(2): entering while ADX is falling means entering as the trend decays. |

**Why ADX + slope and not two moving averages:** two MAs on the same series are
~90% correlated — stacking them feels like confirmation but adds almost no
information. ADX is computed from directional movement and true range, a different
transformation of the data, so its agreement is worth something.

### 1b. Volatility filter
`Filters.mqh :: VolatilityOk()`, `UpdateShockGuard()`

| gate | default | why |
|---|---|---|
| ATR percentile rank over 250 bars | must be in `[25, 92]` | **Percentile, not absolute ATR.** An absolute pip threshold is wrong on any other symbol and wrong on the same symbol in a different decade. Below the 25th percentile the market is dead: spread is a larger fraction of the move and the trend filter produces false positives on drift. Above the 92nd percentile, stop distances become so wide that position size collapses, and gap risk rises non-linearly. |
| ATR(14) / ATR(100) | `[0.70, 2.20]` | Regime *change* detector. A ratio under 0.70 means volatility is collapsing — breakouts fail. Over 2.20 means an expansion event is underway (news, a central bank, a flash move); the historical relationship between ATR and realised stop distance has broken down. |
| shock-bar guard | bar range > 3×ATR → stand down 6 bars | The news filter only catches *scheduled* events. This catches everything else: unscheduled statements, liquidity holes, fat fingers. It is a reaction, not a prediction, and it is the only volatility protection that works when the calendar is unavailable. |

### 1c. Session / time filter
`Clock.mqh` — this is the most-defective component in most retail EAs, so it gets
explicit treatment.

**The problem.** `Hour()` returns *broker server* time. Most retail FX servers run
EET/EEST (UTC+2 winter, UTC+3 summer). Worse, **the EU and the US switch DST on
different dates** — for ~3 weeks each March, New York is on EDT while London is
still on GMT. A session window written as server-time constants silently trades the
wrong hours twice a year.

**The solution.** Everything internally is UTC. Session boundaries are declared in
**exchange local minutes-of-day** and converted to UTC per-date using that
exchange's own DST rule:

- London: standard offset UTC+0, EU rule (last Sun Mar 01:00 UTC → last Sun Oct 01:00 UTC)
- New York: standard offset UTC−5, US rule (2nd Sun Mar 02:00 local → 1st Sun Nov 02:00 local)

**Verified**, not asserted. `tools/verify_clock.py` ports the exact MQL arithmetic to
Python and compares it against the IANA tz database: **280,466 hourly DST checks and
8,346 daily session-window checks, zero mismatches, 2015–2030.**

Resulting London/NY overlap in UTC:

| period | London | New York | overlap | length |
|---|---|---|---|---|
| mid-winter | 08:00–16:30 | 13:00–22:00 | **13:00–16:30** | 210 min |
| Mar gap (US switched, EU not) | 08:00–16:30 | 12:00–21:00 | **12:00–16:30** | 270 min |
| mid-summer | 07:00–15:30 | 12:00–21:00 | **12:00–15:30** | 210 min |
| Oct gap (EU switched, US not) | 08:00–16:30 | 12:00–21:00 | **12:00–16:30** | 270 min |

Additional time rules:

| rule | input | why |
|---|---|---|
| server offset: auto live, manual in tester | `InpTzMode` | `TimeGMT()` is real UTC live but is derived from the local PC clock inside the Strategy Tester, so auto-detection is **unreliable in backtests**. Default mode auto-detects live and forces manual in the tester. Backtests must set the broker's real winter offset. |
| entry cutoff before window close | 20 min | Never open a trade the flatten rule will close minutes later. Paying spread for a 15-minute hold is a guaranteed loss with an optional gain. |
| rollover blackout | 20:50–21:15 UTC | Spreads routinely widen 5–20× at the daily rollover. Trading through it converts an edge into a broker subsidy. |
| EOD force-flatten | 20:45 UTC | Overnight holds add gap risk that the ATR-based stop does not price. |
| Friday last entry / flatten | 15:00 / 19:00 UTC | Weekend gap risk is uncontrollable — a stop cannot be filled while the market is shut. |
| DST transition guard | ±2 h around all four switch instants | Inside the switch hour, server→UTC mapping is not injective (one server timestamp maps to two UTC instants). Rather than guess, stand down. |

`InpSessionExit` chooses block-only, flatten-at-window-close, or flatten-at-EOD.
Default `SEXIT_FLATTEN_EOD` lets a trade run through the afternoon but never overnight.

### 1d. News blackout
`Filters.mqh :: RebuildCalendarCache()`, `NewsOk()`

Uses the MQL5 economic calendar, filtered to the symbol's own two currencies and to
importance ≥ moderate, blocking 15 min before to 20 min after. Degrades **loudly**:
if the calendar returns zero records (common in the tester on un-synchronised
terminals), it logs a warning and disables itself rather than silently pretending to
protect you. MQL4 has no calendar API, so the `.mq4` reads a CSV blackout file instead.

### 1e. Entry geometry — pullback, not breakout
`Filters.mqh :: PullbackQualified()`, `TriggerFired()`

Two-part structure:

1. **Pullback** — some bar in the last 6 closed bars must have traded into
   `EMA20 ± 0.25×ATR`, *and* that bar must have closed no worse than
   `EMA50 ∓ 0.60×ATR`. The second half is the important one: it rejects "pullbacks"
   that are actually the first leg of a reversal.
2. **Trigger** — the last closed bar must be directional (`close > open`), must have
   reclaimed `EMA20`, and (optionally, default on) must close beyond the prior bar's
   extreme.

**Why pullback over breakout:** win rates are broadly similar, but the stop is much
tighter for the same target because it sits behind nearby structure rather than
behind the whole breakout range. Since `payoff` is the term that actually decides
profitability (see §0), that is where the money is.

**Why a separate trigger:** a pullback without a resumption signal is just "buy the
dip", which keeps averaging into trends that have already ended.

---

## 2. Intelligent compounding / position sizing
`Risk.mqh :: CalcLots()`, `ApplyCeilings()`, `OnTick()`

### 2a. Equity-percent sizing, recomputed every trade

```
riskMoney  = Equity × riskPct/100 × deRiskFactor
slPoints   = |entry − stop| / Point
valuePerPointPerLot = OrderCalcProfit(BUY, sym, 1.0 lot, price, price + Point)
lots       = riskMoney / (slPoints × valuePerPointPerLot)
```

Then floored to lot step, clamped, and **the actual risk is recomputed after
rounding** and re-checked against the hard cap — because rounding can push realised
risk above the intended cap, and on small accounts the minimum lot alone may exceed
it (in which case the trade is **rejected**, not silently oversized).

Two deliberate choices:

- **Equity, not balance.** Balance ignores open positions. Sizing off balance while
  three trades are underwater means levering up precisely when you are already exposed.
- **`OrderCalcProfit`, not a hand-rolled tick-value formula.** It is the broker's own
  calculation, so it is correct for CFDs, metals, indices and cross-rate pairs where
  `tickValue × lots` quietly breaks. A tick-value fallback exists for MQL4.

### 2b. Compounding caps — the upside bound

| ceiling | default | why |
|---|---|---|
| per-trade risk hard cap | 1.00% | `InpRiskPercent` is clamped by this independently, so a fat-fingered input cannot escape it. |
| aggregate open risk | 1.50% equity | Summed remaining risk-to-stop across all open positions. Two 1% trades in correlated conditions is a 2% trade. Measured from **current price to stop**, floored at zero, so a position trailed into profit correctly frees up budget. |
| max lots absolute | 5.00 | The requested hard ceiling regardless of equity. Validation **refuses to start** if this is ≤ 0. |
| max effective leverage | 10× | `Σ notional / equity`. Independent of the lot ceiling because notional scales with price. |
| max margin utilisation | 20% of equity | Broker's own `OrderCalcMargin`. This is the ceiling that actually binds on leveraged CFDs. |
| free-margin sanity | 90% | Never submit an order that could fail on margin. |
| max positions | 2 total, 1 per direction | Prevents the "one setup, five entries" failure mode. |

Every ceiling reports which one bound, and it is logged. If size is being clipped on
every trade, your risk % and your instrument are mismatched and you should know.

### 2c. Drawdown de-risking — the downside bound
`Risk.mqh :: OnTick()`

| equity DD from high-water mark | size multiplier |
|---|---|
| < 5% | 1.00× |
| ≥ 5% | 0.50× |
| ≥ 10% | 0.25× |
| ≥ 18% | **halt — no new entries** |

**The multiplier latches downward and is restored to 1.00× only at a new equity
high** (`InpRestoreOnlyAtNewHwm`). This asymmetry is the whole point. Restoring size
on partial recovery re-levers into the same conditions that caused the drawdown and
is the standard mechanism by which a 10% drawdown becomes a 40% one.

The high-water mark is **persisted to disk** (`Risk.mqh :: Save/Load`). Without
persistence, restarting the terminal resets the HWM to current equity and hands you a
free reset of every protective limit.

### 2d. Cool-down after consecutive losses
`Risk.mqh :: OnClosedTrade()`

Three consecutive losses → 24-hour pause, doubling per repeat offence (capped at 8×).
Counter resets on any win.

Rationale: a loss streak is either bad luck or a regime the filters do not recognise.
You cannot tell which in real time. Pausing costs the expected value of a few trades;
continuing into an unrecognised regime costs considerably more. Fed by
`OnTradeTransaction` so it reacts to **broker-side stop-outs**, not only to closes the
EA initiates — and it only counts a trade once the position is **fully** closed, so a
partial scale-out at +1R does not falsely reset the streak while the remainder is
still at risk.

---

## 3. Risk management — non-negotiables

### 3a. Hard stop-loss on every trade, no exceptions
`Execution.mqh :: Open()`, `EnforceStopOnTicket()`, `AuditStops()`

Passing `sl=` into `OrderSend` is **not sufficient**. On ECN/market-execution accounts
the broker can accept the deal and reject the stop, leaving a naked position. The
escalation actually implemented:

1. Send the order with the stop attached (one round trip, safest).
2. After the fill, **verify `POSITION_SL != 0`**. If zero, retry `PositionModify` up to
   `InpOrderRetries` times with linear backoff.
3. If the stop still cannot be attached — **close the position immediately.**

Step 3 is what makes the guarantee real rather than aspirational. Additionally,
`AuditStops()` runs **every tick** and applies the same escalation to any of our
positions found without a stop, whatever the cause (manual interference, partial-close
side effects, broker-side stop removal).

Stops are also legalised against `SYMBOL_TRADE_STOPS_LEVEL` **and** current spread
(brokers reporting a zero stops level still reject stops inside the spread), and stop
modifications respect `SYMBOL_TRADE_FREEZE_LEVEL`.

### 3b. Daily max loss
`Risk.mqh :: OnTick()`

Default 2% of **day-start equity**, including floating P/L by default
(`InpDailyLimitIncludesFloat`) — a 2% unrealised loss is a 2% loss. On breach: new
entries disabled for the rest of the server day, and open positions flattened if
`InpDailyLimitFlattens`. Weekly limit at 5% works the same way. Day boundaries follow
the **server** day because that is the boundary the broker's rollover and your
statement use.

### 3c. Maximum leverage / lot ceiling
See §2b. Four independent ceilings, all active simultaneously; the binding one is logged.

### 3d. Spread / slippage filter
`Filters.mqh :: SpreadOk()`

Three independent tests, all must pass:

| test | default | why |
|---|---|---|
| absolute | ≤ 25 points | Catches the obvious. |
| vs rolling median | ≤ 2× median of last 600 tick samples | **The adaptive one.** A 3-point spread is normal on EURUSD and abnormal on nothing; a 3-point spread on a pair whose median is 1.2 is a warning. Absolute limits cannot express this. |
| vs ATR | ≤ 8% of ATR | Ties cost to opportunity. A 2-point spread is irrelevant when ATR is 120 points and prohibitive when ATR is 15. |

Realised slippage is measured post-fill (`requested − filled`) and averaged; if the
running average exceeds `InpMaxAvgSlippagePoints` over ≥20 fills, entries are blocked.
That is execution-quality monitoring, not just a pre-trade filter — it detects a
broker degrading over time.

---

## 4. Exit structure — where the payoff ratio comes from
`Execution.mqh :: Manage()`

| stage | default | why |
|---|---|---|
| stop placement | swing extreme of last 8 bars ∓ 0.15×ATR | Anchored to the structure that would invalidate the setup, not to an arbitrary pip count. |
| stop floor | 0.80×ATR | Tighter than this is inside the noise; you get stopped by oscillation, not by being wrong. |
| stop ceiling | 3.00×ATR | Wider than this and position size collapses so far that costs dominate. **If the structural stop exceeds the ceiling the setup is rejected, not truncated** — truncating changes the trade's logic while keeping its label. |
| take profit | 1.60R | |
| partial close | 50% at 1.00R | Converts part of the position to realised profit and cuts the variance of the remainder. Costs some expectancy in the right tail; buys a materially smoother equity curve. |
| break-even | at 1.00R, locking 0.10×ATR | |
| trailing | chandelier: 10-bar extreme ∓ 2.0×ATR, from 1.00R | Chandelier trails the *structure*, so it stays out of the way in an accelerating trend, which is where the right tail lives. A fixed-pip trail cuts winners short at exactly the wrong moment. |
| time stop | 96 bars | A trade that has gone nowhere is capital under risk with no thesis. |

Stops are only ever moved in the favourable direction (`improves` check). There is no
code path that widens a stop.

---

## 5. Diagnostics
`Log.mqh :: CApexRejectStats`

Every gate rejection is counted by reason and printed as a histogram at the end of a
run. This is the difference between knowing "the strategy took 40 trades" and knowing
"37,000 bar evaluations were rejected, 71% of them by `outside_session` and 12% by
`vol_too_low`". It tells you whether a low trade count means *no opportunity* or *a
mis-tuned filter*. Gates are ordered cheap-and-most-rejecting first so the histogram
is informative and the CPU cost stays low.

---

## 6. Deliberate omissions

Things intentionally **not** included, and why:

- **No martingale, grid, or averaging down.** Any of these invalidates every risk
  calculation in §2 and §3.
- **No hidden/virtual stops.** A stop held in EA memory does not exist if the terminal,
  the VPS, or the internet connection dies.
- **No equity-curve trading** (disabling the system when its own curve dips). It adds a
  parameter that is fitted to one realisation of the equity path and generalises poorly.
  The drawdown tiers in §2c address the same concern with a monotone, non-fitted rule.
- **No "recovery mode" that increases size after losses.** This is martingale wearing a
  suit.
