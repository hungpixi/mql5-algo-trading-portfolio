//+------------------------------------------------------------------+
//| BTC_Pullback_EA.mq5 v2.0                                        |
//| Style: Can Cu Bu Sieng Nang (CCBSN) cho BTC/XAU                 |
//|                                                                  |
//| SIGNAL: CCI(14) momentum + EMA trend filter                      |
//|  BUY : CCI cắt lên 0 + close > EMA50 (uptrend)                 |
//|  SELL: CCI cắt xuống 0 + close < EMA50 (downtrend)             |
//|  → Simple, fires 5-10 lần/ngày trên M5 BTC                     |
//|                                                                  |
//| TRADE MGMT (CCBSN-style):                                       |
//|  - SL/TP theo USD (phù hợp BTC)                                 |
//|  - Trailing stop theo USD                                        |
//|  - Time exit nếu lệnh mở quá lâu mà profit < 0.5R              |
//|  - Multi-window session filter + day filter                     |
//|                                                                  |
//| Author: Phạm Phú Nguyễn Hưng — comarai.com                    |
//| GitHub: https://github.com/hungpixi/btc-smc-rl-bot             |
//+------------------------------------------------------------------+
#property copyright "hungpixi × Antigravity (comarai.com)"
#property link      "https://github.com/hungpixi/btc-smc-rl-bot"
#property version   "2.00"

#include <Trade\Trade.mqh>
CTrade trade;

//=== ENUM ===========================================================
enum ENUM_SIGNAL { SIGNAL_NONE=0, SIGNAL_BUY=1, SIGNAL_SELL=-1 };

//=== INPUTS =========================================================
input group "══ 1. VOLUME ══"
input double InpLot            = 0.02;    // Lot size (0.01 - 0.10)

input group "══ 2. SL / TP ══"
input double InpSL             = 200.0;   // SL (USD)
input double InpTP             = 500.0;   // TP (USD) — ~2.5R
input bool   InpAutoSL         = false;   // Auto SL từ ATR (override InpSL)
input double InpATRMulti       = 1.5;     // Nếu AutoSL: SL = ATR × này

input group "══ 3. TRAILING ══"
input bool   InpUseTrailing    = true;    // Bật trailing
input double InpTrailStart     = 150.0;   // Bắt đầu trail khi lời X USD
input double InpTrailStep      = 80.0;    // Mỗi bước trail X USD

input group "══ 4. THỜI GIAN (Broker time) ══"
input bool   InpUseTime1       = true;    // Kích hoạt khung 1
input string InpStartTime1     = "08:00"; // Bắt đầu 1
input string InpEndTime1       = "12:00"; // Kết thúc 1
input bool   InpUseTime2       = true;    // Kích hoạt khung 2
input string InpStartTime2     = "13:00"; // Bắt đầu 2
input string InpEndTime2       = "21:00"; // Kết thúc 2
input bool   InpMon            = true;
input bool   InpTue            = true;
input bool   InpWed            = true;
input bool   InpThu            = true;
input bool   InpFri            = true;
input bool   InpSat            = false;
input bool   InpSun            = false;

input group "══ 5. QUẢN LÝ LỆNH ══"
input int    InpMaxHoldMin     = 120;     // Đóng sau X phút nếu chưa đạt MinProfit
input double InpMinProfitHold  = 50.0;   // Profit tối thiểu để giữ lệnh (USD)
input int    InpMaxDay         = 10;      // Max lệnh/ngày
input double InpMaxSpread      = 50.0;   // Max spread (USD), bỏ qua nếu 0
input int    InpDelayAfterClose = 3;     // Bars cooldown sau lệnh đóng

input group "══ 6. INDICATOR ══"
input int    InpCCIPeriod      = 14;      // CCI period
input int    InpEMAPeriod      = 50;      // EMA trend filter period

input group "══ MISC ══"
input ulong  InpMagic          = 20260312;
input int    InpLogLevel       = 1;       // 0=tắt, 1=events, 2=verbose/debug

//=== GLOBALS ========================================================
int      h_cci, h_ema, h_atr;
datetime g_last_close     = 0;
int      g_daily          = 0;
int      g_last_day       = -1;
double   g_trail_price    = 0;   // Giá tại thời điểm trail kích hoạt lần đầu

