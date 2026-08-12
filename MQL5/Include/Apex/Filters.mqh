//+------------------------------------------------------------------+
//|                                                      Filters.mqh |
//|   Edge #1 (trend/momentum regime) + Edge #2 (volatility regime)   |
//|   + tradeability gates (spread, shock bars, news blackout).       |
//+------------------------------------------------------------------+
//| NON-REPAINTING CONTRACT
//| -----------------------
//| Every value read here comes from index >= 1, i.e. CLOSED bars only.
//| The forming bar (index 0) is never used for a decision. This is the
//| difference between a backtest you can trust and one you cannot: any
//| filter that reads bar 0 will "know" the bar's outcome in the tester
//| while it cannot know it live.
//+------------------------------------------------------------------+
#ifndef APEX_FILTERS_MQH
#define APEX_FILTERS_MQH

#include <Apex/Config.mqh>
#include <Apex/Log.mqh>

class CApexFilters
  {
private:
   //--- indicator handles
   int               m_hAtr, m_hAtrSlow, m_hEmaFast, m_hEmaSlow, m_hAdx;
   int               m_hHtfEma, m_hHtfAdx, m_hHtfAtr;

   //--- rolling spread statistics
   double            m_spreadRing[];
   int               m_spreadIdx;
   int               m_spreadFilled;
   double            m_spreadMedianCache;
   datetime          m_spreadMedianStamp;

   //--- realised slippage tracking
   double            m_slipSum;
   int               m_slipCount;

   //--- shock-bar cool-down
   int               m_shockBarsLeft;
   datetime          m_lastShockCheckBar;

   //--- calendar blackout cache (server-time domain)
   datetime          m_calCacheDay;
   datetime          m_calFrom[];
   datetime          m_calTo[];
   string            m_calName[];
   int               m_calCount;
   bool              m_calAvailable;

   double            m_point;

   static double     Median(double &src[],const int n)
     {
      if(n<=0) return 0.0;
      double tmp[]; ArrayResize(tmp,n);
      for(int i=0;i<n;i++) tmp[i]=src[i];
      ArraySort(tmp);
      if(n%2==1) return tmp[n/2];
      return 0.5*(tmp[n/2-1]+tmp[n/2]);
     }

   // Ordinary-least-squares slope of y over equally spaced x=0..n-1.
   static double     OlsSlope(const double &y[],const int n)
     {
      if(n<3) return 0.0;
      double xbar=(n-1)/2.0, ybar=0.0;
      for(int i=0;i<n;i++) ybar+=y[i];
      ybar/=n;
      double num=0.0, den=0.0;
      for(int i=0;i<n;i++)
        {
         double dx=i-xbar;
         num+=dx*(y[i]-ybar);
         den+=dx*dx;
        }
      if(den<=0.0) return 0.0;
      return num/den;
     }

public:
                     CApexFilters(void): m_hAtr(INVALID_HANDLE),m_hAtrSlow(INVALID_HANDLE),
                                         m_hEmaFast(INVALID_HANDLE),m_hEmaSlow(INVALID_HANDLE),
                                         m_hAdx(INVALID_HANDLE),m_hHtfEma(INVALID_HANDLE),
                                         m_hHtfAdx(INVALID_HANDLE),m_hHtfAtr(INVALID_HANDLE),
                                         m_spreadIdx(0),m_spreadFilled(0),m_spreadMedianCache(0),
                                         m_spreadMedianStamp(0),m_slipSum(0),m_slipCount(0),
                                         m_shockBarsLeft(0),m_lastShockCheckBar(0),
                                         m_calCacheDay(0),m_calCount(0),m_calAvailable(false),
                                         m_point(0) {}

                    ~CApexFilters(void) { Release(); }

   void              Release(void)
     {
      if(m_hAtr    !=INVALID_HANDLE) IndicatorRelease(m_hAtr);
      if(m_hAtrSlow!=INVALID_HANDLE) IndicatorRelease(m_hAtrSlow);
      if(m_hEmaFast!=INVALID_HANDLE) IndicatorRelease(m_hEmaFast);
      if(m_hEmaSlow!=INVALID_HANDLE) IndicatorRelease(m_hEmaSlow);
      if(m_hAdx    !=INVALID_HANDLE) IndicatorRelease(m_hAdx);
      if(m_hHtfEma !=INVALID_HANDLE) IndicatorRelease(m_hHtfEma);
      if(m_hHtfAdx !=INVALID_HANDLE) IndicatorRelease(m_hHtfAdx);
      if(m_hHtfAtr !=INVALID_HANDLE) IndicatorRelease(m_hHtfAtr);
     }

   //================================================================//
   bool              Init(void)
     {
      m_point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
      if(m_point<=0.0) { ApexLog(LOG_ERROR,"Filters: SYMBOL_POINT is zero"); return false; }

      m_hAtr     = iATR(_Symbol,PERIOD_CURRENT,InpAtrPeriod);
      m_hAtrSlow = iATR(_Symbol,PERIOD_CURRENT,InpAtrSlowPeriod);
      m_hEmaFast = iMA (_Symbol,PERIOD_CURRENT,InpEmaFast,0,MODE_EMA,PRICE_CLOSE);
      m_hEmaSlow = iMA (_Symbol,PERIOD_CURRENT,InpEmaSlow,0,MODE_EMA,PRICE_CLOSE);
      m_hAdx     = iADX(_Symbol,PERIOD_CURRENT,InpAdxPeriod);
      m_hHtfEma  = iMA (_Symbol,InpHtf,InpHtfEmaPeriod,0,MODE_EMA,PRICE_CLOSE);
      m_hHtfAdx  = iADX(_Symbol,InpHtf,InpHtfAdxPeriod);
      m_hHtfAtr  = iATR(_Symbol,InpHtf,InpAtrPeriod);

      if(m_hAtr==INVALID_HANDLE || m_hAtrSlow==INVALID_HANDLE || m_hEmaFast==INVALID_HANDLE ||
         m_hEmaSlow==INVALID_HANDLE || m_hAdx==INVALID_HANDLE || m_hHtfEma==INVALID_HANDLE ||
         m_hHtfAdx==INVALID_HANDLE || m_hHtfAtr==INVALID_HANDLE)
        { ApexLog(LOG_ERROR,"Filters: indicator handle creation failed"); return false; }

      ArrayResize(m_spreadRing,MathMax(30,InpSpreadSampleSize));
      ArrayInitialize(m_spreadRing,0.0);

      // Probe calendar availability once. In the tester this can be empty even
      // on supported builds if the terminal has never synchronised the base.
      if(InpUseCalendar)
        {
         MqlCalendarValue probe[];
         int got=CalendarValueHistory(probe,TimeCurrent()-30*APEX_SECONDS_PER_DAY,TimeCurrent());
         m_calAvailable=(got>0);
         if(!m_calAvailable)
            ApexLog(LOG_WARN,"Filters: economic calendar unavailable (got 0 records). "
                             "News blackout will be INACTIVE - rely on the volatility shock guard.");
        }
      return true;
     }

   //================================================================//
   //  Called on every tick: maintain the rolling spread distribution.  //
   //================================================================//
   void              SampleSpread(void)
     {
      MqlTick t;
      if(!SymbolInfoTick(_Symbol,t)) return;
      if(t.ask<=0.0 || t.bid<=0.0) return;
      double sp=(t.ask-t.bid)/m_point;
      if(sp<0.0) return;
      int cap=ArraySize(m_spreadRing);
      m_spreadRing[m_spreadIdx]=sp;
      m_spreadIdx=(m_spreadIdx+1)%cap;
      if(m_spreadFilled<cap) m_spreadFilled++;
     }

   double            CurrentSpreadPoints(void)
     {
      MqlTick t;
      if(!SymbolInfoTick(_Symbol,t)) return 1e9;
      return (t.ask-t.bid)/m_point;
     }

   double            MedianSpreadPoints(void)
     {
      if(m_spreadFilled<30) return 0.0;             // not enough data -> disable the ratio test
      // recompute at most once per minute: ArraySort on 600 elements per tick is wasteful
      if(TimeCurrent()-m_spreadMedianStamp<60 && m_spreadMedianCache>0.0)
         return m_spreadMedianCache;
      double tmp[]; ArrayResize(tmp,m_spreadFilled);
      for(int i=0;i<m_spreadFilled;i++) tmp[i]=m_spreadRing[i];
      m_spreadMedianCache=Median(tmp,m_spreadFilled);
      m_spreadMedianStamp=TimeCurrent();
      return m_spreadMedianCache;
     }

   //================================================================//
   //  RULE 3d: spread / execution-quality gate                        //
   //================================================================//
   bool              SpreadOk(const double atr,string &reason)
     {
      double sp=CurrentSpreadPoints();

      if(sp<=0.0)
        { reason="spread_invalid"; return false; }

      if(InpMaxSpreadPoints>0.0 && sp>InpMaxSpreadPoints)
        { reason="spread_abs"; return false; }

      double med=MedianSpreadPoints();
      if(med>0.0 && InpSpreadMedianMult>0.0 && sp>med*InpSpreadMedianMult)
        { reason="spread_vs_median"; return false; }

      if(InpSpreadAtrPct>0.0 && atr>0.0)
        {
         double atrPts=atr/m_point;
         if(sp>atrPts*InpSpreadAtrPct/100.0)
           { reason="spread_vs_atr"; return false; }
        }

      if(InpMaxAvgSlippagePoints>0.0 && m_slipCount>=20)
        {
         double avg=m_slipSum/m_slipCount;
         if(avg>InpMaxAvgSlippagePoints)
           { reason="slippage_degraded"; return false; }
        }
      return true;
     }

   void              RecordSlippage(const double points)
     { m_slipSum+=MathAbs(points); m_slipCount++; }

   double            AvgSlippage(void) const
     { return (m_slipCount>0 ? m_slipSum/m_slipCount : 0.0); }

   //================================================================//
   //  Snapshot builder - one read of everything, on a closed bar.      //
   //================================================================//
   bool              Refresh(ApexMarketSnapshot &s)
     {
      s.valid=false;
      s.barTime=iTime(_Symbol,PERIOD_CURRENT,1);

      double atrBuf[], atrSlowBuf[], emaFBuf[], emaSBuf[];
      double adxBuf[], diPBuf[], diMBuf[];
      double htfEmaBuf[], htfAdxBuf[], htfAtrBuf[];

      int need=(int)MathMax(InpAtrPctLookback+2,InpAtrSlowPeriod+2);

      if(CopyBuffer(m_hAtr,0,1,need,atrBuf)<need)              { return false; }
      if(CopyBuffer(m_hAtrSlow,0,1,2,atrSlowBuf)<2)            { return false; }
      if(CopyBuffer(m_hEmaFast,0,1,3,emaFBuf)<3)               { return false; }
      if(CopyBuffer(m_hEmaSlow,0,1,3,emaSBuf)<3)               { return false; }
      if(CopyBuffer(m_hAdx,0,1,3,adxBuf)<3)                    { return false; }
      if(CopyBuffer(m_hAdx,1,1,2,diPBuf)<2)                    { return false; }
      if(CopyBuffer(m_hAdx,2,1,2,diMBuf)<2)                    { return false; }

      int htfNeed=InpHtfSlopeBars+2;
      if(CopyBuffer(m_hHtfEma,0,1,htfNeed,htfEmaBuf)<htfNeed)  { return false; }
      if(CopyBuffer(m_hHtfAdx,0,1,2,htfAdxBuf)<2)              { return false; }
      if(CopyBuffer(m_hHtfAtr,0,1,2,htfAtrBuf)<2)              { return false; }

      // CopyBuffer with a positive start index returns oldest-first by default;
      // index 0 of the array is therefore the OLDEST element. Normalise to
      // "series" orientation (0 = most recent closed bar) for clarity.
      ArraySetAsSeries(atrBuf,true);
      ArraySetAsSeries(atrSlowBuf,true);
      ArraySetAsSeries(emaFBuf,true);
      ArraySetAsSeries(emaSBuf,true);
      ArraySetAsSeries(adxBuf,true);
      ArraySetAsSeries(diPBuf,true);
      ArraySetAsSeries(diMBuf,true);
      ArraySetAsSeries(htfAdxBuf,true);
      ArraySetAsSeries(htfAtrBuf,true);

      s.atr     = atrBuf[0];
      s.atrSlow = atrSlowBuf[0];
      s.emaFast = emaFBuf[0];
      s.emaSlow = emaSBuf[0];
      s.adx     = adxBuf[0];
      s.adxPrev = adxBuf[1];
      s.diPlus  = diPBuf[0];
      s.diMinus = diMBuf[0];
      s.htfAdx  = htfAdxBuf[0];
      s.htfAtr  = htfAtrBuf[0];

      if(s.atr<=0.0 || s.atrSlow<=0.0 || s.htfAtr<=0.0) return false;
      s.atrRatio=s.atr/s.atrSlow;

      //--- ATR percentile rank over the lookback window
      int lb=(int)MathMin(InpAtrPctLookback,ArraySize(atrBuf));
      int below=0, counted=0;
      for(int i=0;i<lb;i++)
        {
         if(atrBuf[i]<=0.0) continue;
         counted++;
         if(atrBuf[i]<=s.atr) below++;
        }
      s.atrPercentile=(counted>0 ? 100.0*(double)below/(double)counted : 50.0);

      //--- HTF EMA slope via OLS, chronological order, normalised by HTF ATR
      double chrono[]; ArrayResize(chrono,InpHtfSlopeBars);
      // htfEmaBuf is oldest-first as returned; take the last InpHtfSlopeBars
      int have=ArraySize(htfEmaBuf);
      for(int i=0;i<InpHtfSlopeBars;i++)
         chrono[i]=htfEmaBuf[have-InpHtfSlopeBars+i];
      double slope=OlsSlope(chrono,InpHtfSlopeBars);
      s.htfSlopeAtr=slope/s.htfAtr;
      s.htfEma=chrono[InpHtfSlopeBars-1];
      s.htfClose=iClose(_Symbol,InpHtf,1);

      if(!MathIsValidNumber(s.atr) || !MathIsValidNumber(s.htfSlopeAtr)) return false;

      s.valid=true;
      return true;
     }

   //================================================================//
   //  RULE 1: trend / momentum regime. Returns +1 long, -1 short, 0. //
   //================================================================//
   int               TrendDirection(const ApexMarketSnapshot &s,string &reason)
     {
      reason="";

      //--- higher-timeframe bias: direction, strength, and location
      bool htfUp   = (s.htfSlopeAtr >=  InpHtfMinSlopeAtr) && (s.htfClose > s.htfEma);
      bool htfDown = (s.htfSlopeAtr <= -InpHtfMinSlopeAtr) && (s.htfClose < s.htfEma);

      if(!htfUp && !htfDown) { reason="htf_no_bias"; return 0; }
      if(s.htfAdx < InpHtfAdxMin) { reason="htf_adx_weak"; return 0; }

      //--- entry-timeframe alignment
      bool ltfUp   = (s.emaFast > s.emaSlow);
      bool ltfDown = (s.emaFast < s.emaSlow);

      if(s.adx < InpAdxMin) { reason="adx_weak"; return 0; }
      if(InpRequireAdxRising && s.adx <= s.adxPrev) { reason="adx_not_rising"; return 0; }

      if(htfUp && ltfUp)
        {
         if(InpRequireDiAlignment && s.diPlus<=s.diMinus) { reason="di_misaligned"; return 0; }
         return +1;
        }
      if(htfDown && ltfDown)
        {
         if(InpRequireDiAlignment && s.diMinus<=s.diPlus) { reason="di_misaligned"; return 0; }
         return -1;
        }

      reason="htf_ltf_conflict";
      return 0;
     }

   //================================================================//
   //  RULE 2: volatility regime + shock guard                         //
   //================================================================//
   bool              VolatilityOk(const ApexMarketSnapshot &s,string &reason)
     {
      reason="";

      if(InpMinAtrPoints>0.0 && (s.atr/m_point)<InpMinAtrPoints)
        { reason="atr_below_floor"; return false; }

      if(s.atrPercentile < InpAtrPctFloor)
        { reason="vol_too_low"; return false; }

      if(s.atrPercentile > InpAtrPctCeiling)
        { reason="vol_too_high"; return false; }

      if(s.atrRatio < InpAtrRatioMin)
        { reason="vol_contracting"; return false; }

      if(s.atrRatio > InpAtrRatioMax)
        { reason="vol_exploding"; return false; }

      if(m_shockBarsLeft>0)
        { reason="shock_cooldown"; return false; }

      return true;
     }

   // Detect a shock bar on the newly closed bar and arm the cool-down.
   // Called once per new bar, before the gate stack.
   void              UpdateShockGuard(const ApexMarketSnapshot &s)
     {
      datetime bt=s.barTime;
      if(bt==m_lastShockCheckBar) return;
      m_lastShockCheckBar=bt;

      if(m_shockBarsLeft>0) m_shockBarsLeft--;

      if(InpSpikeBarAtrMult<=0.0 || InpSpikeLookbackBars<=0) return;

      int n=InpSpikeLookbackBars;
      double hi[],lo[];
      if(CopyHigh(_Symbol,PERIOD_CURRENT,1,n,hi)<n) return;
      if(CopyLow (_Symbol,PERIOD_CURRENT,1,n,lo)<n) return;

      for(int i=0;i<n;i++)
        {
         double rng=hi[i]-lo[i];
         if(s.atr>0.0 && rng>InpSpikeBarAtrMult*s.atr)
           {
            m_shockBarsLeft=InpSpikeCooldownBars;
            ApexLog(LOG_INFO,StringFormat("Shock bar detected (range %.1f pts = %.2f x ATR). "
                                          "Standing down %d bars.",rng/m_point,rng/s.atr,
                                          InpSpikeCooldownBars));
            return;
           }
        }
     }

   int               ShockBarsLeft(void) const { return m_shockBarsLeft; }

   //================================================================//
   //  RULE 5: economic-calendar blackout                              //
   //  NOTE ON TIME DOMAIN: MqlCalendarValue.time is compared directly //
   //  against TimeCurrent() (server time). We therefore keep this      //
   //  entire function in the SERVER time domain and never mix it with   //
   //  the UTC domain used by the session filter.                       //
   //================================================================//
   void              RebuildCalendarCache(const datetime serverNow)
     {
      datetime day=serverNow-(serverNow%APEX_SECONDS_PER_DAY);
      if(day==m_calCacheDay) return;
      m_calCacheDay=day;
      m_calCount=0;
      ArrayResize(m_calFrom,0);
      ArrayResize(m_calTo,0);
      ArrayResize(m_calName,0);

      if(!InpUseCalendar || !m_calAvailable) return;

      string cur1="",cur2="";
      if(InpNewsCurrencies=="AUTO")
        {
         cur1=SymbolInfoString(_Symbol,SYMBOL_CURRENCY_BASE);
         cur2=SymbolInfoString(_Symbol,SYMBOL_CURRENCY_PROFIT);
        }

      MqlCalendarValue vals[];
      int got=CalendarValueHistory(vals,day-APEX_SECONDS_PER_DAY,day+2*APEX_SECONDS_PER_DAY);
      if(got<=0) return;

      for(int i=0;i<got;i++)
        {
         MqlCalendarEvent ev;
         if(!CalendarEventById(vals[i].event_id,ev)) continue;

         int imp=0;
         if(ev.importance==CALENDAR_IMPORTANCE_LOW)      imp=1;
         else if(ev.importance==CALENDAR_IMPORTANCE_MODERATE) imp=2;
         else if(ev.importance==CALENDAR_IMPORTANCE_HIGH)     imp=3;
         if(imp<InpCalendarMinImportance) continue;

         if(InpNewsCurrencies=="AUTO")
           {
            if(ev.currency!=cur1 && ev.currency!=cur2) continue;
           }
         else if(InpNewsCurrencies!="" && StringFind(InpNewsCurrencies,ev.currency)<0)
            continue;

         int k=m_calCount;
         ArrayResize(m_calFrom,k+1);
         ArrayResize(m_calTo,k+1);
         ArrayResize(m_calName,k+1);
         m_calFrom[k]=vals[i].time-(datetime)(InpNewsBlockBeforeMin*60);
         m_calTo[k]  =vals[i].time+(datetime)(InpNewsBlockAfterMin*60);
         m_calName[k]=ev.name+" ["+ev.currency+"]";
         m_calCount=k+1;
        }
      ApexLog(LOG_DEBUG,StringFormat("Calendar: %d blackout windows cached for %s",
                                     m_calCount,TimeToString(day,TIME_DATE)));
     }

   bool              NewsOk(const datetime serverNow,string &reason,string &eventName)
     {
      reason=""; eventName="";
      if(!InpUseCalendar || !m_calAvailable) return true;
      RebuildCalendarCache(serverNow);
      for(int i=0;i<m_calCount;i++)
        {
         if(serverNow>=m_calFrom[i] && serverNow<=m_calTo[i])
           { reason="news_blackout"; eventName=m_calName[i]; return false; }
        }
      return true;
     }

   bool              CalendarActive(void) const { return m_calAvailable; }

   //================================================================//
   //  RULE 7a: PULLBACK QUALIFICATION                                 //
   //                                                                   //
   //  We do not enter on breakouts. In a confirmed trend, entering on a  //
   //  pullback into the fast EMA gives a materially tighter stop for the  //
   //  same target, which is what actually moves expectancy - the win rate //
   //  of breakout vs pullback entries is similar, but the R:R is not.     //
   //                                                                     //
   //  Conditions (long):                                                 //
   //    * some bar in the last N closed bars traded down INTO the zone     //
   //      [emaFast - tol*ATR, emaFast + tol*ATR]                          //
   //    * that same bar did NOT close below emaSlow - structureTol*ATR,    //
   //      i.e. the pullback respected trend structure rather than breaking  //
   //      it (this is the filter that rejects "pullbacks" that are         //
   //      actually the first leg of a reversal)                            //
   //================================================================//
   bool              PullbackQualified(const int dir,const ApexMarketSnapshot &s,string &reason)
     {
      reason="";
      int n=(int)MathMax(2,InpPullbackLookback);
      double emaF[],emaS[],hi[],lo[],cl[];
      if(CopyBuffer(m_hEmaFast,0,1,n,emaF)<n) { reason="data_ema_fast"; return false; }
      if(CopyBuffer(m_hEmaSlow,0,1,n,emaS)<n) { reason="data_ema_slow"; return false; }
      if(CopyHigh (_Symbol,PERIOD_CURRENT,1,n,hi)<n) { reason="data_high"; return false; }
      if(CopyLow  (_Symbol,PERIOD_CURRENT,1,n,lo)<n) { reason="data_low";  return false; }
      if(CopyClose(_Symbol,PERIOD_CURRENT,1,n,cl)<n) { reason="data_close";return false; }

      ArraySetAsSeries(emaF,true); ArraySetAsSeries(emaS,true);
      ArraySetAsSeries(hi,true);   ArraySetAsSeries(lo,true);
      ArraySetAsSeries(cl,true);

      double tol=InpPullbackAtrTol*s.atr;
      double stol=InpStructureAtrTol*s.atr;

      for(int i=0;i<n;i++)
        {
         if(dir>0)
           {
            bool touched=(lo[i]<=emaF[i]+tol);
            bool held   =(cl[i]>=emaS[i]-stol);
            if(touched && held) return true;
           }
         else
           {
            bool touched=(hi[i]>=emaF[i]-tol);
            bool held   =(cl[i]<=emaS[i]+stol);
            if(touched && held) return true;
           }
        }
      reason="no_pullback";
      return false;
     }

   //================================================================//
   //  RULE 7b: TRIGGER BAR                                            //
   //  The pullback tells us WHERE, the trigger tells us WHEN. Without a  //
   //  trigger, a pullback entry is just "buy the dip" and will keep       //
   //  averaging into a trend that has actually ended.                     //
   //                                                                      //
   //  Long trigger, all on CLOSED bars:                                    //
   //    close[1] > open[1]        - the resumption bar is directional        //
   //    close[1] > emaFast[1]     - price reclaimed the mean                 //
   //    close[1] > high[2]        - it took out the previous bar's high      //
   //                                (optional; this is the strictest part     //
   //                                 and roughly halves trade frequency)      //
   //================================================================//
   bool              TriggerFired(const int dir,string &reason)
     {
      reason="";
      double emaF[],op[],cl[],hi[],lo[];
      if(CopyBuffer(m_hEmaFast,0,1,3,emaF)<3) { reason="data_ema_fast"; return false; }
      if(CopyOpen (_Symbol,PERIOD_CURRENT,1,3,op)<3) { reason="data_open"; return false; }
      if(CopyClose(_Symbol,PERIOD_CURRENT,1,3,cl)<3) { reason="data_close";return false; }
      if(CopyHigh (_Symbol,PERIOD_CURRENT,1,3,hi)<3) { reason="data_high"; return false; }
      if(CopyLow  (_Symbol,PERIOD_CURRENT,1,3,lo)<3) { reason="data_low";  return false; }

      ArraySetAsSeries(emaF,true); ArraySetAsSeries(op,true);
      ArraySetAsSeries(cl,true);   ArraySetAsSeries(hi,true);
      ArraySetAsSeries(lo,true);

      if(dir>0)
        {
         if(cl[0]<=op[0])                                   { reason="trigger_bar_not_bull"; return false; }
         if(cl[0]<=emaF[0])                                 { reason="close_below_ema";      return false; }
         if(InpRequireBreakPrevHigh && cl[0]<=hi[1])        { reason="no_break_prev_high";   return false; }
         return true;
        }
      else
        {
         if(cl[0]>=op[0])                                   { reason="trigger_bar_not_bear"; return false; }
         if(cl[0]>=emaF[0])                                 { reason="close_above_ema";      return false; }
         if(InpRequireBreakPrevHigh && cl[0]>=lo[1])        { reason="no_break_prev_low";    return false; }
         return true;
        }
     }

   //================================================================//
   //  RULE 8: STOP PLACEMENT                                          //
   //  Anchored to market structure (the swing that would invalidate the //
   //  setup), then FLOORED and CAPPED in ATR units:                     //
   //    * floor  - a stop tighter than 0.8 ATR is inside the noise; it   //
   //               will be hit by random oscillation, not by being wrong //
   //    * cap    - a stop wider than 3 ATR makes the position size so     //
   //               small that costs dominate, and it hides a bad entry     //
   //  If the structural stop exceeds the cap, the setup is REJECTED        //
   //  rather than silently truncated to the cap - truncating would change  //
   //  the trade's logic while keeping its label.                           //
   //================================================================//
   double            SwingStopPrice(const int dir,const double atr,const double refPrice,
                                    string &reason)
     {
      reason="";
      int n=(int)MathMax(2,InpSwingLookback);
      double hi[],lo[];
      if(CopyHigh(_Symbol,PERIOD_CURRENT,1,n,hi)<n) { reason="data_high"; return 0.0; }
      if(CopyLow (_Symbol,PERIOD_CURRENT,1,n,lo)<n) { reason="data_low";  return 0.0; }

      double buf=InpSlBufferAtr*atr;
      double sl=0.0;
      if(dir>0)
        {
         int k=ArrayMinimum(lo,0,n);
         sl=lo[k]-buf;
        }
      else
        {
         int k=ArrayMaximum(hi,0,n);
         sl=hi[k]+buf;
        }

      double dist=MathAbs(refPrice-sl);
      double minD=InpMinSlAtr*atr;
      double maxD=InpMaxSlAtr*atr;

      if(dist<minD)
         sl=(dir>0 ? refPrice-minD : refPrice+minD);
      else if(dist>maxD)
        { reason=StringFormat("stop_too_wide(%.2f ATR)",dist/atr); return 0.0; }

      return sl;
     }
  };

#endif // APEX_FILTERS_MQH
//+------------------------------------------------------------------+
