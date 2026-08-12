//+------------------------------------------------------------------+
//|                                                       Config.mqh |
//|   Apex Session Trend EA - central configuration / inputs / enums |
//|                                                                  |
//|   All inputs live here so that:                                  |
//|    (a) the .set preset files map 1:1 to a single declaration site |
//|    (b) the walk-forward harness can generate .ini blocks from a   |
//|        single source of truth (tools/params.py mirrors this file) |
//+------------------------------------------------------------------+
#ifndef APEX_CONFIG_MQH
#define APEX_CONFIG_MQH

//==================================================================//
//  ENUMS                                                            //
//==================================================================//

// How the broker's server clock relates to UTC.
// AUTO works live (TimeCurrent vs TimeGMT). It is NOT reliable inside the
// Strategy Tester, because the tester derives TimeGMT() from the local PC
// timezone; therefore the tester must use MANUAL with the broker's real
// winter offset (most FX brokers are EET = UTC+2 winter / UTC+3 summer).
enum ENUM_TZ_MODE
  {
   TZ_AUTO_LIVE_MANUAL_TEST = 0,  // Auto live / manual in tester (recommended)
   TZ_MANUAL_ALWAYS         = 1,  // Always use the manual offset below
   TZ_AUTO_ALWAYS           = 2   // Always auto-detect (diagnostics only)
  };

// Daylight-saving rule that the *server* clock follows.
enum ENUM_DST_RULE
  {
   DST_NONE = 0,  // Fixed offset all year (e.g. some Asian/UTC brokers)
   DST_EU   = 1,  // Last Sun Mar 01:00 UTC -> last Sun Oct 01:00 UTC (EET->EEST)
   DST_US   = 2   // 2nd Sun Mar 02:00 local -> 1st Sun Nov 02:00 local
  };

// Which trading window(s) are permitted.
enum ENUM_SESSION_MODE
  {
   SESS_LONDON_NY_OVERLAP = 0, // Intersection of London and New York cash hours
   SESS_LONDON            = 1, // London only
   SESS_NEWYORK           = 2, // New York only
   SESS_LONDON_OR_NY      = 3, // Union of both
   SESS_CUSTOM_UTC        = 4, // Fixed UTC window from inputs
   SESS_ALWAYS            = 5  // No session filter (research only)
  };

// What to do with open positions when the window closes.
enum ENUM_SESSION_EXIT
  {
   SEXIT_BLOCK_ONLY   = 0, // Stop new entries, let open trades run to SL/TP
   SEXIT_FLATTEN      = 1, // Close everything at window close
   SEXIT_FLATTEN_EOD  = 2  // Let trades run inside the day, flatten at EOD cutoff
  };

// Position-sizing basis.
enum ENUM_SIZING_MODE
  {
   SIZE_EQUITY_PERCENT = 0, // % of *current equity* risked to the stop  (default)
   SIZE_FIXED_LOT      = 1, // Fixed lots (validation / comparison baseline)
   SIZE_BALANCE_PERCENT= 2  // % of balance (for A/B comparison only)
  };

// Trailing style.
enum ENUM_TRAIL_MODE
  {
   TRAIL_NONE       = 0,
   TRAIL_ATR_CHAND  = 1, // Chandelier: extreme of last N bars -/+ k*ATR
   TRAIL_R_STEP     = 2  // Step stop by 1R increments
  };

enum ENUM_LOG_LEVEL
  {
   LOG_SILENT = 0,
   LOG_ERROR  = 1,
   LOG_WARN   = 2,
   LOG_INFO   = 3,
   LOG_DEBUG  = 4
  };

//==================================================================//
//  INPUTS                                                           //
//==================================================================//

input group "=========== 1. IDENTITY ==========="
input long   InpMagic                  = 8811452;   // Magic number (unique per EA instance)
input string InpTradeComment            = "APEX-ST"; // Order comment
input ENUM_LOG_LEVEL InpLogLevel        = LOG_INFO;  // Journal verbosity
input bool   InpEnableCsvTradeLog       = true;      // Write per-trade CSV (Common\Apex\)

