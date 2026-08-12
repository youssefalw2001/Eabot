//+------------------------------------------------------------------+
//|                                             ApexSessionTrend.mq4 |
//|                                                            v1.0.0 |
//|   MQL4 port of the Apex Session Trend EA. Single file, procedural. |
//|                                                                    |
//|   PARITY NOTES vs THE MQL5 VERSION                                 |
//|   --------------------------------                                  |
//|   Identical: session/DST arithmetic, trend+volatility gate stack,    |
//|              pullback/trigger entry, swing-anchored ATR-bounded      |
//|              stops, equity-% sizing, all ceilings, DD de-risk tiers,  |
//|              loss-streak cool-down, daily/weekly limits, hard-stop   |
//|              enforcement including close-if-naked.                    |
//|   Different: 1. No MQL5 economic calendar in MQL4. A CSV blackout     |
//|                 file is read instead (see LoadNewsCsv).               |
//|              2. No OrderCalcProfit. Point value is derived from       |
//|                 MODE_TICKVALUE / MODE_TICKSIZE, which is correct for  |
//|                 FX but should be sanity-checked on CFDs and indices.  |
//|              3. MQL4 is order-centric and always hedging; "positions" //
//|                 below means orders carrying our magic number.         |
//+------------------------------------------------------------------+
#property copyright "Apex"
#property version   "1.00"
#property strict

//==================================================================//
//  INPUTS  (mirror of the MQL5 Config.mqh)                          //
//==================================================================//
enum ENUM_TZ_MODE_4     { TZ4_AUTO_LIVE_MANUAL_TEST=0, TZ4_MANUAL_ALWAYS=1, TZ4_AUTO_ALWAYS=2 };
enum ENUM_DST_RULE_4    { DST4_NONE=0, DST4_EU=1, DST4_US=2 };
enum ENUM_SESSION_MODE_4{ S4_LONDON_NY_OVERLAP=0, S4_LONDON=1, S4_NEWYORK=2,
                          S4_LONDON_OR_NY=3, S4_CUSTOM_UTC=4, S4_ALWAYS=5 };
enum ENUM_SESSION_EXIT_4{ SE4_BLOCK_ONLY=0, SE4_FLATTEN=1, SE4_FLATTEN_EOD=2 };
enum ENUM_SIZING_MODE_4 { SZ4_EQUITY_PCT=0, SZ4_FIXED_LOT=1, SZ4_BALANCE_PCT=2 };
enum ENUM_TRAIL_MODE_4  { TR4_NONE=0, TR4_ATR_CHAND=1, TR4_R_STEP=2 };
enum ENUM_LOG_LEVEL_4   { L4_SILENT=0, L4_ERROR=1, L4_WARN=2, L4_INFO=3, L4_DEBUG=4 };

extern string  s01="=========== 1. IDENTITY ===========";
extern int     InpMagic                  = 8811452;
extern string  InpTradeComment           = "APEX-ST";
extern ENUM_LOG_LEVEL_4 InpLogLevel      = L4_INFO;

extern string  s02="=========== 2. TIMEZONE / SESSIONS ===========";
extern ENUM_TZ_MODE_4      InpTzMode         = TZ4_AUTO_LIVE_MANUAL_TEST;
extern int                 InpServerWinterGmtOff = 2;
extern ENUM_DST_RULE_4     InpServerDstRule  = DST4_EU;
extern ENUM_SESSION_MODE_4 InpSessionMode    = S4_LONDON_NY_OVERLAP;
extern ENUM_SESSION_EXIT_4 InpSessionExit    = SE4_FLATTEN_EOD;
extern int     InpLondonOpenMin           = 480;    // 08:00 London local
extern int     InpLondonCloseMin          = 990;    // 16:30 London local
extern int     InpNewYorkOpenMin          = 480;    // 08:00 New York local
extern int     InpNewYorkCloseMin         = 1020;   // 17:00 New York local
extern int     InpCustomUtcOpenMin        = 720;
extern int     InpCustomUtcCloseMin       = 960;
extern int     InpEntryCutoffMinBeforeEnd = 20;
extern int     InpEodFlattenUtcMin        = 1245;   // 20:45 UTC
extern bool    InpBlockRollover           = true;
extern int     InpRolloverStartUtcMin     = 1250;
extern int     InpRolloverEndUtcMin       = 1275;
extern bool    InpBlockMonday             = false;
extern bool    InpBlockFriday             = false;
extern int     InpFridayLastEntryUtcMin   = 900;
extern int     InpFridayFlattenUtcMin     = 1140;
extern int     InpDstTransitionGuardHours = 2;

extern string  s03="=========== 3. TREND / MOMENTUM ===========";
extern int     InpHtfMinutes              = 240;    // HTF in minutes (240 = H4)
extern int     InpHtfEmaPeriod            = 50;
extern int     InpHtfSlopeBars            = 8;
extern double  InpHtfMinSlopeAtr          = 0.04;
extern int     InpHtfAdxPeriod            = 14;
extern double  InpHtfAdxMin               = 18.0;
extern int     InpEmaFast                 = 20;
extern int     InpEmaSlow                 = 50;
extern int     InpAdxPeriod               = 14;
extern double  InpAdxMin                  = 20.0;
extern bool    InpRequireAdxRising        = true;
extern bool    InpRequireDiAlignment      = true;

extern string  s04="=========== 4. VOLATILITY ===========";
extern int     InpAtrPeriod               = 14;
extern int     InpAtrSlowPeriod           = 100;
extern int     InpAtrPctLookback          = 250;
extern double  InpAtrPctFloor             = 25.0;
extern double  InpAtrPctCeiling           = 92.0;
extern double  InpAtrRatioMin             = 0.70;
extern double  InpAtrRatioMax             = 2.20;
extern double  InpSpikeBarAtrMult         = 3.0;
extern int     InpSpikeLookbackBars       = 3;
extern int     InpSpikeCooldownBars       = 6;

extern string  s05="=========== 5. NEWS (CSV) ===========";
extern bool    InpUseNewsCsv              = true;
extern string  InpNewsCsvFile             = "apex_news.csv";
extern int     InpNewsMinImportance       = 2;
extern int     InpNewsBlockBeforeMin      = 15;
extern int     InpNewsBlockAfterMin       = 20;

extern string  s06="=========== 6. SPREAD / EXECUTION ===========";
extern double  InpMaxSpreadPoints         = 25.0;
extern double  InpSpreadMedianMult        = 2.0;
extern double  InpSpreadAtrPct            = 8.0;
extern int     InpSpreadSampleSize        = 600;
extern int     InpSlippagePoints          = 12;
extern int     InpOrderRetries            = 3;
extern int     InpOrderRetryWaitMs        = 250;

extern string  s07="=========== 7. ENTRY ===========";
extern int     InpPullbackLookback        = 6;
extern double  InpPullbackAtrTol          = 0.25;
extern double  InpStructureAtrTol         = 0.60;
extern bool    InpRequireBreakPrevHigh    = true;
extern int     InpMinBarsBetweenEntries   = 3;
extern int     InpMaxBarsInTrade          = 96;

extern string  s08="=========== 8. STOP / TARGET ===========";
extern int     InpSwingLookback           = 8;
extern double  InpSlBufferAtr             = 0.15;
extern double  InpMinSlAtr                = 0.80;
extern double  InpMaxSlAtr                = 3.00;
extern double  InpTpR                     = 1.60;
extern bool    InpUsePartialClose         = true;
extern double  InpPartialAtR              = 1.00;
extern double  InpPartialFraction         = 0.50;
extern bool    InpUseBreakEven            = true;
extern double  InpBreakEvenAtR            = 1.00;
extern double  InpBreakEvenOffsetAtr      = 0.10;
extern ENUM_TRAIL_MODE_4 InpTrailMode     = TR4_ATR_CHAND;
extern double  InpTrailStartR             = 1.00;
extern int     InpTrailChandBars          = 10;
extern double  InpTrailAtrMult            = 2.00;

extern string  s09="=========== 9. SIZING / COMPOUNDING ===========";
extern ENUM_SIZING_MODE_4 InpSizingMode   = SZ4_EQUITY_PCT;
extern double  InpRiskPercent             = 0.50;
extern double  InpMaxRiskPercentHardCap   = 1.00;
extern double  InpFixedLots               = 0.10;
extern double  InpMaxAggregateRiskPct     = 1.50;
extern int     InpMaxOpenPositions        = 2;
extern int     InpMaxPositionsPerDirection= 1;
extern double  InpMaxLotAbsolute          = 5.00;
extern double  InpMaxEffectiveLeverage    = 10.0;
extern double  InpMaxMarginUtilPct        = 20.0;

extern string  s10="=========== 10. DRAWDOWN DE-RISK ===========";
extern bool    InpUseDdDerisk             = true;
extern double  InpDdTier1Pct              = 5.0;
extern double  InpDdTier1Factor           = 0.50;
extern double  InpDdTier2Pct              = 10.0;
extern double  InpDdTier2Factor           = 0.25;
extern double  InpDdHaltPct               = 18.0;

extern string  s11="=========== 11. LOSS LIMITS / COOL-DOWN ===========";
extern double  InpDailyMaxLossPct         = 2.0;
extern bool    InpDailyLimitIncludesFloat = true;
extern bool    InpDailyLimitFlattens      = true;
extern double  InpWeeklyMaxLossPct        = 5.0;
extern int     InpCoolDownLossCount       = 3;
extern int     InpCoolDownHours           = 24;
extern bool    InpCoolDownEscalates       = true;
extern int     InpMaxTradesPerDay         = 4;

//==================================================================//
//  GLOBAL STATE                                                     //
//==================================================================//
#define SECONDS_PER_DAY 86400

int      g_stdOffsetSec  = 0;
bool     g_tzAuto        = false;
bool     g_ambiguous     = false;

double   g_spreadRing[];
int      g_spreadIdx     = 0;
int      g_spreadFilled  = 0;
double   g_spreadMedian  = 0.0;
datetime g_spreadStamp   = 0;

int      g_shockBarsLeft = 0;
datetime g_lastShockBar  = 0;

datetime g_newsFrom[];
datetime g_newsTo[];
int      g_newsCount     = 0;
datetime g_newsLoadedDay = 0;

// risk state
double   g_equityHwm     = 0.0;
double   g_dayStartEquity= 0.0;
double   g_weekStartEquity=0.0;
int      g_dayKey        = 0;
int      g_weekKey       = 0;
int      g_consecLosses  = 0;
int      g_cooldownStrikes=0;
datetime g_cooldownUntil = 0;
bool     g_dayBlocked    = false;
bool     g_weekBlocked   = false;
bool     g_haltedByDd    = false;
int      g_tradesToday   = 0;
double   g_realizedToday = 0.0;
double   g_latchedFactor = 1.0;

