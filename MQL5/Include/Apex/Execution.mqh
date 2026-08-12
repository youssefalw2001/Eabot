//+------------------------------------------------------------------+
//|                                                    Execution.mqh |
//|   Order placement with retries, GUARANTEED server-side stop-loss,  |
//|   break-even, partial scale-out, ATR chandelier trail, flatten.    |
//+------------------------------------------------------------------+
//| THE HARD-STOP GUARANTEE
//| -----------------------
//| "Hard stop-loss on every trade, no exceptions" cannot be implemented by
//| simply passing sl= into OrderSend. On ECN/market-execution accounts the
//| broker may accept the deal and reject the stop, leaving a naked position.
//| The escalation implemented here is:
//|
//|   1. Send the order WITH the stop attached (one round trip, safest).
//|   2. After the fill, verify POSITION_SL != 0. If it is 0, retry
//|      PositionModify up to InpOrderRetries times with backoff.
//|   3. If the stop STILL cannot be attached, CLOSE THE POSITION IMMEDIATELY.
//|      An unprotected position is a worse outcome than a missed trade.
//|
//| Step 3 is the part that almost no retail EA implements, and it is the only
//| thing that makes the guarantee real rather than aspirational.
//+------------------------------------------------------------------+
#ifndef APEX_EXECUTION_MQH
#define APEX_EXECUTION_MQH

#include <Apex/Config.mqh>
#include <Apex/Log.mqh>
#include <Trade/Trade.mqh>
#include <Trade/PositionInfo.mqh>
#include <Trade/SymbolInfo.mqh>

// Per-position management memory. Needed because R multiples are defined
// against the ORIGINAL stop, which we deliberately move over the trade's life.
struct ApexPosMeta
  {
   ulong             ticket;
   double            entry;
   double            initialSl;
   double            initialVol;
   double            rMoneyPerPoint;   // not used for decisions, diagnostics only
   datetime          openTime;
   bool              beDone;
   bool              partialDone;
   bool              reconstructed;
  };

