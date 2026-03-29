//+------------------------------------------------------------------+
//|                                        IchiDCA_ML_CCBSN.mq5      |
//|            ML-Optimized DCA + Ichimoku Cloud Break + CCBSN        |
//|            Version 3.0 - Adaptive DCA + Danger Zone Protection    |
//|            Author: Comarai (https://comarai.com)                  |
//+------------------------------------------------------------------+
#property copyright "IchiDCA ML CCBSN EA v3.0 - Comarai"
#property link      "https://comarai.com"
#property version   "3.00"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include "ml_params.mqh"

//+------------------------------------------------------------------+
//| ENUMS                                                            |
//+------------------------------------------------------------------+
enum ENUM_TRADE_DIR
{
   DIR_BOTH = 0,   // Buy & Sell
   DIR_BUY  = 1,   // Chi Buy
   DIR_SELL = 2    // Chi Sell
};

enum ENUM_VOL_REGIME
{
   VOL_LOW     = 0,
   VOL_MEDIUM  = 1,
   VOL_HIGH    = 2,
   VOL_EXTREME = 3
};

//+------------------------------------------------------------------+
//| INPUT PARAMETERS                                                 |
//+------------------------------------------------------------------+
// === Co ban ===
input int      InpMagicID           = 9196;       // Magic Number
input double   InpLots              = 0.01;       // Lot Size
input ENUM_TRADE_DIR InpTradeDir    = DIR_BOTH;   // Huong trade

// === Ichimoku ===
input int      InpIchiTenkan        = 9;          // Ichimoku Tenkan-sen
input int      InpIchiKijun         = 26;         // Ichimoku Kijun-sen
input int      InpIchiSenkou        = 52;         // Ichimoku Senkou Span B

// === EMA Trend Filter ===
input bool     InpUseEMAFilter      = true;       // Dung EMA Filter
input ENUM_TIMEFRAMES InpTFEMAFilter = PERIOD_CURRENT; // Timeframe EMA Filter
input int      InpEMAFast           = 34;         // EMA nhanh
input int      InpEMASlow           = 89;         // EMA cham

// === MACD Trend Filter ===
input bool     InpUseMACDFilter     = false;      // Dung MACD Filter
input ENUM_TIMEFRAMES InpTFMACDFilter = PERIOD_CURRENT;
input int      InpFastEMAMACD       = 30;
input int      InpSlowEMAMACD       = 50;
input int      InpSMAMACD           = 5;
input ENUM_APPLIED_PRICE InpAppliedPriceMACD = PRICE_WEIGHTED;

// === DCA (base values - ML overrides per regime) ===
input bool     InpUseDCA            = true;       // Bat DCA
input double   InpDCATPPips         = 50.0;       // TP chuoi DCA (pips)
input bool     InpDCANeedSignal     = true;       // DCA phai cung trend
input bool     InpDCAOutTime        = true;       // Cho DCA ngoai gio

// === Sniper ===
input bool     InpUseSniper         = true;
input int      InpOrders2StartSniper = 20;
input int      InpFirstOrdersSniper = 2;
input double   InpPercentSniper     = 10.0;
input double   InpTPSniper          = 5.0;

// === Risk Management ===
input double   InpMaxSpread         = 40.0;       // Max Spread (pips) - XAUUSD default 36
input double   InpMaxDrawdownMoney  = 0.0;        // Max DD tien ($, 0=tat)
input double   InpMaxDrawdownPct    = 0.0;        // Max DD % (0=tat)
input double   InpDailyLossLimit    = 0.0;        // Gioi han lo ngay ($)
input double   InpDailyProfitTarget = 0.0;        // Muc tieu loi ngay ($)
input double   InpTPPips            = 10.0;       // TP lenh don (pips)
input double   InpSLPips            = 0.0;        // SL lenh don (pips, 0=ko SL)

// === Equity Trailing ===
input bool     InpUseEquityTrail    = false;
input double   InpEquityTrailStart  = 15.0;
input double   InpEquityTrailStep   = 5.0;

// === CCBSN: Chot Cat Ban Som Nua ===
input bool     InpUsePartialClose   = true;       // Bat chot nua (CCBSN)
input double   InpPartialPercent    = 50.0;       // % lot chot
input bool     InpMoveSLToBE        = true;
input double   InpBEOffsetPips      = 1.0;

// === Trailing ===
input bool     InpUseTrailing       = true;
input double   InpTrailStartPips    = 10.0;
input double   InpTrailStepPips     = 5.0;
input bool     InpUseATRTrail       = false;
input ENUM_TIMEFRAMES InpATRTimeframe = PERIOD_M15;
input int      InpATRPeriod         = 14;
input double   InpATRMultiplier     = 1.5;

// === Anti-Detect ===
input bool     InpAntiDetect        = true;
input int      InpMinDelaySeconds   = 3;
input int      InpMaxDelaySeconds   = 15;
input int      InpMaxOrdersPerDay   = 10;
input int      InpDelayAfterClose   = 60;

// === Trading Time ===
input bool     InpUseTradingTime    = false;
input string   InpStartTime         = "08:00";
input string   InpEndTime           = "22:00";
input bool     InpCloseFriday       = false;
input int      InpCloseFridayHour   = 20;
input int      InpFilterStartHour   = 1;
input int      InpFilterEndHour     = 23;

// === ML Override ===
input bool     InpUseMLParams       = true;       // Dung ML parameters (tu ml_params.mqh)

//+------------------------------------------------------------------+
//| GLOBAL VARIABLES                                                 |
//+------------------------------------------------------------------+
CTrade         g_trade;
CPositionInfo  g_posInfo;

int            g_handleIchi   = INVALID_HANDLE;
int            g_handleEMAF   = INVALID_HANDLE;
int            g_handleEMAS   = INVALID_HANDLE;
int            g_handleMACD   = INVALID_HANDLE;
int            g_handleATR    = INVALID_HANDLE;
int            g_handleATR_ML = INVALID_HANDLE;  // ATR for ML regime detection

datetime       g_lastOrderTime     = 0;
datetime       g_lastCloseTime     = 0;
int            g_ordersOpenedToday  = 0;
int            g_lastDay            = -1;
double         g_dailyStartBalance  = 0;
double         g_maxEquity          = 0;
datetime       g_nextAllowedTime    = 0;
datetime       g_lastBarTime        = 0;
int            g_cachedSignal       = 0;

// CCBSN State
bool           g_buyPartialDone     = false;
bool           g_sellPartialDone    = false;
double         g_buyTrailSL         = 0;
double         g_sellTrailSL        = 0;
double         g_buyAvgAfterPartial = 0;
double         g_sellAvgAfterPartial = 0;