// per-order management memory (parallel arrays keyed by ticket)
int      g_mTicket[];
double   g_mEntry[];
double   g_mInitSl[];
double   g_mInitVol[];
datetime g_mOpenTime[];
bool     g_mBeDone[];
bool     g_mPartialDone[];

datetime g_lastBarTime   = 0;
int      g_barsSinceEntry= 100000;
datetime g_lastHistScan  = 0;
int      g_lastHistTotal = 0;

// symbol specs
double   g_point, g_lotMin, g_lotMax, g_lotStep, g_lotSize;
int      g_digits, g_lotDigits;

// diagnostics
long     g_evaluations   = 0;
long     g_entries       = 0;
string   g_rejKeys[64];
long     g_rejCounts[64];
int      g_rejN          = 0;

//==================================================================//
//  LOGGING                                                          //
//==================================================================//
void Lg(int level,string msg)
  {
   if(level>InpLogLevel) return;
   string tag="INFO";
   if(level==L4_ERROR) tag="ERROR";
   else if(level==L4_WARN) tag="WARN";
   else if(level==L4_DEBUG) tag="DEBUG";
   Print("[APEX][",tag,"] ",msg);
  }

void Rej(string reason)
  {
   if(reason=="") return;
   for(int i=0;i<g_rejN;i++)
      if(g_rejKeys[i]==reason) { g_rejCounts[i]++; return; }
   if(g_rejN<64) { g_rejKeys[g_rejN]=reason; g_rejCounts[g_rejN]=1; g_rejN++; }
  }

void PrintRejects()
  {
   long total=0;
   for(int i=0;i<g_rejN;i++) total+=g_rejCounts[i];
   if(total<=0) { Print("[APEX] no gate rejections recorded"); return; }
   Print("[APEX] gate rejections (bar evaluations):");
   for(int i=0;i<g_rejN;i++)
      PrintFormat("    %-24s %8d  (%5.1f%%)",g_rejKeys[i],(int)g_rejCounts[i],
                  100.0*(double)g_rejCounts[i]/(double)total);
  }

//==================================================================//
//  CLOCK: DST + SESSIONS  (identical arithmetic to the MQL5 version) //
//==================================================================//
datetime NthDowUtc(int year,int month,int dow,int nth)
  {
   MqlDateTime t;
   t.year=year; t.mon=month; t.day=1; t.hour=0; t.min=0; t.sec=0;
   datetime first=StructToTime(t);
   MqlDateTime f; TimeToStruct(first,f);
   int shift=(dow-f.day_of_week+7)%7;
   return(first+(shift+(nth-1)*7)*SECONDS_PER_DAY);
  }

datetime LastDowUtc(int year,int month,int dow)
  {
   int nextM=month+1, nextY=year;
   if(nextM>12) { nextM=1; nextY++; }
   MqlDateTime t; t.year=nextY; t.mon=nextM; t.day=1; t.hour=0; t.min=0; t.sec=0;
   datetime firstOfNext=StructToTime(t);
   datetime lastDay=firstOfNext-SECONDS_PER_DAY;
   MqlDateTime l; TimeToStruct(lastDay,l);
   int back=(l.day_of_week-dow+7)%7;
   return(lastDay-back*SECONDS_PER_DAY);
  }

bool IsDstAtUtc(datetime utc,int rule,int stdOffsetHours)
  {
   if(rule==DST4_NONE) return(false);
   MqlDateTime t; TimeToStruct(utc,t);
   if(rule==DST4_EU)
     {
      datetime start=LastDowUtc(t.year,3,0)+3600;
      datetime end  =LastDowUtc(t.year,10,0)+3600;
      return(utc>=start && utc<end);
     }
   datetime sMid=NthDowUtc(t.year,3,0,2);
   datetime eMid=NthDowUtc(t.year,11,0,1);
   datetime sUtc=sMid+2*3600-stdOffsetHours*3600;
   datetime eUtc=eMid+2*3600-(stdOffsetHours+1)*3600;
   return(utc>=sUtc && utc<eUtc);
  }

void ClockInit()
  {
   g_stdOffsetSec=InpServerWinterGmtOff*3600;
   g_tzAuto=false;
   bool wantAuto=(InpTzMode==TZ4_AUTO_ALWAYS) ||
                 (InpTzMode==TZ4_AUTO_LIVE_MANUAL_TEST && !IsTesting());
   if(wantAuto)
     {
      int diff=(int)(TimeCurrent()-TimeGMT());
      int rounded=(int)(MathRound((double)diff/900.0)*900);
      if(MathAbs(rounded)<=13*3600)
        {
         bool dstNow=IsDstAtUtc(TimeGMT(),InpServerDstRule,rounded/3600);
         g_stdOffsetSec=rounded-(dstNow?3600:0);
         g_tzAuto=true;
        }
      else
         Lg(L4_WARN,StringFormat("Clock: implausible auto offset %d s, using manual %d h",
                                 rounded,InpServerWinterGmtOff));
     }
   Lg(L4_INFO,StringFormat("Clock: server standard offset UTC%+.2f h, DST rule %d, source %s",
                           g_stdOffsetSec/3600.0,InpServerDstRule,g_tzAuto?"auto":"manual"));
  }

datetime ServerToUtc(datetime serverTime)
  {
   datetime approx=serverTime-g_stdOffsetSec;
   bool dst=IsDstAtUtc(approx,InpServerDstRule,g_stdOffsetSec/3600);
   datetime utc=serverTime-g_stdOffsetSec-(dst?3600:0);
   bool dst2=IsDstAtUtc(utc,InpServerDstRule,g_stdOffsetSec/3600);
   g_ambiguous=(dst2!=dst);
   return(utc);
  }

datetime UtcNow() { return(ServerToUtc(TimeCurrent())); }

int MinuteOfDay(datetime t) { MqlDateTime d; TimeToStruct(t,d); return(d.hour*60+d.min); }
int DowOf(datetime t)       { MqlDateTime d; TimeToStruct(t,d); return(d.day_of_week); }

void ZoneWindowUtc(datetime utc,int stdOffHours,int rule,int localOpen,int localClose,
                   int &openUtc,int &closeUtc)
  {
   bool dst=IsDstAtUtc(utc,rule,stdOffHours);
   int offMin=stdOffHours*60+(dst?60:0);
   openUtc =localOpen -offMin;
   closeUtc=localClose-offMin;
  }

bool InMinuteWindow(int nowMin,int openMin,int closeMin)
  {
   int n=((nowMin%1440)+1440)%1440;
   int o=((openMin%1440)+1440)%1440;
   int c=((closeMin%1440)+1440)%1440;
   if(o<=c) return(n>=o && n<c);
   return(n>=o || n<c);
  }

int MinutesToClose(int nowMin,int openMin,int closeMin)
  {
   if(!InMinuteWindow(nowMin,openMin,closeMin)) return(0);
   int n=((nowMin%1440)+1440)%1440;
   int c=((closeMin%1440)+1440)%1440;
   int d=c-n; if(d<0) d+=1440;
   return(d);
  }

bool IsNearDstTransition(datetime utc)
  {
   if(InpDstTransitionGuardHours<=0) return(false);
   MqlDateTime t; TimeToStruct(utc,t);
   int guard=InpDstTransitionGuardHours*3600;
   datetime m0=LastDowUtc(t.year,3,0)+3600;
   datetime m1=LastDowUtc(t.year,10,0)+3600;
   datetime m2=NthDowUtc(t.year,3,0,2)+2*3600+5*3600;
   datetime m3=NthDowUtc(t.year,11,0,1)+2*3600+4*3600;
   if(MathAbs((double)(utc-m0))<=guard) return(true);
   if(MathAbs((double)(utc-m1))<=guard) return(true);
   if(MathAbs((double)(utc-m2))<=guard) return(true);
   if(MathAbs((double)(utc-m3))<=guard) return(true);
   return(false);
  }

void EvaluateSession(datetime utc,bool &inWindow,bool &entryAllowed,int &minutesLeft,string &reason)
  {
   inWindow=false; entryAllowed=false; minutesLeft=0; reason="";
   int nowMin=MinuteOfDay(utc);
   int dow=DowOf(utc);

   if(dow==0 || dow==6) { reason="weekend"; return; }
   if(InpBlockMonday && dow==1) { reason="monday_blocked"; return; }
   if(InpBlockFriday && dow==5) { reason="friday_blocked"; return; }
   if(IsNearDstTransition(utc)) { reason="dst_transition_guard"; return; }
   if(InpBlockRollover && InMinuteWindow(nowMin,InpRolloverStartUtcMin,InpRolloverEndUtcMin))
     { reason="rollover_window"; return; }

   int oA=0,cA=0,oB=0,cB=0;
   bool haveA=false,haveB=false;

   if(InpSessionMode==S4_ALWAYS) { inWindow=true; minutesLeft=1440; }
   else if(InpSessionMode==S4_CUSTOM_UTC)
     { oA=InpCustomUtcOpenMin; cA=InpCustomUtcCloseMin; haveA=true; }
   else if(InpSessionMode==S4_LONDON)
     { ZoneWindowUtc(utc,0,DST4_EU,InpLondonOpenMin,InpLondonCloseMin,oA,cA); haveA=true; }
   else if(InpSessionMode==S4_NEWYORK)
     { ZoneWindowUtc(utc,-5,DST4_US,InpNewYorkOpenMin,InpNewYorkCloseMin,oA,cA); haveA=true; }
   else if(InpSessionMode==S4_LONDON_OR_NY)
     {
      ZoneWindowUtc(utc,0,DST4_EU,InpLondonOpenMin,InpLondonCloseMin,oA,cA);
      ZoneWindowUtc(utc,-5,DST4_US,InpNewYorkOpenMin,InpNewYorkCloseMin,oB,cB);
      haveA=true; haveB=true;
     }
   else if(InpSessionMode==S4_LONDON_NY_OVERLAP)
     {
      int lo,lc,no,nc;
      ZoneWindowUtc(utc,0,DST4_EU,InpLondonOpenMin,InpLondonCloseMin,lo,lc);
      ZoneWindowUtc(utc,-5,DST4_US,InpNewYorkOpenMin,InpNewYorkCloseMin,no,nc);
      oA=MathMax(lo,no); cA=MathMin(lc,nc); haveA=true;
      if(cA<=oA) { reason="no_overlap_today"; return; }
     }

   if(haveA && InMinuteWindow(nowMin,oA,cA))
     { inWindow=true; minutesLeft=MinutesToClose(nowMin,oA,cA); }
   else if(haveB && InMinuteWindow(nowMin,oB,cB))
     { inWindow=true; minutesLeft=MinutesToClose(nowMin,oB,cB); }

   if(!inWindow) { if(reason=="") reason="outside_session"; return; }
   if(dow==5 && nowMin>=InpFridayLastEntryUtcMin) { reason="friday_entry_cutoff"; return; }
   if(minutesLeft<=InpEntryCutoffMinBeforeEnd) { reason="pre_close_cutoff"; return; }
   entryAllowed=true;
  }

