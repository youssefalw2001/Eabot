//+------------------------------------------------------------------+
//|                                             ApexSessionTrend.mq5 |
//|                                                            v1.0.0 |
//|   Session-gated, multi-confirmation trend-continuation EA with     |
//|   bounded equity compounding.                                      |
//|                                                                    |
//|   STRATEGY IN ONE PARAGRAPH                                        |
//|   ------------------------                                          |
//|   Trade only during the London/New York overlap, only when the      |
//|   higher timeframe has a measurable directional slope AND enough     |
//|   trend strength (ADX), only when volatility sits in a workable      |
//|   middle band (not dead, not exploding), and only on a pullback to   |
//|   the fast EMA that then resumes. Risk a fixed fraction of CURRENT   |
//|   EQUITY per trade with hard ceilings on lots, leverage and margin;  |
//|   halve size on drawdown and restore it only at a new equity high.   |
//|                                                                     |
//|   Every edge is a filter on WHEN to act, not a prediction of WHAT     |
//|   will happen. The money is made by the position sizing and the exit  |
//|   asymmetry, not by the indicator combination.                        |
//+------------------------------------------------------------------+
#property copyright   "Apex"
#property version     "1.00"
#property description "Session-gated trend continuation with bounded equity compounding"
#include <Apex/Config.mqh>
#include <Apex/Log.mqh>
#include <Apex/Clock.mqh>
#include <Apex/Filters.mqh>
#include <Apex/Risk.mqh>
#include <Apex/Execution.mqh>
#include <Apex/Stats.mqh>
#include <Apex/Optimizer.mqh>

//--- modules
CApexClock        g_clock;
CApexFilters      g_filters;
CApexRisk         g_risk;
CApexExec         g_exec;
CApexStats        g_stats;
CApexRejectStats  g_rejects;

//--- runtime state
ApexMarketSnapshot g_snap;
datetime           g_lastBarTime   = 0;
datetime           g_lastEntryBar  = 0;
int                g_barsSinceEntry= 100000;
bool               g_initOk        = false;
long               g_evaluations   = 0;
long               g_entriesTaken  = 0;

