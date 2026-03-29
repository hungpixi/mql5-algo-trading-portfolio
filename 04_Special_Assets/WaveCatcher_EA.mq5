//+------------------------------------------------------------------+
//|                                        WaveCatcher_EA.mq5         |
//|      Multi-Signal Confluence + Full Input Optimization            |
//|      v4.0 - Designed for MT5 Strategy Tester Optimization         |
//|      Author: Comarai (https://comarai.com)                       |
//+------------------------------------------------------------------+
#property copyright "WaveCatcher EA v4.0 - Comarai"
#property link      "https://comarai.com"
#property version   "4.00"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>

// ===================== CORE =====================
input int      InpMagicID        = 7777;      // [1] Magic Number
input double   InpLots           = 0.01;      // [2] Lot Size
input double   InpTPPips         = 30.0;      // [3] Take Profit (pips)
input double   InpSLPips         = 20.0;      // [4] Stop Loss (pips)
input double   InpMaxSpread      = 40.0;      // [5] Max Spread (pips)

// ===================== BOLLINGER BANDS =====================
input bool     InpUseBB          = true;      // [6] Su dung BB Signal
input int      InpBBPeriod       = 20;        // [7] BB Period (10-50)
input double   InpBBDev          = 2.0;       // [8] BB Deviation (1.0-3.0)

// ===================== RSI FILTER =====================
input bool     InpUseRSI         = true;      // [9] Su dung RSI Filter
input int      InpRSIPeriod      = 14;        // [10] RSI Period (5-30)
input double   InpRSIBuyMax      = 70.0;      // [11] RSI max de BUY (50-80)
input double   InpRSISellMin     = 30.0;      // [12] RSI min de SELL (20-50)

// ===================== STOCHASTIC FILTER =====================
input bool     InpUseStoch       = false;     // [13] Su dung Stochastic Filter
input int      InpStochK         = 14;        // [14] Stoch %K Period (5-21)
input double   InpStochBuyMax    = 80.0;      // [15] Stoch max de BUY
input double   InpStochSellMin   = 20.0;      // [16] Stoch min de SELL

// ===================== EMA TREND FILTER =====================
input bool     InpUseEMA         = false;     // [17] Su dung EMA Trend Filter
input int      InpEMAPeriod      = 50;        // [18] EMA Period (20-200)

// ===================== CONFIRM CANDLE =====================
input bool     InpNeedConfirm    = true;      // [19] Can nen xac nhan (bullish/bearish)

// ===================== SESSION FILTER =====================
input bool     InpUseSession     = false;     // [20] Loc theo gio
input int      InpSessionStart   = 7;         // [21] Gio bat dau (0-23)
input int      InpSessionEnd     = 21;        // [22] Gio ket thuc (0-23)

// ===================== EXTRA TP/SL =====================
input bool     InpUseTrailing    = false;     // [23] Su dung trailing stop
input double   InpTrailStart     = 15.0;      // [24] Trailing bat dau (pips)
input double   InpTrailStep      = 5.0;       // [25] Trailing step (pips)


CTrade g_trade;
CPositionInfo g_posInfo;
int g_hBB = INVALID_HANDLE;
int g_hRSI = INVALID_HANDLE;
int g_hEMA = INVALID_HANDLE;
int g_hStoch = INVALID_HANDLE;
datetime g_lastBar = 0;

//+------------------------------------------------------------------+
ENUM_ORDER_TYPE_FILLING GetFillingType()
{
   long fm = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((fm & SYMBOL_FILLING_FOK) != 0) return ORDER_FILLING_FOK;
   if((fm & SYMBOL_FILLING_IOC) != 0) return ORDER_FILLING_IOC;
   return ORDER_FILLING_RETURN;
}

double GetPipPoint()
{
   int d = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   if(d <= 3) return 0.1;
   if(d == 5) return _Point * 10;
   return _Point;
}