bool ShouldForceFlatten(datetime utc,string &why)
  {
   why="";
   int nowMin=MinuteOfDay(utc);
   int dow=DowOf(utc);
   if(dow==5 && nowMin>=InpFridayFlattenUtcMin) { why="friday_flatten"; return(true); }
   if(InpSessionExit==SE4_FLATTEN)
     {
      bool inW,eOk; int left; string r;
      EvaluateSession(utc,inW,eOk,left,r);
      if(!inW && r!="pre_close_cutoff") { why="session_close_flatten"; return(true); }
     }
   else if(InpSessionExit==SE4_FLATTEN_EOD)
     {
      if(nowMin>=InpEodFlattenUtcMin && nowMin<InpEodFlattenUtcMin+30)
        { why="eod_flatten"; return(true); }
     }
   return(false);
  }

//==================================================================//
//  NEWS BLACKOUT FROM CSV                                           //
//  File format (terminal Files folder), one event per line:           //
//     2026.08.12 12:30,3,USD,Nonfarm Payrolls                        //
//  datetime is SERVER time to match TimeCurrent().                    //
//==================================================================//
void LoadNewsCsv()
  {
   datetime day=TimeCurrent()-(TimeCurrent()%SECONDS_PER_DAY);
   if(day==g_newsLoadedDay) return;
   g_newsLoadedDay=day;
   g_newsCount=0;
   ArrayResize(g_newsFrom,0);
   ArrayResize(g_newsTo,0);
   if(!InpUseNewsCsv) return;

   int h=FileOpen(InpNewsCsvFile,FILE_READ|FILE_CSV|FILE_ANSI,',');
   if(h==INVALID_HANDLE)
     {
      Lg(L4_WARN,StringFormat("News CSV '%s' not found - news blackout INACTIVE. "
                              "The volatility shock guard remains active.",InpNewsCsvFile));
      InpUseNewsCsv=false;
      return;
     }
   string base=StringSubstr(Symbol(),0,3);
   string quote=StringSubstr(Symbol(),3,3);
   while(!FileIsEnding(h))
     {
      string ts=FileReadString(h);
      if(FileIsEnding(h) && ts=="") break;
      string simp=FileReadString(h);
      string ccy=FileReadString(h);
      string name=FileReadString(h);
      if(ts=="") continue;
      datetime et=StringToTime(ts);
      if(et<=0) continue;
      int imp=(int)StringToInteger(simp);
      if(imp<InpNewsMinImportance) continue;
      if(ccy!=base && ccy!=quote) continue;
      if(et<day-SECONDS_PER_DAY || et>day+2*SECONDS_PER_DAY) continue;
      int k=g_newsCount;
      ArrayResize(g_newsFrom,k+1);
      ArrayResize(g_newsTo,k+1);
      g_newsFrom[k]=et-InpNewsBlockBeforeMin*60;
      g_newsTo[k]  =et+InpNewsBlockAfterMin*60;
      g_newsCount=k+1;
     }
   FileClose(h);
   Lg(L4_DEBUG,StringFormat("News CSV: %d blackout windows for today",g_newsCount));
  }

bool NewsOk()
  {
   if(!InpUseNewsCsv) return(true);
   LoadNewsCsv();
   datetime now=TimeCurrent();
   for(int i=0;i<g_newsCount;i++)
      if(now>=g_newsFrom[i] && now<=g_newsTo[i]) return(false);
   return(true);
  }

//==================================================================//
//  SPREAD STATISTICS                                                //
//==================================================================//
void SampleSpread()
  {
   double sp=(Ask-Bid)/g_point;
   if(sp<0.0) return;
   int cap=ArraySize(g_spreadRing);
   if(cap<=0) return;
   g_spreadRing[g_spreadIdx]=sp;
   g_spreadIdx=(g_spreadIdx+1)%cap;
   if(g_spreadFilled<cap) g_spreadFilled++;
  }

double MedianSpread()
  {
   if(g_spreadFilled<30) return(0.0);
   if(TimeCurrent()-g_spreadStamp<60 && g_spreadMedian>0.0) return(g_spreadMedian);
   double tmp[];
   ArrayResize(tmp,g_spreadFilled);
   for(int i=0;i<g_spreadFilled;i++) tmp[i]=g_spreadRing[i];
   ArraySort(tmp);
   if(g_spreadFilled%2==1) g_spreadMedian=tmp[g_spreadFilled/2];
   else g_spreadMedian=0.5*(tmp[g_spreadFilled/2-1]+tmp[g_spreadFilled/2]);
   g_spreadStamp=TimeCurrent();
   return(g_spreadMedian);
  }

bool SpreadOk(double atr,string &reason)
  {
   reason="";
   double sp=(Ask-Bid)/g_point;
   if(sp<=0.0) { reason="spread_invalid"; return(false); }
   if(InpMaxSpreadPoints>0.0 && sp>InpMaxSpreadPoints) { reason="spread_abs"; return(false); }
   double med=MedianSpread();
   if(med>0.0 && InpSpreadMedianMult>0.0 && sp>med*InpSpreadMedianMult)
     { reason="spread_vs_median"; return(false); }
   if(InpSpreadAtrPct>0.0 && atr>0.0)
     {
      double atrPts=atr/g_point;
      if(sp>atrPts*InpSpreadAtrPct/100.0) { reason="spread_vs_atr"; return(false); }
     }
   return(true);
  }

//==================================================================//
//  INDICATOR / REGIME HELPERS                                       //
//==================================================================//
double AtrAt(int shift)     { return(iATR(NULL,0,InpAtrPeriod,shift)); }
double AtrSlowAt(int shift) { return(iATR(NULL,0,InpAtrSlowPeriod,shift)); }
double EmaFastAt(int shift) { return(iMA(NULL,0,InpEmaFast,0,MODE_EMA,PRICE_CLOSE,shift)); }
double EmaSlowAt(int shift) { return(iMA(NULL,0,InpEmaSlow,0,MODE_EMA,PRICE_CLOSE,shift)); }
double AdxAt(int shift)     { return(iADX(NULL,0,InpAdxPeriod,PRICE_CLOSE,MODE_MAIN,shift)); }
double DiPlusAt(int shift)  { return(iADX(NULL,0,InpAdxPeriod,PRICE_CLOSE,MODE_PLUSDI,shift)); }
double DiMinusAt(int shift) { return(iADX(NULL,0,InpAdxPeriod,PRICE_CLOSE,MODE_MINUSDI,shift)); }

double AtrPercentile(double atrNow)
  {
   int lb=InpAtrPctLookback;
   int avail=Bars-InpAtrPeriod-2;
   if(lb>avail) lb=avail;
   if(lb<20) return(50.0);
   int below=0,counted=0;
   for(int i=1;i<=lb;i++)
     {
      double a=AtrAt(i);
      if(a<=0.0) continue;
      counted++;
      if(a<=atrNow) below++;
     }
   if(counted<=0) return(50.0);
   return(100.0*(double)below/(double)counted);
  }

// OLS slope of the HTF EMA over N bars, normalised by HTF ATR.
double HtfSlopeAtr()
  {
   int n=InpHtfSlopeBars;
   if(n<3) return(0.0);
   double htfAtr=iATR(NULL,InpHtfMinutes,InpAtrPeriod,1);
   if(htfAtr<=0.0) return(0.0);
   double xbar=(n-1)/2.0, ybar=0.0;
   double y[];
   ArrayResize(y,n);
   for(int i=0;i<n;i++)
     {
      // chronological: i=0 is the oldest of the window
      int shift=n-i;      // shifts n..1
      y[i]=iMA(NULL,InpHtfMinutes,InpHtfEmaPeriod,0,MODE_EMA,PRICE_CLOSE,shift);
      ybar+=y[i];
     }
   ybar/=n;
   double num=0.0,den=0.0;
   for(int i=0;i<n;i++)
     {
      double dx=i-xbar;
      num+=dx*(y[i]-ybar);
      den+=dx*dx;
     }
   if(den<=0.0) return(0.0);
   return((num/den)/htfAtr);
  }

void UpdateShockGuard(double atr)
  {
   datetime bt=Time[1];
   if(bt==g_lastShockBar) return;
   g_lastShockBar=bt;
   if(g_shockBarsLeft>0) g_shockBarsLeft--;
   if(InpSpikeBarAtrMult<=0.0 || InpSpikeLookbackBars<=0 || atr<=0.0) return;
   for(int i=1;i<=InpSpikeLookbackBars;i++)
     {
      double rng=High[i]-Low[i];
      if(rng>InpSpikeBarAtrMult*atr)
        {
         g_shockBarsLeft=InpSpikeCooldownBars;
         Lg(L4_INFO,StringFormat("Shock bar (%.2f x ATR). Standing down %d bars.",
                                 rng/atr,InpSpikeCooldownBars));
         return;
        }
     }
  }

bool VolatilityOk(double atr,double atrSlow,double atrPct,string &reason)
  {
   reason="";
   if(atrPct<InpAtrPctFloor)   { reason="vol_too_low";      return(false); }
   if(atrPct>InpAtrPctCeiling) { reason="vol_too_high";     return(false); }
   double ratio=(atrSlow>0.0?atr/atrSlow:0.0);
   if(ratio<InpAtrRatioMin)    { reason="vol_contracting";  return(false); }
   if(ratio>InpAtrRatioMax)    { reason="vol_exploding";    return(false); }
   if(g_shockBarsLeft>0)       { reason="shock_cooldown";   return(false); }
   return(true);
  }