//+------------------------------------------------------------------+
//| Input sanity checks. Fail fast and loudly: a mis-parameterised     |
//| risk EA is more dangerous than a broken one, because it runs.      |
//+------------------------------------------------------------------+
bool ValidateInputs()
  {
   bool ok=true;

   if(InpRiskPercent<=0.0)
     { ApexLog(LOG_ERROR,"InpRiskPercent must be > 0"); ok=false; }
   if(InpMaxRiskPercentHardCap<=0.0 || InpMaxRiskPercentHardCap>5.0)
     { ApexLog(LOG_ERROR,"InpMaxRiskPercentHardCap must be in (0,5]"); ok=false; }
   if(InpRiskPercent>InpMaxRiskPercentHardCap)
      ApexLog(LOG_WARN,"InpRiskPercent > hard cap: the cap will bind on every trade");
   if(InpMaxAggregateRiskPct>0.0 && InpMaxAggregateRiskPct<InpMaxRiskPercentHardCap)
     { ApexLog(LOG_ERROR,"Aggregate risk cap is below the single-trade cap"); ok=false; }
   if(InpMinSlAtr<=0.0 || InpMaxSlAtr<=InpMinSlAtr)
     { ApexLog(LOG_ERROR,"Require 0 < InpMinSlAtr < InpMaxSlAtr"); ok=false; }
   if(InpEmaFast>=InpEmaSlow)
     { ApexLog(LOG_ERROR,"InpEmaFast must be < InpEmaSlow"); ok=false; }
   if(InpAtrPeriod>=InpAtrSlowPeriod)
     { ApexLog(LOG_ERROR,"InpAtrPeriod must be < InpAtrSlowPeriod"); ok=false; }
   if(InpAtrPctFloor>=InpAtrPctCeiling)
     { ApexLog(LOG_ERROR,"ATR percentile floor must be < ceiling"); ok=false; }
   if(InpDdTier1Pct>=InpDdTier2Pct || InpDdTier2Pct>=InpDdHaltPct)
     { ApexLog(LOG_ERROR,"Require DdTier1 < DdTier2 < DdHalt"); ok=false; }
   if(InpDdTier1Factor<=0.0 || InpDdTier1Factor>1.0 ||
      InpDdTier2Factor<=0.0 || InpDdTier2Factor>InpDdTier1Factor)
     { ApexLog(LOG_ERROR,"Require 0 < Tier2Factor <= Tier1Factor <= 1"); ok=false; }
   if(InpMaxLotAbsolute<=0.0)
     { ApexLog(LOG_ERROR,"InpMaxLotAbsolute must be > 0 - the lot ceiling is not optional"); ok=false; }
   if(InpMaxEffectiveLeverage<=0.0)
     { ApexLog(LOG_ERROR,"InpMaxEffectiveLeverage must be > 0"); ok=false; }
   if(InpPartialFraction<=0.0 || InpPartialFraction>=1.0)
      ApexLog(LOG_WARN,"InpPartialFraction outside (0,1): partial close will be skipped");

   //--- timeframe coherence
   if(PeriodSeconds(InpHtf)<=PeriodSeconds(PERIOD_CURRENT))
     {
      ApexLog(LOG_ERROR,StringFormat("InpHtf (%s) must be strictly higher than the chart "
                                     "timeframe (%s)",EnumToString(InpHtf),
                                     EnumToString((ENUM_TIMEFRAMES)Period())));
      ok=false;
     }
   if(PeriodSeconds(PERIOD_CURRENT)<PeriodSeconds(PERIOD_M15))
      ApexLog(LOG_WARN,"Chart timeframe below M15: spread and slippage will dominate the edge. "
                       "Backtest with real tick data and real commission before believing anything.");

   //--- trading permissions
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
      ApexLog(LOG_WARN,"Terminal: AutoTrading is disabled");
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
      ApexLog(LOG_WARN,"EA: trading is not allowed for this program");
   if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT))
      ApexLog(LOG_WARN,"Account: expert trading is disabled server-side");

   ENUM_SYMBOL_TRADE_MODE tm=(ENUM_SYMBOL_TRADE_MODE)
                             SymbolInfoInteger(_Symbol,SYMBOL_TRADE_MODE);
   if(tm==SYMBOL_TRADE_DISABLED || tm==SYMBOL_TRADE_CLOSEONLY)
     { ApexLog(LOG_ERROR,"Symbol trading is disabled or close-only"); ok=false; }

   return ok;
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   ApexLog(LOG_INFO,StringFormat("=== Apex Session Trend %s starting on %s %s ===",
                                 APEX_VERSION,_Symbol,EnumToString((ENUM_TIMEFRAMES)Period())));

   if(!ValidateInputs())
     { ApexLog(LOG_ERROR,"Input validation FAILED - EA will not trade"); return INIT_PARAMETERS_INCORRECT; }

   if(!g_clock.Init())   return INIT_FAILED;
   if(!g_filters.Init()) return INIT_FAILED;
   if(!g_risk.Init())    return INIT_FAILED;
   if(!g_exec.Init())    return INIT_FAILED;

   ApexLog(LOG_INFO,"Session map today: "+g_clock.Describe(g_clock.UtcNow()));
   ApexLog(LOG_INFO,StringFormat("Sizing: %.2f%% equity/trade (cap %.2f%%), aggregate cap %.2f%%, "
                                 "lot ceiling %.2f, leverage ceiling %.1fx, margin ceiling %.1f%%",
                                 InpRiskPercent,InpMaxRiskPercentHardCap,InpMaxAggregateRiskPct,
                                 InpMaxLotAbsolute,InpMaxEffectiveLeverage,InpMaxMarginUtilPct));

   g_initOk=true;
   EventSetTimer(60);      // periodic state save / dashboard refresh
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
   g_risk.Save();
   g_filters.Release();

   ApexLog(LOG_INFO,StringFormat("Deinit (reason %d). Bar evaluations %I64d, entries %I64d "
                                 "(%.2f%% conversion). Avg fill slippage %.2f pts.",
                                 reason,g_evaluations,g_entriesTaken,
                                 (g_evaluations>0?100.0*(double)g_entriesTaken/(double)g_evaluations:0.0),
                                 g_filters.AvgSlippage()));
   Print(g_rejects.Report());
   Comment("");
  }

//+------------------------------------------------------------------+
void OnTimer()
  {
   if(!g_initOk) return;
   g_risk.Save();
   UpdateDashboard();
  }

