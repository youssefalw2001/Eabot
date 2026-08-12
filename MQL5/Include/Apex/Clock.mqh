//+------------------------------------------------------------------+
//|                                                        Clock.mqh |
//|   Broker-clock -> UTC normalisation, DST arithmetic, and session  |
//|   windows anchored to EXCHANGE LOCAL time (not to server time).   |
//+------------------------------------------------------------------+
//| WHY THIS FILE EXISTS
//| -------------------
//| Almost every "session filter" EA is subtly wrong because it compares
//| Hour() (server time) against hardcoded constants. Two failure modes:
//|
//|   1. Server time is not UTC. Most retail FX servers run EET/EEST
//|      (UTC+2 winter, UTC+3 summer). A window written as 08:00-16:00
//|      "server" silently shifts by one hour twice a year.
//|
//|   2. The EU and the US switch DST on DIFFERENT dates. Between the
//|      2nd Sunday of March and the last Sunday of March, New York is
//|      already on EDT while London is still on GMT. The London/NY
//|      overlap expressed in UTC therefore MOVES for ~3 weeks in spring
//|      and ~1 week in autumn. Anchoring to exchange local time is the
//|      only correct treatment.
//|
//| Design: everything internally is UTC. Session boundaries are declared
//| in exchange local minutes-of-day and converted to UTC per-date using
//| that exchange's own DST rule.
//+------------------------------------------------------------------+
#ifndef APEX_CLOCK_MQH
#define APEX_CLOCK_MQH

#include <Apex/Config.mqh>
#include <Apex/Log.mqh>

// Exchange descriptor: standard (winter) UTC offset in hours + DST rule.
struct ApexZone
  {
   int               stdOffsetHours;
   ENUM_DST_RULE     dstRule;
  };

