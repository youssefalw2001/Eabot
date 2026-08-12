//+------------------------------------------------------------------+
//|                                                          Log.mqh |
//|   Level-filtered logging + gate-rejection histogram.              |
//|                                                                   |
//|   The rejection histogram is the single most useful diagnostic in  |
//|   a filtered EA: after a backtest it tells you WHICH gate is       |
//|   suppressing trades, so you can tell "no edge" apart from         |
//|   "filter mis-tuned" instead of guessing.                         |
//+------------------------------------------------------------------+
#ifndef APEX_LOG_MQH
#define APEX_LOG_MQH

#include <Apex/Config.mqh>

void ApexLog(const ENUM_LOG_LEVEL level,const string msg)
  {
   if(level>InpLogLevel) return;
   string tag="INFO";
   switch(level)
     {
      case LOG_ERROR: tag="ERROR"; break;
      case LOG_WARN:  tag="WARN";  break;
      case LOG_INFO:  tag="INFO";  break;
      case LOG_DEBUG: tag="DEBUG"; break;
      default: tag="LOG";
     }
   Print("[APEX][",tag,"] ",msg);
  }

class CApexRejectStats
  {
private:
   string            m_keys[64];
   long              m_counts[64];
   int               m_n;
public:
                     CApexRejectStats(void): m_n(0) {}

   void              Add(const string reason)
     {
      if(reason=="") return;
      for(int i=0;i<m_n;i++)
         if(m_keys[i]==reason) { m_counts[i]++; return; }
      if(m_n<64) { m_keys[m_n]=reason; m_counts[m_n]=1; m_n++; }
     }

   string            Report(void)
     {
      // simple insertion sort by count, descending
      int idx[64];
      for(int i=0;i<m_n;i++) idx[i]=i;
      for(int i=1;i<m_n;i++)
        {
         int k=idx[i], j=i-1;
         while(j>=0 && m_counts[idx[j]]<m_counts[k]) { idx[j+1]=idx[j]; j--; }
         idx[j+1]=k;
        }
      long total=0;
      for(int i=0;i<m_n;i++) total+=m_counts[i];
      if(total<=0) return "no gate rejections recorded";
      string s="gate rejections (bar evaluations):\n";
      for(int i=0;i<m_n;i++)
        {
         int k=idx[i];
         s+=StringFormat("    %-24s %8I64d  (%5.1f%%)\n",m_keys[k],m_counts[k],
                         100.0*(double)m_counts[k]/(double)total);
        }
      return s;
     }
  };

#endif // APEX_LOG_MQH
//+------------------------------------------------------------------+