//+------------------------------------------------------------------+
int OnInit()
{
   g_trade.SetExpertMagicNumber(InpMagicID);
   g_trade.SetDeviationInPoints(10);
   g_trade.SetTypeFilling(GetFillingType());
   
   // BB
   if(InpUseBB)
   {
      g_hBB = iBands(_Symbol, PERIOD_M5, InpBBPeriod, 0, InpBBDev, PRICE_CLOSE);
      if(g_hBB == INVALID_HANDLE) { Print("BB init failed!"); return INIT_FAILED; }
   }
   
   // RSI
   if(InpUseRSI)
   {
      g_hRSI = iRSI(_Symbol, PERIOD_M5, InpRSIPeriod, PRICE_CLOSE);
      if(g_hRSI == INVALID_HANDLE) { Print("RSI init failed!"); return INIT_FAILED; }
   }
   
   // EMA
   if(InpUseEMA)
   {
      g_hEMA = iMA(_Symbol, PERIOD_M5, InpEMAPeriod, 0, MODE_EMA, PRICE_CLOSE);
      if(g_hEMA == INVALID_HANDLE) { Print("EMA init failed!"); return INIT_FAILED; }
   }
   
   // Stochastic
   if(InpUseStoch)
   {
      g_hStoch = iStochastic(_Symbol, PERIOD_M5, InpStochK, 3, 3, MODE_SMA, STO_LOWHIGH);
      if(g_hStoch == INVALID_HANDLE) { Print("Stoch init failed!"); return INIT_FAILED; }
   }
   
   Print("WaveCatcher v4.0 | Comarai.com | BB=", InpUseBB, " RSI=", InpUseRSI, 
         " Stoch=", InpUseStoch, " EMA=", InpUseEMA,
         " TP=", InpTPPips, " SL=", InpSLPips);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(g_hBB != INVALID_HANDLE) IndicatorRelease(g_hBB);
   if(g_hRSI != INVALID_HANDLE) IndicatorRelease(g_hRSI);
   if(g_hEMA != INVALID_HANDLE) IndicatorRelease(g_hEMA);
   if(g_hStoch != INVALID_HANDLE) IndicatorRelease(g_hStoch);
}

//+------------------------------------------------------------------+
int CountPos(ENUM_POSITION_TYPE type)
{
   int c = 0;
   for(int i = PositionsTotal()-1; i >= 0; i--)
   {
      if(g_posInfo.SelectByIndex(i) && g_posInfo.Symbol()==_Symbol && 
         g_posInfo.Magic()==InpMagicID && g_posInfo.PositionType()==type) c++;
   }
   return c;
}

void CloseType(ENUM_POSITION_TYPE type)
{
   for(int r = 0; r < 3; r++)
   {
      int rem = 0;
      for(int i = PositionsTotal()-1; i >= 0; i--)
      {
         if(!g_posInfo.SelectByIndex(i)) continue;
         if(g_posInfo.Symbol()!=_Symbol || g_posInfo.Magic()!=InpMagicID || 
            g_posInfo.PositionType()!=type) continue;
         if(!g_trade.PositionClose(g_posInfo.Ticket())) rem++;
      }
      if(rem == 0) break;
      Sleep(300);
   }
}