// ML State
ENUM_VOL_REGIME g_currentRegime     = VOL_MEDIUM;
double         g_currentATR         = 0;
int            g_mlLogHandle        = INVALID_HANDLE;

// Anti-detect
string         g_comments[];

//+------------------------------------------------------------------+
//| Expert initialization                                            |
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
//| Auto-detect correct filling type for broker                      |
//+------------------------------------------------------------------+
ENUM_ORDER_TYPE_FILLING GetFillingType()
{
   // Get symbol filling modes
   long fillModes = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   
   // Check FOK first (most common)
   if((fillModes & SYMBOL_FILLING_FOK) != 0)
   {
      Print("Filling mode: FOK");
      return ORDER_FILLING_FOK;
   }
   // Then IOC
   if((fillModes & SYMBOL_FILLING_IOC) != 0)
   {
      Print("Filling mode: IOC");
      return ORDER_FILLING_IOC;
   }
   // Fallback: RETURN (works on most brokers including Exness)
   Print("Filling mode: RETURN (fallback)");
   return ORDER_FILLING_RETURN;
}

int OnInit()
{
   g_trade.SetExpertMagicNumber(InpMagicID);
   g_trade.SetDeviationInPoints(10);
   g_trade.SetTypeFilling(GetFillingType());
   
   // Ichimoku
   g_handleIchi = iIchimoku(_Symbol, PERIOD_M5, InpIchiTenkan, InpIchiKijun, InpIchiSenkou);
   if(g_handleIchi == INVALID_HANDLE) { Print("FATAL: Ichimoku failed!"); return INIT_FAILED; }
   
   // ATR for CCBSN trailing
   if(InpUseATRTrail)
   {
      g_handleATR = iATR(_Symbol, InpATRTimeframe, InpATRPeriod);
      if(g_handleATR == INVALID_HANDLE) Print("WARNING: ATR trail failed, using fixed.");
   }
   
   // ATR for ML regime detection (M5, 14 period)
   if(InpUseMLParams)
   {
      g_handleATR_ML = iATR(_Symbol, PERIOD_M5, 14);
      if(g_handleATR_ML == INVALID_HANDLE) Print("WARNING: ML ATR failed, using default regime.");
   }
   
   // EMA Filter
   if(InpUseEMAFilter)
   {
      ENUM_TIMEFRAMES emaTF = (InpTFEMAFilter == PERIOD_CURRENT) ? PERIOD_M5 : InpTFEMAFilter;
      g_handleEMAF = iMA(_Symbol, emaTF, InpEMAFast, 0, MODE_EMA, PRICE_CLOSE);
      g_handleEMAS = iMA(_Symbol, emaTF, InpEMASlow, 0, MODE_EMA, PRICE_CLOSE);
      if(g_handleEMAF == INVALID_HANDLE || g_handleEMAS == INVALID_HANDLE)
      { Print("FATAL: EMA failed!"); return INIT_FAILED; }
   }
   
   // MACD Filter
   if(InpUseMACDFilter)
   {
      ENUM_TIMEFRAMES macdTF = (InpTFMACDFilter == PERIOD_CURRENT) ? PERIOD_M5 : InpTFMACDFilter;
      g_handleMACD = iMACD(_Symbol, macdTF, InpFastEMAMACD, InpSlowEMAMACD, InpSMAMACD, InpAppliedPriceMACD);
      if(g_handleMACD == INVALID_HANDLE) { Print("FATAL: MACD failed!"); return INIT_FAILED; }
   }
   
   // Init comment pool
   InitCommentPool();
   
   // Open ML log file
   if(InpUseMLParams)
   {
      string logName = "ML_DCA_Log_" + _Symbol + "_" + IntegerToString(InpMagicID) + ".csv";
      g_mlLogHandle = FileOpen(logName, FILE_WRITE|FILE_CSV|FILE_COMMON, ',');
      if(g_mlLogHandle != INVALID_HANDLE)
         FileWrite(g_mlLogHandle, "Time", "Action", "Regime", "ATR", "Distance", "LotUsed", 
                   "TotalLots", "TotalDist", "Orders", "AvgPrice", "CurrentPrice");
   }
   
   g_dailyStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   MqlDateTime dt; TimeCurrent(dt);
   g_lastDay = dt.day;
   g_ordersOpenedToday = 0;
   
   Print("==============================================");
   Print("IchiDCA ML CCBSN EA v3.0 - Comarai.com");
   Print("Symbol: ", _Symbol, " | Magic: ", InpMagicID);
   Print("ML Params: ", InpUseMLParams ? "ON" : "OFF");
   Print("Lots: ", InpLots, " | Max Spread: ", InpMaxSpread, "p");
   Print("CCBSN: ", InpUsePartialClose ? "ON" : "OFF");
   Print("Anti-Detect: ", InpAntiDetect ? "ON" : "OFF");
   Print("==============================================");
   
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_handleIchi != INVALID_HANDLE) IndicatorRelease(g_handleIchi);
   if(g_handleEMAF != INVALID_HANDLE) IndicatorRelease(g_handleEMAF);
   if(g_handleEMAS != INVALID_HANDLE) IndicatorRelease(g_handleEMAS);
   if(g_handleMACD != INVALID_HANDLE) IndicatorRelease(g_handleMACD);
   if(g_handleATR  != INVALID_HANDLE) IndicatorRelease(g_handleATR);
   if(g_handleATR_ML != INVALID_HANDLE) IndicatorRelease(g_handleATR_ML);
   if(g_mlLogHandle != INVALID_HANDLE) FileClose(g_mlLogHandle);
   Print("IchiDCA ML CCBSN deinitialized. Reason: ", reason);
}

//+------------------------------------------------------------------+
//| UTILITY FUNCTIONS                                                |
//+------------------------------------------------------------------+
void InitCommentPool()
{
   ArrayResize(g_comments, 12);
   g_comments[0]  = "manual trade"; g_comments[1]  = "scalp entry";
   g_comments[2]  = "trend follow"; g_comments[3]  = "breakout";
   g_comments[4]  = "pullback";     g_comments[5]  = "retest";
   g_comments[6]  = "momentum";     g_comments[7]  = "swing";
   g_comments[8]  = "position";     g_comments[9]  = "dip buy";
   g_comments[10] = "rally sell";   g_comments[11] = "range trade";
}

string GetRandomComment()
{
   if(!InpAntiDetect) return "IchiDCA_ML";
   return g_comments[MathRand() % ArraySize(g_comments)];
}

double GetPipPoint()
{
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   if(digits <= 3) { if(digits == 2 || digits == 3) return 0.1; if(digits == 1) return 1.0; }
   if(digits == 5) return _Point * 10;
   if(digits == 4) return _Point;
   return _Point;
}