int TrendDirection(string &reason)
  {
   reason="";
   double slope=HtfSlopeAtr();
   double htfEma=iMA(NULL,InpHtfMinutes,InpHtfEmaPeriod,0,MODE_EMA,PRICE_CLOSE,1);
   double htfClose=iClose(NULL,InpHtfMinutes,1);
   double htfAdx=iADX(NULL,InpHtfMinutes,InpHtfAdxPeriod,PRICE_CLOSE,MODE_MAIN,1);

   bool htfUp  =(slope>= InpHtfMinSlopeAtr && htfClose>htfEma);
   bool htfDown=(slope<=-InpHtfMinSlopeAtr && htfClose<htfEma);
   if(!htfUp && !htfDown)      { reason="htf_no_bias";   return(0); }
   if(htfAdx<InpHtfAdxMin)     { reason="htf_adx_weak";  return(0); }

   double adx=AdxAt(1), adxPrev=AdxAt(2);
   if(adx<InpAdxMin)           { reason="adx_weak";      return(0); }
   if(InpRequireAdxRising && adx<=adxPrev) { reason="adx_not_rising"; return(0); }

   double ef=EmaFastAt(1), es=EmaSlowAt(1);
   double dip=DiPlusAt(1), dim=DiMinusAt(1);

   if(htfUp && ef>es)
     {
      if(InpRequireDiAlignment && dip<=dim) { reason="di_misaligned"; return(0); }
      return(1);
     }
   if(htfDown && ef<es)
     {
      if(InpRequireDiAlignment && dim<=dip) { reason="di_misaligned"; return(0); }
      return(-1);
     }
   reason="htf_ltf_conflict";
   return(0);
  }

bool PullbackQualified(int dir,double atr,string &reason)
  {
   reason="";
   int n=MathMax(2,InpPullbackLookback);
   double tol=InpPullbackAtrTol*atr;
   double stol=InpStructureAtrTol*atr;
   for(int i=1;i<=n;i++)
     {
      double ef=EmaFastAt(i), es=EmaSlowAt(i);
      if(dir>0)
        {
         if(Low[i]<=ef+tol && Close[i]>=es-stol) return(true);
        }
      else
        {
         if(High[i]>=ef-tol && Close[i]<=es+stol) return(true);
        }
     }
   reason="no_pullback";
   return(false);
  }

bool TriggerFired(int dir,string &reason)
  {
   reason="";
   double ef=EmaFastAt(1);
   if(dir>0)
     {
      if(Close[1]<=Open[1])                              { reason="trigger_bar_not_bull"; return(false); }
      if(Close[1]<=ef)                                   { reason="close_below_ema";      return(false); }
      if(InpRequireBreakPrevHigh && Close[1]<=High[2])   { reason="no_break_prev_high";   return(false); }
      return(true);
     }
   if(Close[1]>=Open[1])                                 { reason="trigger_bar_not_bear"; return(false); }
   if(Close[1]>=ef)                                      { reason="close_above_ema";      return(false); }
   if(InpRequireBreakPrevHigh && Close[1]>=Low[2])       { reason="no_break_prev_low";    return(false); }
   return(true);
  }

double SwingStopPrice(int dir,double atr,double ref,string &reason)
  {
   reason="";
   int n=MathMax(2,InpSwingLookback);
   double buf=InpSlBufferAtr*atr;
   double sl=0.0;
   if(dir>0)
     {
      int k=iLowest(NULL,0,MODE_LOW,n,1);
      if(k<0) { reason="data_low"; return(0.0); }
      sl=Low[k]-buf;
     }
   else
     {
      int k=iHighest(NULL,0,MODE_HIGH,n,1);
      if(k<0) { reason="data_high"; return(0.0); }
      sl=High[k]+buf;
     }
   double dist=MathAbs(ref-sl);
   double minD=InpMinSlAtr*atr;
   double maxD=InpMaxSlAtr*atr;
   if(dist<minD) sl=(dir>0? ref-minD : ref+minD);
   else if(dist>maxD)
     { reason=StringFormat("stop_too_wide(%.2f ATR)",dist/atr); return(0.0); }
   return(sl);
  }

//==================================================================//
//  RISK: STATE, LIMITS, SIZING                                      //
//==================================================================//
int DayKeyOf(datetime t)  { MqlDateTime d; TimeToStruct(t,d); return(d.year*10000+d.mon*100+d.day); }
int WeekKeyOf(datetime t) { MqlDateTime d; TimeToStruct(t,d); return(d.year*100+d.day_of_year/7); }

string StateGvPrefix()
  { return(StringFormat("APEX_%d_%s_%d_",AccountNumber(),Symbol(),InpMagic)); }

void SaveState()
  {
   if(IsTesting()) return;
   string p=StateGvPrefix();
   GlobalVariableSet(p+"hwm",g_equityHwm);
   GlobalVariableSet(p+"dayEq",g_dayStartEquity);
   GlobalVariableSet(p+"weekEq",g_weekStartEquity);
   GlobalVariableSet(p+"dayKey",g_dayKey);
   GlobalVariableSet(p+"weekKey",g_weekKey);
   GlobalVariableSet(p+"losses",g_consecLosses);
   GlobalVariableSet(p+"strikes",g_cooldownStrikes);
   GlobalVariableSet(p+"cdUntil",(double)g_cooldownUntil);
   GlobalVariableSet(p+"trades",g_tradesToday);
   GlobalVariableSet(p+"realized",g_realizedToday);
   GlobalVariableSet(p+"factor",g_latchedFactor);
   GlobalVariableSet(p+"ddHalt",g_haltedByDd?1:0);
  }

bool LoadState()
  {
   if(IsTesting()) return(false);
   string p=StateGvPrefix();
   if(!GlobalVariableCheck(p+"hwm")) return(false);
   g_equityHwm      =GlobalVariableGet(p+"hwm");
   g_dayStartEquity =GlobalVariableGet(p+"dayEq");
   g_weekStartEquity=GlobalVariableGet(p+"weekEq");
   g_dayKey         =(int)GlobalVariableGet(p+"dayKey");
   g_weekKey        =(int)GlobalVariableGet(p+"weekKey");
   g_consecLosses   =(int)GlobalVariableGet(p+"losses");
   g_cooldownStrikes=(int)GlobalVariableGet(p+"strikes");
   g_cooldownUntil  =(datetime)GlobalVariableGet(p+"cdUntil");
   g_tradesToday    =(int)GlobalVariableGet(p+"trades");
   g_realizedToday  =GlobalVariableGet(p+"realized");
   g_latchedFactor  =GlobalVariableGet(p+"factor");
   g_haltedByDd     =(GlobalVariableGet(p+"ddHalt")!=0);
   if(g_equityHwm<=0.0) g_equityHwm=AccountEquity();
   if(g_latchedFactor<=0.0) g_latchedFactor=1.0;
   return(true);
  }

// Money value of one POINT per 1.00 lot, in account currency.
double ValuePerPointPerLot()
  {
   double tv=MarketInfo(Symbol(),MODE_TICKVALUE);
   double ts=MarketInfo(Symbol(),MODE_TICKSIZE);
   if(tv>0.0 && ts>0.0) return(tv*(g_point/ts));
   if(tv>0.0) return(tv);
   Lg(L4_ERROR,"Cannot determine value per point");
   return(0.0);
  }

double NormalizeLots(double lots)
  {
   if(lots<=0.0) return(0.0);
   lots=MathFloor(lots/g_lotStep)*g_lotStep;
   lots=NormalizeDouble(lots,g_lotDigits);
   if(lots<g_lotMin) return(0.0);
   if(lots>g_lotMax) lots=g_lotMax;
   return(lots);
  }

int CountPositions(int dir)
  {
   int n=0;
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      if(!OrderSelect(i,SELECT_BY_POS,MODE_TRADES)) continue;
      if(OrderMagicNumber()!=InpMagic || OrderSymbol()!=Symbol()) continue;
      int t=OrderType();
      if(t!=OP_BUY && t!=OP_SELL) continue;
      if(dir>0 && t!=OP_BUY)  continue;
      if(dir<0 && t!=OP_SELL) continue;
      n++;
     }
   return(n);
  }

double OpenRiskMoney()
  {
   double vpp=ValuePerPointPerLot();
   if(vpp<=0.0) return(0.0);
   double total=0.0;
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      if(!OrderSelect(i,SELECT_BY_POS,MODE_TRADES)) continue;
      if(OrderMagicNumber()!=InpMagic || OrderSymbol()!=Symbol()) continue;
      int t=OrderType();
      if(t!=OP_BUY && t!=OP_SELL) continue;
      double sl=OrderStopLoss();
      if(sl<=0.0)
        {
         total+=OrderLots()*g_lotSize*0.02;   // shock proxy for a naked order
         continue;
        }
      double px=(t==OP_BUY?Bid:Ask);
      double dist=(t==OP_BUY? px-sl : sl-px);
      if(dist<0.0) dist=0.0;
      total+=(dist/g_point)*vpp*OrderLots();
     }
   return(total);
  }

double DeRiskFactor() { return(InpUseDdDerisk? g_latchedFactor : 1.0); }

void RiskOnTick()
  {
   double eq=AccountEquity();
   datetime now=TimeCurrent();

   int dk=DayKeyOf(now);
   if(dk!=g_dayKey)
     {
      g_dayKey=dk; g_dayStartEquity=eq; g_dayBlocked=false;
      g_tradesToday=0; g_realizedToday=0.0;
      Lg(L4_INFO,StringFormat("New trading day %d, day-start equity %.2f",dk,eq));
      SaveState();
     }
   int wk=WeekKeyOf(now);
   if(wk!=g_weekKey)
     { g_weekKey=wk; g_weekStartEquity=eq; g_weekBlocked=false; SaveState(); }

   if(eq>g_equityHwm)
     {
      g_equityHwm=eq;
      if(g_latchedFactor<1.0)
        { Lg(L4_INFO,"New equity high: size factor restored to 1.00x"); g_latchedFactor=1.0; }
      if(g_haltedByDd)
        { Lg(L4_INFO,"New equity high: drawdown halt lifted"); g_haltedByDd=false; }
      SaveState();
     }

   if(InpUseDdDerisk && g_equityHwm>0.0)
     {
      double dd=100.0*(g_equityHwm-eq)/g_equityHwm;
      double f=1.0;
      if(dd>=InpDdTier2Pct)      f=InpDdTier2Factor;
      else if(dd>=InpDdTier1Pct) f=InpDdTier1Factor;
      if(f<g_latchedFactor)
        {
         g_latchedFactor=f;
         Lg(L4_WARN,StringFormat("Drawdown %.2f%% -> size factor %.2fx "
                                 "(restores only at a new equity high)",dd,f));
         SaveState();
        }
      if(dd>=InpDdHaltPct && !g_haltedByDd)
        {
         g_haltedByDd=true;
         Lg(L4_ERROR,StringFormat("DRAWDOWN HALT: %.2f%% exceeds %.2f%%",dd,InpDdHaltPct));
         SaveState();
        }
     }

   if(InpDailyMaxLossPct>0.0 && !g_dayBlocked && g_dayStartEquity>0.0)
     {
      double pnl=(InpDailyLimitIncludesFloat? eq-g_dayStartEquity : g_realizedToday);
      double lim=-g_dayStartEquity*InpDailyMaxLossPct/100.0;
      if(pnl<=lim)
        {
         g_dayBlocked=true;
         Lg(L4_ERROR,StringFormat("DAILY LOSS LIMIT hit: %.2f (limit %.2f)",pnl,lim));
         SaveState();
        }
     }
   if(InpWeeklyMaxLossPct>0.0 && !g_weekBlocked && g_weekStartEquity>0.0)
     {
      double pnl=eq-g_weekStartEquity;
      double lim=-g_weekStartEquity*InpWeeklyMaxLossPct/100.0;
      if(pnl<=lim)
        { g_weekBlocked=true; Lg(L4_ERROR,StringFormat("WEEKLY LOSS LIMIT hit: %.2f",pnl)); SaveState(); }
     }
  }

