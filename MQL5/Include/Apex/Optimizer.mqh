//+------------------------------------------------------------------+
//|                                                    Optimizer.mqh |
//|   Optimization-frame collection: capture EVERY pass, with its      |
//|   parameters and its monthly return series, for overfitting        |
//|   analysis (PBO/CSCV and the Deflated Sharpe Ratio).               |
//+------------------------------------------------------------------+
//| WHY FRAMES AND NOT A CSV FROM OnTester()
//| ----------------------------------------
//| OnTester() executes ON THE TESTING AGENT, not in the terminal. Writing a
//| shared CSV from there is wrong for two reasons:
//|   1. With N local agents you get N processes appending to one file
//|      concurrently - interleaved and corrupted rows.
//|   2. MQL5 Cloud Network forbids agent disk writes; exceeding the limit
//|      silently voids the run while still billing for it.
//|      ref: https://www.mql5.com/en/docs/optimization_frames
//|
//| The documented pattern is:
//|   agent    : OnTester()      -> FrameAdd(...)      (memory, no disk)
//|   terminal : OnTesterPass()  -> FrameNext(...)     (collect + write once)
//|
//| An EA that defines OnTesterPass()/OnTesterDeinit() is auto-loaded onto a
//| separate chart for the duration of the optimization. That instance receives
//| TesterInit/TesterPass/TesterDeinit but NOT Init/Deinit/NewTick - so all
//| result-collection logic must live in these handlers and must not assume
//| that OnInit() ever ran.
//|
//| WHY CAPTURE ALL PASSES AND NOT JUST THE BEST
//| --------------------------------------------
//| The single best pass is the least informative point in the search. What you
//| need to know is:
//|   * is the best pass on a PLATEAU or a SPIKE? (neighbourhood stability)
//|   * how many configurations were tried? (the multiple-testing correction in
//|     the Deflated Sharpe Ratio is a function of N)
//|   * would the IS-best config have ranked above median OOS? (this is what
//|     PBO/CSCV measures, and it needs the full returns matrix)
//| None of that is computable from the "best pass" row alone.
//+------------------------------------------------------------------+

#ifndef APEX_OPTIMIZER_MQH
#define APEX_OPTIMIZER_MQH

#include <Apex/Config.mqh>
#include <Apex/Log.mqh>
#include <Apex/Stats.mqh>

#define APEX_FRAME_NAME    "APEX"
#define APEX_FRAME_ID      1
#define APEX_MAX_MONTHS    180        // 15 years of monthly returns
#define APEX_METRIC_COUNT  18