double GetSpreadPips()
{
   return (SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID)) / GetPipPoint();
}

double NormLots(double lots)
{
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   lots = MathMax(lots, minLot); lots = MathMin(lots, maxLot);
   lots = MathRound(lots / step) * step;
   return NormalizeDouble(lots, 2);
}

int CountOrders(ENUM_POSITION_TYPE type)
{
   int count = 0;
   for(int i = PositionsTotal()-1; i >= 0; i--)
   { if(g_posInfo.SelectByIndex(i)) { if(g_posInfo.Symbol()!=_Symbol || g_posInfo.Magic()!=InpMagicID) continue; if(g_posInfo.PositionType()==type) count++; } }
   return count;
}

int CountAllOrders()
{
   int count = 0;
   for(int i = PositionsTotal()-1; i >= 0; i--)
   { if(g_posInfo.SelectByIndex(i)) { if(g_posInfo.Symbol()!=_Symbol || g_posInfo.Magic()!=InpMagicID) continue; count++; } }
   return count;
}

double GetFloatingProfit(ENUM_POSITION_TYPE type = -1)
{
   double total = 0;
   for(int i = PositionsTotal()-1; i >= 0; i--)
   { if(g_posInfo.SelectByIndex(i)) { if(g_posInfo.Symbol()!=_Symbol || g_posInfo.Magic()!=InpMagicID) continue; if(type!=-1 && g_posInfo.PositionType()!=type) continue; total += g_posInfo.Profit()+g_posInfo.Swap()+g_posInfo.Commission(); } }
   return total;
}

double GetAveragePrice(ENUM_POSITION_TYPE type)
{
   double totalLots = 0, totalValue = 0;
   for(int i = PositionsTotal()-1; i >= 0; i--)
   { if(g_posInfo.SelectByIndex(i)) { if(g_posInfo.Symbol()!=_Symbol || g_posInfo.Magic()!=InpMagicID) continue; if(g_posInfo.PositionType()!=type) continue; totalLots += g_posInfo.Volume(); totalValue += g_posInfo.PriceOpen()*g_posInfo.Volume(); } }
   if(totalLots > 0) return totalValue / totalLots;
   return 0;
}

double GetLastEntryPrice(ENUM_POSITION_TYPE type)
{
   datetime lastTime = 0; double lastPrice = 0;
   for(int i = PositionsTotal()-1; i >= 0; i--)
   { if(g_posInfo.SelectByIndex(i)) { if(g_posInfo.Symbol()!=_Symbol || g_posInfo.Magic()!=InpMagicID) continue; if(g_posInfo.PositionType()!=type) continue; if(g_posInfo.Time()>lastTime) { lastTime=g_posInfo.Time(); lastPrice=g_posInfo.PriceOpen(); } } }
   return lastPrice;
}

double GetTotalLots(ENUM_POSITION_TYPE type)
{
   double total = 0;
   for(int i = PositionsTotal()-1; i >= 0; i--)
   { if(g_posInfo.SelectByIndex(i)) { if(g_posInfo.Symbol()!=_Symbol || g_posInfo.Magic()!=InpMagicID) continue; if(g_posInfo.PositionType()!=type) continue; total += g_posInfo.Volume(); } }
   return total;
}

void CloseAllByType(ENUM_POSITION_TYPE type)
{
   for(int retry = 0; retry < 3; retry++)
   {
      int remaining = 0;
      for(int i = PositionsTotal()-1; i >= 0; i--)
      {
         if(!g_posInfo.SelectByIndex(i)) continue;
         if(g_posInfo.Symbol()!=_Symbol || g_posInfo.Magic()!=InpMagicID) continue;
         if(g_posInfo.PositionType()!=type) continue;
         
         if(!g_trade.PositionClose(g_posInfo.Ticket()))
         {
            Print("CLOSE FAILED ticket=", g_posInfo.Ticket(), " err=", g_trade.ResultRetcode(),
                  " - ", g_trade.ResultRetcodeDescription());
            remaining++;
         }
      }
      if(remaining == 0) break;
      Sleep(500); // Wait before retry
   }
   g_lastCloseTime = TimeCurrent();
}

void CloseAllOrders()
{
   for(int retry = 0; retry < 3; retry++)
   {
      int remaining = 0;
      for(int i = PositionsTotal()-1; i >= 0; i--)
      {
         if(!g_posInfo.SelectByIndex(i)) continue;
         if(g_posInfo.Symbol()!=_Symbol || g_posInfo.Magic()!=InpMagicID) continue;
         
         if(!g_trade.PositionClose(g_posInfo.Ticket()))
         {
            Print("CLOSE FAILED ticket=", g_posInfo.Ticket(), " err=", g_trade.ResultRetcode(),
                  " - ", g_trade.ResultRetcodeDescription());
            remaining++;
         }
      }
      if(remaining == 0) break;
      Sleep(500);
   }
   g_lastCloseTime = TimeCurrent();
}

//+------------------------------------------------------------------+
//| ML: Detect volatility regime from ATR                            |
//+------------------------------------------------------------------+
ENUM_VOL_REGIME DetectVolatilityRegime()
{
   if(!InpUseMLParams || g_handleATR_ML == INVALID_HANDLE) return VOL_MEDIUM;
   
   double atr[];
   ArraySetAsSeries(atr, true);
   if(CopyBuffer(g_handleATR_ML, 0, 0, 2, atr) < 2) return VOL_MEDIUM;
   
   g_currentATR = atr[1]; // Use completed bar ATR
   
   if(g_currentATR < ML_ATR_LOW_THRESHOLD)     return VOL_LOW;
   if(g_currentATR < ML_ATR_MED_THRESHOLD)     return VOL_MEDIUM;
   if(g_currentATR < ML_ATR_HIGH_THRESHOLD)     return VOL_HIGH;
   return VOL_EXTREME;
}

string RegimeToString(ENUM_VOL_REGIME r)
{
   switch(r)
   {
      case VOL_LOW:     return "LOW";
      case VOL_MEDIUM:  return "MED";
      case VOL_HIGH:    return "HIGH";
      case VOL_EXTREME: return "EXTREME";
   }
   return "UNKNOWN";
}

//+------------------------------------------------------------------+
//| ML: Get DCA distance for current regime                          |
//+------------------------------------------------------------------+
double GetMLDCADistance()
{
   switch(g_currentRegime)
   {
      case VOL_LOW:     return ML_DCA_DIST_LOW_VOL;
      case VOL_MEDIUM:  return ML_DCA_DIST_MED_VOL;
      case VOL_HIGH:    return ML_DCA_DIST_HIGH_VOL;
      case VOL_EXTREME: return ML_DCA_DIST_EXTREME;
   }
   return ML_DCA_DIST_MED_VOL;
}

