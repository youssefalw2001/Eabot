//+------------------------------------------------------------------+
//|                                                         Risk.mqh |
//|   Equity-based compounding with hard ceilings, drawdown de-risking |
//|   consecutive-loss cool-down, daily/weekly loss limits.           |
//+------------------------------------------------------------------+
//| THE CENTRAL IDEA
//| ----------------
//| Compounding is only safe if it is bounded on BOTH sides:
//|   * upside bound  - lot ceiling, leverage ceiling, margin ceiling, so a
//|                     growing equity curve cannot escalate into a position
//|                     size the market can gap through;
//|   * downside bound - drawdown tiers that shrink size automatically, a
//|                     daily stop, and a loss-streak cool-down, so a losing
//|                     cluster compounds DOWNWARD slower than it compounds up.
//|
//| Note the asymmetry: size is cut at -5% but only restored at a NEW equity
//| high. That is deliberate. Restoring size on partial recovery is what turns
//| a 10% drawdown into a 40% one, because you re-lever into the same
//| conditions that caused the drawdown.
//+------------------------------------------------------------------+
#ifndef APEX_RISK_MQH
#define APEX_RISK_MQH

#include <Apex/Config.mqh>
#include <Apex/Log.mqh>
#include <Trade/PositionInfo.mqh>

struct ApexRiskState
  {
   double            equityHwm;
   double            dayStartEquity;
   double            weekStartEquity;
   int               dayKey;            // yyyymmdd in server time
   int               weekKey;           // yyyyww
   int               consecLosses;
   int               cooldownStrikes;
   datetime          cooldownUntil;
   bool              dayBlocked;
   bool               weekBlocked;
   bool              haltedByDd;
   int               tradesToday;
   double            realizedToday;
   double            latchedFactor;     // lowest de-risk factor since last HWM
  };