// Poll closed history to drive the loss-streak cool-down. MQL4 has no
// OnTradeTransaction, so we scan for orders closed since the last scan.
void ScanClosedTrades()
  {
   int total=OrdersHistoryTotal();
   if(total==g_lastHistTotal) return;
   g_lastHistTotal=total;

   for(int i=total-1;i>=0;i--)
     {
      if(!OrderSelect(i,SELECT_BY_POS,MODE_HISTORY)) continue;
      if(OrderMagicNumber()!=InpMagic || OrderSymbol()!=Symbol()) continue;
      int t=OrderType();
      if(t!=OP_BUY && t!=OP_SELL) continue;
      datetime ct=OrderCloseTime();
      if(ct<=g_lastHistScan) continue;

      double net=OrderProfit()+OrderSwap()+OrderCommission();
      g_realizedToday+=net;

      if(net<0.0)
        {
         g_consecLosses++;
         Lg(L4_INFO,StringFormat("Closed loss %.2f, consecutive losses = %d",net,g_consecLosses));
         if(InpCoolDownLossCount>0 && g_consecLosses>=InpCoolDownLossCount)
           {
            int mult=1;
            if(InpCoolDownEscalates) mult=(int)MathPow(2,MathMin(g_cooldownStrikes,3));
            g_cooldownUntil=TimeCurrent()+InpCoolDownHours*3600*mult;
            g_cooldownStrikes++;
            g_consecLosses=0;
            Lg(L4_ERROR,StringFormat("COOL-DOWN engaged: no entries until %s (%d h, strike #%d)",
                                     TimeToStr(g_cooldownUntil,TIME_DATE|TIME_MINUTES),
                                     InpCoolDownHours*mult,g_cooldownStrikes));
           }
        }
      else if(net>0.0)
         g_consecLosses=0;
     }
   g_lastHistScan=TimeCurrent();
   SaveState();
  }

bool EntryAllowed(int dir,string &reason)
  {
   reason="";
   if(g_haltedByDd)   { reason="dd_halt";           return(false); }
   if(g_dayBlocked)   { reason="daily_loss_limit";  return(false); }
   if(g_weekBlocked)  { reason="weekly_loss_limit"; return(false); }
   if(g_cooldownUntil>0 && TimeCurrent()<g_cooldownUntil) { reason="loss_cooldown"; return(false); }
   if(InpMaxTradesPerDay>0 && g_tradesToday>=InpMaxTradesPerDay)
     { reason="max_trades_today"; return(false); }
   if(CountPositions(0)>=InpMaxOpenPositions)   { reason="max_positions";     return(false); }
   if(CountPositions(dir)>=InpMaxPositionsPerDirection) { reason="max_per_direction"; return(false); }

   double eq=AccountEquity();
   if(eq<=0.0) { reason="no_equity"; return(false); }
   if(InpMaxAggregateRiskPct>0.0)
     {
      double used=OpenRiskMoney();
      double budget=eq*InpMaxAggregateRiskPct/100.0;
      if(used>=budget*0.98) { reason="aggregate_risk_full"; return(false); }
     }
   return(true);
  }

double ApplyCeilings(double lots,string &binding,string &reason)
  {
   double eq=AccountEquity();

   if(InpMaxLotAbsolute>0.0 && lots>InpMaxLotAbsolute)
     { lots=NormalizeLots(InpMaxLotAbsolute); binding="max_lot_absolute"; }

   // effective leverage: notional / equity.
   // Notional is only directly computable in account currency for two cases:
   //   quote ccy == account ccy -> notional = lots * contract * price
   //   base  ccy == account ccy -> notional = lots * contract
   // For any other cross the margin-based ceiling below is the binding control.
   if(InpMaxEffectiveLeverage>0.0 && eq>0.0)
     {
      double perLot=0.0;
      if(StringSubstr(Symbol(),3,3)==AccountCurrency()) perLot=g_lotSize*(Bid>0.0?Bid:1.0);
      else if(StringSubstr(Symbol(),0,3)==AccountCurrency()) perLot=g_lotSize;
      if(perLot>0.0)
        {
         double allowed=eq*InpMaxEffectiveLeverage;
         double open=0.0;
         for(int i=OrdersTotal()-1;i>=0;i--)
           {
            if(!OrderSelect(i,SELECT_BY_POS,MODE_TRADES)) continue;
            if(OrderMagicNumber()!=InpMagic || OrderSymbol()!=Symbol()) continue;
            if(OrderType()!=OP_BUY && OrderType()!=OP_SELL) continue;
            open+=OrderLots()*perLot;
           }
         double room=allowed-open;
         if(room<=0.0) { reason="leverage_cap_full"; return(0.0); }
         double maxLots=room/perLot;
         if(lots>maxLots) { lots=NormalizeLots(maxLots); binding="max_leverage"; }
        }
     }

   // margin utilisation ceiling
   if(InpMaxMarginUtilPct>0.0 && lots>0.0 && eq>0.0)
     {
      double mpl=MarketInfo(Symbol(),MODE_MARGINREQUIRED);
      if(mpl>0.0)
        {
         double allowed=eq*InpMaxMarginUtilPct/100.0;
         double used=AccountMargin();
         double need=lots*mpl;
         if(used+need>allowed)
           {
            double room=allowed-used;
            if(room<=0.0) { reason="margin_cap_full"; return(0.0); }
            lots=NormalizeLots(room/mpl);
            binding="margin_cap";
           }
        }
     }

   // free margin sanity
   if(lots>0.0)
     {
      double mpl=MarketInfo(Symbol(),MODE_MARGINREQUIRED);
      if(mpl>0.0)
        {
         double need=lots*mpl;
         double freeM=AccountFreeMargin();
         if(need>freeM*0.90)
           { lots=NormalizeLots(freeM*0.90/mpl); binding="free_margin"; }
        }
     }

   if(lots<=0.0 && reason=="") reason="ceilings_reduced_below_min_lot";
   return(lots);
  }

double CalcLots(double entry,double sl,double &riskMoneyOut,string &reason,string &binding)
  {
   riskMoneyOut=0.0; reason=""; binding="risk_percent";

   if(InpSizingMode==SZ4_FIXED_LOT)
     {
      double fl=NormalizeLots(InpFixedLots);
      if(fl<=0.0) { reason="fixed_lot_below_min"; return(0.0); }
      binding="fixed";
      return(ApplyCeilings(fl,binding,reason));
     }

   double slDist=MathAbs(entry-sl);
   if(slDist<=0.0) { reason="zero_stop_distance"; return(0.0); }
   double slPoints=slDist/g_point;
   if(slPoints<1.0) { reason="stop_too_tight"; return(0.0); }

   double eq=AccountEquity();
   double basis=(InpSizingMode==SZ4_BALANCE_PCT? AccountBalance() : eq);
   if(basis<=0.0) { reason="no_equity"; return(0.0); }

   double pct=MathMin(InpRiskPercent,InpMaxRiskPercentHardCap)*DeRiskFactor();
   if(pct<=0.0) { reason="risk_pct_zero"; return(0.0); }
   double riskMoney=basis*pct/100.0;

   if(InpMaxAggregateRiskPct>0.0)
     {
      double used=OpenRiskMoney();
      double budget=eq*InpMaxAggregateRiskPct/100.0;
      double remaining=budget-used;
      if(remaining<=0.0) { reason="aggregate_risk_full"; return(0.0); }
      if(remaining<riskMoney) { riskMoney=remaining; binding="aggregate_risk"; }
     }

   double vpp=ValuePerPointPerLot();
   if(vpp<=0.0) { reason="no_point_value"; return(0.0); }

   double lots=NormalizeLots(riskMoney/(slPoints*vpp));
   if(lots<=0.0)
     {
      reason=StringFormat("size_below_min_lot (wanted %.4f, min %.2f)",
                          riskMoney/(slPoints*vpp),g_lotMin);
      return(0.0);
     }

   lots=ApplyCeilings(lots,binding,reason);
   if(lots<=0.0) return(0.0);

   double actualRisk=lots*slPoints*vpp;
   double capMoney=eq*InpMaxRiskPercentHardCap/100.0;
   if(actualRisk>capMoney*1.0001)
     {
      double reduced=NormalizeLots(capMoney/(slPoints*vpp));
      if(reduced<=0.0)
        {
         reason=StringFormat("min_lot_exceeds_risk_cap (min risks %.2f, cap %.2f)",
                             g_lotMin*slPoints*vpp,capMoney);
         return(0.0);
        }
      lots=reduced;
      actualRisk=lots*slPoints*vpp;
      binding="hard_risk_cap";
     }

   riskMoneyOut=actualRisk;
   return(lots);
  }

//==================================================================//
//  EXECUTION                                                        //
//==================================================================//
double MinStopDistance()
  {
   double bySpec=MarketInfo(Symbol(),MODE_STOPLEVEL)*g_point;
   double sp=(Ask-Bid);
   return(MathMax(MathMax(bySpec,sp*1.5),2.0*g_point));
  }

bool LegalizeStop(int dir,double ref,double &sl,double maxDist)
  {
   double minDist=MinStopDistance();
   if(dir>0)
     {
      if(ref-sl<minDist) sl=ref-minDist;
      if(ref-sl>maxDist) return(false);
     }
   else
     {
      if(sl-ref<minDist) sl=ref+minDist;
      if(sl-ref>maxDist) return(false);
     }
   sl=NormalizeDouble(sl,g_digits);
   return(true);
  }