input group "=========== 2. TIMEZONE / SESSIONS ==========="
input ENUM_TZ_MODE      InpTzMode              = TZ_AUTO_LIVE_MANUAL_TEST; // Server timezone mode
input int               InpServerWinterGmtOff  = 2;        // Server GMT offset in WINTER (hours)
input ENUM_DST_RULE     InpServerDstRule       = DST_EU;   // DST rule the server follows
input ENUM_SESSION_MODE InpSessionMode         = SESS_LONDON_NY_OVERLAP; // Trading window
input ENUM_SESSION_EXIT InpSessionExit         = SEXIT_FLATTEN_EOD;      // Behaviour at window close
// Exchange-local session definitions (minutes from local midnight).
input int    InpLondonOpenMin           = 8*60;      // London open  (local, 480 = 08:00)
input int    InpLondonCloseMin          = 16*60+30;  // London close (local, 990 = 16:30)
input int    InpNewYorkOpenMin          = 8*60;      // New York open  (local, 480 = 08:00)
input int    InpNewYorkCloseMin         = 17*60;     // New York close (local, 1020 = 17:00)
input int    InpCustomUtcOpenMin        = 12*60;     // Custom window open (UTC minutes)
input int    InpCustomUtcCloseMin       = 16*60;     // Custom window close (UTC minutes)
input int    InpEntryCutoffMinBeforeEnd = 20;        // No NEW entries in last N min of window
input int    InpEodFlattenUtcMin        = 20*60+45;  // EOD force-flatten time (UTC minutes)
input bool   InpBlockRollover           = true;      // Block the daily rollover spread spike
input int    InpRolloverStartUtcMin     = 20*60+50;  // Rollover block start (UTC min)
input int    InpRolloverEndUtcMin       = 21*60+15;  // Rollover block end   (UTC min)
input bool   InpBlockMonday             = false;     // Skip Mondays
input bool   InpBlockFriday             = false;     // Skip Fridays entirely
input int    InpFridayLastEntryUtcMin   = 15*60;     // Friday: last new entry (UTC min)
input int    InpFridayFlattenUtcMin     = 19*60;     // Friday: force flat (UTC min)
input int    InpDstTransitionGuardHours = 2;         // Stand down +/- N h around a DST switch

input group "=========== 3. TREND / MOMENTUM FILTER ==========="
input ENUM_TIMEFRAMES InpHtf            = PERIOD_H4;  // Higher-timeframe bias
input int    InpHtfEmaPeriod            = 50;         // HTF EMA period
input int    InpHtfSlopeBars            = 8;          // Bars used for HTF EMA OLS slope
input double InpHtfMinSlopeAtr          = 0.04;       // Min |slope| per bar, in HTF ATR units
input int    InpHtfAdxPeriod            = 14;         // HTF ADX period
input double InpHtfAdxMin               = 18.0;       // Min HTF ADX
input int    InpEmaFast                 = 20;         // Entry-TF fast EMA
input int    InpEmaSlow                 = 50;         // Entry-TF slow EMA
input int    InpAdxPeriod               = 14;         // Entry-TF ADX period
input double InpAdxMin                  = 20.0;       // Min entry-TF ADX
input bool   InpRequireAdxRising        = true;       // ADX(1) > ADX(2)
input bool   InpRequireDiAlignment      = true;       // +DI > -DI for longs (and inverse)

input group "=========== 4. VOLATILITY FILTER ==========="
input int    InpAtrPeriod               = 14;         // Entry-TF ATR period (risk unit)
input int    InpAtrSlowPeriod           = 100;        // Slow ATR for expansion ratio
input int    InpAtrPctLookback          = 250;        // Bars for ATR percentile ranking
input double InpAtrPctFloor             = 25.0;       // Min ATR percentile (dead-market cut)
input double InpAtrPctCeiling           = 92.0;       // Max ATR percentile (chaos cut)
input double InpAtrRatioMin             = 0.70;       // Min ATR(fast)/ATR(slow)
input double InpAtrRatioMax             = 2.20;       // Max ATR(fast)/ATR(slow)
input double InpSpikeBarAtrMult         = 3.0;        // Bar range > k*ATR == shock bar
input int    InpSpikeLookbackBars       = 3;          // How far back to look for a shock bar
input int    InpSpikeCooldownBars       = 6;          // Bars to stand down after a shock bar
input double InpMinAtrPoints            = 0.0;        // Absolute ATR floor in points (0=off)