// Packed frame layout:
//   data[0 .. APEX_METRIC_COUNT-1]  scalar metrics
//   data[APEX_METRIC_COUNT]         number of monthly returns that follow
//   data[APEX_METRIC_COUNT+1 ...]   monthly returns, as fractions
class CApexOptimizer
  {
private:
   static string     PassFile(void)   { return APEX_COMMON_DIR+"\\opt_passes.csv";  }
   static string     ReturnFile(void) { return APEX_COMMON_DIR+"\\opt_returns.csv"; }

public:
   //================================================================//
   //  AGENT SIDE - called from OnTester()                             //
   //================================================================//
   static bool       SendFrame(CApexStats &stats,const double criterion)
     {
      ApexMetrics m=stats.Metrics();

      double monthly[];
      int nm=stats.MonthlyReturns(monthly);
      if(nm>APEX_MAX_MONTHS) nm=APEX_MAX_MONTHS;

      double data[];
      ArrayResize(data,APEX_METRIC_COUNT+1+nm);
      ArrayInitialize(data,0.0);

      data[0]  = (double)m.trades;
      data[1]  = m.netProfit;
      data[2]  = m.cagr;
      data[3]  = (m.profitFactor>1e9 ? 1e9 : m.profitFactor);
      data[4]  = m.expectancy;
      data[5]  = m.winRate;
      data[6]  = m.payoff;
      data[7]  = m.largestLoss;
      data[8]  = m.maxDdClosedPct;
      data[9]  = m.maxDdEquityPct;
      data[10] = (double)m.worstLossStreak;
      data[11] = m.worstStreakMoney;
      data[12] = m.sharpeDaily;
      data[13] = m.sortinoDaily;
      data[14] = m.ulcerIndex;
      data[15] = (m.recoveryFactor>1e9 ? 1e9 : m.recoveryFactor);
      data[16] = m.avgTradesPerWeek;
      data[17] = m.yearsSpan;
      data[APEX_METRIC_COUNT] = (double)nm;
      for(int i=0;i<nm;i++)
         data[APEX_METRIC_COUNT+1+i]=monthly[i];

      if(!FrameAdd(APEX_FRAME_NAME,APEX_FRAME_ID,criterion,data))
        {
         ApexLog(LOG_WARN,StringFormat("FrameAdd failed, err %d",GetLastError()));
         return false;
        }
      return true;
     }

   //================================================================//
   //  TERMINAL SIDE - called from OnTesterInit()                      //
   //================================================================//
   static void       BeginCollection(void)
     {
      // Truncate both outputs so a new optimization does not append to the
      // previous one - mixing two searches invalidates the trial count N that
      // the Deflated Sharpe Ratio depends on.
      int h=FileOpen(PassFile(),FILE_WRITE|FILE_CSV|FILE_COMMON|FILE_ANSI,',');
      if(h!=INVALID_HANDLE)
        {
         FileWrite(h,"pass","criterion","trades","net_profit","cagr_pct","profit_factor",
                   "expectancy","win_rate_pct","payoff","largest_loss","max_dd_closed_pct",
                   "max_dd_equity_pct","worst_loss_streak","worst_streak_money",
                   "sharpe_ann","sortino_ann","ulcer","recovery_factor","trades_per_week",
                   "years","params");
         FileClose(h);
        }
      else
         ApexLog(LOG_ERROR,StringFormat("Cannot create %s (err %d)",PassFile(),GetLastError()));

      h=FileOpen(ReturnFile(),FILE_WRITE|FILE_CSV|FILE_COMMON|FILE_ANSI,',');
      if(h!=INVALID_HANDLE)
        {
         FileWrite(h,"pass","month_index","return");
         FileClose(h);
        }

      ApexLog(LOG_INFO,"Optimizer: frame collection armed. Every pass will be recorded "
                       "to Common\\"+PassFile()+" for PBO / Deflated-Sharpe analysis.");
     }

   //================================================================//
   //  TERMINAL SIDE - called from OnTesterPass()                      //
   //================================================================//
   static int        CollectAvailable(void)
     {
      string  name;
      ulong   pass;
      long    id;
      double  value;
      double  data[];
      int     collected=0;

      while(FrameNext(pass,name,id,value,data))
        {
         if(name!=APEX_FRAME_NAME) continue;
         if(ArraySize(data)<APEX_METRIC_COUNT+1) continue;

         //--- input parameters for this pass, as "name=value" strings
         string params[];
         uint   pcount=0;
         string joined="";
         if(FrameInputs(pass,params,pcount))
           {
            for(uint i=0;i<pcount;i++)
              {
               // Keep only the parameters that are actually being optimised,
               // otherwise every row carries 114 columns of constants.
               if(StringFind(params[i],"Inp")!=0) continue;
               if(!IsOptimisableName(params[i])) continue;
               if(joined!="") joined+=" ";
               joined+=params[i];
              }
           }

         int h=FileOpen(PassFile(),FILE_READ|FILE_WRITE|FILE_CSV|FILE_COMMON|FILE_ANSI,',');
         if(h!=INVALID_HANDLE)
           {
            FileSeek(h,0,SEEK_END);
            FileWrite(h,
                      IntegerToString((int)pass),
                      DoubleToString(value,6),
                      DoubleToString(data[0],0),
                      DoubleToString(data[1],2),
                      DoubleToString(data[2],4),
                      DoubleToString(data[3],4),
                      DoubleToString(data[4],4),
                      DoubleToString(data[5],3),
                      DoubleToString(data[6],4),
                      DoubleToString(data[7],2),
                      DoubleToString(data[8],4),
                      DoubleToString(data[9],4),
                      DoubleToString(data[10],0),
                      DoubleToString(data[11],2),
                      DoubleToString(data[12],5),
                      DoubleToString(data[13],5),
                      DoubleToString(data[14],5),
                      DoubleToString(data[15],5),
                      DoubleToString(data[16],4),
                      DoubleToString(data[17],4),
                      joined);
            FileClose(h);
           }

         //--- monthly return series in long format
         int nm=(int)data[APEX_METRIC_COUNT];
         if(nm>0 && ArraySize(data)>=APEX_METRIC_COUNT+1+nm)
           {
            int hr=FileOpen(ReturnFile(),FILE_READ|FILE_WRITE|FILE_CSV|FILE_COMMON|FILE_ANSI,',');
            if(hr!=INVALID_HANDLE)
              {
               FileSeek(hr,0,SEEK_END);
               for(int i=0;i<nm;i++)
                  FileWrite(hr,IntegerToString((int)pass),IntegerToString(i),
                            DoubleToString(data[APEX_METRIC_COUNT+1+i],8));
               FileClose(hr);
              }
           }
         collected++;
        }
      return collected;
     }

   // Mirror of the OPTIMISE dict in tools/walkforward.py. Kept as an explicit
   // list so the CSV column set is stable and diffable across runs.
   static bool       IsOptimisableName(const string kv)
     {
      string names[]=
        {
         "InpAdxMin","InpHtfAdxMin","InpAtrPctFloor","InpAtrPctCeiling",
         "InpTpR","InpMinSlAtr","InpMaxSlAtr","InpTrailAtrMult","InpTrailStartR",
         "InpHtfMinSlopeAtr","InpPullbackAtrTol","InpStructureAtrTol",
         "InpAtrRatioMin","InpAtrRatioMax","InpPartialAtR","InpBreakEvenAtR",
         "InpSwingLookback","InpPullbackLookback","InpEmaFast","InpEmaSlow"
        };
      for(int i=0;i<ArraySize(names);i++)
         if(StringFind(kv,names[i]+"=")==0) return true;
      return false;
     }

   //================================================================//
   //  TERMINAL SIDE - called from OnTesterDeinit()                    //
   //================================================================//
   static void       EndCollection(const int totalCollected)
     {
      ApexLog(LOG_INFO,StringFormat(
                 "Optimizer: collection finished, %d passes recorded.\n"
                 "  Next: copy the two CSVs out of <Terminal>\\Common\\Files\\%s\\ and run\n"
                 "    python3 tools/robustness.py --passes opt_passes.csv --returns opt_returns.csv\n"
                 "  That reports the Probability of Backtest Overfitting, the Deflated\n"
                 "  Sharpe Ratio corrected for %d trials, and whether the best pass sits\n"
                 "  on a parameter plateau or a spike.",
                 totalCollected,APEX_COMMON_DIR,totalCollected));
     }
  };

#endif // APEX_OPTIMIZER_MQH
//+------------------------------------------------------------------+