double GetMLLotMultiplier()
{
   switch(g_currentRegime)
   {
      case VOL_LOW:     return ML_LOT_MULT_LOW_VOL;
      case VOL_MEDIUM:  return ML_LOT_MULT_MED_VOL;
      case VOL_HIGH:    return ML_LOT_MULT_HIGH_VOL;
      case VOL_EXTREME: return ML_LOT_MULT_EXTREME;
   }
   return ML_LOT_MULT_MED_VOL;
}

int GetMLMaxDCA()
{
   switch(g_currentRegime)
   {
      case VOL_LOW:     return ML_MAX_DCA_LOW_VOL;
      case VOL_MEDIUM:  return ML_MAX_DCA_MED_VOL;
      case VOL_HIGH:    return ML_MAX_DCA_HIGH_VOL;
      case VOL_EXTREME: return ML_MAX_DCA_EXTREME;
   }
   return ML_MAX_DCA_MED_VOL;
}

//+------------------------------------------------------------------+
//| ML: Danger Zone Check                                            |
//+------------------------------------------------------------------+
bool IsDangerZone(ENUM_POSITION_TYPE type)
{
   if(!InpUseMLParams) return false;
   
   double totalLots = GetTotalLots(type);
   double avgPrice  = GetAveragePrice(type);
   if(avgPrice <= 0) return false;
   
   double pip = GetPipPoint();
   double currentPrice = (type == POSITION_TYPE_BUY) ? 
      SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   
   double distPips;
   if(type == POSITION_TYPE_BUY)
      distPips = (avgPrice - currentPrice) / pip;
   else
      distPips = (currentPrice - avgPrice) / pip;
   
   if(distPips < 0) distPips = 0; // Position is in profit
   
   // Emergency cut: close ALL if extreme danger
   if(totalLots >= ML_EMERGENCY_CUT_LOTS && distPips >= ML_EMERGENCY_CUT_DIST)
   {
      Print("!!! ML EMERGENCY CUT: lots=", DoubleToString(totalLots,2), 
            " dist=", DoubleToString(distPips,1), "p -> CLOSING ALL");
      LogMLAction("EMERGENCY_CUT", totalLots, distPips, CountOrders(type));
      CloseAllByType(type);
      return true;
   }
   
   // Max total lots check
   if(totalLots >= ML_MAX_TOTAL_LOTS)
   {
      Print(">>> ML DANGER: Total lots ", DoubleToString(totalLots,2), " >= ", ML_MAX_TOTAL_LOTS, " -> DCA STOPPED");
      return true;
   }
   
   // Distance danger zone
   if(distPips >= ML_DANGER_ZONE_DIST)
   {
      Print(">>> ML DANGER: Distance ", DoubleToString(distPips,1), "p >= ", ML_DANGER_ZONE_DIST, "p -> DCA STOPPED");
      return true;
   }
   
   // Combined danger: lots > threshold AND distance > 50p
   if(totalLots >= ML_DANGER_ZONE_LOTS && distPips >= 50.0)
   {
      Print(">>> ML DANGER: Combined lots=", DoubleToString(totalLots,2), 
            " dist=", DoubleToString(distPips,1), "p -> DCA STOPPED");
      return true;
   }
   
   return false;
}

//+------------------------------------------------------------------+
//| ML: Log action for analysis                                      |
//+------------------------------------------------------------------+
void LogMLAction(string action, double lots, double dist, int orders)
{
   if(g_mlLogHandle == INVALID_HANDLE) return;
   FileWrite(g_mlLogHandle, TimeToString(TimeCurrent()), action,
             RegimeToString(g_currentRegime), DoubleToString(g_currentATR,4),
             DoubleToString(GetMLDCADistance(),1), DoubleToString(lots,2),
             DoubleToString(GetTotalLots(POSITION_TYPE_BUY)+GetTotalLots(POSITION_TYPE_SELL),2),
             DoubleToString(dist,1), IntegerToString(orders),
             "", DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_BID),2));
   FileFlush(g_mlLogHandle);
}

//+------------------------------------------------------------------+
//| ICHIMOKU SIGNAL                                                  |
//+------------------------------------------------------------------+
int GetIchimokuSignal()
{
   double tenkan[], kijun[], spanA[], spanB[];
   ArraySetAsSeries(tenkan, true); ArraySetAsSeries(kijun, true);
   ArraySetAsSeries(spanA, true);  ArraySetAsSeries(spanB, true);
   if(CopyBuffer(g_handleIchi, 0, 0, 3, tenkan) < 3) return 0;
   if(CopyBuffer(g_handleIchi, 1, 0, 3, kijun)  < 3) return 0;
   if(CopyBuffer(g_handleIchi, 2, 0, 3, spanA)  < 3) return 0;
   if(CopyBuffer(g_handleIchi, 3, 0, 3, spanB)  < 3) return 0;
   
   double close[];
   ArraySetAsSeries(close, true);
   if(CopyClose(_Symbol, PERIOD_M5, 0, 3, close) < 3) return 0;
   
   double cloudTop1 = MathMax(spanA[1], spanB[1]);
   double cloudBot1 = MathMin(spanA[1], spanB[1]);
   double cloudTop2 = MathMax(spanA[2], spanB[2]);
   double cloudBot2 = MathMin(spanA[2], spanB[2]);
   
   bool buyBreak = (close[2] <= cloudTop2) && (close[1] > cloudTop1);
   bool buyTrend = (tenkan[1] > kijun[1]);
   if(buyBreak && buyTrend) return +1;
   
   bool sellBreak = (close[2] >= cloudBot2) && (close[1] < cloudBot1);
   bool sellTrend = (tenkan[1] < kijun[1]);
   if(sellBreak && sellTrend) return -1;
   
   return 0;
}

int GetIchimokuTrend()
{
   double spanA[], spanB[], close[];
   ArraySetAsSeries(spanA, true); ArraySetAsSeries(spanB, true); ArraySetAsSeries(close, true);
   if(CopyBuffer(g_handleIchi, 2, 0, 2, spanA) < 2) return 0;
   if(CopyBuffer(g_handleIchi, 3, 0, 2, spanB) < 2) return 0;
   if(CopyClose(_Symbol, PERIOD_M5, 0, 2, close) < 2) return 0;
   double cloudTop = MathMax(spanA[1], spanB[1]);
   double cloudBot = MathMin(spanA[1], spanB[1]);
   if(close[1] > cloudTop) return +1;
   if(close[1] < cloudBot) return -1;
   return 0;
}

