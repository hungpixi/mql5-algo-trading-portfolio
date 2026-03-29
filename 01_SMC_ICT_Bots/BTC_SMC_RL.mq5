//+------------------------------------------------------------------+
//| BTC_SMC_RL.mq5  v3.1 — BTC/XAU Quant Momentum                 |
//| Multi-Timeframe: M1/M5/M15/H1 (dùng _Period tự động)           |
//|                                                                  |
//| CHIẾN LƯỢC (Jim Simons + Ernest Chan):                          |
//|  1. REGIME: H4 macro + H1 trend phải đồng thuận                |
//|  2. ENTRY: Giá gần EMA34_H1 trong hướng trend + bull candle    |
//|     "Trend-following pullback" — không chase, không reversal    |
//|  3. SL = 1.5 × ATR (current period) — volatility-adjusted      |
//|  4. TP = 3R, SIZING = 1% equity risk                           |
//|                                                                  |
//| Author: Phạm Phú Nguyễn Hưng — comarai.com                    |
//| GitHub: https://github.com/hungpixi/btc-smc-rl-bot             |
//+------------------------------------------------------------------+
#property copyright "hungpixi & Antigravity (comarai.com)"
#property link      "https://github.com/hungpixi/btc-smc-rl-bot"
#property version   "3.10"

#include <Trade\Trade.mqh>
CTrade trade;

//--- INPUTS
input group "=== RISK ==="
input double InpRiskPct     = 1.0;    // Risk per trade (% equity)
input double InpSLxATR      = 1.5;    // SL = ATR × này
input int    InpTPRatio     = 3;      // TP = SL × 3R

input group "=== REGIME ==="
input int    InpEMAFast     = 34;     // EMA nhanh H1 (support/resistance)
input int    InpEMASlow     = 89;     // EMA chậm H1 (trend direction)
input int    InpEMABias     = 34;     // EMA H4 (macro bias)
input double InpSlopeMin    = 0.04;   // H4 slope min (ATR-normalized) — giảm nếu 0 trades

input group "=== ENTRY ==="
input double InpZoneATR     = 2.0;    // Entry zone = EMA34_H1 ± ZoneATR × ATR_H1
                                       // 2.0 = giao dịch khi giá cách EMA trong 2 ATR
input double InpBodyRatio   = 0.40;   // Min candle body/range
input int    InpCooldown    = 3;      // Bars cooldown sau lệnh đóng
input int    InpMaxDay      = 8;      // Max lệnh/ngày

input group "=== SESSION ==="
input bool   InpSession     = true;
input int    InpSesStart    = 8;      // UTC
input int    InpSesEnd      = 21;     // UTC

input group "=== MISC ==="
input ulong  InpMagic       = 20260311;

//--- HANDLES
int h_atr;       // ATR(_Period) — cho SL và filter
int h_atr_h1;   // ATR(H1)     — cho zone
int h_ema34_h1;  // EMA34 H1
int h_ema89_h1;  // EMA89 H1
int h_ema34_h4;  // EMA34 H4

datetime g_last_close = 0;
int      g_daily      = 0;
int      g_last_day   = -1;

//+------------------------------------------------------------------+
int OnInit()
{
   // Dùng _Period (chart hiện tại) cho entry ATR
   h_atr      = iATR(_Symbol, _Period,   14);
   h_atr_h1   = iATR(_Symbol, PERIOD_H1, 14);
   h_ema34_h1 = iMA (_Symbol, PERIOD_H1, InpEMAFast, 0, MODE_EMA, PRICE_CLOSE);
   h_ema89_h1 = iMA (_Symbol, PERIOD_H1, InpEMASlow, 0, MODE_EMA, PRICE_CLOSE);
   h_ema34_h4 = iMA (_Symbol, PERIOD_H4, InpEMABias, 0, MODE_EMA, PRICE_CLOSE);

   if(h_atr == INVALID_HANDLE || h_atr_h1 == INVALID_HANDLE ||
      h_ema34_h1 == INVALID_HANDLE || h_ema89_h1 == INVALID_HANDLE ||
      h_ema34_h4 == INVALID_HANDLE)
   { Print("❌ Handle fail"); return INIT_FAILED; }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(50);

   Print("✅ BTC Quant v3.1 | TF:", EnumToString(_Period),
         " | Risk:", InpRiskPct, "% | SL:", InpSLxATR, "xATR | TP:", InpTPRatio, "R");
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   IndicatorRelease(h_atr);
   IndicatorRelease(h_atr_h1);
   IndicatorRelease(h_ema34_h1);
   IndicatorRelease(h_ema89_h1);
   IndicatorRelease(h_ema34_h4);
}

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &, const MqlTradeResult &)
{
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;
   if(!HistoryDealSelect(trans.deal)) return;
   if((long)HistoryDealGetInteger(trans.deal, DEAL_MAGIC) == (long)InpMagic &&
      HistoryDealGetInteger(trans.deal, DEAL_ENTRY) == DEAL_ENTRY_OUT)
   { g_last_close = TimeCurrent(); g_daily++; }
}

//--- Helpers
double GetBuf(int h, int buf = 0, int shift = 0)
{ double a[1]; return (CopyBuffer(h, buf, shift, 1, a) < 1) ? 0 : a[0]; }

bool IsNewBar()
{
   static datetime last = 0;
   datetime cur = iTime(_Symbol, _Period, 0);
   if(cur == last) return false;
   last = cur; return true;
}

bool IsSession()
{
   if(!InpSession) return true;
   MqlDateTime dt; TimeToStruct(TimeGMT(), dt);
   return (dt.hour >= InpSesStart && dt.hour < InpSesEnd);
}