class CApexClock
  {
private:
   int               m_stdOffsetSec;      // server standard/winter offset from UTC, seconds
   ENUM_DST_RULE     m_serverRule;
   bool              m_autoDetected;
   bool              m_ambiguous;         // last conversion fell inside a DST switch hour
   ApexZone          m_london;
   ApexZone          m_newyork;

   //--- calendar helpers -------------------------------------------------
   // UTC midnight of the Nth given weekday of a month. nth is 1-based.
   static datetime   NthDowUtc(const int year,const int month,const int dow,const int nth)
     {
      MqlDateTime t;
      t.year=year; t.mon=month; t.day=1; t.hour=0; t.min=0; t.sec=0;
      datetime first=StructToTime(t);
      MqlDateTime f; TimeToStruct(first,f);
      int shift=(dow-f.day_of_week+7)%7;          // days until first wanted dow
      return first+(datetime)((shift+(nth-1)*7)*APEX_SECONDS_PER_DAY);
     }

   // UTC midnight of the last given weekday of a month.
   static datetime   LastDowUtc(const int year,const int month,const int dow)
     {
      int nextM=month+1, nextY=year;
      if(nextM>12){ nextM=1; nextY++; }
      MqlDateTime t; t.year=nextY; t.mon=nextM; t.day=1; t.hour=0; t.min=0; t.sec=0;
      datetime firstOfNext=StructToTime(t);
      datetime lastDay=firstOfNext-APEX_SECONDS_PER_DAY;
      MqlDateTime l; TimeToStruct(lastDay,l);
      int back=(l.day_of_week-dow+7)%7;
      return lastDay-(datetime)(back*APEX_SECONDS_PER_DAY);
     }

public:
                     CApexClock(void): m_stdOffsetSec(0),m_serverRule(DST_NONE),
                                       m_autoDetected(false),m_ambiguous(false)
     {
      m_london.stdOffsetHours  = 0;   m_london.dstRule  = DST_EU;  // GMT / BST
      m_newyork.stdOffsetHours = -5;  m_newyork.dstRule = DST_US;  // EST / EDT
     }

   //--- DST predicate, evaluated on a UTC instant ------------------------
   // stdOffsetHours is the zone's WINTER offset; needed because the US rule
   // is defined in local wall-clock time, not UTC.
   static bool       IsDstAtUtc(const datetime utc,const ENUM_DST_RULE rule,const int stdOffsetHours)
     {
      if(rule==DST_NONE) return false;
      MqlDateTime t; TimeToStruct(utc,t);

      if(rule==DST_EU)
        {
         // EU: last Sunday of March 01:00 UTC -> last Sunday of October 01:00 UTC.
         // Defined directly in UTC for all member states, so no offset needed.
         datetime start=LastDowUtc(t.year,3,0)+3600;
         datetime end  =LastDowUtc(t.year,10,0)+3600;
         return (utc>=start && utc<end);
        }

      // DST_US: 2nd Sunday of March 02:00 local standard -> 1st Sunday of
      // November 02:00 local daylight. Convert both to UTC.
      datetime startLocalMidnight=NthDowUtc(t.year,3,0,2);
      datetime endLocalMidnight  =NthDowUtc(t.year,11,0,1);
      datetime startUtc=startLocalMidnight+2*3600-(datetime)(stdOffsetHours*3600);
      datetime endUtc  =endLocalMidnight  +2*3600-(datetime)((stdOffsetHours+1)*3600);
      return (utc>=startUtc && utc<endUtc);
     }

   //--- initialisation ---------------------------------------------------
   bool              Init(void)
     {
      m_serverRule=InpServerDstRule;
      m_stdOffsetSec=InpServerWinterGmtOff*3600;
      m_autoDetected=false;

      bool wantAuto=(InpTzMode==TZ_AUTO_ALWAYS) ||
                    (InpTzMode==TZ_AUTO_LIVE_MANUAL_TEST && !MQLInfoInteger(MQL_TESTER));

      if(wantAuto)
        {
         // Live only: TimeCurrent() is server time, TimeGMT() is true UTC from
         // the OS. Round to the nearest 15 minutes (a few brokers use :30).
         long diff=(long)TimeCurrent()-(long)TimeGMT();
         long rounded=(long)MathRound((double)diff/900.0)*900;
         if(MathAbs(rounded)<=13*3600)
           {
            // Strip the DST hour to recover the STANDARD offset.
            bool dstNow=IsDstAtUtc(TimeGMT(),m_serverRule,(int)(rounded/3600));
            m_stdOffsetSec=(int)rounded-(dstNow?3600:0);
            m_autoDetected=true;
           }
         else
            ApexLog(LOG_WARN,StringFormat("Clock: implausible auto offset %d s, falling back to manual %d h",
                                          (int)rounded,InpServerWinterGmtOff));
        }

      if(MQLInfoInteger(MQL_TESTER) && InpTzMode==TZ_AUTO_ALWAYS)
         ApexLog(LOG_WARN,"Clock: TZ_AUTO_ALWAYS inside the tester is unreliable. Use manual offset.");

      ApexLog(LOG_INFO,StringFormat("Clock: server standard offset UTC%+.2f h, DST rule %d, source %s",
                                    m_stdOffsetSec/3600.0,(int)m_serverRule,
                                    m_autoDetected?"auto":"manual"));
      return true;
     }

   //--- conversions -----------------------------------------------------
   datetime          ServerToUtc(const datetime serverTime)
     {
      datetime approx=serverTime-(datetime)m_stdOffsetSec;
      bool dst=IsDstAtUtc(approx,m_serverRule,m_stdOffsetSec/3600);
      datetime utc=serverTime-(datetime)m_stdOffsetSec-(datetime)(dst?3600:0);
      // Re-verify: inside the switch hour the mapping is not injective.
      bool dst2=IsDstAtUtc(utc,m_serverRule,m_stdOffsetSec/3600);
      m_ambiguous=(dst2!=dst);
      return utc;
     }

   datetime          UtcNow(void) { return ServerToUtc(TimeCurrent()); }
   bool              LastConversionAmbiguous(void) const { return m_ambiguous; }

   static int        MinuteOfDay(const datetime t)
     { MqlDateTime d; TimeToStruct(t,d); return d.hour*60+d.min; }

   static int        DayOfWeek(const datetime t)
     { MqlDateTime d; TimeToStruct(t,d); return d.day_of_week; } // 0=Sunday

   //--- exchange window -> UTC minutes ----------------------------------
   // Returns the [openUtcMin, closeUtcMin] pair for the UTC date of 'utc'.
   // May legitimately fall outside 0..1439 for zones that wrap midnight; the
   // membership test below normalises that.
   void              ZoneWindowUtc(const datetime utc,const ApexZone &z,
                                   const int localOpenMin,const int localCloseMin,
                                   int &openUtcMin,int &closeUtcMin)
     {
      bool dst=IsDstAtUtc(utc,z.dstRule,z.stdOffsetHours);
      int offMin=(z.stdOffsetHours*60)+(dst?60:0);
      openUtcMin  = localOpenMin  - offMin;
      closeUtcMin = localCloseMin - offMin;
     }

   static bool       InMinuteWindow(const int nowMin,const int openMin,const int closeMin)
     {
      int n=((nowMin%1440)+1440)%1440;
      int o=((openMin%1440)+1440)%1440;
      int c=((closeMin%1440)+1440)%1440;
      if(o<=c) return (n>=o && n<c);
      return (n>=o || n<c);            // window wraps UTC midnight
     }

   // Minutes remaining until the window closes (>=0), 0 if outside.
   static int        MinutesToClose(const int nowMin,const int openMin,const int closeMin)
     {
      if(!InMinuteWindow(nowMin,openMin,closeMin)) return 0;
      int n=((nowMin%1440)+1440)%1440;
      int c=((closeMin%1440)+1440)%1440;
      int d=c-n; if(d<0) d+=1440;
      return d;
     }

   //--- the actual session gate -----------------------------------------
   // 'inWindow'      : we are inside the permitted trading window
   // 'entryAllowed'  : inWindow AND not inside the pre-close entry cutoff
   // 'minutesLeft'   : minutes until window close
   void              EvaluateSession(const datetime utc,bool &inWindow,bool &entryAllowed,
                                     int &minutesLeft,string &reason)
     {
      inWindow=false; entryAllowed=false; minutesLeft=0; reason="";
      int nowMin=MinuteOfDay(utc);
      int dow=DayOfWeek(utc);

      //--- weekend / weekday gates
      if(dow==0 || dow==6) { reason="weekend"; return; }
      if(InpBlockMonday && dow==1) { reason="monday_blocked"; return; }
      if(InpBlockFriday && dow==5) { reason="friday_blocked"; return; }

      //--- DST transition stand-down (both EU and US switch dates)
      if(InpDstTransitionGuardHours>0 && IsNearDstTransition(utc))
        { reason="dst_transition_guard"; return; }

      //--- rollover spread spike window
      if(InpBlockRollover && InMinuteWindow(nowMin,InpRolloverStartUtcMin,InpRolloverEndUtcMin))
        { reason="rollover_window"; return; }

      //--- resolve the window
      int oA=0,cA=0,oB=0,cB=0;
      bool haveA=false,haveB=false;

      switch(InpSessionMode)
        {
         case SESS_ALWAYS:
            inWindow=true; minutesLeft=1440;
            break;

         case SESS_CUSTOM_UTC:
            oA=InpCustomUtcOpenMin; cA=InpCustomUtcCloseMin; haveA=true;
            break;

         case SESS_LONDON:
            ZoneWindowUtc(utc,m_london,InpLondonOpenMin,InpLondonCloseMin,oA,cA); haveA=true;
            break;

         case SESS_NEWYORK:
            ZoneWindowUtc(utc,m_newyork,InpNewYorkOpenMin,InpNewYorkCloseMin,oA,cA); haveA=true;
            break;

         case SESS_LONDON_OR_NY:
            ZoneWindowUtc(utc,m_london, InpLondonOpenMin, InpLondonCloseMin, oA,cA);
            ZoneWindowUtc(utc,m_newyork,InpNewYorkOpenMin,InpNewYorkCloseMin,oB,cB);
            haveA=true; haveB=true;
            break;

         case SESS_LONDON_NY_OVERLAP:
           {
            int lo,lc,no,nc;
            ZoneWindowUtc(utc,m_london, InpLondonOpenMin, InpLondonCloseMin, lo,lc);
            ZoneWindowUtc(utc,m_newyork,InpNewYorkOpenMin,InpNewYorkCloseMin,no,nc);
            // Both windows are same-UTC-day for these two zones, so a plain
            // interval intersection is valid.
            oA=MathMax(lo,no); cA=MathMin(lc,nc); haveA=true;
            if(cA<=oA) { reason="no_overlap_today"; return; }
            break;
           }
        }

      if(haveA && InMinuteWindow(nowMin,oA,cA))
        { inWindow=true; minutesLeft=MinutesToClose(nowMin,oA,cA); }
      else if(haveB && InMinuteWindow(nowMin,oB,cB))
        { inWindow=true; minutesLeft=MinutesToClose(nowMin,oB,cB); }

      if(!inWindow) { if(reason=="") reason="outside_session"; return; }

      //--- Friday early stand-down
      if(dow==5 && nowMin>=InpFridayLastEntryUtcMin)
        { reason="friday_entry_cutoff"; return; }

      //--- pre-close entry cutoff: do not open a trade we must immediately close
      if(minutesLeft<=InpEntryCutoffMinBeforeEnd)
        { reason="pre_close_cutoff"; return; }

      entryAllowed=true;
     }

   //--- force-flatten predicate ----------------------------------------
   bool              ShouldForceFlatten(const datetime utc,string &why)
     {
      why="";
      int nowMin=MinuteOfDay(utc);
      int dow=DayOfWeek(utc);

      if(dow==5 && nowMin>=InpFridayFlattenUtcMin) { why="friday_flatten"; return true; }

      if(InpSessionExit==SEXIT_FLATTEN)
        {
         bool inW,entryOk; int left; string r;
         EvaluateSession(utc,inW,entryOk,left,r);
         if(!inW && r!="pre_close_cutoff") { why="session_close_flatten"; return true; }
        }
      else if(InpSessionExit==SEXIT_FLATTEN_EOD)
        {
         if(nowMin>=InpEodFlattenUtcMin && nowMin<InpEodFlattenUtcMin+30)
           { why="eod_flatten"; return true; }
        }
      return false;
     }

   //--- DST switch proximity (checks both EU and US switch instants) -----
   bool              IsNearDstTransition(const datetime utc)
     {
      MqlDateTime t; TimeToStruct(utc,t);
      long guard=(long)InpDstTransitionGuardHours*3600;
      datetime marks[4];
      marks[0]=LastDowUtc(t.year,3,0)+3600;                    // EU spring forward
      marks[1]=LastDowUtc(t.year,10,0)+3600;                   // EU fall back
      marks[2]=NthDowUtc(t.year,3,0,2)+2*3600+5*3600;          // US spring (02:00 EST = 07:00 UTC)
      marks[3]=NthDowUtc(t.year,11,0,1)+2*3600+4*3600;         // US fall  (02:00 EDT = 06:00 UTC)
      for(int i=0;i<4;i++)
         if(MathAbs((long)utc-(long)marks[i])<=guard) return true;
      return false;
     }

   //--- diagnostics -----------------------------------------------------
   string            Describe(const datetime utc)
     {
      int lo,lc,no,nc;
      ZoneWindowUtc(utc,m_london, InpLondonOpenMin, InpLondonCloseMin, lo,lc);
      ZoneWindowUtc(utc,m_newyork,InpNewYorkOpenMin,InpNewYorkCloseMin,no,nc);
      return StringFormat("UTC %s | LON %02d:%02d-%02d:%02d | NY %02d:%02d-%02d:%02d | OVERLAP %02d:%02d-%02d:%02d",
                          TimeToString(utc,TIME_DATE|TIME_MINUTES),
                          (lo/60+24)%24,((lo%60)+60)%60,(lc/60+24)%24,((lc%60)+60)%60,
                          (no/60+24)%24,((no%60)+60)%60,(nc/60+24)%24,((nc%60)+60)%60,
                          (MathMax(lo,no)/60+24)%24,((MathMax(lo,no)%60)+60)%60,
                          (MathMin(lc,nc)/60+24)%24,((MathMin(lc,nc)%60)+60)%60);
     }
  };

#endif // APEX_CLOCK_MQH
//+------------------------------------------------------------------+