//=== LOGGING ========================================================
void Log(string msg, int level = 1)
{
   if(InpLogLevel >= level)
      Print("[", TimeToString(TimeCurrent(), TIME_DATE|TIME_SECONDS), "] ", msg);
}

//+------------------------------------------------------------------+
int OnInit()
{
   h_cci = iCCI(_Symbol, _Period, InpCCIPeriod, PRICE_TYPICAL);
   h_ema = iMA (_Symbol, _Period, InpEMAPeriod, 0, MODE_EMA, PRICE_CLOSE);
   h_atr = iATR(_Symbol, _Period, 14);

   if(h_cci == INVALID_HANDLE || h_ema == INVALID_HANDLE || h_atr == INVALID_HANDLE)
   { Alert("❌ Init failed!"); return INIT_FAILED; }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(50);

   Log("=== BTC Pullback EA v2.0 | " + _Symbol + " " + EnumToString(_Period) +
       " | Lot=" + DoubleToString(InpLot,2) +
       " | SL=$" + DoubleToString(InpSL,0) +
       " | TP=$" + DoubleToString(InpTP,0) + " ===");
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   IndicatorRelease(h_cci);
   IndicatorRelease(h_ema);
   IndicatorRelease(h_atr);
   Log("Deinitialized. Reason=" + IntegerToString(reason));
}

//=== HELPERS ========================================================
double Buf(int h, int buf = 0, int shift = 0)
{ double a[1]; return (CopyBuffer(h, buf, shift, 1, a) < 1) ? 0 : a[0]; }

bool IsNewBar()
{
   static datetime last = 0;
   datetime cur = iTime(_Symbol, _Period, 0);
   if(cur == last) return false;
   last = cur; return true;
}

string CurrentTimeStr()
{
   MqlDateTime dt; TimeToStruct(TimeCurrent(), dt);
   return StringFormat("%02d:%02d", dt.hour, dt.min);
}

bool CheckTimeWindow(bool use, string start, string end)
{
   if(!use) return false;
   string now = CurrentTimeStr();
   return (now >= start && now <= end);
}

bool IsTradingTime()
{
   MqlDateTime dt; TimeToStruct(TimeCurrent(), dt);
   switch(dt.day_of_week)
   {
      case 0: if(!InpSun) return false; break;
      case 1: if(!InpMon) return false; break;
      case 2: if(!InpTue) return false; break;
      case 3: if(!InpWed) return false; break;
      case 4: if(!InpThu) return false; break;
      case 5: if(!InpFri) return false; break;
      case 6: if(!InpSat) return false; break;
   }
   return CheckTimeWindow(InpUseTime1, InpStartTime1, InpEndTime1) ||
          CheckTimeWindow(InpUseTime2, InpStartTime2, InpEndTime2);
}

double GetSpread()
{
   return SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
}

bool CheckSpread()
{
   if(InpMaxSpread <= 0) return true;
   return GetSpread() <= InpMaxSpread;
}