int CountPos()
{
   int n = 0;
   for(int i = 0; i < PositionsTotal(); i++)
      if(PositionGetTicket(i) > 0 &&
         PositionGetString(POSITION_SYMBOL) == _Symbol &&
         (long)PositionGetInteger(POSITION_MAGIC) == (long)InpMagic) n++;
   return n;
}

double CalcLot(double sl_usd)
{
   if(sl_usd <= 0) return 0;
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double risk = eq * InpRiskPct / 100.0;
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double mn   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double mx   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lot  = MathFloor((risk / sl_usd) / step) * step;
   return NormalizeDouble(MathMax(mn, MathMin(mx, lot)), 2);
}

//+------------------------------------------------------------------+
//| REGIME: H4 slope + H1 EMA alignment                             |
//| Returns 1=up, -1=down, 0=ranging                                |
//+------------------------------------------------------------------+
int GetRegime()
{
   double atr_h1     = GetBuf(h_atr_h1);
   if(atr_h1 <= 0) return 0;

   double ema34_h4_0 = GetBuf(h_ema34_h4, 0, 0);
   double ema34_h4_1 = GetBuf(h_ema34_h4, 0, 1);
   double ema34_h1   = GetBuf(h_ema34_h1);
   double ema89_h1   = GetBuf(h_ema89_h1);

   double h4_slope   = (ema34_h4_0 - ema34_h4_1) / atr_h1;

   bool h4_up = (h4_slope  >=  InpSlopeMin);
   bool h4_dn = (h4_slope  <= -InpSlopeMin);
   bool h1_up = (ema34_h1  >   ema89_h1);
   bool h1_dn = (ema34_h1  <   ema89_h1);

   if(h4_up && h1_up) return  1;
   if(h4_dn && h1_dn) return -1;
   return 0;
}

//+------------------------------------------------------------------+
//| ENTRY: Price near EMA34_H1 in trend direction                   |
//|                                                                  |
//| Logic đơn giản, rõ ràng:                                        |
//|  BULL: close ở trên EMA34_H1 VÀ cách EMA34_H1 không quá zone  |
//|        VÀ candle bullish (body > ratio)                          |
//|  → Tức là: đang trong uptrend, giá vừa pullback về EMA xong,   |
//|     bar hiện tại confirm bounce                                  |
//+------------------------------------------------------------------+
bool GetEntry(int regime, double &sl_usd)
{
   sl_usd = 0;
   if(regime == 0) return false;

   double ema34   = GetBuf(h_ema34_h1);
   double atr_h1  = GetBuf(h_atr_h1);
   double atr_cur = GetBuf(h_atr);

   if(atr_h1 <= 0 || atr_cur <= 0) return false;

   double close = iClose(_Symbol, _Period, 0);
   double open  = iOpen (_Symbol, _Period, 0);
   double high  = iHigh (_Symbol, _Period, 0);
   double low   = iLow  (_Symbol, _Period, 0);

   // Candle body check
   double range = high - low;
   if(range < atr_cur * 0.2) return false;  // Quá nhỏ (doji)
   if(MathAbs(close - open) / range < InpBodyRatio) return false;

   double zone = atr_h1 * InpZoneATR;

   if(regime == 1)  // BULL: close trên EMA nhưng không quá xa
   {
      bool above_ema   = (close > ema34);
      bool in_zone     = (close <= ema34 + zone);  // Không quá extended
      bool bull_candle = (close > open);
      if(above_ema && in_zone && bull_candle)
      { sl_usd = atr_cur * InpSLxATR; return true; }
   }
   else  // BEAR: close dưới EMA nhưng không quá xa
   {
      bool below_ema   = (close < ema34);
      bool in_zone     = (close >= ema34 - zone);
      bool bear_candle = (close < open);
      if(below_ema && in_zone && bear_candle)
      { sl_usd = atr_cur * InpSLxATR; return true; }
   }
   return false;
}

//+------------------------------------------------------------------+
void OnTick()
{
   if(!IsNewBar()) return;

   MqlDateTime dt; TimeToStruct(TimeCurrent(), dt);
   int day = dt.year * 1000 + dt.day_of_year;
   if(day != g_last_day) { g_daily = 0; g_last_day = day; }

   if(!IsSession())              return;
   if(g_daily >= InpMaxDay)      return;
   if(CountPos() > 0)            return;

   int bars_since = (g_last_close > 0)
      ? (int)((TimeCurrent() - g_last_close) / PeriodSeconds(_Period)) : 9999;
   if(bars_since < InpCooldown) return;

   int regime = GetRegime();
   if(regime == 0) return;

   double sl_usd = 0;
   if(!GetEntry(regime, sl_usd) || sl_usd <= 0) return;

   double lot    = CalcLot(sl_usd);
   double tp_usd = sl_usd * InpTPRatio;
   double ask    = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid    = SymbolInfoDouble(_Symbol, SYMBOL_BID);

   if(regime == 1)
   {
      double sl = NormalizeDouble(ask - sl_usd, _Digits);
      double tp = NormalizeDouble(ask + tp_usd, _Digits);
      if(trade.Buy(lot, _Symbol, ask, sl, tp, "BSMC|B"))
         Print("📈 BUY lot=", lot, " SL=$", sl_usd, " TP=$", tp_usd);
   }
   else
   {
      double sl = NormalizeDouble(bid + sl_usd, _Digits);
      double tp = NormalizeDouble(bid - tp_usd, _Digits);
      if(trade.Sell(lot, _Symbol, bid, sl, tp, "BSMC|S"))
         Print("📉 SELL lot=", lot, " SL=$", sl_usd, " TP=$", tp_usd);
   }
}
//+------------------------------------------------------------------+