int GetEMATrend()
{
   if(!InpUseEMAFilter) return 0;
   double emaFast[], emaSlow[];
   ArraySetAsSeries(emaFast, true); ArraySetAsSeries(emaSlow, true);
   if(CopyBuffer(g_handleEMAF, 0, 0, 2, emaFast) < 2) return 0;
   if(CopyBuffer(g_handleEMAS, 0, 0, 2, emaSlow) < 2) return 0;
   if(emaFast[1] > emaSlow[1]) return +1;
   if(emaFast[1] < emaSlow[1]) return -1;
   return 0;
}

int GetMACDTrend()
{
   if(!InpUseMACDFilter || g_handleMACD == INVALID_HANDLE) return 0;
   double macdMain[], macdSignal[];
   ArraySetAsSeries(macdMain, true); ArraySetAsSeries(macdSignal, true);
   if(CopyBuffer(g_handleMACD, 0, 0, 2, macdMain) < 2) return 0;
   if(CopyBuffer(g_handleMACD, 1, 0, 2, macdSignal) < 2) return 0;
   if(macdMain[1] > macdSignal[1]) return +1;
   if(macdMain[1] < macdSignal[1]) return -1;
   return 0;
}

bool IsSpreadOK() { return (GetSpreadPips() <= InpMaxSpread); }

bool IsTradingTimeOK()
{
   MqlDateTime dt; TimeCurrent(dt);
   if(dt.hour < InpFilterStartHour || dt.hour > InpFilterEndHour) return false;
   if(!InpUseTradingTime) return true;
   string currentTime = StringFormat("%02d:%02d", dt.hour, dt.min);
   return (currentTime >= InpStartTime && currentTime <= InpEndTime);
}

bool CanOpenNewOrder()
{
   if(!InpAntiDetect) return true;
   if(g_ordersOpenedToday >= InpMaxOrdersPerDay) return false;
   if(TimeCurrent() < g_nextAllowedTime) return false;
   if(g_lastCloseTime > 0 && (TimeCurrent() - g_lastCloseTime) < InpDelayAfterClose) return false;
   return true;
}

void SetRandomDelay()
{
   if(!InpAntiDetect) return;
   g_nextAllowedTime = TimeCurrent() + InpMinDelaySeconds + (MathRand() % (InpMaxDelaySeconds - InpMinDelaySeconds + 1));
}

void CheckDailyReset()
{
   MqlDateTime dt; TimeCurrent(dt);
   if(dt.day != g_lastDay)
   { g_lastDay = dt.day; g_ordersOpenedToday = 0; g_dailyStartBalance = AccountInfoDouble(ACCOUNT_BALANCE); }
}

bool IsRiskBreached()
{
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   
   if(InpDailyLossLimit > 0 && (equity - g_dailyStartBalance) <= -InpDailyLossLimit) return true;
   if(InpMaxDrawdownMoney > 0 && (balance - equity) >= InpMaxDrawdownMoney) { CloseAllOrders(); return true; }
   if(InpMaxDrawdownPct > 0 && balance > 0 && ((balance-equity)/balance*100) >= InpMaxDrawdownPct) { CloseAllOrders(); return true; }
   if(InpDailyProfitTarget > 0 && (equity - g_dailyStartBalance) >= InpDailyProfitTarget) return true;
   return false;
}

bool IsNewBar()
{
   datetime barTime = iTime(_Symbol, PERIOD_M5, 0);
   if(barTime == 0) return false;
   if(barTime != g_lastBarTime) { g_lastBarTime = barTime; return true; }
   return false;
}

//+------------------------------------------------------------------+
//| PLACE ORDER                                                      |
//+------------------------------------------------------------------+
bool PlaceOrder(ENUM_POSITION_TYPE type, double lots, double tpPips, double slPips, string comment)
{
   lots = NormLots(lots);
   double pip = GetPipPoint();
   double price, tp = 0, sl = 0;
   
   if(type == POSITION_TYPE_BUY)
   {
      price = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      if(tpPips > 0) tp = price + tpPips * pip;
      if(slPips > 0) sl = price - slPips * pip;
      if(!g_trade.Buy(lots, _Symbol, price, sl, tp, comment)) { Print("BUY FAILED: ", g_trade.ResultRetcode()); return false; }
   }
   else
   {
      price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      if(tpPips > 0) tp = price - tpPips * pip;
      if(slPips > 0) sl = price + slPips * pip;
      if(!g_trade.Sell(lots, _Symbol, price, sl, tp, comment)) { Print("SELL FAILED: ", g_trade.ResultRetcode()); return false; }
   }
   
   g_lastOrderTime = TimeCurrent();
   g_ordersOpenedToday++;
   return true;
}

//+------------------------------------------------------------------+
//| CCBSN: ATR Trail Distance                                       |
//+------------------------------------------------------------------+
double GetATRTrailDistance()
{
   if(!InpUseATRTrail || g_handleATR == INVALID_HANDLE) return InpTrailStepPips * GetPipPoint();
   double atr[]; ArraySetAsSeries(atr, true);
   if(CopyBuffer(g_handleATR, 0, 0, 2, atr) < 2) return InpTrailStepPips * GetPipPoint();
   return atr[1] * InpATRMultiplier;
}

//+------------------------------------------------------------------+
//| CCBSN: Partial Close                                             |
//+------------------------------------------------------------------+
void PartialCloseByType(ENUM_POSITION_TYPE type)
{
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   int closedCount = 0;
   
   for(int i = PositionsTotal()-1; i >= 0; i--)
   {
      if(!g_posInfo.SelectByIndex(i)) continue;
      if(g_posInfo.Symbol()!=_Symbol || g_posInfo.Magic()!=InpMagicID) continue;
      if(g_posInfo.PositionType()!=type) continue;
      
      double currentLots = g_posInfo.Volume();
      double closeLots = MathFloor(currentLots * InpPartialPercent / 100.0 / lotStep) * lotStep;
      closeLots = NormalizeDouble(closeLots, 2);
      if(closeLots < minLot) continue;
      
      double remainLots = currentLots - closeLots;
      if(remainLots < minLot) { closeLots = currentLots - minLot; closeLots = MathFloor(closeLots/lotStep)*lotStep; closeLots = NormalizeDouble(closeLots,2); if(closeLots < minLot) continue; }
      
      if(g_trade.PositionClosePartial(g_posInfo.Ticket(), closeLots))
      {
         closedCount++;
         Print("CCBSN PARTIAL OK: ticket=", g_posInfo.Ticket(), " closed=", closeLots);
      }
      else
      {
         Print("CCBSN PARTIAL FAILED: ticket=", g_posInfo.Ticket(), " err=", g_trade.ResultRetcode(),
               " - ", g_trade.ResultRetcodeDescription());
      }
   }
   
   if(closedCount > 0)
   {
      if(type == POSITION_TYPE_BUY) { g_buyPartialDone = true; g_buyAvgAfterPartial = GetAveragePrice(POSITION_TYPE_BUY); }
      else { g_sellPartialDone = true; g_sellAvgAfterPartial = GetAveragePrice(POSITION_TYPE_SELL); }
      if(InpMoveSLToBE) MoveSLToBreakeven(type);
      LogMLAction("CCBSN_PARTIAL", GetTotalLots(type), 0, CountOrders(type));
   }
}