class CApexExec
  {
private:
   CTrade            m_trade;
   CPositionInfo     m_pos;
   ApexPosMeta       m_meta[];
   double            m_point;
   int               m_digits;
   long              m_stopsLevel;
   long              m_freezeLevel;
   string            m_metaFile;
   double            m_lastRequestedPrice;
   double            m_lastFillSlippage;

   int               FindMeta(const ulong ticket)
     {
      for(int i=ArraySize(m_meta)-1;i>=0;i--)
         if(m_meta[i].ticket==ticket) return i;
      return -1;
     }

   int               AddMeta(const ApexPosMeta &m)
     {
      int n=ArraySize(m_meta);
      ArrayResize(m_meta,n+1);
      m_meta[n]=m;
      return n;
     }

   void              RemoveMeta(const int idx)
     {
      int n=ArraySize(m_meta);
      if(idx<0 || idx>=n) return;
      for(int i=idx;i<n-1;i++) m_meta[i]=m_meta[i+1];
      ArrayResize(m_meta,n-1);
     }

   static bool       IsRetryable(const uint rc)
     {
      return (rc==TRADE_RETCODE_REQUOTE        || rc==TRADE_RETCODE_PRICE_CHANGED ||
              rc==TRADE_RETCODE_PRICE_OFF      || rc==TRADE_RETCODE_TIMEOUT       ||
              rc==TRADE_RETCODE_CONNECTION     || rc==TRADE_RETCODE_TOO_MANY_REQUESTS ||
              rc==TRADE_RETCODE_INVALID_PRICE);
     }

public:
                     CApexExec(void): m_point(0),m_digits(0),m_stopsLevel(0),m_freezeLevel(0),
                                      m_lastRequestedPrice(0),m_lastFillSlippage(0) {}

   bool              Init(void)
     {
      m_point       = SymbolInfoDouble(_Symbol,SYMBOL_POINT);
      m_digits      = (int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
      m_stopsLevel  = SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL);
      m_freezeLevel = SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL);

      m_trade.SetExpertMagicNumber((ulong)InpMagic);
      m_trade.SetDeviationInPoints((ulong)InpSlippagePoints);
      m_trade.SetTypeFillingBySymbol(_Symbol);
      m_trade.SetAsyncMode(false);
      m_trade.LogLevel(InpLogLevel>=LOG_DEBUG?LOG_LEVEL_ALL:LOG_LEVEL_ERRORS);

      m_metaFile=StringFormat("%s\\meta_%I64d_%s_%I64d.csv",APEX_COMMON_DIR,
                              AccountInfoInteger(ACCOUNT_LOGIN),_Symbol,InpMagic);
      LoadMeta();
      SyncMeta();
      ApexLog(LOG_INFO,StringFormat("Exec: digits %d, stops level %d pts, freeze %d pts, "
                                    "filling mode set from symbol",
                                    m_digits,(int)m_stopsLevel,(int)m_freezeLevel));
      return true;
     }

   double            LastFillSlippagePoints(void) const { return m_lastFillSlippage; }

   double            NormPrice(const double p) const { return NormalizeDouble(p,m_digits); }

   //--- minimum permitted stop distance in price terms, including spread
   double            MinStopDistance(void)
     {
      double bySpec=(double)m_stopsLevel*m_point;
      double sp=(SymbolInfoDouble(_Symbol,SYMBOL_ASK)-SymbolInfoDouble(_Symbol,SYMBOL_BID));
      // Brokers with a zero stops level still reject stops inside the spread.
      double floorDist=MathMax(bySpec,sp*1.5);
      return MathMax(floorDist,2.0*m_point);
     }

   // Push the stop outward to the nearest legal level. Returns false if the
   // adjustment would be so large that the trade's risk profile is invalidated.
   bool              LegalizeStop(const int dir,const double refPrice,double &sl,const double maxDist)
     {
      double minDist=MinStopDistance();
      if(dir>0)
        {
         if(refPrice-sl<minDist) sl=refPrice-minDist;
         if(refPrice-sl>maxDist) return false;
        }
      else
        {
         if(sl-refPrice<minDist) sl=refPrice+minDist;
         if(sl-refPrice>maxDist) return false;
        }
      sl=NormPrice(sl);
      return true;
     }

   //================================================================//
   //  OPEN                                                            //
   //================================================================//
   bool              Open(const int dir,const double lots,const double slPrice,const double tpPrice,
                          const string tag,ulong &ticketOut)
     {
      ticketOut=0;
      if(lots<=0.0) return false;

      string cmt=InpTradeComment+(tag!=""?("-"+tag):"");
      uint rc=0;
      bool ok=false;

      for(int attempt=0;attempt<=InpOrderRetries && !ok;attempt++)
        {
         MqlTick tk;
         if(!SymbolInfoTick(_Symbol,tk)) { Sleep(InpOrderRetryWaitMs); continue; }
         double price=(dir>0?tk.ask:tk.bid);
         m_lastRequestedPrice=price;

         if(dir>0) ok=m_trade.Buy (lots,_Symbol,price,NormPrice(slPrice),NormPrice(tpPrice),cmt);
         else      ok=m_trade.Sell(lots,_Symbol,price,NormPrice(slPrice),NormPrice(tpPrice),cmt);

         rc=m_trade.ResultRetcode();
         if(ok && (rc==TRADE_RETCODE_DONE || rc==TRADE_RETCODE_PLACED ||
                   rc==TRADE_RETCODE_DONE_PARTIAL)) break;

         ok=false;
         ApexLog(LOG_WARN,StringFormat("Open attempt %d/%d failed: rc=%u (%s)",
                                       attempt+1,InpOrderRetries+1,rc,m_trade.ResultRetcodeDescription()));
         if(!IsRetryable(rc)) break;
         Sleep(InpOrderRetryWaitMs*(attempt+1));
        }

      if(!ok)
        {
         ApexLog(LOG_ERROR,StringFormat("Open FAILED after retries: rc=%u %s",
                                        rc,m_trade.ResultRetcodeDescription()));
         return false;
        }

      double fill=m_trade.ResultPrice();
      ulong deal=m_trade.ResultDeal();
      m_lastFillSlippage=(m_lastRequestedPrice>0.0 && fill>0.0)
                         ? MathAbs(fill-m_lastRequestedPrice)/m_point : 0.0;

      //--- locate the resulting position
      ulong ticket=0;
      if(PositionSelect(_Symbol))
         ticket=(ulong)PositionGetInteger(POSITION_TICKET);
      if(ticket==0)
        {
         // Netting/hedging edge case: scan for the newest matching position.
         for(int i=PositionsTotal()-1;i>=0;i--)
            if(m_pos.SelectByIndex(i) && m_pos.Magic()==InpMagic && m_pos.Symbol()==_Symbol)
              { ticket=m_pos.Ticket(); break; }
        }
      if(ticket==0)
        {
         ApexLog(LOG_ERROR,"Open: filled but no position found - manual review required");
         return false;
        }

      ticketOut=ticket;

      //--- THE GUARANTEE: verify the stop actually exists on the server
      if(!EnforceStopOnTicket(ticket,slPrice,dir))
        {
         ApexLog(LOG_ERROR,StringFormat("Ticket %I64u could not be protected with a stop. "
                                        "CLOSING IMMEDIATELY.",ticket));
         ClosePosition(ticket,"no_stop_emergency");
         return false;
        }

      //--- register management metadata
      ApexPosMeta m;
      m.ticket=ticket;
      m.entry=(fill>0.0?fill:m_lastRequestedPrice);
      m.initialSl=NormPrice(slPrice);
      m.initialVol=lots;
      m.rMoneyPerPoint=0.0;
      m.openTime=TimeCurrent();
      m.beDone=false;
      m.partialDone=false;
      m.reconstructed=false;
      int existing=FindMeta(ticket);
      if(existing>=0) m_meta[existing]=m; else AddMeta(m);
      SaveMeta();

      ApexLog(LOG_INFO,StringFormat("OPEN %s %.2f lots @ %.*f SL %.*f TP %.*f | slippage %.1f pts | deal %I64u",
                                    (dir>0?"BUY":"SELL"),lots,m_digits,m.entry,
                                    m_digits,m.initialSl,m_digits,tpPrice,
                                    m_lastFillSlippage,deal));
      return true;
     }

   //--- retry-until-protected, then give up and report failure
   bool              EnforceStopOnTicket(const ulong ticket,const double wantedSl,const int dir)
     {
      for(int attempt=0;attempt<=InpOrderRetries;attempt++)
        {
         if(!PositionSelectByTicket(ticket)) return false;
         double sl=PositionGetDouble(POSITION_SL);
         if(sl>0.0) return true;

         double tp=PositionGetDouble(POSITION_TP);
         double ref=PositionGetDouble(POSITION_PRICE_CURRENT);
         double target=wantedSl;
         double maxDist=MathAbs(ref-wantedSl)*3.0+10*m_point;
         if(!LegalizeStop(dir,ref,target,maxDist)) target=wantedSl;

         ApexLog(LOG_WARN,StringFormat("Ticket %I64u has NO stop. Attaching %.*f (attempt %d/%d)",
                                       ticket,m_digits,target,attempt+1,InpOrderRetries+1));
         if(m_trade.PositionModify(ticket,NormPrice(target),NormPrice(tp)))
           {
            if(PositionSelectByTicket(ticket) && PositionGetDouble(POSITION_SL)>0.0) return true;
           }
         Sleep(InpOrderRetryWaitMs*(attempt+1));
        }
      return false;
     }

   //--- called every tick: no position of ours may exist without a stop
   void              AuditStops(void)
     {
      for(int i=PositionsTotal()-1;i>=0;i--)
        {
         if(!m_pos.SelectByIndex(i)) continue;
         if(m_pos.Magic()!=InpMagic || m_pos.Symbol()!=_Symbol) continue;
         if(m_pos.StopLoss()>0.0) continue;

         ulong ticket=m_pos.Ticket();
         int dir=(m_pos.PositionType()==POSITION_TYPE_BUY?1:-1);
         int mi=FindMeta(ticket);
         double want=(mi>=0 ? m_meta[mi].initialSl : 0.0);
         if(want<=0.0)
           {
            // No memory of the intended stop: synthesise one from the spec
            // floor so the position is at least bounded.
            double ref=m_pos.PriceCurrent();
            double d=MathMax(MinStopDistance(),20*m_point);
            want=(dir>0? ref-d : ref+d);
           }
         ApexLog(LOG_ERROR,StringFormat("AUDIT: naked position %I64u detected",ticket));
         if(!EnforceStopOnTicket(ticket,want,dir))
            ClosePosition(ticket,"audit_no_stop");
        }
     }

   //================================================================//
   //  MANAGE                                                          //
   //================================================================//
   void              Manage(const double atr)
     {
      for(int i=PositionsTotal()-1;i>=0;i--)
        {
         if(!m_pos.SelectByIndex(i)) continue;
         if(m_pos.Magic()!=InpMagic || m_pos.Symbol()!=_Symbol) continue;

         ulong ticket=m_pos.Ticket();
         int mi=FindMeta(ticket);
         if(mi<0)
           {
            // Reconstruct after a restart: treat the current stop as original.
            ApexPosMeta m;
            m.ticket=ticket;
            m.entry=m_pos.PriceOpen();
            m.initialSl=m_pos.StopLoss();
            m.initialVol=m_pos.Volume();
            m.openTime=(datetime)m_pos.Time();
            m.beDone=false; m.partialDone=false; m.reconstructed=true;
            m.rMoneyPerPoint=0.0;
            mi=AddMeta(m);
            ApexLog(LOG_WARN,StringFormat("Reconstructed metadata for ticket %I64u "
                                          "(R multiples approximate)",ticket));
            SaveMeta();
           }

         bool isLong=(m_pos.PositionType()==POSITION_TYPE_BUY);
         double entry=m_meta[mi].entry;
         double sl0=m_meta[mi].initialSl;
         double R=MathAbs(entry-sl0);
         if(R<=0.0) continue;

         double px=m_pos.PriceCurrent();
         double moved=(isLong? px-entry : entry-px);
         double rMult=moved/R;
         double curSl=m_pos.StopLoss();
         double curTp=m_pos.TakeProfit();
         double newSl=curSl;

         //--- partial scale-out
         if(InpUsePartialClose && !m_meta[mi].partialDone && rMult>=InpPartialAtR)
           {
            double closeVol=m_meta[mi].initialVol*InpPartialFraction;
            double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
            double minV=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
            closeVol=MathFloor(closeVol/step)*step;
            double remaining=m_pos.Volume()-closeVol;
            if(closeVol>=minV && remaining>=minV)
              {
               if(m_trade.PositionClosePartial(ticket,closeVol,(ulong)InpSlippagePoints))
                 {
                  m_meta[mi].partialDone=true;
                  ApexLog(LOG_INFO,StringFormat("Partial close %.2f lots on %I64u at %.2fR",
                                                closeVol,ticket,rMult));
                  SaveMeta();
                 }
              }
            else
               m_meta[mi].partialDone=true;   // position too small to split
           }

         //--- break-even
         if(InpUseBreakEven && !m_meta[mi].beDone && rMult>=InpBreakEvenAtR)
           {
            double off=InpBreakEvenOffsetAtr*atr;
            double be=(isLong? entry+off : entry-off);
            if((isLong && (curSl<=0.0 || be>curSl)) || (!isLong && (curSl<=0.0 || be<curSl)))
              { newSl=be; }
            m_meta[mi].beDone=true;
            SaveMeta();
           }

         //--- trailing
         if(InpTrailMode!=TRAIL_NONE && rMult>=InpTrailStartR && atr>0.0)
           {
            double cand=newSl;
            if(InpTrailMode==TRAIL_ATR_CHAND)
              {
               int n=(int)MathMax(2,InpTrailChandBars);
               double hi[],lo[];
               if(isLong)
                 {
                  if(CopyHigh(_Symbol,PERIOD_CURRENT,1,n,hi)==n)
                    {
                     int k=ArrayMaximum(hi,0,n);
                     cand=hi[k]-InpTrailAtrMult*atr;
                    }
                 }
               else
                 {
                  if(CopyLow(_Symbol,PERIOD_CURRENT,1,n,lo)==n)
                    {
                     int k=ArrayMinimum(lo,0,n);
                     cand=lo[k]+InpTrailAtrMult*atr;
                    }
                 }
              }
            else if(InpTrailMode==TRAIL_R_STEP)
              {
               double steps=MathFloor(rMult)-1.0;
               if(steps>=0.0) cand=(isLong? entry+steps*R : entry-steps*R);
              }

            if(cand>0.0)
              {
               if(isLong  && (newSl<=0.0 || cand>newSl)) newSl=cand;
               if(!isLong && (newSl<=0.0 || cand<newSl)) newSl=cand;
              }
           }

         //--- time stop
         if(InpMaxBarsInTrade>0)
           {
            int barsHeld=(int)((TimeCurrent()-m_meta[mi].openTime)/PeriodSeconds(PERIOD_CURRENT));
            if(barsHeld>=InpMaxBarsInTrade)
              {
               ApexLog(LOG_INFO,StringFormat("Time stop on %I64u after %d bars (%.2fR)",
                                             ticket,barsHeld,rMult));
               ClosePosition(ticket,"time_stop");
               continue;
              }
           }

         //--- apply the stop move, never loosening it, never illegal
         if(newSl>0.0 && MathAbs(newSl-curSl)>=m_point)
           {
            bool improves=(isLong ? (curSl<=0.0 || newSl>curSl) : (curSl<=0.0 || newSl<curSl));
            if(improves)
              {
               double minDist=MinStopDistance();
               bool legal=(isLong ? (px-newSl>=minDist) : (newSl-px>=minDist));
               // Freeze level: modifications are rejected too close to market.
               bool frozen=(m_freezeLevel>0 &&
                            MathAbs(px-newSl)<(double)m_freezeLevel*m_point);
               if(legal && !frozen)
                 {
                  if(!m_trade.PositionModify(ticket,NormPrice(newSl),NormPrice(curTp)))
                     ApexLog(LOG_DEBUG,StringFormat("PositionModify %I64u rejected rc=%u",
                                                    ticket,m_trade.ResultRetcode()));
                 }
              }
           }
        }
      PruneMeta();
     }

   //================================================================//
   //  CLOSE                                                           //
   //================================================================//
   bool              ClosePosition(const ulong ticket,const string why)
     {
      for(int attempt=0;attempt<=InpOrderRetries;attempt++)
        {
         if(!PositionSelectByTicket(ticket)) return true;   // already gone
         if(m_trade.PositionClose(ticket,(ulong)InpSlippagePoints))
           {
            ApexLog(LOG_INFO,StringFormat("CLOSE %I64u (%s)",ticket,why));
            int mi=FindMeta(ticket);
            if(mi>=0) { RemoveMeta(mi); SaveMeta(); }
            return true;
           }
         uint rc=m_trade.ResultRetcode();
         ApexLog(LOG_WARN,StringFormat("Close %I64u failed rc=%u (%s) attempt %d",
                                       ticket,rc,m_trade.ResultRetcodeDescription(),attempt+1));
         if(!IsRetryable(rc)) break;
         Sleep(InpOrderRetryWaitMs*(attempt+1));
        }
      return false;
     }

   int               CloseAll(const string why)
     {
      int closed=0;
      for(int i=PositionsTotal()-1;i>=0;i--)
        {
         if(!m_pos.SelectByIndex(i)) continue;
         if(m_pos.Magic()!=InpMagic || m_pos.Symbol()!=_Symbol) continue;
         if(ClosePosition(m_pos.Ticket(),why)) closed++;
        }
      if(closed>0) ApexLog(LOG_WARN,StringFormat("Flattened %d position(s): %s",closed,why));
      return closed;
     }

   //================================================================//
   //  METADATA PERSISTENCE                                            //
   //================================================================//
   void              SyncMeta(void)
     {
      // drop metadata for positions that no longer exist
      PruneMeta();
     }

   void              PruneMeta(void)
     {
      for(int i=ArraySize(m_meta)-1;i>=0;i--)
         if(!PositionSelectByTicket(m_meta[i].ticket))
            RemoveMeta(i);
     }

   bool              SaveMeta(void)
     {
      if(MQLInfoInteger(MQL_TESTER)) return true;
      int h=FileOpen(m_metaFile,FILE_WRITE|FILE_CSV|FILE_COMMON|FILE_ANSI,',');
      if(h==INVALID_HANDLE) return false;
      for(int i=0;i<ArraySize(m_meta);i++)
         FileWrite(h,(string)m_meta[i].ticket,
                   DoubleToString(m_meta[i].entry,m_digits),
                   DoubleToString(m_meta[i].initialSl,m_digits),
                   DoubleToString(m_meta[i].initialVol,2),
                   IntegerToString((int)m_meta[i].openTime),
                   m_meta[i].beDone?"1":"0",
                   m_meta[i].partialDone?"1":"0");
      FileClose(h);
      return true;
     }

   bool              LoadMeta(void)
     {
      ArrayResize(m_meta,0);
      if(MQLInfoInteger(MQL_TESTER)) return false;
      if(!FileIsExist(m_metaFile,FILE_COMMON)) return false;
      int h=FileOpen(m_metaFile,FILE_READ|FILE_CSV|FILE_COMMON|FILE_ANSI,',');
      if(h==INVALID_HANDLE) return false;
      while(!FileIsEnding(h))
        {
         string a=FileReadString(h);
         if(a=="" || FileIsEnding(h)) break;
         ApexPosMeta m;
         m.ticket=(ulong)StringToInteger(a);
         m.entry=StringToDouble(FileReadString(h));
         m.initialSl=StringToDouble(FileReadString(h));
         m.initialVol=StringToDouble(FileReadString(h));
         m.openTime=(datetime)StringToInteger(FileReadString(h));
         m.beDone=(FileReadString(h)=="1");
         m.partialDone=(FileReadString(h)=="1");
         m.reconstructed=false;
         m.rMoneyPerPoint=0.0;
         AddMeta(m);
        }
      FileClose(h);
      return true;
     }

   CTrade*           Trade(void) { return GetPointer(m_trade); }
  };

#endif // APEX_EXECUTION_MQH
//+------------------------------------------------------------------+