//+------------------------------------------------------------------+
//| Detect a fully closed position and feed the loss-streak logic.     |
//| Using OnTradeTransaction rather than polling means the cool-down    |
//| reacts to broker-side stop-outs, not just to our own closes.        |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
  {
   if(!g_initOk) return;
   if(trans.type!=TRADE_TRANSACTION_DEAL_ADD) return;
   if(trans.symbol!=_Symbol) return;

   if(!HistoryDealSelect(trans.deal)) return;
   if((long)HistoryDealGetInteger(trans.deal,DEAL_MAGIC)!=InpMagic) return;

   long entryType=HistoryDealGetInteger(trans.deal,DEAL_ENTRY);
   if(entryType!=DEAL_ENTRY_OUT && entryType!=DEAL_ENTRY_OUT_BY &&
      entryType!=DEAL_ENTRY_INOUT) return;

   long posId=HistoryDealGetInteger(trans.deal,DEAL_POSITION_ID);
   if(posId==0) return;

   // Only account for the trade once it is FULLY closed, otherwise a partial
   // scale-out at +1R would be counted as a completed "win" and would reset
   // the loss streak while the remainder is still open and may stop out.
   if(PositionSelectByTicket((ulong)posId)) return;

   double net=PositionNetFromHistory(posId);
   g_risk.OnClosedTrade(net,TimeCurrent());
  }

//+------------------------------------------------------------------+
double PositionNetFromHistory(const long posId)
  {
   double net=0.0;
   if(!HistorySelectByPosition(posId)) return 0.0;
   int n=HistoryDealsTotal();
   for(int i=0;i<n;i++)
     {
      ulong t=HistoryDealGetTicket(i);
      if(t==0) continue;
      net+=HistoryDealGetDouble(t,DEAL_PROFIT)
          +HistoryDealGetDouble(t,DEAL_SWAP)
          +HistoryDealGetDouble(t,DEAL_COMMISSION);
     }
   return net;
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   if(!g_initOk) return;

   //--- 1. maintain the rolling spread distribution on every tick
   g_filters.SampleSpread();

   datetime serverNow=TimeCurrent();
   datetime utcNow   =g_clock.ServerToUtc(serverNow);

   //--- 2. risk bookkeeping: HWM, day/week roll, DD tiers, loss limits
   g_risk.OnTick(serverNow);

   //--- 3. the hard-stop guarantee is audited continuously, not just at entry
   g_exec.AuditStops();

   //--- 4. forced exits take precedence over everything else
   if(HandleForcedExits(utcNow,serverNow)) { UpdateDashboard(); return; }

   //--- 5. new-bar work: refresh the snapshot, shock guard, entry evaluation
   datetime barTime=iTime(_Symbol,PERIOD_CURRENT,0);
   bool newBar=(barTime!=g_lastBarTime);
   if(newBar)
     {
      g_lastBarTime=barTime;
      if(g_barsSinceEntry<1000000) g_barsSinceEntry++;

      if(g_filters.Refresh(g_snap))
        {
         g_filters.UpdateShockGuard(g_snap);
         EvaluateAndTrade(utcNow,serverNow);
        }
      else
         ApexLog(LOG_DEBUG,"Snapshot refresh failed (indicator warm-up or missing history)");
     }

   //--- 6. position management runs on every tick so trailing stops and the
   //       time stop react intrabar, using the last valid snapshot ATR
   if(g_snap.valid)
      g_exec.Manage(g_snap.atr);

   UpdateDashboard();
  }

//+------------------------------------------------------------------+
//| Force-flatten paths, in priority order.                            |
//| Returns true if a flatten was executed this tick.                  |
//+------------------------------------------------------------------+
bool HandleForcedExits(const datetime utcNow,const datetime serverNow)
  {
   //--- daily loss limit
   if(g_risk.ShouldFlattenOnDailyLimit())
     {
      if(g_exec.CloseAll("daily_loss_limit")>0) return true;
      return false;
     }

   //--- session / EOD / Friday
   string why="";
   if(g_clock.ShouldForceFlatten(utcNow,why))
     {
      if(g_exec.CloseAll(why)>0) return true;
      return false;
     }

   //--- pre-news flatten (opt-in: it converts a market-risk problem into a
   //    guaranteed cost, which is only worth it on high-impact releases)
   if(InpNewsFlattenOpen)
     {
      string r="",ev="";
      if(!g_filters.NewsOk(serverNow,r,ev))
        {
         if(g_exec.CloseAll("pre_news:"+ev)>0) return true;
        }
     }
   return false;
  }

