//+------------------------------------------------------------------+
//|                                                        Stats.mqh |
//|   Post-run analytics: Sharpe, Sortino, max drawdown, worst losing  |
//|   streak, expectancy, Ulcer index, plus a CSV row per tester run   |
//|   so the walk-forward harness can aggregate windows.               |
//+------------------------------------------------------------------+
//| WHY NOT JUST USE THE BUILT-IN REPORT
//| ------------------------------------
//| The tester reports net profit and "Sharpe ratio" computed per-TRADE, not
//| per-period, which is not comparable across strategies with different trade
//| frequencies. We recompute on DAILY returns (the industry convention) and we
//| add Sortino, because a trend strategy's return distribution is right-skewed:
//| penalising upside deviation (as Sharpe does) understates it.
//+------------------------------------------------------------------+
#ifndef APEX_STATS_MQH
#define APEX_STATS_MQH

#include <Apex/Config.mqh>
#include <Apex/Log.mqh>

struct ApexTrade
  {
   long              positionId;
   datetime          openTime;
   datetime          closeTime;
   double            net;        // profit + swap + commission, all deals
   double            volume;
   int               dir;        // +1 long, -1 short
  };

struct ApexMetrics
  {
   int               trades;
   double            netProfit;
   double            grossProfit;
   double            grossLoss;
   double            profitFactor;
   double            expectancy;
   double            winRate;
   double            avgWin;
   double            avgLoss;
   double            payoff;              // avgWin / |avgLoss|
   double            largestLoss;
   double            sharpeDaily;         // annualised
   double            sortinoDaily;        // annualised
   double            maxDdClosedPct;      // on the closed-trade equity curve
   double            maxDdMoney;
   double            maxDdEquityPct;      // intra-trade, from TesterStatistics
   int               worstLossStreak;
   double            worstStreakMoney;
   int               worstWinStreak;
   double            cagr;
   double            ulcerIndex;
   double            recoveryFactor;
   double            initialDeposit;
   double            finalEquity;
   double            yearsSpan;
   int               tradingDays;
   double            avgTradesPerWeek;
  };