//=== TÌM VỊ THẾ ====================================================
bool FindMyPos(ulong &ticket, ENUM_POSITION_TYPE &type, double &open_price, datetime &open_time, double &sl, double &tp)
{
   for(int i = 0; i < PositionsTotal(); i++)
   {
      ulong tk = PositionGetTicket(i);
      if(tk <= 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((long)PositionGetInteger(POSITION_MAGIC) != (long)InpMagic) continue;
      ticket     = tk;
      type       = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      open_price = PositionGetDouble(POSITION_PRICE_OPEN);
      open_time  = (datetime)PositionGetInteger(POSITION_TIME);
      sl         = PositionGetDouble(POSITION_SL);
      tp         = PositionGetDouble(POSITION_TP);
      return true;
   }
   return false;
}

//=== SIGNAL =========================================================
//
//  CCI(14) cross 0 + EMA50 trend filter:
//
//  BUY : CCI[1] < 0 → CCI[0] > 0   AND   close > EMA50
//  SELL: CCI[1] > 0 → CCI[0] < 0   AND   close < EMA50
//
//  CCI cross 0 trên M5 BTC xảy ra ~15-20 lần/ngày
//  Sau filter EMA trend → còn ~5-10 trade/ngày
//
ENUM_SIGNAL GetSignal()
{
   double cci_0   = Buf(h_cci, 0, 0);   // CCI bar hiện tại
   double cci_1   = Buf(h_cci, 0, 1);   // CCI bar trước
   double ema_0   = Buf(h_ema, 0, 0);
   double close   = iClose(_Symbol, _Period, 0);

   Log("DBG | CCI[0]=" + DoubleToString(cci_0,1) +
       " CCI[1]=" + DoubleToString(cci_1,1) +
       " EMA=" + DoubleToString(ema_0,1) +
       " close=" + DoubleToString(close,1), 2);

   // BUY: CCI cross above 0 + price above EMA
   if(cci_1 < 0 && cci_0 > 0 && close > ema_0)
      return SIGNAL_BUY;

   // SELL: CCI cross below 0 + price below EMA
   if(cci_1 > 0 && cci_0 < 0 && close < ema_0)
      return SIGNAL_SELL;

   return SIGNAL_NONE;
}

//=== MỞ LỆNH ĐẦU TIÊN ==============================================
void ProcessFirstOrder()
{
   // Đã có vị thế?
   ulong tk; ENUM_POSITION_TYPE pt; double op, sl, tp; datetime ot;
   if(FindMyPos(tk, pt, op, ot, sl, tp)) return;

   // Guards
   if(!IsTradingTime())
   { Log("SKIP: out of trading time", 2); return; }

   if(!CheckSpread())
   { Log("SKIP: spread=" + DoubleToString(GetSpread(),1) + " > " + DoubleToString(InpMaxSpread,1), 2); return; }

   if(g_daily >= InpMaxDay)
   { Log("SKIP: daily=" + IntegerToString(g_daily) + " >= max=" + IntegerToString(InpMaxDay), 2); return; }

   // Cooldown
   if(g_last_close > 0)
   {
      int bars_since = (int)((TimeCurrent() - g_last_close) / PeriodSeconds(_Period));
      if(bars_since < InpDelayAfterClose)
      { Log("SKIP: cooldown " + IntegerToString(bars_since) + "/" + IntegerToString(InpDelayAfterClose), 2); return; }
   }

   ENUM_SIGNAL sig = GetSignal();
   if(sig == SIGNAL_NONE)
   { Log("SKIP: no signal", 2); return; }

   // Tính SL/TP
   double sl_usd = InpAutoSL ? (Buf(h_atr) * InpATRMulti) : InpSL;
   double tp_usd = InpTP;
   double lot    = InpLot;
   double lot_min = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double lot_max = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   lot = MathMax(lot_min, MathMin(lot_max, lot));

   if(sig == SIGNAL_BUY)
   {
      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double sl_p = NormalizeDouble(ask - sl_usd, _Digits);
      double tp_p = NormalizeDouble(ask + tp_usd, _Digits);
      g_trail_price = 0;
      if(trade.Buy(lot, _Symbol, ask, sl_p, tp_p, "PB|BUY"))
         Log(">>> BUY | lot=" + DoubleToString(lot,2) + " ask=" + DoubleToString(ask,2) +
             " SL=$" + DoubleToString(sl_usd,0) + " TP=$" + DoubleToString(tp_usd,0));
      else
         Log("❌ BUY FAILED err=" + IntegerToString(GetLastError()));
   }
   else
   {
      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double sl_p = NormalizeDouble(bid + sl_usd, _Digits);
      double tp_p = NormalizeDouble(bid - tp_usd, _Digits);
      g_trail_price = 0;
      if(trade.Sell(lot, _Symbol, bid, sl_p, tp_p, "PB|SELL"))
         Log(">>> SELL | lot=" + DoubleToString(lot,2) + " bid=" + DoubleToString(bid,2) +
             " SL=$" + DoubleToString(sl_usd,0) + " TP=$" + DoubleToString(tp_usd,0));
      else
         Log("❌ SELL FAILED err=" + IntegerToString(GetLastError()));
   }
}

//=== QUẢN LÝ LỆNH ĐANG MỞ ==========================================
void ProcessExistingOrders()
{
   ulong ticket; ENUM_POSITION_TYPE type; double open_price, sl_cur, tp_cur; datetime open_time;
   if(!FindMyPos(ticket, type, open_price, open_time, sl_cur, tp_cur)) return;

   double profit   = PositionGetDouble(POSITION_PROFIT);
   double sl_dist  = MathAbs(open_price - sl_cur);
   int    mins_open = (int)((TimeCurrent() - open_time) / 60);

   // --- TIME EXIT ---
   if(InpMaxHoldMin > 0 && mins_open >= InpMaxHoldMin && profit < InpMinProfitHold)
   {
      Log("⏱ TIME EXIT | mins=" + IntegerToString(mins_open) +
          " profit=$" + DoubleToString(profit,2) +
          " < min=$" + DoubleToString(InpMinProfitHold,2));
      trade.PositionClose(ticket);
      return;
   }

   // --- TRAILING (USD-based, CCBSN-style) ---
   if(!InpUseTrailing || InpTrailStart <= 0) return;

   if(type == POSITION_TYPE_BUY)
   {
      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double float_usd = bid - open_price;

      if(float_usd >= InpTrailStart)
      {
         // Lần đầu kích hoạt
         if(g_trail_price <= 0) g_trail_price = bid;

         // Dời SL khi giá tăng thêm >= InpTrailStep
         if(bid - g_trail_price >= InpTrailStep)
         {
            double new_sl = NormalizeDouble(bid - InpTrailStep, _Digits);
            if(new_sl > sl_cur + _Point)
            {
               if(trade.PositionModify(ticket, new_sl, tp_cur))
               {
                  Log("📌 TRAIL BUY | new_sl=" + DoubleToString(new_sl,2) + " profit=$" + DoubleToString(profit,2));
                  g_trail_price = bid;
               }
            }
         }
      }
   }
   else // SELL
   {
      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double float_usd = open_price - ask;

      if(float_usd >= InpTrailStart)
      {
         if(g_trail_price <= 0) g_trail_price = ask;

         if(g_trail_price - ask >= InpTrailStep)
         {
            double new_sl = NormalizeDouble(ask + InpTrailStep, _Digits);
            if(sl_cur <= 0 || new_sl < sl_cur - _Point)
            {
               if(trade.PositionModify(ticket, new_sl, tp_cur))
               {
                  Log("📌 TRAIL SELL | new_sl=" + DoubleToString(new_sl,2) + " profit=$" + DoubleToString(profit,2));
                  g_trail_price = ask;
               }
            }
         }
      }
   }
}

//=== TRADE TRANSACTION ==============================================
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &, const MqlTradeResult &)
{
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;
   if(!HistoryDealSelect(trans.deal)) return;
   if((long)HistoryDealGetInteger(trans.deal, DEAL_MAGIC) != (long)InpMagic) return;
   if(HistoryDealGetInteger(trans.deal, DEAL_ENTRY) != DEAL_ENTRY_OUT) return;

   double profit = HistoryDealGetDouble(trans.deal, DEAL_PROFIT);
   g_last_close = TimeCurrent();
   g_trail_price = 0;
   g_daily++;
   Log("🔔 CLOSED | P&L=$" + DoubleToString(profit,2) + " | daily=" + IntegerToString(g_daily));
}

//=== MAIN ===========================================================
void OnTick()
{
   // Quản lý lệnh đang mở (mỗi tick — trailing, time exit)
   ProcessExistingOrders();

   // Chỉ check signal khi có bar mới (không spam mỗi tick)
   if(!IsNewBar()) return;

   // Reset daily counter
   MqlDateTime dt; TimeToStruct(TimeCurrent(), dt);
   int day_num = dt.year * 1000 + dt.day_of_year;
   if(day_num != g_last_day) { g_daily = 0; g_last_day = day_num; Log("=== NEW DAY ==="); }

   // Xử lý mở lệnh đầu tiên
   ProcessFirstOrder();
}
//+------------------------------------------------------------------+