//+------------------------------------------------------------------+
//| THE GATE STACK. Order matters: cheap and most-rejecting first, so   |
//| the rejection histogram is informative and the CPU cost is low.     |
//+------------------------------------------------------------------+
void EvaluateAndTrade(const datetime utcNow,const datetime serverNow)
  {
   g_evaluations++;

   //--- GATE 1: session window (rule 1c)
   bool inWindow=false,entryAllowed=false;
   int  minutesLeft=0;
   string sreason="";
   g_clock.EvaluateSession(utcNow,inWindow,entryAllowed,minutesLeft,sreason);
   if(!entryAllowed) { g_rejects.Add(sreason); return; }

   if(g_clock.LastConversionAmbiguous())
     { g_rejects.Add("dst_ambiguous_hour"); return; }

   //--- GATE 2: news blackout (rule 5)
   string nreason="",nevent="";
   if(!g_filters.NewsOk(serverNow,nreason,nevent))
     {
      g_rejects.Add(nreason);
      ApexLog(LOG_DEBUG,"Blocked by news: "+nevent);
      return;
     }

   //--- GATE 3: volatility regime (rule 1b / 2)
   string vreason="";
   if(!g_filters.VolatilityOk(g_snap,vreason)) { g_rejects.Add(vreason); return; }

   //--- GATE 4: trend / momentum regime (rule 1a)
   string treason="";
   int dir=g_filters.TrendDirection(g_snap,treason);
   if(dir==0) { g_rejects.Add(treason); return; }

   //--- GATE 5: entry spacing
   if(InpMinBarsBetweenEntries>0 && g_barsSinceEntry<InpMinBarsBetweenEntries)
     { g_rejects.Add("entry_spacing"); return; }

   //--- GATE 6: risk-engine permission (rules 2c/2d/3b, exposure caps)
   string rreason="";
   if(!g_risk.EntryAllowed(serverNow,dir,rreason)) { g_rejects.Add(rreason); return; }

   //--- GATE 7: spread / execution quality (rule 3d)
   string spreason="";
   if(!g_filters.SpreadOk(g_snap.atr,spreason)) { g_rejects.Add(spreason); return; }

   //--- GATE 8: setup geometry (rule 7a)
   string preason="";
   if(!g_filters.PullbackQualified(dir,g_snap,preason)) { g_rejects.Add(preason); return; }

   //--- GATE 9: trigger (rule 7b)
   string greason="";
   if(!g_filters.TriggerFired(dir,greason)) { g_rejects.Add(greason); return; }

   //--- all gates passed
   ExecuteEntry(dir,serverNow);
  }

//+------------------------------------------------------------------+
void ExecuteEntry(const int dir,const datetime serverNow)
  {
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol,tk)) { g_rejects.Add("no_tick"); return; }
   double ref=(dir>0?tk.ask:tk.bid);

   //--- stop first: the stop determines the size, never the other way round
   string sreason="";
   double sl=g_filters.SwingStopPrice(dir,g_snap.atr,ref,sreason);
   if(sl<=0.0) { g_rejects.Add(sreason==""?"no_stop":sreason); return; }

   //--- respect the broker's minimum stop distance
   double maxDist=InpMaxSlAtr*g_snap.atr;
   if(!g_exec.LegalizeStop(dir,ref,sl,maxDist))
     { g_rejects.Add("stop_illegal_after_legalize"); return; }

   double R=MathAbs(ref-sl);
   if(R<=0.0) { g_rejects.Add("zero_r"); return; }

   double tp=0.0;
   if(InpTpR>0.0) tp=(dir>0 ? ref+InpTpR*R : ref-InpTpR*R);

   //--- size
   double riskMoney=0.0;
   string lreason="",binding="";
   double lots=g_risk.CalcLots(ref,sl,riskMoney,lreason,binding);
   if(lots<=0.0)
     {
      g_rejects.Add(lreason==""?"sizing_rejected":lreason);
      ApexLog(LOG_WARN,"Sizing rejected: "+lreason);
      return;
     }
   if(binding!="risk_percent")
      ApexLog(LOG_INFO,StringFormat("Size constrained by: %s -> %.2f lots",binding,lots));

   ApexLog(LOG_INFO,StringFormat("SIGNAL %s | ADX %.1f (HTF %.1f) | ATRpct %.0f | ATRratio %.2f | "
                                 "R %.1f pts | risk %.2f (%.2f%% eq, %.2fx) | lots %.2f",
                                 (dir>0?"LONG":"SHORT"),g_snap.adx,g_snap.htfAdx,
                                 g_snap.atrPercentile,g_snap.atrRatio,
                                 R/SymbolInfoDouble(_Symbol,SYMBOL_POINT),
                                 riskMoney,
                                 100.0*riskMoney/MathMax(AccountInfoDouble(ACCOUNT_EQUITY),1e-9),
                                 g_risk.DeRiskFactor(),lots));

   ulong ticket=0;
   if(g_exec.Open(dir,lots,sl,tp,InpRunTag,ticket))
     {
      g_filters.RecordSlippage(g_exec.LastFillSlippagePoints());
      g_risk.OnTradeOpened();
      g_entriesTaken++;
      g_barsSinceEntry=0;
      g_lastEntryBar=g_snap.barTime;
     }
   else
      g_rejects.Add("order_failed");
  }