class CApexRisk
  {
private:
   ApexRiskState     m_st;
   string            m_stateFile;
   CPositionInfo     m_pos;
   double            m_point;
   double            m_lotMin, m_lotMax, m_lotStep;
   double            m_contractSize;
   int               m_digitsLot;

   static int        DayKeyOf(const datetime t)
     { MqlDateTime d; TimeToStruct(t,d); return d.year*10000+d.mon*100+d.day; }

   static int        WeekKeyOf(const datetime t)
     {
      MqlDateTime d; TimeToStruct(t,d);
      int doy=d.day_of_year;
      return d.year*100+(doy/7);
     }

   static int        LotDigits(const double step)
     {
      if(step<=0.0) return 2;
      for(int d=0;d<8;d++)
        {
         double scaled=step*MathPow(10,d);
         if(MathAbs(scaled-MathRound(scaled))<1e-9) return d;
        }
      return 2;
     }

public:
                     CApexRisk(void): m_point(0),m_lotMin(0),m_lotMax(0),m_lotStep(0),
                                      m_contractSize(0),m_digitsLot(2)
     {
      ZeroMemory(m_st);
      m_st.latchedFactor=1.0;
     }

   ApexRiskState     State(void) const { return m_st; }

   //================================================================//
   bool              Init(void)
     {
      m_point        = SymbolInfoDouble(_Symbol,SYMBOL_POINT);
      m_lotMin       = SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
      m_lotMax       = SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
      m_lotStep      = SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
      m_contractSize = SymbolInfoDouble(_Symbol,SYMBOL_TRADE_CONTRACT_SIZE);
      m_digitsLot    = LotDigits(m_lotStep);

      if(m_point<=0.0 || m_lotMin<=0.0 || m_lotStep<=0.0)
        { ApexLog(LOG_ERROR,"Risk: invalid symbol volume/point specification"); return false; }

      if(InpRiskPercent>InpMaxRiskPercentHardCap)
         ApexLog(LOG_WARN,StringFormat("Risk: InpRiskPercent %.2f%% exceeds hard cap %.2f%%; "
                                       "clamping to the cap.",InpRiskPercent,InpMaxRiskPercentHardCap));

      m_stateFile=StringFormat("%s\\state_%I64d_%s_%I64d.csv",APEX_COMMON_DIR,
                               AccountInfoInteger(ACCOUNT_LOGIN),_Symbol,InpMagic);

      double eq=AccountInfoDouble(ACCOUNT_EQUITY);
      if(!Load())
        {
         m_st.equityHwm       = eq;
         m_st.dayStartEquity  = eq;
         m_st.weekStartEquity = eq;
         m_st.dayKey          = DayKeyOf(TimeCurrent());
         m_st.weekKey         = WeekKeyOf(TimeCurrent());
         m_st.latchedFactor   = 1.0;
         ApexLog(LOG_INFO,StringFormat("Risk: fresh state, equity HWM initialised to %.2f",eq));
        }
      else
         ApexLog(LOG_INFO,StringFormat("Risk: state restored (HWM %.2f, consecLosses %d, "
                                       "factor %.2fx, cooldownUntil %s)",
                                       m_st.equityHwm,m_st.consecLosses,m_st.latchedFactor,
                                       (m_st.cooldownUntil>0?TimeToString(m_st.cooldownUntil):"none")));
      return true;
     }

   //================================================================//
   //  PERSISTENCE - the state must survive a terminal restart, or a    //
   //  restart becomes a free reset of every protective limit.          //
   //================================================================//
   bool              Save(void)
     {
      if(MQLInfoInteger(MQL_TESTER)) return true;   // no cross-run leakage in tests
      int h=FileOpen(m_stateFile,FILE_WRITE|FILE_CSV|FILE_COMMON|FILE_ANSI,',');
      if(h==INVALID_HANDLE) return false;
      FileWrite(h,"equityHwm",DoubleToString(m_st.equityHwm,2));
      FileWrite(h,"dayStartEquity",DoubleToString(m_st.dayStartEquity,2));
      FileWrite(h,"weekStartEquity",DoubleToString(m_st.weekStartEquity,2));
      FileWrite(h,"dayKey",IntegerToString(m_st.dayKey));
      FileWrite(h,"weekKey",IntegerToString(m_st.weekKey));
      FileWrite(h,"consecLosses",IntegerToString(m_st.consecLosses));
      FileWrite(h,"cooldownStrikes",IntegerToString(m_st.cooldownStrikes));
      FileWrite(h,"cooldownUntil",IntegerToString((int)m_st.cooldownUntil));
      FileWrite(h,"tradesToday",IntegerToString(m_st.tradesToday));
      FileWrite(h,"realizedToday",DoubleToString(m_st.realizedToday,2));
      FileWrite(h,"latchedFactor",DoubleToString(m_st.latchedFactor,4));
      FileWrite(h,"haltedByDd",IntegerToString(m_st.haltedByDd?1:0));
      FileClose(h);
      return true;
     }

   bool              Load(void)
     {
      if(MQLInfoInteger(MQL_TESTER)) return false;
      if(!FileIsExist(m_stateFile,FILE_COMMON)) return false;
      int h=FileOpen(m_stateFile,FILE_READ|FILE_CSV|FILE_COMMON|FILE_ANSI,',');
      if(h==INVALID_HANDLE) return false;
      while(!FileIsEnding(h))
        {
         string k=FileReadString(h);
         if(FileIsEnding(h)) break;
         string v=FileReadString(h);
         if(k=="equityHwm")            m_st.equityHwm=StringToDouble(v);
         else if(k=="dayStartEquity")  m_st.dayStartEquity=StringToDouble(v);
         else if(k=="weekStartEquity") m_st.weekStartEquity=StringToDouble(v);
         else if(k=="dayKey")          m_st.dayKey=(int)StringToInteger(v);
         else if(k=="weekKey")         m_st.weekKey=(int)StringToInteger(v);
         else if(k=="consecLosses")    m_st.consecLosses=(int)StringToInteger(v);
         else if(k=="cooldownStrikes") m_st.cooldownStrikes=(int)StringToInteger(v);
         else if(k=="cooldownUntil")   m_st.cooldownUntil=(datetime)StringToInteger(v);
         else if(k=="tradesToday")     m_st.tradesToday=(int)StringToInteger(v);
         else if(k=="realizedToday")   m_st.realizedToday=StringToDouble(v);
         else if(k=="latchedFactor")   m_st.latchedFactor=StringToDouble(v);
         else if(k=="haltedByDd")      m_st.haltedByDd=(StringToInteger(v)!=0);
        }
      FileClose(h);
      if(m_st.equityHwm<=0.0)   m_st.equityHwm=AccountInfoDouble(ACCOUNT_EQUITY);
      if(m_st.latchedFactor<=0.0) m_st.latchedFactor=1.0;
      return true;
     }

   //================================================================//
   //  PER-TICK BOOKKEEPING                                            //
   //================================================================//
   void              OnTick(const datetime serverNow)
     {
      double eq=AccountInfoDouble(ACCOUNT_EQUITY);

      //--- day / week roll
      int dk=DayKeyOf(serverNow);
      if(dk!=m_st.dayKey)
        {
         m_st.dayKey=dk;
         m_st.dayStartEquity=eq;
         m_st.dayBlocked=false;
         m_st.tradesToday=0;
         m_st.realizedToday=0.0;
         ApexLog(LOG_INFO,StringFormat("New trading day %d, day-start equity %.2f",dk,eq));
         Save();
        }
      int wk=WeekKeyOf(serverNow);
      if(wk!=m_st.weekKey)
        {
         m_st.weekKey=wk;
         m_st.weekStartEquity=eq;
         m_st.weekBlocked=false;
         Save();
        }

      //--- equity high-water mark + de-risk latch release
      if(eq>m_st.equityHwm)
        {
         m_st.equityHwm=eq;
         if(m_st.latchedFactor<1.0)
           {
            ApexLog(LOG_INFO,"New equity high: de-risk factor restored to 1.00x");
            m_st.latchedFactor=1.0;
           }
         if(m_st.haltedByDd)
           {
            ApexLog(LOG_INFO,"New equity high: drawdown halt lifted");
            m_st.haltedByDd=false;
           }
         Save();
        }

      //--- drawdown tiers (latching downward only)
      if(InpUseDdDerisk && m_st.equityHwm>0.0)
        {
         double dd=100.0*(m_st.equityHwm-eq)/m_st.equityHwm;
         double f=1.0;
         if(dd>=InpDdTier2Pct)      f=InpDdTier2Factor;
         else if(dd>=InpDdTier1Pct) f=InpDdTier1Factor;

         if(f<m_st.latchedFactor)
           {
            m_st.latchedFactor=f;
            ApexLog(LOG_WARN,StringFormat("Drawdown %.2f%% from HWM -> position size factor %.2fx "
                                          "(restores only at a new equity high)",dd,f));
            Save();
           }
         if(dd>=InpDdHaltPct && !m_st.haltedByDd)
           {
            m_st.haltedByDd=true;
            ApexLog(LOG_ERROR,StringFormat("DRAWDOWN HALT: %.2f%% from HWM exceeds %.2f%%. "
                                           "No new entries until a new equity high.",dd,InpDdHaltPct));
            Save();
           }
        }

      //--- daily loss limit
      if(InpDailyMaxLossPct>0.0 && !m_st.dayBlocked && m_st.dayStartEquity>0.0)
        {
         double pnl=(InpDailyLimitIncludesFloat ? eq-m_st.dayStartEquity : m_st.realizedToday);
         double lim=-m_st.dayStartEquity*InpDailyMaxLossPct/100.0;
         if(pnl<=lim)
           {
            m_st.dayBlocked=true;
            ApexLog(LOG_ERROR,StringFormat("DAILY LOSS LIMIT hit: %.2f (limit %.2f). "
                                           "New entries disabled for the rest of the day.",pnl,lim));
            Save();
           }
        }

      //--- weekly loss limit
      if(InpWeeklyMaxLossPct>0.0 && !m_st.weekBlocked && m_st.weekStartEquity>0.0)
        {
         double pnl=eq-m_st.weekStartEquity;
         double lim=-m_st.weekStartEquity*InpWeeklyMaxLossPct/100.0;
         if(pnl<=lim)
           {
            m_st.weekBlocked=true;
            ApexLog(LOG_ERROR,StringFormat("WEEKLY LOSS LIMIT hit: %.2f (limit %.2f).",pnl,lim));
            Save();
           }
        }
     }

   bool              DailyLimitBreached(void) const { return m_st.dayBlocked; }
   bool              ShouldFlattenOnDailyLimit(void) const
     { return (m_st.dayBlocked && InpDailyLimitFlattens); }

   //================================================================//
   //  TRADE RESULT FEEDBACK - drives the loss-streak cool-down         //
   //================================================================//
   void              OnClosedTrade(const double netProfit,const datetime serverNow)
     {
      m_st.realizedToday+=netProfit;

      if(netProfit<0.0)
        {
         m_st.consecLosses++;
         ApexLog(LOG_INFO,StringFormat("Closed loss %.2f, consecutive losses = %d",
                                       netProfit,m_st.consecLosses));
         if(InpCoolDownLossCount>0 && m_st.consecLosses>=InpCoolDownLossCount)
           {
            int mult=1;
            if(InpCoolDownEscalates)
              {
               mult=(int)MathPow(2,MathMin(m_st.cooldownStrikes,3)); // cap at 8x
              }
            long secs=(long)InpCoolDownHours*3600*mult;
            m_st.cooldownUntil=serverNow+(datetime)secs;
            m_st.cooldownStrikes++;
            m_st.consecLosses=0;
            ApexLog(LOG_ERROR,StringFormat("COOL-DOWN engaged after %d consecutive losses: "
                                           "no entries until %s (%d h, strike #%d)",
                                           InpCoolDownLossCount,
                                           TimeToString(m_st.cooldownUntil,TIME_DATE|TIME_MINUTES),
                                           (int)(secs/3600),m_st.cooldownStrikes));
           }
        }
      else if(netProfit>0.0)
        {
         if(m_st.consecLosses>0)
            ApexLog(LOG_DEBUG,"Win recorded, consecutive-loss counter reset");
         m_st.consecLosses=0;
        }
      Save();
     }

   void              OnTradeOpened(void) { m_st.tradesToday++; Save(); }

   //================================================================//
   //  SIZING PRIMITIVES                                               //
   //================================================================//
   // Money value of one POINT of price movement, per 1.00 lot, in account
   // currency. OrderCalcProfit is used because it is the broker's own
   // calculation and therefore correct for CFDs, metals, indices and
   // cross-rate FX pairs where a naive tick-value formula silently breaks.
   double            ValuePerPointPerLot(void)
     {
      double price=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
      if(price<=0.0) price=SymbolInfoDouble(_Symbol,SYMBOL_BID);
      if(price<=0.0) return 0.0;

      double profit=0.0;
      if(OrderCalcProfit(ORDER_TYPE_BUY,_Symbol,1.0,price,price+m_point,profit) && profit>0.0)
         return profit;

      // Fallback: tick value scaled from tick size to point size.
      double tv=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE_LOSS);
      if(tv<=0.0) tv=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE);
      double ts=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
      if(tv>0.0 && ts>0.0) return tv*(m_point/ts);

      ApexLog(LOG_ERROR,"Risk: cannot determine value per point; sizing unavailable");
      return 0.0;
     }

   double            NormalizeLots(double lots)
     {
      if(lots<=0.0) return 0.0;
      double steps=(InpRoundLotsDown ? MathFloor(lots/m_lotStep) : MathRound(lots/m_lotStep));
      lots=steps*m_lotStep;
      lots=NormalizeDouble(lots,m_digitsLot);
      if(lots<m_lotMin) return 0.0;
      if(lots>m_lotMax) lots=m_lotMax;
      return lots;
     }

   // FX conversion rate from 'from' currency into 'to' currency, using any
   // quoted symbol on the server. Returns 0 if no route is found.
   double            FxRate(const string from,const string to)
     {
      if(from==to) return 1.0;
      string direct=from+to;
      string inverse=to+from;
      int total=SymbolsTotal(false);
      for(int i=0;i<total;i++)
        {
         string s=SymbolName(i,false);
         if(StringFind(s,direct)==0)
           {
            double bid=SymbolInfoDouble(s,SYMBOL_BID);
            if(bid>0.0) return bid;
           }
        }
      for(int i=0;i<total;i++)
        {
         string s=SymbolName(i,false);
         if(StringFind(s,inverse)==0)
           {
            double bid=SymbolInfoDouble(s,SYMBOL_BID);
            if(bid>0.0) return 1.0/bid;
           }
        }
      return 0.0;
     }

   // Notional value of 'lots' in account currency.
   double            NotionalAcct(const double lots)
     {
      double price=SymbolInfoDouble(_Symbol,SYMBOL_BID);
      if(price<=0.0) return 0.0;
      string base=SymbolInfoString(_Symbol,SYMBOL_CURRENCY_BASE);
      string acct=AccountInfoString(ACCOUNT_CURRENCY);
      double units=lots*m_contractSize;                 // units of BASE currency
      double r=FxRate(base,acct);
      if(r<=0.0)
        {
         // Fall back to quote-currency valuation.
         string quote=SymbolInfoString(_Symbol,SYMBOL_CURRENCY_PROFIT);
         double rq=FxRate(quote,acct);
         if(rq<=0.0) return units*price;                 // last resort, unconverted
         return units*price*rq;
        }
      return units*r;
     }

   //================================================================//
   //  OPEN EXPOSURE                                                   //
   //================================================================//
   // Remaining money at risk on open positions: distance from CURRENT price
   // to the stop, floored at zero (a position trailed into profit contributes
   // no residual risk to the budget).
   double            OpenRiskMoney(void)
     {
      double vpp=ValuePerPointPerLot();
      if(vpp<=0.0) return 0.0;
      double total=0.0;
      for(int i=PositionsTotal()-1;i>=0;i--)
        {
         if(!m_pos.SelectByIndex(i)) continue;
         if(m_pos.Magic()!=InpMagic) continue;
         if(m_pos.Symbol()!=_Symbol) continue;
         double sl=m_pos.StopLoss();
         double px=m_pos.PriceCurrent();
         double dist=0.0;
         if(sl<=0.0)
           {
            // Should be impossible (the hard-SL rule closes naked positions).
            // If it happens anyway, charge a 2%-of-notional shock proxy against
            // the budget so the aggregate check reacts instead of ignoring it.
            total+=NotionalAcct(m_pos.Volume())*0.02;
            continue;
           }
         if(m_pos.PositionType()==POSITION_TYPE_BUY) dist=px-sl;
         else                                        dist=sl-px;
         if(dist<0.0) dist=0.0;
         total+=(dist/m_point)*vpp*m_pos.Volume();
        }
      return total;
     }

   double            OpenNotionalAcct(void)
     {
      double total=0.0;
      for(int i=PositionsTotal()-1;i>=0;i--)
        {
         if(!m_pos.SelectByIndex(i)) continue;
         if(m_pos.Magic()!=InpMagic) continue;
         total+=NotionalAcct(m_pos.Volume());
        }
      return total;
     }

   double            OpenMargin(void)
     { return AccountInfoDouble(ACCOUNT_MARGIN); }

   int               CountPositions(const int dir=0)  // dir 0=any, +1 buy, -1 sell
     {
      int n=0;
      for(int i=PositionsTotal()-1;i>=0;i--)
        {
         if(!m_pos.SelectByIndex(i)) continue;
         if(m_pos.Magic()!=InpMagic) continue;
         if(m_pos.Symbol()!=_Symbol) continue;
         if(dir>0 && m_pos.PositionType()!=POSITION_TYPE_BUY)  continue;
         if(dir<0 && m_pos.PositionType()!=POSITION_TYPE_SELL) continue;
         n++;
        }
      return n;
     }

   //================================================================//
   //  ENTRY PERMISSION (everything except the market filters)          //
   //================================================================//
   bool              EntryAllowed(const datetime serverNow,const int dir,string &reason)
     {
      reason="";
      if(m_st.haltedByDd)                 { reason="dd_halt";          return false; }
      if(m_st.dayBlocked)                 { reason="daily_loss_limit"; return false; }
      if(m_st.weekBlocked)                { reason="weekly_loss_limit";return false; }
      if(m_st.cooldownUntil>0 && serverNow<m_st.cooldownUntil)
                                          { reason="loss_cooldown";    return false; }
      if(InpMaxTradesPerDay>0 && m_st.tradesToday>=InpMaxTradesPerDay)
                                          { reason="max_trades_today"; return false; }
      if(CountPositions(0)>=InpMaxOpenPositions)
                                          { reason="max_positions";    return false; }
      if(CountPositions(dir)>=InpMaxPositionsPerDirection)
                                          { reason="max_per_direction";return false; }

      double eq=AccountInfoDouble(ACCOUNT_EQUITY);
      if(eq<=0.0)                         { reason="no_equity";        return false; }

      if(InpMaxAggregateRiskPct>0.0)
        {
         double used=OpenRiskMoney();
         double budget=eq*InpMaxAggregateRiskPct/100.0;
         if(used>=budget*0.98)            { reason="aggregate_risk_full"; return false; }
        }
      return true;
     }

   double            DeRiskFactor(void) const { return (InpUseDdDerisk ? m_st.latchedFactor : 1.0); }

   //================================================================//
   //  THE SIZING FUNCTION                                             //
   //================================================================//
   // Returns lots, 0.0 on rejection. 'reason' explains any rejection or the
   // binding constraint that reduced the size.
   double            CalcLots(const double entryPrice,const double stopPrice,
                              double &riskMoneyOut,string &reason,string &binding)
     {
      riskMoneyOut=0.0; reason=""; binding="risk_percent";

      if(InpSizingMode==SIZE_FIXED_LOT)
        {
         double fl=NormalizeLots(InpFixedLots);
         if(fl<=0.0) { reason="fixed_lot_below_min"; return 0.0; }
         binding="fixed";
         return ApplyCeilings(fl,binding,reason);
        }

      double slDist=MathAbs(entryPrice-stopPrice);
      if(slDist<=0.0) { reason="zero_stop_distance"; return 0.0; }
      double slPoints=slDist/m_point;
      if(slPoints<1.0) { reason="stop_too_tight"; return 0.0; }

      double eq=AccountInfoDouble(ACCOUNT_EQUITY);
      double basis=(InpSizingMode==SIZE_BALANCE_PERCENT
                    ? AccountInfoDouble(ACCOUNT_BALANCE) : eq);
      if(basis<=0.0) { reason="no_equity"; return 0.0; }

      //--- per-trade risk %, clamped by the hard cap, scaled by the DD factor
      double pct=MathMin(InpRiskPercent,InpMaxRiskPercentHardCap);
      pct*=DeRiskFactor();
      if(pct<=0.0) { reason="risk_pct_zero"; return 0.0; }

      double riskMoney=basis*pct/100.0;

      //--- clamp by the remaining aggregate-risk budget
      if(InpMaxAggregateRiskPct>0.0)
        {
         double used=OpenRiskMoney();
         double budget=eq*InpMaxAggregateRiskPct/100.0;
         double remaining=budget-used;
         if(remaining<=0.0) { reason="aggregate_risk_full"; return 0.0; }
         if(remaining<riskMoney) { riskMoney=remaining; binding="aggregate_risk"; }
        }

      double vpp=ValuePerPointPerLot();
      if(vpp<=0.0) { reason="no_point_value"; return 0.0; }

      double lots=riskMoney/(slPoints*vpp);
      lots=NormalizeLots(lots);
      if(lots<=0.0)
        {
         reason=StringFormat("size_below_min_lot (wanted %.4f, min %.2f) - risk %.2f over %.0f pts",
                             riskMoney/(slPoints*vpp),m_lotMin,riskMoney,slPoints);
         return 0.0;
        }

      lots=ApplyCeilings(lots,binding,reason);
      if(lots<=0.0) return 0.0;

      //--- recompute the ACTUAL risk after rounding and ceilings, and verify
      //    it did not creep above the hard cap (rounding up can do this)
      double actualRisk=lots*slPoints*vpp;
      double hardCapMoney=eq*InpMaxRiskPercentHardCap/100.0;
      if(actualRisk>hardCapMoney*1.0001)
        {
         double reduced=NormalizeLots(hardCapMoney/(slPoints*vpp));
         if(reduced<=0.0)
           {
            reason=StringFormat("min_lot_exceeds_risk_cap (min lot risks %.2f, cap %.2f)",
                                m_lotMin*slPoints*vpp,hardCapMoney);
            return 0.0;
           }
         lots=reduced;
         actualRisk=lots*slPoints*vpp;
         binding="hard_risk_cap";
        }

      riskMoneyOut=actualRisk;
      return lots;
     }

   //--- upside ceilings: lot, leverage, margin, currency concentration
   double            ApplyCeilings(double lots,string &binding,string &reason)
     {
      double eq=AccountInfoDouble(ACCOUNT_EQUITY);

      //--- 1. absolute lot ceiling
      if(InpMaxLotAbsolute>0.0 && lots>InpMaxLotAbsolute)
        { lots=NormalizeLots(InpMaxLotAbsolute); binding="max_lot_absolute"; }

      //--- 2. effective leverage ceiling across ALL open positions + this one
      if(InpMaxEffectiveLeverage>0.0 && eq>0.0)
        {
         double openNotional=OpenNotionalAcct();
         double allowed=eq*InpMaxEffectiveLeverage;
         double perLot=NotionalAcct(1.0);
         if(perLot>0.0)
           {
            double room=allowed-openNotional;
            if(room<=0.0) { reason="leverage_cap_full"; return 0.0; }
            double maxLots=room/perLot;
            if(lots>maxLots)
              { lots=NormalizeLots(maxLots); binding="max_leverage"; }
           }
        }

      //--- 3. margin utilisation ceiling (broker's own calculation)
      if(InpMaxMarginUtilPct>0.0 && lots>0.0 && eq>0.0)
        {
         double price=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
         double margin=0.0;
         if(OrderCalcMargin(ORDER_TYPE_BUY,_Symbol,lots,price,margin) && margin>0.0)
           {
            double allowed=eq*InpMaxMarginUtilPct/100.0;
            double usedMargin=AccountInfoDouble(ACCOUNT_MARGIN);
            if(usedMargin+margin>allowed)
              {
               double room=allowed-usedMargin;
               if(room<=0.0) { reason="margin_cap_full"; return 0.0; }
               double scaled=lots*(room/margin);
               lots=NormalizeLots(scaled);
               binding="margin_cap";
              }
           }
        }

      //--- 4. free-margin sanity check (never send an order we cannot afford)
      if(lots>0.0)
        {
         double price=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
         double margin=0.0;
         if(OrderCalcMargin(ORDER_TYPE_BUY,_Symbol,lots,price,margin))
           {
            double freeMargin=AccountInfoDouble(ACCOUNT_MARGIN_FREE);
            if(margin>freeMargin*0.90)
              {
               double scaled=lots*(freeMargin*0.90/MathMax(margin,1e-9));
               lots=NormalizeLots(scaled);
               binding="free_margin";
              }
           }
        }

      if(lots<=0.0 && reason=="") reason="ceilings_reduced_below_min_lot";
      return lots;
     }

   //--- reporting helper for the dashboard
   string            Describe(void)
     {
      double eq=AccountInfoDouble(ACCOUNT_EQUITY);
      double dd=(m_st.equityHwm>0.0 ? 100.0*(m_st.equityHwm-eq)/m_st.equityHwm : 0.0);
      double dayPnl=eq-m_st.dayStartEquity;
      return StringFormat("Eq %.2f | HWM %.2f | DD %.2f%% | size %.2fx | day %+.2f (%.2f%%) | "
                          "openRisk %.2f | streak %d | cooldown %s",
                          eq,m_st.equityHwm,dd,DeRiskFactor(),dayPnl,
                          (m_st.dayStartEquity>0.0?100.0*dayPnl/m_st.dayStartEquity:0.0),
                          OpenRiskMoney(),m_st.consecLosses,
                          (m_st.cooldownUntil>TimeCurrent()
                           ? TimeToString(m_st.cooldownUntil,TIME_DATE|TIME_MINUTES) : "no"));
     }
  };

#endif // APEX_RISK_MQH
//+------------------------------------------------------------------+