bool IsRetryableError(int err)
  {
   return(err==134 || err==135 || err==136 || err==137 || err==138 ||
          err==128 || err==129 || err==141 || err==146);
  }

int MetaFind(int ticket)
  {
   for(int i=ArraySize(g_mTicket)-1;i>=0;i--)
      if(g_mTicket[i]==ticket) return(i);
   return(-1);
  }

void MetaAdd(int ticket,double entry,double sl,double vol,datetime ot)
  {
   int n=ArraySize(g_mTicket);
   ArrayResize(g_mTicket,n+1);      ArrayResize(g_mEntry,n+1);
   ArrayResize(g_mInitSl,n+1);      ArrayResize(g_mInitVol,n+1);
   ArrayResize(g_mOpenTime,n+1);    ArrayResize(g_mBeDone,n+1);
   ArrayResize(g_mPartialDone,n+1);
   g_mTicket[n]=ticket; g_mEntry[n]=entry; g_mInitSl[n]=sl;
   g_mInitVol[n]=vol;   g_mOpenTime[n]=ot;
   g_mBeDone[n]=false;  g_mPartialDone[n]=false;
  }

void MetaRemove(int idx)
  {
   int n=ArraySize(g_mTicket);
   if(idx<0 || idx>=n) return;
   for(int i=idx;i<n-1;i++)
     {
      g_mTicket[i]=g_mTicket[i+1];   g_mEntry[i]=g_mEntry[i+1];
      g_mInitSl[i]=g_mInitSl[i+1];   g_mInitVol[i]=g_mInitVol[i+1];
      g_mOpenTime[i]=g_mOpenTime[i+1];g_mBeDone[i]=g_mBeDone[i+1];
      g_mPartialDone[i]=g_mPartialDone[i+1];
     }
   ArrayResize(g_mTicket,n-1);   ArrayResize(g_mEntry,n-1);
   ArrayResize(g_mInitSl,n-1);   ArrayResize(g_mInitVol,n-1);
   ArrayResize(g_mOpenTime,n-1); ArrayResize(g_mBeDone,n-1);
   ArrayResize(g_mPartialDone,n-1);
  }

void MetaPrune()
  {
   for(int i=ArraySize(g_mTicket)-1;i>=0;i--)
      if(!OrderSelect(g_mTicket[i],SELECT_BY_TICKET)) MetaRemove(i);
      else if(OrderCloseTime()>0) MetaRemove(i);
  }

bool ClosePositionTicket(int ticket,string why)
  {
   for(int attempt=0;attempt<=InpOrderRetries;attempt++)
     {
      if(!OrderSelect(ticket,SELECT_BY_TICKET)) return(true);
      if(OrderCloseTime()>0) return(true);
      RefreshRates();
      double px=(OrderType()==OP_BUY? Bid : Ask);
      if(OrderClose(ticket,OrderLots(),NormalizeDouble(px,g_digits),InpSlippagePoints,clrNONE))
        {
         Lg(L4_INFO,StringFormat("CLOSE #%d (%s)",ticket,why));
         int mi=MetaFind(ticket);
         if(mi>=0) MetaRemove(mi);
         return(true);
        }
      int err=GetLastError();
      Lg(L4_WARN,StringFormat("Close #%d failed err=%d attempt %d",ticket,err,attempt+1));
      if(!IsRetryableError(err)) break;
      Sleep(InpOrderRetryWaitMs*(attempt+1));
     }
   return(false);
  }

int CloseAll(string why)
  {
   int closed=0;
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      if(!OrderSelect(i,SELECT_BY_POS,MODE_TRADES)) continue;
      if(OrderMagicNumber()!=InpMagic || OrderSymbol()!=Symbol()) continue;
      int t=OrderType();
      if(t!=OP_BUY && t!=OP_SELL) continue;
      if(ClosePositionTicket(OrderTicket(),why)) closed++;
     }
   if(closed>0) Lg(L4_WARN,StringFormat("Flattened %d order(s): %s",closed,why));
   return(closed);
  }

// THE GUARANTEE: attach a stop, or close the position.
bool EnforceStop(int ticket,double wantedSl,int dir)
  {
   for(int attempt=0;attempt<=InpOrderRetries;attempt++)
     {
      if(!OrderSelect(ticket,SELECT_BY_TICKET)) return(false);
      if(OrderStopLoss()>0.0) return(true);
      RefreshRates();
      double ref=(dir>0?Bid:Ask);
      double target=wantedSl;
      double maxDist=MathAbs(ref-wantedSl)*3.0+10*g_point;
      if(!LegalizeStop(dir,ref,target,maxDist)) target=NormalizeDouble(wantedSl,g_digits);
      Lg(L4_WARN,StringFormat("#%d has NO stop. Attaching %s (attempt %d)",
                              ticket,DoubleToStr(target,g_digits),attempt+1));
      if(OrderModify(ticket,OrderOpenPrice(),target,OrderTakeProfit(),0,clrNONE))
        {
         if(OrderSelect(ticket,SELECT_BY_TICKET) && OrderStopLoss()>0.0) return(true);
        }
      Sleep(InpOrderRetryWaitMs*(attempt+1));
     }
   return(false);
  }

void AuditStops()
  {
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      if(!OrderSelect(i,SELECT_BY_POS,MODE_TRADES)) continue;
      if(OrderMagicNumber()!=InpMagic || OrderSymbol()!=Symbol()) continue;
      int t=OrderType();
      if(t!=OP_BUY && t!=OP_SELL) continue;
      if(OrderStopLoss()>0.0) continue;

      int ticket=OrderTicket();
      int dir=(t==OP_BUY?1:-1);
      int mi=MetaFind(ticket);
      double want=(mi>=0? g_mInitSl[mi] : 0.0);
      if(want<=0.0)
        {
         double ref=(dir>0?Bid:Ask);
         double d=MathMax(MinStopDistance(),20*g_point);
         want=(dir>0? ref-d : ref+d);
        }
      Lg(L4_ERROR,StringFormat("AUDIT: naked order #%d",ticket));
      if(!EnforceStop(ticket,want,dir)) ClosePositionTicket(ticket,"audit_no_stop");
     }
  }

bool OpenPosition(int dir,double lots,double sl,double tp,int &ticketOut)
  {
   ticketOut=-1;
   string cmt=InpTradeComment;
   int ticket=-1;
   int err=0;

   for(int attempt=0;attempt<=InpOrderRetries;attempt++)
     {
      RefreshRates();
      double price=(dir>0?Ask:Bid);
      int cmd=(dir>0?OP_BUY:OP_SELL);
      ticket=OrderSend(Symbol(),cmd,lots,NormalizeDouble(price,g_digits),InpSlippagePoints,
                       NormalizeDouble(sl,g_digits),NormalizeDouble(tp,g_digits),
                       cmt,InpMagic,0,clrNONE);
      if(ticket>0) break;
      err=GetLastError();
      Lg(L4_WARN,StringFormat("OrderSend attempt %d failed err=%d",attempt+1,err));

      // ERR_INVALID_STOPS: send naked, then attach the stop, then verify.
      if(err==130)
        {
         RefreshRates();
         price=(dir>0?Ask:Bid);
         ticket=OrderSend(Symbol(),cmd,lots,NormalizeDouble(price,g_digits),InpSlippagePoints,
                          0,0,cmt,InpMagic,0,clrNONE);
         if(ticket>0)
           {
            if(!EnforceStop(ticket,sl,dir))
              {
               Lg(L4_ERROR,StringFormat("#%d cannot be protected. CLOSING IMMEDIATELY.",ticket));
               ClosePositionTicket(ticket,"no_stop_emergency");
               return(false);
              }
            if(tp>0.0 && OrderSelect(ticket,SELECT_BY_TICKET))
               OrderModify(ticket,OrderOpenPrice(),OrderStopLoss(),
                           NormalizeDouble(tp,g_digits),0,clrNONE);
            break;
           }
         err=GetLastError();
        }
      if(!IsRetryableError(err)) break;
      Sleep(InpOrderRetryWaitMs*(attempt+1));
     }

   if(ticket<=0)
     { Lg(L4_ERROR,StringFormat("Open FAILED after retries, last err=%d",err)); return(false); }

   if(!OrderSelect(ticket,SELECT_BY_TICKET))
     { Lg(L4_ERROR,"Opened but cannot select the ticket"); return(false); }

   if(OrderStopLoss()<=0.0 && !EnforceStop(ticket,sl,dir))
     {
      Lg(L4_ERROR,StringFormat("#%d unprotected. CLOSING IMMEDIATELY.",ticket));
      ClosePositionTicket(ticket,"no_stop_emergency");
      return(false);
     }

   MetaAdd(ticket,OrderOpenPrice(),NormalizeDouble(sl,g_digits),lots,OrderOpenTime());
   ticketOut=ticket;
   Lg(L4_INFO,StringFormat("OPEN %s %.2f lots @ %s SL %s TP %s #%d",
                           (dir>0?"BUY":"SELL"),lots,DoubleToStr(OrderOpenPrice(),g_digits),
                           DoubleToStr(OrderStopLoss(),g_digits),
                           DoubleToStr(OrderTakeProfit(),g_digits),ticket));
   return(true);
  }