input group "=========== 5. NEWS / CALENDAR BLACKOUT ==========="
input bool   InpUseCalendar             = true;       // Use MQL5 economic calendar
input int    InpCalendarMinImportance   = 2;          // 1=low 2=moderate 3=high
input int    InpNewsBlockBeforeMin      = 15;         // Block N min before event
input int    InpNewsBlockAfterMin       = 20;         // Block N min after event
input bool   InpNewsFlattenOpen         = false;      // Also close open trades pre-event
input string InpNewsCurrencies          = "AUTO";     // "AUTO" = symbol's two currencies

input group "=========== 6. SPREAD / EXECUTION QUALITY ==========="
input double InpMaxSpreadPoints         = 25.0;       // Absolute spread ceiling (points)
input double InpSpreadMedianMult        = 2.0;        // Block if spread > k * rolling median
input double InpSpreadAtrPct            = 8.0;        // Block if spread > x% of ATR
input int    InpSpreadSampleSize        = 600;        // Rolling spread samples
input int    InpSlippagePoints          = 12;         // Max deviation on market orders
input double InpMaxAvgSlippagePoints    = 6.0;        // Halt if realised avg slippage exceeds
input int    InpOrderRetries            = 3;          // Retries on requote/price-off
input int    InpOrderRetryWaitMs        = 250;        // Wait between retries

input group "=========== 7. ENTRY TRIGGER ==========="
input int    InpPullbackLookback        = 6;          // Bars to look for the pullback touch
input double InpPullbackAtrTol          = 0.25;       // Touch zone = EMAfast +/- k*ATR
input double InpStructureAtrTol         = 0.60;       // Pullback must hold EMAslow -/+ k*ATR
input bool   InpRequireBreakPrevHigh    = true;       // Trigger bar must close beyond prev bar extreme
input int    InpMinBarsBetweenEntries   = 3;          // Cool-off between entries (bars)
input int    InpMaxBarsInTrade           = 96;        // Time stop (bars, 0 = off)

input group "=========== 8. STOP / TARGET ==========="
input int    InpSwingLookback           = 8;          // Bars for swing low/high stop anchor
input double InpSlBufferAtr             = 0.15;       // Extra buffer beyond swing, in ATR
input double InpMinSlAtr                = 0.80;       // Stop distance floor, in ATR
input double InpMaxSlAtr                = 3.00;       // Stop distance ceiling, in ATR
input double InpTpR                     = 1.60;       // Take profit in R multiples (0 = none)
input bool   InpUsePartialClose         = true;       // Scale out part of the position
input double InpPartialAtR              = 1.00;       // Scale-out trigger in R
input double InpPartialFraction         = 0.50;       // Fraction of volume to close
input bool   InpUseBreakEven            = true;       // Move stop to break-even
input double InpBreakEvenAtR            = 1.00;       // BE trigger in R
input double InpBreakEvenOffsetAtr      = 0.10;       // Lock in k*ATR at BE
input ENUM_TRAIL_MODE InpTrailMode      = TRAIL_ATR_CHAND; // Trailing style
input double InpTrailStartR             = 1.00;       // Start trailing after x R
input int    InpTrailChandBars          = 10;         // Chandelier lookback
input double InpTrailAtrMult            = 2.00;       // Chandelier ATR multiple