//+------------------------------------------------------------------+
//| SIGNAL LOGIC                                                      |
//+------------------------------------------------------------------+
int GetSignal()
{
   int buyScore = 0, sellScore = 0;
   int filtersUsed = 0;
   int filtersPassed_buy = 0, filtersPassed_sell = 0;
   
   // ==================== BB BOUNCE ====================
   if(InpUseBB && g_hBB != INVALID_HANDLE)
   {
      // MT5 iBands: 0=BASE, 1=UPPER, 2=LOWER
      double bbU[3], bbM[3], bbL[3];
      double lo[3], hi[3], cl[3], opn[3];
      ArraySetAsSeries(bbU, true); ArraySetAsSeries(bbM, true); ArraySetAsSeries(bbL, true);
      ArraySetAsSeries(lo, true); ArraySetAsSeries(hi, true); ArraySetAsSeries(cl, true);
      ArraySetAsSeries(opn, true);
      
      if(CopyBuffer(g_hBB, 1, 0, 3, bbU) < 3) return 0;
      if(CopyBuffer(g_hBB, 0, 0, 3, bbM) < 3) return 0;
      if(CopyBuffer(g_hBB, 2, 0, 3, bbL) < 3) return 0;
      if(CopyLow(_Symbol, PERIOD_M5, 0, 3, lo) < 3) return 0;
      if(CopyHigh(_Symbol, PERIOD_M5, 0, 3, hi) < 3) return 0;
      if(CopyClose(_Symbol, PERIOD_M5, 0, 3, cl) < 3) return 0;
      if(CopyOpen(_Symbol, PERIOD_M5, 0, 3, opn) < 3) return 0;
      
      // BUY: bar[2] low touched lower band + bar[1] close above lower band
      bool bbBuy = (lo[2] <= bbL[2] && cl[1] > bbL[1]);
      // SELL: bar[2] high touched upper band + bar[1] close below upper band  
      bool bbSell = (hi[2] >= bbU[2] && cl[1] < bbU[1]);
      
      // Confirmation candle
      if(InpNeedConfirm)
      {
         if(bbBuy && cl[1] <= opn[1]) bbBuy = false;
         if(bbSell && cl[1] >= opn[1]) bbSell = false;
      }
      
      if(bbBuy) buyScore += 2;
      if(bbSell) sellScore += 2;
   }
   
   // No base signal = no trade
   if(buyScore == 0 && sellScore == 0) return 0;
   
   // ==================== RSI FILTER ====================
   if(InpUseRSI && g_hRSI != INVALID_HANDLE)
   {
      double rsi[3];
      ArraySetAsSeries(rsi, true);
      if(CopyBuffer(g_hRSI, 0, 0, 3, rsi) >= 3)
      {
         filtersUsed++;
         // For BUY: RSI should not be too high (overbought = bad buy)
         if(buyScore > 0 && rsi[1] < InpRSIBuyMax) filtersPassed_buy++;
         else if(buyScore > 0) buyScore = 0;  // RSI blocks buy
         
         // For SELL: RSI should not be too low (oversold = bad sell)
         if(sellScore > 0 && rsi[1] > InpRSISellMin) filtersPassed_sell++;
         else if(sellScore > 0) sellScore = 0;  // RSI blocks sell
      }
   }
   
   // ==================== STOCHASTIC FILTER ====================
   if(InpUseStoch && g_hStoch != INVALID_HANDLE)
   {
      double stK[3];
      ArraySetAsSeries(stK, true);
      if(CopyBuffer(g_hStoch, 0, 0, 3, stK) >= 3)
      {
         filtersUsed++;
         if(buyScore > 0 && stK[1] < InpStochBuyMax) filtersPassed_buy++;
         else if(buyScore > 0) buyScore = 0;
         
         if(sellScore > 0 && stK[1] > InpStochSellMin) filtersPassed_sell++;
         else if(sellScore > 0) sellScore = 0;
      }
   }
   
   // ==================== EMA TREND FILTER ====================
   if(InpUseEMA && g_hEMA != INVALID_HANDLE)
   {
      double ema[2], emaCl[2];
      ArraySetAsSeries(ema, true); ArraySetAsSeries(emaCl, true);
      if(CopyBuffer(g_hEMA, 0, 0, 2, ema) >= 2 && CopyClose(_Symbol, PERIOD_M5, 0, 2, emaCl) >= 2)
      {
         filtersUsed++;
         if(buyScore > 0 && emaCl[1] > ema[1]) filtersPassed_buy++;
         else if(buyScore > 0) buyScore = 0;
         
         if(sellScore > 0 && emaCl[1] < ema[1]) filtersPassed_sell++;
         else if(sellScore > 0) sellScore = 0;
      }
   }
   
   // ==================== SESSION FILTER ====================
   if(InpUseSession)
   {
      MqlDateTime dt;
      TimeCurrent(dt);
      if(dt.hour < InpSessionStart || dt.hour >= InpSessionEnd)
      {
         buyScore = 0;
         sellScore = 0;
      }
   }
   
   // ==================== FINAL DECISION ====================
   if(buyScore > 0) return 1;
   if(sellScore > 0) return -1;
   return 0;
}