void ManagePositions(double atr)
  {
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      if(!OrderSelect(i,SELECT_BY_POS,MODE_TRADES)) continue;
      if(OrderMagicNumber()!=InpMagic || OrderSymbol()!=Symbol()) continue;
      int t=OrderType();
      if(t!=OP_BUY && t!=OP_SELL) continue;

      int ticket=OrderTicket();
      bool isLong=(t==OP_BUY);
      int mi=MetaFind(ticket);
      if(mi<0)
        {
         MetaAdd(ticket,OrderOpenPrice(),OrderStopLoss(),OrderLots(),OrderOpenTime());
         mi=MetaFind(ticket);
         if(mi<0) continue;
         // CRITICAL MQL4 QUIRK: a partial OrderClose closes the original ticket
         // and opens a NEW one for the remainder. Without the check below the
         // remainder would be treated as a fresh trade and scaled out AGAIN at
         // the same R level, repeatedly, bleeding the position away in slices.
         // MT4 stamps the remainder's comment as "from #<original ticket>".
         if(StringFind(OrderComment(),"from #")>=0)
           {
            g_mPartialDone[mi]=true;
            Lg(L4_INFO,StringFormat("#%d is a partial-close remainder; scale-out "
                                    "marked complete",ticket));
           }
         else
            Lg(L4_WARN,StringFormat("Reconstructed metadata for #%d "
                                    "(R multiples approximate)",ticket));
        }

      double entry=g_mEntry[mi];
      double sl0=g_mInitSl[mi];
      double R=MathAbs(entry-sl0);
      if(R<=0.0) continue;

      double px=(isLong?Bid:Ask);
      double rMult=(isLong? px-entry : entry-px)/R;
      double curSl=OrderStopLoss();
      double curTp=OrderTakeProfit();
      double newSl=curSl;

      // partial scale-out
      if(InpUsePartialClose && !g_mPartialDone[mi] && rMult>=InpPartialAtR &&
         InpPartialFraction>0.0 && InpPartialFraction<1.0)
        {
         double closeVol=MathFloor(g_mInitVol[mi]*InpPartialFraction/g_lotStep)*g_lotStep;
         double remaining=OrderLots()-closeVol;
         if(closeVol>=g_lotMin && remaining>=g_lotMin)
           {
            RefreshRates();
            double cpx=(isLong?Bid:Ask);
            if(OrderClose(ticket,closeVol,NormalizeDouble(cpx,g_digits),InpSlippagePoints,clrNONE))
              {
               Lg(L4_INFO,StringFormat("Partial close %.2f lots on #%d at %.2fR",
                                       closeVol,ticket,rMult));
               g_mPartialDone[mi]=true;
               // MQL4 partial close creates a NEW ticket for the remainder.
               continue;
              }
           }
         else
            g_mPartialDone[mi]=true;
        }

      // break-even
      if(InpUseBreakEven && !g_mBeDone[mi] && rMult>=InpBreakEvenAtR)
        {
         double off=InpBreakEvenOffsetAtr*atr;
         double be=(isLong? entry+off : entry-off);
         if((isLong && (curSl<=0.0 || be>curSl)) || (!isLong && (curSl<=0.0 || be<curSl)))
            newSl=be;
         g_mBeDone[mi]=true;
        }

      // trailing
      if(InpTrailMode!=TR4_NONE && rMult>=InpTrailStartR && atr>0.0)
        {
         double cand=newSl;
         if(InpTrailMode==TR4_ATR_CHAND)
           {
            int n=MathMax(2,InpTrailChandBars);
            if(isLong)
              {
               int k=iHighest(NULL,0,MODE_HIGH,n,1);
               if(k>=0) cand=High[k]-InpTrailAtrMult*atr;
              }
            else
              {
               int k=iLowest(NULL,0,MODE_LOW,n,1);
               if(k>=0) cand=Low[k]+InpTrailAtrMult*atr;
              }
           }
         else if(InpTrailMode==TR4_R_STEP)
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

      // time stop
      if(InpMaxBarsInTrade>0)
        {
         int barsHeld=(int)((TimeCurrent()-g_mOpenTime[mi])/(Period()*60));
         if(barsHeld>=InpMaxBarsInTrade)
           {
            Lg(L4_INFO,StringFormat("Time stop on #%d after %d bars (%.2fR)",ticket,barsHeld,rMult));
            ClosePositionTicket(ticket,"time_stop");
            continue;
           }
        }

      // apply, never loosening
      if(newSl>0.0 && MathAbs(newSl-curSl)>=g_point)
        {
         bool improves=(isLong? (curSl<=0.0 || newSl>curSl) : (curSl<=0.0 || newSl<curSl));
         if(improves)
           {
            RefreshRates();
            px=(isLong?Bid:Ask);
            double minDist=MinStopDistance();
            bool legal=(isLong? (px-newSl>=minDist) : (newSl-px>=minDist));
            double freeze=MarketInfo(Symbol(),MODE_FREEZELEVEL)*g_point;
            bool frozen=(freeze>0.0 && MathAbs(px-newSl)<freeze);
            if(legal && !frozen)
              {
               if(!OrderModify(ticket,OrderOpenPrice(),NormalizeDouble(newSl,g_digits),
                               NormalizeDouble(curTp,g_digits),0,clrNONE))
                  Lg(L4_DEBUG,StringFormat("OrderModify #%d rejected err=%d",ticket,GetLastError()));
              }
           }
        }
     }
   MetaPrune();
  }

//==================================================================//
//  MAIN                                                             //
//==================================================================//
int LotDigitsOf(double step)
  {
   for(int d=0;d<8;d++)
     {
      double s=step*MathPow(10,d);
      if(MathAbs(s-MathRound(s))<1e-9) return(d);
     }
   return(2);
  }

int OnInit()
  {
   g_point   =MarketInfo(Symbol(),MODE_POINT);
   g_digits  =(int)MarketInfo(Symbol(),MODE_DIGITS);
   g_lotMin  =MarketInfo(Symbol(),MODE_MINLOT);
   g_lotMax  =MarketInfo(Symbol(),MODE_MAXLOT);
   g_lotStep =MarketInfo(Symbol(),MODE_LOTSTEP);
   g_lotSize =MarketInfo(Symbol(),MODE_LOTSIZE);
   g_lotDigits=LotDigitsOf(g_lotStep);

   if(g_point<=0.0 || g_lotMin<=0.0 || g_lotStep<=0.0)
     { Lg(L4_ERROR,"Invalid symbol specification"); return(INIT_FAILED); }

   //--- input validation
   bool ok=true;
   if(InpRiskPercent<=0.0) { Lg(L4_ERROR,"InpRiskPercent must be > 0"); ok=false; }
   if(InpMaxRiskPercentHardCap<=0.0 || InpMaxRiskPercentHardCap>5.0)
     { Lg(L4_ERROR,"InpMaxRiskPercentHardCap must be in (0,5]"); ok=false; }
   if(InpMaxAggregateRiskPct>0.0 && InpMaxAggregateRiskPct<InpMaxRiskPercentHardCap)
     { Lg(L4_ERROR,"Aggregate risk cap below single-trade cap"); ok=false; }
   if(InpMinSlAtr<=0.0 || InpMaxSlAtr<=InpMinSlAtr)
     { Lg(L4_ERROR,"Require 0 < MinSlAtr < MaxSlAtr"); ok=false; }
   if(InpEmaFast>=InpEmaSlow) { Lg(L4_ERROR,"EmaFast must be < EmaSlow"); ok=false; }
   if(InpAtrPeriod>=InpAtrSlowPeriod) { Lg(L4_ERROR,"AtrPeriod must be < AtrSlowPeriod"); ok=false; }
   if(InpAtrPctFloor>=InpAtrPctCeiling) { Lg(L4_ERROR,"ATR pct floor must be < ceiling"); ok=false; }
   if(InpDdTier1Pct>=InpDdTier2Pct || InpDdTier2Pct>=InpDdHaltPct)
     { Lg(L4_ERROR,"Require DdTier1 < DdTier2 < DdHalt"); ok=false; }
   if(InpMaxLotAbsolute<=0.0)
     { Lg(L4_ERROR,"InpMaxLotAbsolute must be > 0 - the lot ceiling is not optional"); ok=false; }
   if(InpHtfMinutes<=Period())
     { Lg(L4_ERROR,StringFormat("InpHtfMinutes (%d) must exceed the chart period (%d)",
                                InpHtfMinutes,Period())); ok=false; }
   if(!ok) { Lg(L4_ERROR,"Input validation FAILED - EA will not trade"); return(INIT_FAILED); }

   ArrayResize(g_spreadRing,MathMax(30,InpSpreadSampleSize));
   ArrayInitialize(g_spreadRing,0.0);

   ClockInit();

   double eq=AccountEquity();
   if(!LoadState())
     {
      g_equityHwm=eq; g_dayStartEquity=eq; g_weekStartEquity=eq;
      g_dayKey=DayKeyOf(TimeCurrent()); g_weekKey=WeekKeyOf(TimeCurrent());
      g_latchedFactor=1.0;
      Lg(L4_INFO,StringFormat("Fresh state, equity HWM %.2f",eq));
     }
   else
      Lg(L4_INFO,StringFormat("State restored (HWM %.2f, losses %d, factor %.2fx)",
                              g_equityHwm,g_consecLosses,g_latchedFactor));

   g_lastHistTotal=OrdersHistoryTotal();
   g_lastHistScan=TimeCurrent();

   Lg(L4_INFO,StringFormat("=== Apex Session Trend (MQL4) on %s M%d ===",Symbol(),Period()));
   Lg(L4_INFO,StringFormat("Sizing %.2f%%/trade (cap %.2f%%), agg %.2f%%, lot ceiling %.2f, "
                           "leverage ceiling %.1fx",InpRiskPercent,InpMaxRiskPercentHardCap,
                           InpMaxAggregateRiskPct,InpMaxLotAbsolute,InpMaxEffectiveLeverage));
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   SaveState();
   Lg(L4_INFO,StringFormat("Deinit (%d). Evaluations %d, entries %d.",
                           reason,(int)g_evaluations,(int)g_entries));
   PrintRejects();
   PrintClosedTradeStats();
   Comment("");
  }

void OnTick()
  {
   SampleSpread();
   RiskOnTick();
   ScanClosedTrades();
   AuditStops();

   datetime utc=UtcNow();

   //--- forced exits
   if(g_dayBlocked && InpDailyLimitFlattens)
     { if(CloseAll("daily_loss_limit")>0) { UpdateDash(utc); return; } }
   string why="";
   if(ShouldForceFlatten(utc,why))
     { if(CloseAll(why)>0) { UpdateDash(utc); return; } }

   double atr=AtrAt(1);

   //--- new bar work
   if(Time[0]!=g_lastBarTime)
     {
      g_lastBarTime=Time[0];
      if(g_barsSinceEntry<1000000) g_barsSinceEntry++;
      if(atr>0.0)
        {
         UpdateShockGuard(atr);
         EvaluateAndTrade(utc,atr);
        }
     }

   if(atr>0.0) ManagePositions(atr);
   UpdateDash(utc);
  }

void EvaluateAndTrade(datetime utc,double atr)
  {
   g_evaluations++;

   bool inW=false,entryOk=false; int left=0; string sr="";
   EvaluateSession(utc,inW,entryOk,left,sr);
   if(!entryOk) { Rej(sr); return; }
   if(g_ambiguous) { Rej("dst_ambiguous_hour"); return; }

   if(!NewsOk()) { Rej("news_blackout"); return; }

   double atrSlow=AtrSlowAt(1);
   double atrPct=AtrPercentile(atr);
   string vr="";
   if(!VolatilityOk(atr,atrSlow,atrPct,vr)) { Rej(vr); return; }

   string tr="";
   int dir=TrendDirection(tr);
   if(dir==0) { Rej(tr); return; }

   if(InpMinBarsBetweenEntries>0 && g_barsSinceEntry<InpMinBarsBetweenEntries)
     { Rej("entry_spacing"); return; }

   string rr="";
   if(!EntryAllowed(dir,rr)) { Rej(rr); return; }

   string spr="";
   if(!SpreadOk(atr,spr)) { Rej(spr); return; }

   string pr="";
   if(!PullbackQualified(dir,atr,pr)) { Rej(pr); return; }

   string gr="";
   if(!TriggerFired(dir,gr)) { Rej(gr); return; }

   ExecuteEntry(dir,atr,atrPct);
  }