void MoveSLToBreakeven(ENUM_POSITION_TYPE type)
{
   double pip = GetPipPoint();
   double avgPrice = (type == POSITION_TYPE_BUY) ? g_buyAvgAfterPartial : g_sellAvgAfterPartial;
   if(avgPrice <= 0) avgPrice = GetAveragePrice(type);
   
   double newSL = (type == POSITION_TYPE_BUY) ? avgPrice + InpBEOffsetPips*pip : avgPrice - InpBEOffsetPips*pip;
   newSL = NormalizeDouble(newSL, (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS));
   
   for(int i = PositionsTotal()-1; i >= 0; i--)
   {
      if(!g_posInfo.SelectByIndex(i)) continue;
      if(g_posInfo.Symbol()!=_Symbol || g_posInfo.Magic()!=InpMagicID) continue;
      if(g_posInfo.PositionType()!=type) continue;
      
      bool shouldModify = false;
      if(type == POSITION_TYPE_BUY) shouldModify = (g_posInfo.StopLoss() < newSL || g_posInfo.StopLoss() == 0);
      else shouldModify = (g_posInfo.StopLoss() > newSL || g_posInfo.StopLoss() == 0);
      
      if(shouldModify) g_trade.PositionModify(g_posInfo.Ticket(), newSL, 0);
   }
   
   if(type == POSITION_TYPE_BUY) g_buyTrailSL = newSL; else g_sellTrailSL = newSL;
}

//+------------------------------------------------------------------+
//| CCBSN: Trailing Stop                                             |
//+------------------------------------------------------------------+
void ProcessTrailingStop()
{
   if(!InpUseTrailing) return;
   double pip = GetPipPoint();
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   double trailDist = GetATRTrailDistance();
   double trailStartDist = InpTrailStartPips * pip;
   
   // Trail BUY
   if(g_buyPartialDone)
   {
      if(CountOrders(POSITION_TYPE_BUY) == 0) { ResetCCBSNState(POSITION_TYPE_BUY); }
      else
      {
         double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         if((bid - g_buyAvgAfterPartial) >= trailStartDist)
         {
            double proposedSL = NormalizeDouble(bid - trailDist, digits);
            if(proposedSL > g_buyTrailSL)
            {
               g_buyTrailSL = proposedSL;
               for(int i = PositionsTotal()-1; i >= 0; i--)
               { if(g_posInfo.SelectByIndex(i) && g_posInfo.Symbol()==_Symbol && g_posInfo.Magic()==InpMagicID && g_posInfo.PositionType()==POSITION_TYPE_BUY)
                 if(g_posInfo.StopLoss() < proposedSL || g_posInfo.StopLoss()==0) g_trade.PositionModify(g_posInfo.Ticket(), proposedSL, 0); }
            }
         }
      }
   }
   
   // Trail SELL
   if(g_sellPartialDone)
   {
      if(CountOrders(POSITION_TYPE_SELL) == 0) { ResetCCBSNState(POSITION_TYPE_SELL); }
      else
      {
         double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         if((g_sellAvgAfterPartial - ask) >= trailStartDist)
         {
            double proposedSL = NormalizeDouble(ask + trailDist, digits);
            if(g_sellTrailSL == 0 || proposedSL < g_sellTrailSL)
            {
               g_sellTrailSL = proposedSL;
               for(int i = PositionsTotal()-1; i >= 0; i--)
               { if(g_posInfo.SelectByIndex(i) && g_posInfo.Symbol()==_Symbol && g_posInfo.Magic()==InpMagicID && g_posInfo.PositionType()==POSITION_TYPE_SELL)
                 if(g_posInfo.StopLoss() > proposedSL || g_posInfo.StopLoss()==0) g_trade.PositionModify(g_posInfo.Ticket(), proposedSL, 0); }
            }
         }
      }
   }
}

void ResetCCBSNState(ENUM_POSITION_TYPE type)
{
   if(type == POSITION_TYPE_BUY) { g_buyPartialDone=false; g_buyTrailSL=0; g_buyAvgAfterPartial=0; }
   else { g_sellPartialDone=false; g_sellTrailSL=0; g_sellAvgAfterPartial=0; }
   g_lastCloseTime = TimeCurrent();
}

//+------------------------------------------------------------------+
//| Equity Trailing                                                  |
//+------------------------------------------------------------------+
void ProcessEquityTrailing()
{
   if(!InpUseEquityTrail) return;
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   if(equity >= balance + InpEquityTrailStart) { if(g_maxEquity==0 || equity > g_maxEquity) g_maxEquity = equity; }
   if(g_maxEquity > 0)
   {
      if(equity <= g_maxEquity - InpEquityTrailStep) { CloseAllOrders(); g_maxEquity = 0; }
      if(CountAllOrders() == 0) g_maxEquity = 0;
   }
}

//+------------------------------------------------------------------+
//| CHECK DCA TP                                                     |
//+------------------------------------------------------------------+
void CheckDCATP()
{
   if(InpDCATPPips <= 0) return;
   double pip = GetPipPoint();
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   
   int buyCount = CountOrders(POSITION_TYPE_BUY);
   if(buyCount > 0 && !g_buyPartialDone)
   {
      double avgPrice = GetAveragePrice(POSITION_TYPE_BUY);
      double profitPips = (SymbolInfoDouble(_Symbol, SYMBOL_BID) - avgPrice) / pip;
      double tpTarget = (buyCount > 1) ? InpDCATPPips : InpTPPips;
      if(tpTarget <= 0) tpTarget = InpDCATPPips;
      
      if(profitPips >= tpTarget)
      {
         if(InpUsePartialClose) PartialCloseByType(POSITION_TYPE_BUY);
         else CloseAllByType(POSITION_TYPE_BUY);
         SetRandomDelay();
      }
   }
   
   int sellCount = CountOrders(POSITION_TYPE_SELL);
   if(sellCount > 0 && !g_sellPartialDone)
   {
      double avgPrice = GetAveragePrice(POSITION_TYPE_SELL);
      double profitPips = (avgPrice - SymbolInfoDouble(_Symbol, SYMBOL_ASK)) / pip;
      double tpTarget = (sellCount > 1) ? InpDCATPPips : InpTPPips;
      if(tpTarget <= 0) tpTarget = InpDCATPPips;
      
      if(profitPips >= tpTarget)
      {
         if(InpUsePartialClose) PartialCloseByType(POSITION_TYPE_SELL);
         else CloseAllByType(POSITION_TYPE_SELL);
         SetRandomDelay();
      }
   }
}