input group "=========== 9. POSITION SIZING / COMPOUNDING ==========="
input ENUM_SIZING_MODE InpSizingMode    = SIZE_EQUITY_PERCENT; // Sizing basis
input double InpRiskPercent             = 0.50;       // Risk % of equity per trade
input double InpMaxRiskPercentHardCap   = 1.00;       // Absolute per-trade risk ceiling (%)
input double InpFixedLots               = 0.10;       // Lots when SIZE_FIXED_LOT
input double InpMaxAggregateRiskPct     = 1.50;       // Max summed open risk (% equity)
input int    InpMaxOpenPositions        = 2;          // Max concurrent positions (this EA)
input int    InpMaxPositionsPerDirection= 1;          // Max long / max short
input double InpMaxLotAbsolute          = 5.00;       // Hard lot ceiling regardless of equity
input double InpMaxEffectiveLeverage    = 10.0;       // Max notional / equity across positions
input double InpMaxMarginUtilPct        = 20.0;       // Max used margin as % of equity
input double InpMaxCurrencyExposurePct  = 100.0;      // Max notional per currency (% equity)
input bool   InpRoundLotsDown           = true;       // Always floor to lot step (never up)

input group "=========== 10. DRAWDOWN DE-RISKING ==========="
input bool   InpUseDdDerisk             = true;       // Enable equity-DD de-risking
input double InpDdTier1Pct              = 5.0;        // DD from HWM (%) -> tier 1
input double InpDdTier1Factor           = 0.50;       // Size multiplier at tier 1
input double InpDdTier2Pct              = 10.0;       // DD from HWM (%) -> tier 2
input double InpDdTier2Factor           = 0.25;       // Size multiplier at tier 2
input double InpDdHaltPct               = 18.0;       // DD from HWM (%) -> full stop
input bool   InpRestoreOnlyAtNewHwm     = true;       // Restore 1.0x only on a NEW equity high

input group "=========== 11. LOSS LIMITS / COOL-DOWN ==========="
input double InpDailyMaxLossPct         = 2.0;        // Daily loss limit (% of day-start equity)
input bool   InpDailyLimitIncludesFloat = true;       // Count floating P/L toward the limit
input bool   InpDailyLimitFlattens      = true;       // Close open trades when limit is hit
input double InpWeeklyMaxLossPct        = 5.0;        // Weekly loss limit (0 = off)
input int    InpCoolDownLossCount       = 3;          // Consecutive losses that trigger pause
input int    InpCoolDownHours           = 24;         // Pause length (hours)
input bool   InpCoolDownEscalates       = true;       // Double the pause on repeat offences
input int    InpMaxTradesPerDay         = 4;          // Hard cap on entries per day (0 = off)

input group "=========== 12. TESTER / VALIDATION ==========="
input bool   InpWriteTesterCsv          = true;       // Append run metrics to Common CSV
input string InpRunTag                  = "";         // Free-text tag (WFA window id)
input double InpTesterMinTrades         = 40;         // Below this, custom criterion is penalised
input double InpTesterMaxDdPct          = 25.0;       // DD above this zeroes the criterion

//==================================================================//
//  DERIVED CONSTANTS                                                //
//==================================================================//

#define APEX_VERSION        "1.0.0"
#define APEX_COMMON_DIR     "Apex"
#define APEX_STATE_EXT      ".state"
#define APEX_SECONDS_PER_DAY 86400

//==================================================================//
//  SHARED SNAPSHOT STRUCTS                                          //
//==================================================================//

// One evaluated bar's worth of market context. Populated once per new bar so
// that every filter reads identical, non-repainting values.
struct ApexMarketSnapshot
  {
   datetime          barTime;          // open time of the last CLOSED bar
   double            atr;              // ATR(InpAtrPeriod) on closed bar
   double            atrSlow;          // ATR(InpAtrSlowPeriod)
   double            atrRatio;         // atr / atrSlow
   double            atrPercentile;    // 0..100 rank of atr in lookback
   double            emaFast;
   double            emaSlow;
   double            adx;
   double            adxPrev;
   double            diPlus;
   double            diMinus;
   double            htfEma;
   double            htfSlopeAtr;      // OLS slope per bar / HTF ATR
   double            htfAdx;
   double            htfClose;
   double            htfAtr;
   bool              valid;
  };

// Result of the full gate stack, with a machine-readable reject reason so the
// tester log can be aggregated into a "why did we not trade" histogram.
struct ApexGateResult
  {
   bool              allowLong;
   bool              allowShort;
   string            reason;
  };

#endif // APEX_CONFIG_MQH
//+------------------------------------------------------------------+