class CApexStats
  {
private:
   ApexTrade         m_tr[];
   ApexMetrics       m_m;

   int               FindPos(const long pid)
     {
      for(int i=ArraySize(m_tr)-1;i>=0;i--)
         if(m_tr[i].positionId==pid) return i;
      return -1;
     }

   static void       SortByCloseTime(ApexTrade &a[])
     {
      int n=ArraySize(a);
      for(int i=1;i<n;i++)
        {
         ApexTrade key=a[i];
         int j=i-1;
         while(j>=0 && a[j].closeTime>key.closeTime) { a[j+1]=a[j]; j--; }
         a[j+1]=key;
        }
     }

   static double     Mean(const double &v[],const int n)
     {
      if(n<=0) return 0.0;
      double s=0.0; for(int i=0;i<n;i++) s+=v[i];
      return s/n;
     }

   static double     StdDev(const double &v[],const int n,const double mean)
     {
      if(n<2) return 0.0;
      double s=0.0;
      for(int i=0;i<n;i++) { double d=v[i]-mean; s+=d*d; }
      return MathSqrt(s/(n-1));
     }

   // Downside deviation about a minimum acceptable return of zero.
   static double     DownsideDev(const double &v[],const int n)
     {
      if(n<2) return 0.0;
      double s=0.0; int c=0;
      for(int i=0;i<n;i++) if(v[i]<0.0) { s+=v[i]*v[i]; c++; }
      if(c==0) return 0.0;
      return MathSqrt(s/n);            // divide by n, not c (Sortino convention)
     }

public:
                     CApexStats(void) { ZeroMemory(m_m); }

   ApexMetrics       Metrics(void) const { return m_m; }
   int               TradeCount(void) const { return ArraySize(m_tr); }

   //================================================================//
   //  Build the closed-trade list from the deal history.               //
   //  Deals are grouped by POSITION_ID so partial closes collapse into  //
   //  a single trade record, and entry-side commission is included.     //
   //================================================================//
   bool              Collect(const long magic)
     {
      ArrayResize(m_tr,0);
      if(!HistorySelect(0,TimeCurrent()+APEX_SECONDS_PER_DAY))
        { ApexLog(LOG_ERROR,"Stats: HistorySelect failed"); return false; }

      int total=HistoryDealsTotal();
      for(int i=0;i<total;i++)
        {
         ulong t=HistoryDealGetTicket(i);
         if(t==0) continue;
         if(magic!=0 && (long)HistoryDealGetInteger(t,DEAL_MAGIC)!=magic) continue;
         if(HistoryDealGetString(t,DEAL_SYMBOL)!=_Symbol) continue;

         long entry=HistoryDealGetInteger(t,DEAL_ENTRY);
         if(entry==DEAL_ENTRY_STATE) continue;              // balance/credit records

         long pid=HistoryDealGetInteger(t,DEAL_POSITION_ID);
         if(pid==0) continue;

         double money=HistoryDealGetDouble(t,DEAL_PROFIT)
                     +HistoryDealGetDouble(t,DEAL_SWAP)
                     +HistoryDealGetDouble(t,DEAL_COMMISSION);
         datetime dt=(datetime)HistoryDealGetInteger(t,DEAL_TIME);
         long dtype=HistoryDealGetInteger(t,DEAL_TYPE);

         int idx=FindPos(pid);
         if(idx<0)
           {
            int n=ArraySize(m_tr);
            ArrayResize(m_tr,n+1);
            m_tr[n].positionId=pid;
            m_tr[n].openTime=dt;
            m_tr[n].closeTime=dt;
            m_tr[n].net=money;
            m_tr[n].volume=HistoryDealGetDouble(t,DEAL_VOLUME);
            m_tr[n].dir=(dtype==DEAL_TYPE_BUY?1:-1);
           }
         else
           {
            m_tr[idx].net+=money;
            if(dt>m_tr[idx].closeTime) m_tr[idx].closeTime=dt;
            if(dt<m_tr[idx].openTime)  m_tr[idx].openTime=dt;
           }
        }

      // Discard still-open positions: a position whose deals do not net to a
      // closed state would distort the metrics.
      for(int i=ArraySize(m_tr)-1;i>=0;i--)
        {
         if(PositionSelectByTicket((ulong)m_tr[i].positionId))
           {
            int n=ArraySize(m_tr);
            for(int k=i;k<n-1;k++) m_tr[k]=m_tr[k+1];
            ArrayResize(m_tr,n-1);
           }
        }

      SortByCloseTime(m_tr);
      return (ArraySize(m_tr)>0);
     }

   //================================================================//
   //  Compute every metric.                                           //
   //================================================================//
   void              Compute(void)
     {
      ZeroMemory(m_m);
      int n=ArraySize(m_tr);
      m_m.trades=n;
      if(n==0) return;

      bool inTester=(bool)MQLInfoInteger(MQL_TESTER);
      m_m.initialDeposit=(inTester ? TesterStatistics(STAT_INITIAL_DEPOSIT)
                                   : AccountInfoDouble(ACCOUNT_BALANCE));
      if(m_m.initialDeposit<=0.0) m_m.initialDeposit=10000.0;

      //--- basic aggregates
      int wins=0, losses=0;
      double sumWin=0.0, sumLoss=0.0;
      m_m.largestLoss=0.0;
      for(int i=0;i<n;i++)
        {
         double p=m_tr[i].net;
         m_m.netProfit+=p;
         if(p>=0.0) { wins++; sumWin+=p; m_m.grossProfit+=p; }
         else       { losses++; sumLoss+=p; m_m.grossLoss+=p; if(p<m_m.largestLoss) m_m.largestLoss=p; }
        }
      m_m.winRate=100.0*(double)wins/(double)n;
      m_m.avgWin =(wins>0   ? sumWin/wins    : 0.0);
      m_m.avgLoss=(losses>0 ? sumLoss/losses : 0.0);
      m_m.payoff =(MathAbs(m_m.avgLoss)>0.0 ? m_m.avgWin/MathAbs(m_m.avgLoss) : 0.0);
      m_m.expectancy=m_m.netProfit/n;
      m_m.profitFactor=(MathAbs(m_m.grossLoss)>1e-9
                        ? m_m.grossProfit/MathAbs(m_m.grossLoss) : 0.0);
      m_m.finalEquity=m_m.initialDeposit+m_m.netProfit;

      //--- closed-trade equity curve: drawdown, Ulcer index
      double eq=m_m.initialDeposit, peak=m_m.initialDeposit;
      double sumSqDd=0.0;
      for(int i=0;i<n;i++)
        {
         eq+=m_tr[i].net;
         if(eq>peak) peak=eq;
         double ddMoney=peak-eq;
         double ddPct=(peak>0.0 ? 100.0*ddMoney/peak : 0.0);
         if(ddMoney>m_m.maxDdMoney)    m_m.maxDdMoney=ddMoney;
         if(ddPct>m_m.maxDdClosedPct)  m_m.maxDdClosedPct=ddPct;
         sumSqDd+=ddPct*ddPct;
        }
      m_m.ulcerIndex=MathSqrt(sumSqDd/n);
      m_m.recoveryFactor=(m_m.maxDdMoney>0.0 ? m_m.netProfit/m_m.maxDdMoney : 0.0);
      if(inTester)
        {
         double ddRel=TesterStatistics(STAT_EQUITY_DDREL_PERCENT);
         m_m.maxDdEquityPct=ddRel;
        }

      //--- streaks
      int curL=0, curW=0;
      double curLMoney=0.0;
      for(int i=0;i<n;i++)
        {
         if(m_tr[i].net<0.0)
           {
            curL++; curLMoney+=m_tr[i].net; curW=0;
            if(curL>m_m.worstLossStreak) m_m.worstLossStreak=curL;
            if(curLMoney<m_m.worstStreakMoney) m_m.worstStreakMoney=curLMoney;
           }
         else
           {
            curW++; curL=0; curLMoney=0.0;
            if(curW>m_m.worstWinStreak) m_m.worstWinStreak=curW;
           }
        }

      //--- daily returns -> Sharpe / Sortino
      // Bucket trade P/L into calendar days, then compute the daily return
      // against the equity at the START of that day. Days with no closed
      // trades are included as zero-return days: excluding them inflates
      // Sharpe by shrinking the denominator.
      datetime first=m_tr[0].closeTime;
      datetime last =m_tr[n-1].closeTime;
      int spanDays=(int)((last-first)/APEX_SECONDS_PER_DAY)+1;
      if(spanDays<1) spanDays=1;
      m_m.yearsSpan=(double)spanDays/365.25;

      double dayPnl[]; ArrayResize(dayPnl,spanDays); ArrayInitialize(dayPnl,0.0);
      datetime dayZero=first-(first%APEX_SECONDS_PER_DAY);
      for(int i=0;i<n;i++)
        {
         int d=(int)((m_tr[i].closeTime-dayZero)/APEX_SECONDS_PER_DAY);
         if(d<0) d=0;
         if(d>=spanDays) d=spanDays-1;
         dayPnl[d]+=m_tr[i].net;
        }

      // Convert to returns, skipping weekends (no market days) to avoid
      // diluting the series with structural zeros.
      double rets[]; ArrayResize(rets,spanDays);
      int rn=0, tradingDays=0;
      double running=m_m.initialDeposit;
      for(int d=0;d<spanDays;d++)
        {
         datetime dd=dayZero+(datetime)d*APEX_SECONDS_PER_DAY;
         MqlDateTime st; TimeToStruct(dd,st);
         if(st.day_of_week==0 || st.day_of_week==6) { running+=dayPnl[d]; continue; }
         double r=(running>0.0 ? dayPnl[d]/running : 0.0);
         rets[rn++]=r;
         running+=dayPnl[d];
         if(MathAbs(dayPnl[d])>1e-9) tradingDays++;
        }
      m_m.tradingDays=tradingDays;
      m_m.avgTradesPerWeek=(spanDays>0 ? (double)n/((double)spanDays/7.0) : 0.0);

      if(rn>=10)
        {
         double mu=Mean(rets,rn);
         double sd=StdDev(rets,rn,mu);
         double dsd=DownsideDev(rets,rn);
         double ann=MathSqrt(252.0);
         m_m.sharpeDaily =(sd >1e-12 ? mu/sd *ann : 0.0);
         m_m.sortinoDaily=(dsd>1e-12 ? mu/dsd*ann : 0.0);
        }

      //--- CAGR
      if(m_m.yearsSpan>0.05 && m_m.initialDeposit>0.0 && m_m.finalEquity>0.0)
         m_m.cagr=100.0*(MathPow(m_m.finalEquity/m_m.initialDeposit,1.0/m_m.yearsSpan)-1.0);
     }

   //================================================================//
   string            Report(void)
     {
      string s="\n=============== APEX RUN METRICS ===============\n";
      s+=StringFormat(" tag                 : %s\n",InpRunTag);
      s+=StringFormat(" symbol / period     : %s %s\n",_Symbol,EnumToString((ENUM_TIMEFRAMES)Period()));
      s+=StringFormat(" trades              : %d   (%.2f / week)\n",m_m.trades,m_m.avgTradesPerWeek);
      s+=StringFormat(" span                : %.2f years, %d active days\n",m_m.yearsSpan,m_m.tradingDays);
      s+=StringFormat(" net profit          : %.2f  (CAGR %.2f%%)\n",m_m.netProfit,m_m.cagr);
      s+=StringFormat(" profit factor       : %.3f\n",m_m.profitFactor);
      s+=StringFormat(" expectancy / trade  : %.2f\n",m_m.expectancy);
      s+=StringFormat(" win rate            : %.2f%%  (payoff %.2f)\n",m_m.winRate,m_m.payoff);
      s+=StringFormat(" avg win / avg loss  : %.2f / %.2f\n",m_m.avgWin,m_m.avgLoss);
      s+=StringFormat(" largest single loss  : %.2f\n",m_m.largestLoss);
      s+="------------------ RISK ------------------------\n";
      s+=StringFormat(" max DD (closed eq)  : %.2f%%  (%.2f money)\n",m_m.maxDdClosedPct,m_m.maxDdMoney);
      s+=StringFormat(" max DD (intra-trade): %.2f%%\n",m_m.maxDdEquityPct);
      s+=StringFormat(" worst losing streak : %d trades, %.2f money\n",
                      m_m.worstLossStreak,m_m.worstStreakMoney);
      s+=StringFormat(" best winning streak : %d trades\n",m_m.worstWinStreak);
      s+=StringFormat(" Sharpe (daily, ann) : %.3f\n",m_m.sharpeDaily);
      s+=StringFormat(" Sortino (daily, ann): %.3f\n",m_m.sortinoDaily);
      s+=StringFormat(" Ulcer index         : %.3f\n",m_m.ulcerIndex);
      s+=StringFormat(" recovery factor     : %.3f\n",m_m.recoveryFactor);
      s+="===============================================\n";
      return s;
     }

   //================================================================//
   //  Append one row per run to a Common-folder CSV.                   //
   //================================================================//
   bool              WriteCsv(void)
     {
      // See WriteTradeCsv: never write from an agent during optimization.
      // Optimization passes are captured via frames instead (Optimizer.mqh).
      if(MQLInfoInteger(MQL_OPTIMIZATION) || MQLInfoInteger(MQL_FORWARD)) return false;

      string file=APEX_COMMON_DIR+"\\wfa_results.csv";
      bool exists=FileIsExist(file,FILE_COMMON);
      int h=FileOpen(file,FILE_READ|FILE_WRITE|FILE_CSV|FILE_COMMON|FILE_ANSI,',');
      if(h==INVALID_HANDLE)
        { ApexLog(LOG_ERROR,StringFormat("Stats: cannot open %s (err %d)",file,GetLastError())); return false; }
      FileSeek(h,0,SEEK_END);
      if(!exists || FileSize(h)==0)
         FileWrite(h,"tag","symbol","timeframe","from","to","trades","net_profit","cagr_pct",
                   "profit_factor","expectancy","win_rate_pct","payoff","largest_loss",
                   "max_dd_closed_pct","max_dd_equity_pct","worst_loss_streak","worst_streak_money",
                   "sharpe_ann","sortino_ann","ulcer","recovery_factor","trades_per_week",
                   "risk_pct","tp_r","adx_min","atr_pct_floor","atr_pct_ceiling","session_mode");

      datetime from=(ArraySize(m_tr)>0?m_tr[0].closeTime:0);
      datetime to  =(ArraySize(m_tr)>0?m_tr[ArraySize(m_tr)-1].closeTime:0);

      FileWrite(h,
                (InpRunTag==""?"untagged":InpRunTag),
                _Symbol,
                EnumToString((ENUM_TIMEFRAMES)Period()),
                TimeToString(from,TIME_DATE),
                TimeToString(to,TIME_DATE),
                IntegerToString(m_m.trades),
                DoubleToString(m_m.netProfit,2),
                DoubleToString(m_m.cagr,3),
                DoubleToString(m_m.profitFactor,4),
                DoubleToString(m_m.expectancy,3),
                DoubleToString(m_m.winRate,2),
                DoubleToString(m_m.payoff,3),
                DoubleToString(m_m.largestLoss,2),
                DoubleToString(m_m.maxDdClosedPct,3),
                DoubleToString(m_m.maxDdEquityPct,3),
                IntegerToString(m_m.worstLossStreak),
                DoubleToString(m_m.worstStreakMoney,2),
                DoubleToString(m_m.sharpeDaily,4),
                DoubleToString(m_m.sortinoDaily,4),
                DoubleToString(m_m.ulcerIndex,4),
                DoubleToString(m_m.recoveryFactor,4),
                DoubleToString(m_m.avgTradesPerWeek,3),
                DoubleToString(InpRiskPercent,3),
                DoubleToString(InpTpR,3),
                DoubleToString(InpAdxMin,2),
                DoubleToString(InpAtrPctFloor,2),
                DoubleToString(InpAtrPctCeiling,2),
                IntegerToString((int)InpSessionMode));
      FileClose(h);
      return true;
     }

   //================================================================//
   //  MONTHLY RETURN SERIES                                           //
   //  Required by the overfitting diagnostics: PBO/CSCV needs a        //
   //  returns matrix (periods x configurations), and the Deflated      //
   //  Sharpe Ratio needs the skew and kurtosis of the return series.   //
   //  Monthly is the right granularity - daily is mostly structural    //
   //  zeros for a 2-4 trades/week strategy, which distorts both.       //
   //================================================================//
   int               MonthlyReturns(double &out[])
     {
      ArrayResize(out,0);
      int n=ArraySize(m_tr);
      if(n==0) return 0;

      MqlDateTime f,l;
      TimeToStruct(m_tr[0].closeTime,f);
      TimeToStruct(m_tr[n-1].closeTime,l);
      int firstKey=f.year*12+(f.mon-1);
      int lastKey =l.year*12+(l.mon-1);
      int months=lastKey-firstKey+1;
      if(months<1) return 0;
      if(months>600) months=600;

      double pnl[];
      ArrayResize(pnl,months);
      ArrayInitialize(pnl,0.0);
      for(int i=0;i<n;i++)
        {
         MqlDateTime d;
         TimeToStruct(m_tr[i].closeTime,d);
         int k=(d.year*12+(d.mon-1))-firstKey;
         if(k<0) k=0;
         if(k>=months) k=months-1;
         pnl[k]+=m_tr[i].net;
        }

      double dep=m_m.initialDeposit;
      if(dep<=0.0) dep=10000.0;
      ArrayResize(out,months);
      double running=dep;
      for(int k=0;k<months;k++)
        {
         out[k]=(running>0.0 ? pnl[k]/running : 0.0);
         running+=pnl[k];
         if(running<=0.0) running=1.0;   // guard: a blown account ends the series
        }
      return months;
     }

   //--- per-trade dump, for the Python Monte-Carlo / bootstrap tooling
   bool              WriteTradeCsv(void)
     {
      // Agent-side file IO is unsafe during optimization: concurrent local
      // agents interleave writes, and MQL5 Cloud agents are forbidden from
      // writing to disk. Single-pass tests are fine.
      if(MQLInfoInteger(MQL_OPTIMIZATION) || MQLInfoInteger(MQL_FORWARD)) return false;
      string tag=(InpRunTag==""?"untagged":InpRunTag);
      string file=StringFormat("%s\\trades_%s_%s.csv",APEX_COMMON_DIR,_Symbol,tag);
      int h=FileOpen(file,FILE_WRITE|FILE_CSV|FILE_COMMON|FILE_ANSI,',');
      if(h==INVALID_HANDLE) return false;
      FileWrite(h,"position_id","open_time","close_time","dir","volume","net");
      for(int i=0;i<ArraySize(m_tr);i++)
         FileWrite(h,(string)m_tr[i].positionId,
                   TimeToString(m_tr[i].openTime,TIME_DATE|TIME_SECONDS),
                   TimeToString(m_tr[i].closeTime,TIME_DATE|TIME_SECONDS),
                   IntegerToString(m_tr[i].dir),
                   DoubleToString(m_tr[i].volume,2),
                   DoubleToString(m_tr[i].net,2));
      FileClose(h);
      return true;
     }

   //================================================================//
   //  Custom optimisation criterion.                                   //
   //  Optimising on net profit is the single fastest way to curve-fit.  //
   //  This objective:                                                   //
   //    * uses Sortino (risk-adjusted, tolerant of upside skew)         //
   //    * requires statistical mass (sqrt of trade count, capped)        //
   //    * hard-zeroes any run breaching the drawdown budget             //
   //    * penalises pathological win rates (>85% usually means the       //
   //      stop is absurdly wide relative to the target)                 //
   //================================================================//
   double            CustomCriterion(void)
     {
      if(m_m.trades<=0) return 0.0;
      double dd=MathMax(m_m.maxDdEquityPct,m_m.maxDdClosedPct);
      if(dd>=InpTesterMaxDdPct) return 0.0;
      if(m_m.netProfit<=0.0)    return 0.0;

      double mass=MathSqrt(MathMin((double)m_m.trades,500.0)/100.0);
      if(m_m.trades<InpTesterMinTrades)
         mass*=(double)m_m.trades/InpTesterMinTrades;   // linear penalty below the floor

      double ddPenalty=1.0-(dd/InpTesterMaxDdPct);
      double skewPenalty=(m_m.winRate>85.0 ? 0.5 : 1.0);
      double core=MathMax(m_m.sortinoDaily,0.0);

      return core*mass*ddPenalty*skewPenalty;
     }
  };

#endif // APEX_STATS_MQH
//+------------------------------------------------------------------+