//+------------------------------------------------------------------+
//| TRAILING STOP                                                     |
//+------------------------------------------------------------------+
void ProcessTrailing()
{
   if(!InpUseTrailing) return;
   double pip = GetPipPoint();
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   
   for(int i = PositionsTotal()-1; i >= 0; i--)
   {
      if(!g_posInfo.SelectByIndex(i)) continue;
      if(g_posInfo.Symbol()!=_Symbol || g_posInfo.Magic()!=InpMagicID) continue;
      
      double openPrice = g_posInfo.PriceOpen();
      double currentSL = g_posInfo.StopLoss();
      
      if(g_posInfo.PositionType() == POSITION_TYPE_BUY)
      {
         double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         double profit = (bid - openPrice) / pip;
         if(profit >= InpTrailStart)
         {
            double newSL = NormalizeDouble(bid - InpTrailStep * pip, digits);
            if(newSL > currentSL || currentSL == 0)
               g_trade.PositionModify(g_posInfo.Ticket(), newSL, g_posInfo.TakeProfit());
         }
      }
      else if(g_posInfo.PositionType() == POSITION_TYPE_SELL)
      {
         double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         double profit = (openPrice - ask) / pip;
         if(profit >= InpTrailStart)
         {
            double newSL = NormalizeDouble(ask + InpTrailStep * pip, digits);
            if(newSL < currentSL || currentSL == 0)
               g_trade.PositionModify(g_posInfo.Ticket(), newSL, g_posInfo.TakeProfit());
         }
      }
   }
}

//+------------------------------------------------------------------+
void OnTick()
{
   // Trailing runs every tick
   ProcessTrailing();
   
   // Signals check only on new bar
   datetime bt = iTime(_Symbol, PERIOD_M5, 0);
   if(bt == 0 || bt == g_lastBar) return;
   g_lastBar = bt;
   
   // Spread check
   double spread = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID)) / GetPipPoint();
   if(spread > InpMaxSpread) return;
   
   int sig = GetSignal();
   if(sig == 0) return;
   
   double pip = GetPipPoint();
   
   // Close opposite
   if(sig == 1 && CountPos(POSITION_TYPE_SELL) > 0) CloseType(POSITION_TYPE_SELL);
   if(sig == -1 && CountPos(POSITION_TYPE_BUY) > 0) CloseType(POSITION_TYPE_BUY);
   
   // Open
   if(sig == 1 && CountPos(POSITION_TYPE_BUY) == 0)
   {
      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double tp = (InpTPPips > 0) ? ask + InpTPPips * pip : 0;
      double sl = (InpSLPips > 0) ? ask - InpSLPips * pip : 0;
      g_trade.Buy(InpLots, _Symbol, ask, sl, tp, "WC");
   }
   else if(sig == -1 && CountPos(POSITION_TYPE_SELL) == 0)
   {
      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double tp = (InpTPPips > 0) ? bid - InpTPPips * pip : 0;
      double sl = (InpSLPips > 0) ? bid + InpSLPips * pip : 0;
      g_trade.Sell(InpLots, _Symbol, bid, sl, tp, "WC");
   }
}

//+------------------------------------------------------------------+
double OnTester()
{
   // Custom optimization criterion: Profit / MaxDD
   double profit = TesterStatistics(STAT_PROFIT);
   double dd = TesterStatistics(STAT_EQUITY_DD_RELATIVE);
   double trades = TesterStatistics(STAT_TRADES);
   double winRate = TesterStatistics(STAT_PROFIT_TRADES) / MathMax(trades, 1) * 100;
   double pf = TesterStatistics(STAT_PROFIT_FACTOR);
   
   // Penalize too few trades
   if(trades < 20) return -1000;
   
   // Score = profit * sqrt(trades) * PF / (1 + DD)
   double score = profit * MathSqrt(trades) * pf / (1.0 + dd);
   return score;
}