//+------------------------------------------------------------------+
void UpdateDashboard()
  {
   if(InpLogLevel==LOG_SILENT) return;
   if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE)) return;

   datetime utcNow=g_clock.UtcNow();
   bool inW=false,entryOk=false; int left=0; string sr="";
   g_clock.EvaluateSession(utcNow,inW,entryOk,left,sr);

   string s="";
   s+="APEX SESSION TREND "+APEX_VERSION+"\n";
   s+="-------------------------------------------\n";
   s+=g_clock.Describe(utcNow)+"\n";
   s+=StringFormat("session   : %s%s\n",(inW?"OPEN":"CLOSED"),
                   (inW?StringFormat(" (%d min left, entries %s)",left,entryOk?"ON":"OFF")
                      :" ("+sr+")"));
   s+=StringFormat("spread    : %.1f pts (median %.1f, cap %.1f)\n",
                   g_filters.CurrentSpreadPoints(),g_filters.MedianSpreadPoints(),
                   InpMaxSpreadPoints);
   if(g_snap.valid)
     {
      s+=StringFormat("vol       : ATR %.1f pts, pct %.0f, ratio %.2f%s\n",
                      g_snap.atr/SymbolInfoDouble(_Symbol,SYMBOL_POINT),
                      g_snap.atrPercentile,g_snap.atrRatio,
                      (g_filters.ShockBarsLeft()>0
                       ? StringFormat(" | SHOCK %d bars",g_filters.ShockBarsLeft()):""));
      s+=StringFormat("trend     : ADX %.1f (prev %.1f), +DI %.1f -DI %.1f\n",
                      g_snap.adx,g_snap.adxPrev,g_snap.diPlus,g_snap.diMinus);
      s+=StringFormat("HTF       : slope %.4f ATR/bar, ADX %.1f, %s EMA\n",
                      g_snap.htfSlopeAtr,g_snap.htfAdx,
                      (g_snap.htfClose>g_snap.htfEma?"above":"below"));
     }
   s+="-------------------------------------------\n";
   s+=g_risk.Describe()+"\n";
   s+=StringFormat("positions : %d (L%d / S%d)\n",
                   g_risk.CountPositions(0),g_risk.CountPositions(1),g_risk.CountPositions(-1));
   s+=StringFormat("evals %I64d / entries %I64d\n",g_evaluations,g_entriesTaken);
   Comment(s);
  }

//+------------------------------------------------------------------+
//| Tester hook: recompute the metrics that matter and return a         |
//| risk-adjusted optimisation criterion instead of net profit.         |
//+------------------------------------------------------------------+
double OnTester()
  {
   if(!g_stats.Collect(InpMagic))
     {
      ApexLog(LOG_WARN,"OnTester: no closed trades collected");
      return 0.0;
     }
   g_stats.Compute();
   Print(g_stats.Report());
   Print(g_rejects.Report());

   if(InpWriteTesterCsv)
     {
      g_stats.WriteCsv();
      if(InpEnableCsvTradeLog) g_stats.WriteTradeCsv();
     }

   double score=g_stats.CustomCriterion();
   ApexMetrics m=g_stats.Metrics();
   PrintFormat("OnTester criterion = %.5f (sortino %.3f, trades %d, maxDD %.2f%%)",
               score,m.sortinoDaily,m.trades,MathMax(m.maxDdClosedPct,m.maxDdEquityPct));

   //--- Ship this pass's metrics and monthly return series to the terminal as
   //    an optimization frame. Memory only - no agent disk IO. See Optimizer.mqh.
   CApexOptimizer::SendFrame(g_stats,score);
   return score;
  }

//+------------------------------------------------------------------+
//| OPTIMIZATION-SIDE HANDLERS                                         |
//|                                                                    |
//| These run in the TERMINAL, on an auto-loaded chart instance of this |
//| EA, for the duration of an optimization. That instance receives      |
//| TesterInit / TesterPass / TesterDeinit but NOT Init / Deinit /       |
//| NewTick - so nothing here may assume OnInit() has run or that any    |
//| module (g_clock, g_risk, ...) has been initialised.                  |
//+------------------------------------------------------------------+
int  g_framesCollected = 0;

int OnTesterInit()
  {
   CApexOptimizer::BeginCollection();
   g_framesCollected=0;
   return INIT_SUCCEEDED;
  }

void OnTesterPass()
  {
   g_framesCollected+=CApexOptimizer::CollectAvailable();
  }

void OnTesterDeinit()
  {
   // Drain anything still queued after the final pass.
   g_framesCollected+=CApexOptimizer::CollectAvailable();
   CApexOptimizer::EndCollection(g_framesCollected);
  }
//+------------------------------------------------------------------+