//+------------------------------------------------------------------+
//| PROCESS DCA (ML-Enhanced)                                        |
//+------------------------------------------------------------------+
void ProcessDCA()
{
   if(!InpUseDCA) return;
   if(g_buyPartialDone || g_sellPartialDone) return;
   if(!IsSpreadOK() || !CanOpenNewOrder()) return;
   if(!InpDCAOutTime && !IsTradingTimeOK()) return;
   
   double pip = GetPipPoint();
   
   // ML parameters
   double mlDistance = InpUseMLParams ? GetMLDCADistance() : 10.0;
   double mlLotMulti = InpUseMLParams ? GetMLLotMultiplier() : 1.0;
   int mlMaxDCA = InpUseMLParams ? GetMLMaxDCA() : 5;
   
   // DCA BUY
   int buyCount = CountOrders(POSITION_TYPE_BUY);
   if(buyCount > 0 && buyCount < mlMaxDCA + 1)
   {
      if(InpTradeDir != DIR_SELL)
      {
         // ML Danger Zone Check
         if(InpUseMLParams && IsDangerZone(POSITION_TYPE_BUY)) return;
         
         bool dcaBuyOK = true;
         if(InpDCANeedSignal)
         {
            if(GetIchimokuTrend() != +1) dcaBuyOK = false;
            if(GetEMATrend() == -1) dcaBuyOK = false;
         }
         
         if(dcaBuyOK)
         {
            double lastPrice = GetLastEntryPrice(POSITION_TYPE_BUY);
            double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
            
            // ML-adjusted distance (increases per DCA level)
            double distance = mlDistance;
            for(int i = 1; i < buyCount; i++)
               distance *= ML_DCA_DIST_MULTIPLIER;
            
            if(lastPrice - ask >= distance * pip)
            {
               double dcaLots = InpLots;
               for(int i = 0; i < buyCount; i++)
                  dcaLots *= mlLotMulti;
               
               Print(">>> ML DCA BUY #", buyCount+1, " regime=", RegimeToString(g_currentRegime),
                     " dist=", DoubleToString(distance,1), "p lots=", NormLots(dcaLots));
               LogMLAction("DCA_BUY", dcaLots, distance, buyCount+1);
               PlaceOrder(POSITION_TYPE_BUY, dcaLots, 0, InpSLPips, GetRandomComment());
               SetRandomDelay();
            }
         }
      }
   }
   
   // DCA SELL
   int sellCount = CountOrders(POSITION_TYPE_SELL);
   if(sellCount > 0 && sellCount < mlMaxDCA + 1)
   {
      if(InpTradeDir != DIR_BUY)
      {
         if(InpUseMLParams && IsDangerZone(POSITION_TYPE_SELL)) return;
         
         bool dcaSellOK = true;
         if(InpDCANeedSignal)
         {
            if(GetIchimokuTrend() != -1) dcaSellOK = false;
            if(GetEMATrend() == +1) dcaSellOK = false;
         }
         if(!dcaSellOK) return;
         
         double lastPrice = GetLastEntryPrice(POSITION_TYPE_SELL);
         double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         
         double distance = mlDistance;
         for(int i = 1; i < sellCount; i++)
            distance *= ML_DCA_DIST_MULTIPLIER;
         
         if(bid - lastPrice >= distance * pip)
         {
            double dcaLots = InpLots;
            for(int i = 0; i < sellCount; i++)
               dcaLots *= mlLotMulti;
            
            Print(">>> ML DCA SELL #", sellCount+1, " regime=", RegimeToString(g_currentRegime),
                  " dist=", DoubleToString(distance,1), "p lots=", NormLots(dcaLots));
            LogMLAction("DCA_SELL", dcaLots, distance, sellCount+1);
            PlaceOrder(POSITION_TYPE_SELL, dcaLots, 0, InpSLPips, GetRandomComment());
            SetRandomDelay();
         }
      }
   }
}

//+------------------------------------------------------------------+
//| FIRST ORDER                                                      |
//+------------------------------------------------------------------+
void ProcessFirstOrder()
{
   if(CountOrders(POSITION_TYPE_BUY) > 0 || CountOrders(POSITION_TYPE_SELL) > 0) return;
   if(!IsSpreadOK() || !IsTradingTimeOK() || !CanOpenNewOrder()) return;
   if(IsRiskBreached()) return;
   
   int signal = g_cachedSignal;
   if(signal == 0) return;
   
   int emaTrend = GetEMATrend();
   int macdTrend = GetMACDTrend();
   
   if(signal > 0 && emaTrend >= 0 && macdTrend >= 0)
   {
      if(InpTradeDir == DIR_BOTH || InpTradeDir == DIR_BUY)
      {
         double tp = InpUseDCA ? 0 : InpTPPips;
         Print(">>> ML SIGNAL BUY regime=", RegimeToString(g_currentRegime), " ATR=", DoubleToString(g_currentATR,4));
         LogMLAction("SIGNAL_BUY", InpLots, 0, 1);
         PlaceOrder(POSITION_TYPE_BUY, InpLots, tp, InpSLPips, GetRandomComment());
         SetRandomDelay();
      }
   }
   
   if(signal < 0 && emaTrend <= 0 && macdTrend <= 0)
   {
      if(InpTradeDir == DIR_BOTH || InpTradeDir == DIR_SELL)
      {
         double tp = InpUseDCA ? 0 : InpTPPips;
         Print(">>> ML SIGNAL SELL regime=", RegimeToString(g_currentRegime), " ATR=", DoubleToString(g_currentATR,4));
         LogMLAction("SIGNAL_SELL", InpLots, 0, 1);
         PlaceOrder(POSITION_TYPE_SELL, InpLots, tp, InpSLPips, GetRandomComment());
         SetRandomDelay();
      }
   }
}

//+------------------------------------------------------------------+
//| SNIPER                                                           |
//+------------------------------------------------------------------+
void ProcessSniper()
{
   if(!InpUseSniper) return;
   int buyCount = CountOrders(POSITION_TYPE_BUY);
   if(buyCount >= InpOrders2StartSniper) SniperForType(POSITION_TYPE_BUY, buyCount);
   int sellCount = CountOrders(POSITION_TYPE_SELL);
   if(sellCount >= InpOrders2StartSniper) SniperForType(POSITION_TYPE_SELL, sellCount);
}