void ExecuteEntry(int dir,double atr,double atrPct)
  {
   RefreshRates();
   double ref=(dir>0?Ask:Bid);

   string sr="";
   double sl=SwingStopPrice(dir,atr,ref,sr);
   if(sl<=0.0) { Rej(sr==""?"no_stop":sr); return; }

   double maxDist=InpMaxSlAtr*atr;
   if(!LegalizeStop(dir,ref,sl,maxDist)) { Rej("stop_illegal_after_legalize"); return; }

   double R=MathAbs(ref-sl);
   if(R<=0.0) { Rej("zero_r"); return; }

   double tp=0.0;
   if(InpTpR>0.0) tp=(dir>0? ref+InpTpR*R : ref-InpTpR*R);

   double riskMoney=0.0;
   string lr="",binding="";
   double lots=CalcLots(ref,sl,riskMoney,lr,binding);
   if(lots<=0.0) { Rej(lr==""?"sizing_rejected":lr); Lg(L4_WARN,"Sizing rejected: "+lr); return; }
   if(binding!="risk_percent")
      Lg(L4_INFO,StringFormat("Size constrained by %s -> %.2f lots",binding,lots));

   Lg(L4_INFO,StringFormat("SIGNAL %s | ADX %.1f | ATRpct %.0f | R %.1f pts | risk %.2f (%.2f%%, %.2fx) | %.2f lots",
                           (dir>0?"LONG":"SHORT"),AdxAt(1),atrPct,R/g_point,riskMoney,
                           100.0*riskMoney/MathMax(AccountEquity(),0.01),DeRiskFactor(),lots));

   int ticket=-1;
   if(OpenPosition(dir,lots,sl,tp,ticket))
     {
      g_tradesToday++;
      g_entries++;
      g_barsSinceEntry=0;
      SaveState();
     }
   else
      Rej("order_failed");
  }

void UpdateDash(datetime utc)
  {
   if(InpLogLevel==L4_SILENT) return;
   if(IsOptimization()) return;

   bool inW=false,eOk=false; int left=0; string sr="";
   EvaluateSession(utc,inW,eOk,left,sr);

   int lo,lc,no,nc;
   ZoneWindowUtc(utc,0,DST4_EU,InpLondonOpenMin,InpLondonCloseMin,lo,lc);
   ZoneWindowUtc(utc,-5,DST4_US,InpNewYorkOpenMin,InpNewYorkCloseMin,no,nc);
   int oo=MathMax(lo,no), oc=MathMin(lc,nc);

   double eq=AccountEquity();
   double dd=(g_equityHwm>0.0? 100.0*(g_equityHwm-eq)/g_equityHwm : 0.0);
   double atr=AtrAt(1);

   string s="APEX SESSION TREND (MQL4) v1.0.0\n";
   s=s+"-------------------------------------------\n";
   s=s+StringFormat("UTC %s\n",TimeToStr(utc,TIME_DATE|TIME_MINUTES));
   s=s+StringFormat("LON %02d:%02d-%02d:%02d  NY %02d:%02d-%02d:%02d  OVL %02d:%02d-%02d:%02d\n",
                    (lo/60+24)%24,((lo%60)+60)%60,(lc/60+24)%24,((lc%60)+60)%60,
                    (no/60+24)%24,((no%60)+60)%60,(nc/60+24)%24,((nc%60)+60)%60,
                    (oo/60+24)%24,((oo%60)+60)%60,(oc/60+24)%24,((oc%60)+60)%60);
   s=s+StringFormat("session : %s%s\n",(inW?"OPEN":"CLOSED"),
                    (inW? StringFormat(" (%d min left, entries %s)",left,(eOk?"ON":"OFF"))
                        : " ("+sr+")"));
   s=s+StringFormat("spread  : %.1f pts (median %.1f, cap %.1f)\n",
                    (Ask-Bid)/g_point,MedianSpread(),InpMaxSpreadPoints);
   s=s+StringFormat("vol     : ATR %.1f pts, pct %.0f%s\n",atr/g_point,AtrPercentile(atr),
                    (g_shockBarsLeft>0? StringFormat(" | SHOCK %d",g_shockBarsLeft):""));
   s=s+"-------------------------------------------\n";
   s=s+StringFormat("Eq %.2f | HWM %.2f | DD %.2f%% | size %.2fx\n",eq,g_equityHwm,dd,DeRiskFactor());
   s=s+StringFormat("day %+.2f | openRisk %.2f | streak %d | cooldown %s\n",
                    eq-g_dayStartEquity,OpenRiskMoney(),g_consecLosses,
                    (g_cooldownUntil>TimeCurrent()? TimeToStr(g_cooldownUntil,TIME_MINUTES):"no"));
   s=s+StringFormat("orders %d (L%d/S%d) | evals %d | entries %d\n",
                    CountPositions(0),CountPositions(1),CountPositions(-1),
                    (int)g_evaluations,(int)g_entries);
   Comment(s);
  }

//==================================================================//
//  CLOSED-TRADE STATISTICS (printed at deinit / end of backtest)     //
//==================================================================//
void PrintClosedTradeStats()
  {
   int total=OrdersHistoryTotal();
   double nets[];
   int n=0;
   ArrayResize(nets,total);
   for(int i=0;i<total;i++)
     {
      if(!OrderSelect(i,SELECT_BY_POS,MODE_HISTORY)) continue;
      if(OrderMagicNumber()!=InpMagic || OrderSymbol()!=Symbol()) continue;
      int t=OrderType();
      if(t!=OP_BUY && t!=OP_SELL) continue;
      nets[n]=OrderProfit()+OrderSwap()+OrderCommission();
      n++;
     }
   if(n==0) { Print("[APEX] no closed trades"); return; }
   ArrayResize(nets,n);

   double net=0,gp=0,gl=0,largestLoss=0;
   int wins=0;
   for(int i=0;i<n;i++)
     {
      net+=nets[i];
      if(nets[i]>=0) { wins++; gp+=nets[i]; }
      else { gl+=nets[i]; if(nets[i]<largestLoss) largestLoss=nets[i]; }
     }

   double dep=AccountBalance()-net;
   if(dep<=0) dep=10000.0;
   double eq=dep,peak=dep,maxDdMoney=0,maxDdPct=0,sumSq=0;
   for(int i=0;i<n;i++)
     {
      eq+=nets[i];
      if(eq>peak) peak=eq;
      double ddm=peak-eq;
      double ddp=(peak>0? 100.0*ddm/peak : 0);
      if(ddm>maxDdMoney) maxDdMoney=ddm;
      if(ddp>maxDdPct) maxDdPct=ddp;
      sumSq+=ddp*ddp;
     }

   int curL=0,worstL=0,curW=0,bestW=0;
   double curLM=0,worstLM=0;
   for(int i=0;i<n;i++)
     {
      if(nets[i]<0)
        {
         curL++; curLM+=nets[i]; curW=0;
         if(curL>worstL) worstL=curL;
         if(curLM<worstLM) worstLM=curLM;
        }
      else { curW++; curL=0; curLM=0; if(curW>bestW) bestW=curW; }
     }

   Print("=============== APEX RUN METRICS (MQL4) ===============");
   PrintFormat(" trades            : %d",n);
   PrintFormat(" net profit        : %.2f",net);
   PrintFormat(" profit factor     : %.3f",(MathAbs(gl)>0? gp/MathAbs(gl):0));
   PrintFormat(" expectancy/trade  : %.2f",net/n);
   PrintFormat(" win rate          : %.2f%%",100.0*wins/n);
   PrintFormat(" largest loss      : %.2f",largestLoss);
   PrintFormat(" max DD (closed)   : %.2f%% (%.2f)",maxDdPct,maxDdMoney);
   PrintFormat(" worst loss streak : %d trades, %.2f",worstL,worstLM);
   PrintFormat(" best win streak   : %d trades",bestW);
   PrintFormat(" Ulcer index       : %.3f",MathSqrt(sumSq/n));
   PrintFormat(" recovery factor   : %.3f",(maxDdMoney>0? net/maxDdMoney:0));
   Print(" NOTE: for Sharpe/Sortino on daily returns, export the trade list");
   Print("       and run tools/report.py - MQL4 has no equivalent of OnTester");
   Print("       statistics, so the Python tooling is authoritative.");
   Print("======================================================");
  }

double OnTester()
  {
   // MQL4's OnTester has no TesterStatistics; return a simple risk-adjusted
   // proxy. The authoritative optimisation objective lives in the MQL5 build.
   int total=OrdersHistoryTotal();
   double nets[];
   int n=0;
   ArrayResize(nets,total);
   for(int i=0;i<total;i++)
     {
      if(!OrderSelect(i,SELECT_BY_POS,MODE_HISTORY)) continue;
      if(OrderMagicNumber()!=InpMagic || OrderSymbol()!=Symbol()) continue;
      int t=OrderType();
      if(t!=OP_BUY && t!=OP_SELL) continue;
      nets[n]=OrderProfit()+OrderSwap()+OrderCommission();
      n++;
     }
   if(n<10) return(0.0);
   ArrayResize(nets,n);

   double net=0;
   for(int i=0;i<n;i++) net+=nets[i];
   if(net<=0.0) return(0.0);

   double dep=AccountBalance()-net;
   if(dep<=0) dep=10000.0;
   double eq=dep,peak=dep,maxDdPct=0;
   for(int i=0;i<n;i++)
     {
      eq+=nets[i];
      if(eq>peak) peak=eq;
      double ddp=(peak>0? 100.0*(peak-eq)/peak : 0);
      if(ddp>maxDdPct) maxDdPct=ddp;
     }
   if(maxDdPct>=25.0) return(0.0);

   double mean=net/n, dsum=0;
   int dn=0;
   for(int i=0;i<n;i++) if(nets[i]<0) { dsum+=nets[i]*nets[i]; dn++; }
   double dd=(dn>0? MathSqrt(dsum/n):0);
   double sortino=(dd>0? mean/dd : 0);

   return(sortino*MathSqrt(MathMin(n,500)/100.0)*(1.0-maxDdPct/25.0));
  }
//+------------------------------------------------------------------+