void SniperForType(ENUM_POSITION_TYPE type, int totalOrders)
{
   double floatingProfit = GetFloatingProfit(type);
   if(floatingProfit >= 0) return;
   
   struct OrderInfo { ulong ticket; double profit; datetime openTime; };
   OrderInfo orders[];
   ArrayResize(orders, 0);
   
   for(int i = PositionsTotal()-1; i >= 0; i--)
   {
      if(!g_posInfo.SelectByIndex(i)) continue;
      if(g_posInfo.Symbol()!=_Symbol || g_posInfo.Magic()!=InpMagicID) continue;
      if(g_posInfo.PositionType()!=type) continue;
      int size = ArraySize(orders);
      ArrayResize(orders, size+1);
      orders[size].ticket = g_posInfo.Ticket();
      orders[size].profit = g_posInfo.Profit()+g_posInfo.Swap()+g_posInfo.Commission();
      orders[size].openTime = g_posInfo.Time();
   }
   
   if(ArraySize(orders) < InpOrders2StartSniper) return;
   
   // Sort by open time (oldest first)
   for(int i = 0; i < ArraySize(orders)-1; i++)
      for(int j = i+1; j < ArraySize(orders); j++)
         if(orders[j].openTime < orders[i].openTime) { OrderInfo temp=orders[i]; orders[i]=orders[j]; orders[j]=temp; }
   
   double firstOrdersProfit = 0;
   int trimCount = MathMin(InpFirstOrdersSniper, ArraySize(orders));
   for(int i = 0; i < trimCount; i++) firstOrdersProfit += orders[i].profit;
   
   double threshold = MathAbs(floatingProfit) * InpPercentSniper / 100.0;
   if(MathAbs(firstOrdersProfit) <= threshold)
   {
      for(int i = 0; i < trimCount; i++)
      {
         g_trade.PositionClose(orders[i].ticket);
         Print(">>> SNIPER: Closed ticket ", orders[i].ticket, " profit=", DoubleToString(orders[i].profit,2));
      }
      LogMLAction("SNIPER", 0, 0, totalOrders - trimCount);
   }
}

//+------------------------------------------------------------------+
//| FRIDAY CLOSE                                                     |
//+------------------------------------------------------------------+
void CheckFridayClose()
{
   if(!InpCloseFriday) return;
   MqlDateTime dt; TimeCurrent(dt);
   if(dt.day_of_week == 5 && dt.hour >= InpCloseFridayHour && CountAllOrders() > 0)
   { Print("FRIDAY EXIT"); CloseAllOrders(); }
}

//+------------------------------------------------------------------+
//| DISPLAY PANEL                                                    |
//+------------------------------------------------------------------+
void DisplayPanel()
{
   static datetime lastUpdate = 0;
   if(TimeCurrent() - lastUpdate < 3) return;
   lastUpdate = TimeCurrent();
   
   int buyN = CountOrders(POSITION_TYPE_BUY);
   int sellN = CountOrders(POSITION_TYPE_SELL);
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   
   string info = "";
   info += "IchiDCA ML CCBSN v3.0 | " + _Symbol + " | Comarai.com\n";
   info += "Magic: " + IntegerToString(InpMagicID) + " | Spread: " + DoubleToString(GetSpreadPips(),1) + "p\n";
   info += "ML Regime: " + RegimeToString(g_currentRegime) + " | ATR: " + DoubleToString(g_currentATR,4) + "\n";
   info += "ML DCA Dist: " + DoubleToString(GetMLDCADistance(),1) + "p | Max DCA: " + IntegerToString(GetMLMaxDCA()) + "\n";
   info += "Buy: " + IntegerToString(buyN) + " (" + DoubleToString(GetTotalLots(POSITION_TYPE_BUY),2) + " lots)";
   info += " | Sell: " + IntegerToString(sellN) + " (" + DoubleToString(GetTotalLots(POSITION_TYPE_SELL),2) + " lots)\n";
   info += "Float: $" + DoubleToString(GetFloatingProfit(),2) + "\n";
   
   if(buyN > 1) info += "BUY avg: " + DoubleToString(GetAveragePrice(POSITION_TYPE_BUY), digits) + "\n";
   if(sellN > 1) info += "SELL avg: " + DoubleToString(GetAveragePrice(POSITION_TYPE_SELL), digits) + "\n";
   
   // Danger Zone Status
   if(InpUseMLParams)
   {
      double buyLots = GetTotalLots(POSITION_TYPE_BUY);
      double sellLots = GetTotalLots(POSITION_TYPE_SELL);
      if(buyLots >= ML_DANGER_ZONE_LOTS || sellLots >= ML_DANGER_ZONE_LOTS)
         info += "[!!! DANGER ZONE !!!]\n";
   }
   
   if(g_buyPartialDone) info += "[CCBSN BUY] Trail: " + DoubleToString(g_buyTrailSL, digits) + "\n";
   if(g_sellPartialDone) info += "[CCBSN SELL] Trail: " + DoubleToString(g_sellTrailSL, digits) + "\n";
   if(!IsTradingTimeOK()) info += "[OUT OF TIME]\n";
   if(InpAntiDetect) info += "[STEALTH]\n";
   
   Comment(info);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   DisplayPanel();
   CheckDailyReset();
   
   // Every tick: Risk & TP
   if(IsRiskBreached()) return;
   ProcessEquityTrailing();
   CheckFridayClose();
   CheckDCATP();
   ProcessTrailingStop();
   
   // CCBSN reset check
   if(g_buyPartialDone && CountOrders(POSITION_TYPE_BUY)==0) ResetCCBSNState(POSITION_TYPE_BUY);
   if(g_sellPartialDone && CountOrders(POSITION_TYPE_SELL)==0) ResetCCBSNState(POSITION_TYPE_SELL);
   
   // New bar only
   if(!IsNewBar()) return;
   
   // Update ML regime
   g_currentRegime = DetectVolatilityRegime();
   
   g_cachedSignal = GetIchimokuSignal();
   ProcessSniper();
   ProcessDCA();
   ProcessFirstOrder();
}

//+------------------------------------------------------------------+
//| Tester                                                           |
//+------------------------------------------------------------------+
double OnTester()
{
   if(!MQLInfoInteger(MQL_TESTER)) return 0;
   double profit = TesterStatistics(STAT_PROFIT);
   double dd = TesterStatistics(STAT_EQUITY_DD_RELATIVE);
   if(dd > 0.0001) return profit / dd;
   return profit;
}
//+------------------------------------------------------------------+
