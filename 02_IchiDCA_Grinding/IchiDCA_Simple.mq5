//+------------------------------------------------------------------+
//|                                          IchiDCA_Simple.mq5      |
//|   Ichimoku Cloud Break + DCA - Phiên bản TINH GỌN               |
//|   Chỉ giữ: Signal, DCA, TP chuỗi, DD Guard                      |
//+------------------------------------------------------------------+
#property copyright "hungpixi | github.com/hungpixi | comarai.com"
#property version   "1.00"
#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>

//+------------------------------------------------------------------+
//| INPUTS                                                           |
//+------------------------------------------------------------------+
// === Cơ bản ===
input int    InpMagic      = 9197;       // Magic Number
input double InpLots       = 0.01;       // Lot size ban đầu

// === Ichimoku ===
input int    InpTenkan     = 9;          // Tenkan-sen
input int    InpKijun      = 26;         // Kijun-sen
input int    InpSenkou     = 52;         // Senkou Span B

// === Quản lý lệnh ===
input double InpTPPips     = 50.0;       // TP chuỗi (pips từ avg entry)
input double InpSLPips     = 0.0;        // SL mỗi lệnh (pips, 0 = không SL)
input double InpMaxSpread  = 3.0;        // Max spread cho phép (pips)

// === DCA ===
input bool   InpUseDCA     = true;       // Bật DCA
input double InpDCADist    = 15.0;       // Khoảng cách DCA (pips)
input int    InpMaxDCA     = 4;          // Số lệnh DCA tối đa (không tính lệnh đầu)
input double InpDCALotMult = 1.0;        // Nhân lot mỗi lần DCA (1.0 = cố định)

// === Prop Firm DD Protection ===
input double InpStartBal   = 100000.0;   // Balance khởi đầu challenge ($)
input double InpDailyDD    = 5000.0;     // Giới hạn lỗ ngày ($, 0 = tắt)
input double InpMaxDD      = 10.0;       // Max DD % từ HWM (FTMO=10, 0=tắt)

//+------------------------------------------------------------------+
//| GLOBALS                                                          |
//+------------------------------------------------------------------+
CTrade        g_trade;
CPositionInfo g_pos;
int           g_handleIchi = INVALID_HANDLE;

// DD tracking
double        g_hwm         = 0;     // High-water mark equity
double        g_dayStart    = 0;     // Equity đầu ngày
int           g_lastDay     = -1;

// Bar tracking
datetime      g_lastBar     = 0;

//+------------------------------------------------------------------+
//| INIT                                                             |
//+------------------------------------------------------------------+
int OnInit()
{
   g_trade.SetExpertMagicNumber(InpMagic);
   g_trade.SetDeviationInPoints(20);
   g_trade.SetTypeFilling(ORDER_FILLING_IOC);

   g_handleIchi = iIchimoku(_Symbol, PERIOD_M5, InpTenkan, InpKijun, InpSenkou);
   if(g_handleIchi == INVALID_HANDLE)
   { Print("FATAL: Ichimoku init failed!"); return INIT_FAILED; }

   if(InpStartBal <= 0)
   { Print("FATAL: InpStartBal phải > 0"); return INIT_FAILED; }

   g_hwm      = AccountInfoDouble(ACCOUNT_EQUITY);
   g_dayStart = AccountInfoDouble(ACCOUNT_EQUITY);
   MqlDateTime dt; TimeCurrent(dt);
   g_lastDay  = dt.day;

   Print("IchiDCA Simple v1.0 | Magic=", InpMagic, " Lots=", InpLots,
         " DCA=", InpMaxDCA, "x | TP=", InpTPPips, "p");
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| DEINIT                                                           |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_handleIchi != INVALID_HANDLE) IndicatorRelease(g_handleIchi);
}

//+------------------------------------------------------------------+
//| UTILITIES                                                        |
//+------------------------------------------------------------------+
double PipPoint()
{
   int d = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   if(d <= 3) return 0.1;        // XAUUSD, metals
   if(d == 5) return _Point * 10; // 5-digit forex
   return _Point;
}

double Spread() { return (SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID)) / PipPoint(); }

double NormLot(double lots)
{
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   return NormalizeDouble(MathMax(mn, MathMin(mx, MathRound(lots/st)*st)), 2);
}

// Đếm lệnh của EA theo type
int CountPos(ENUM_POSITION_TYPE t)
{
   int n = 0;
   for(int i = PositionsTotal()-1; i >= 0; i--)
      if(g_pos.SelectByIndex(i) && g_pos.Symbol()==_Symbol && g_pos.Magic()==InpMagic && g_pos.PositionType()==t)
         n++;
   return n;
}

// Giá entry cuối cùng (lệnh mở gần nhất)
double LastEntry(ENUM_POSITION_TYPE t)
{
   datetime last = 0; double price = 0;
   for(int i = PositionsTotal()-1; i >= 0; i--)
      if(g_pos.SelectByIndex(i) && g_pos.Symbol()==_Symbol && g_pos.Magic()==InpMagic && g_pos.PositionType()==t)
         if(g_pos.Time() > last) { last = g_pos.Time(); price = g_pos.PriceOpen(); }
   return price;
}

// Giá trung bình có trọng số
double AvgEntry(ENUM_POSITION_TYPE t)
{
   double tv=0, tl=0;
   for(int i = PositionsTotal()-1; i >= 0; i--)
      if(g_pos.SelectByIndex(i) && g_pos.Symbol()==_Symbol && g_pos.Magic()==InpMagic && g_pos.PositionType()==t)
      { tv += g_pos.PriceOpen()*g_pos.Volume(); tl += g_pos.Volume(); }
   return tl>0 ? tv/tl : 0;
}

// Đóng tất cả lệnh theo type (ticket-first, an toàn)
void CloseAll(ENUM_POSITION_TYPE t)
{
   ulong tickets[];
   for(int i = PositionsTotal()-1; i >= 0; i--)
      if(g_pos.SelectByIndex(i) && g_pos.Symbol()==_Symbol && g_pos.Magic()==InpMagic && g_pos.PositionType()==t)
      { ArrayResize(tickets, ArraySize(tickets)+1); tickets[ArraySize(tickets)-1] = g_pos.Ticket(); }
   for(int i=0; i<ArraySize(tickets); i++)
      if(!g_trade.PositionClose(tickets[i]))
         Print("CloseAll FAIL ticket=", tickets[i], " err=", g_trade.ResultRetcode());
}

// Mở lệnh market
bool OpenOrder(ENUM_POSITION_TYPE t, double lots)
{
   if(Spread() > InpMaxSpread) return false;
   lots = NormLot(lots);
   double pip = PipPoint();
   double sl=0, tp=0;
   if(t == POSITION_TYPE_BUY)
   {
      double price = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      if(InpSLPips > 0) sl = price - InpSLPips*pip;
      return g_trade.Buy(lots, _Symbol, price, sl, tp);
   }
   else
   {
      double price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      if(InpSLPips > 0) sl = price + InpSLPips*pip;
      return g_trade.Sell(lots, _Symbol, price, sl, tp);
   }
}

//+------------------------------------------------------------------+
//| ICHIMOKU SIGNAL                                                  |
//| +1 = BUY, -1 = SELL, 0 = no signal                             |
//+------------------------------------------------------------------+
int IchiSignal()
{
   double tenkan[], kijun[], spanA[], spanB[];
   ArraySetAsSeries(tenkan,true); ArraySetAsSeries(kijun,true);
   ArraySetAsSeries(spanA,true);  ArraySetAsSeries(spanB,true);
   if(CopyBuffer(g_handleIchi,0,0,3,tenkan)<3) return 0;
   if(CopyBuffer(g_handleIchi,1,0,3,kijun) <3) return 0;
   if(CopyBuffer(g_handleIchi,2,0,3,spanA) <3) return 0;
   if(CopyBuffer(g_handleIchi,3,0,3,spanB) <3) return 0;

   double close[];
   ArraySetAsSeries(close,true);
   if(CopyClose(_Symbol,PERIOD_M5,0,3,close)<3) return 0;

   double top1=MathMax(spanA[1],spanB[1]), bot1=MathMin(spanA[1],spanB[1]);
   double top2=MathMax(spanA[2],spanB[2]), bot2=MathMin(spanA[2],spanB[2]);

   // BUY: giá trước dưới/trong mây → giá sau thoát lên trên + Tenkan>Kijun (bullish kumo)
   if(close[2]<=top2 && close[1]>top1 && tenkan[1]>kijun[1] && spanA[1]>spanB[1]) return +1;

   // SELL: giá trước trên/trong mây → giá sau thoát xuống dưới + Tenkan<Kijun (bearish kumo)
   if(close[2]>=bot2 && close[1]<bot1 && tenkan[1]<kijun[1] && spanA[1]<spanB[1]) return -1;

   return 0;
}

//+------------------------------------------------------------------+
//| DD PROTECTION - Gọi mỗi tick                                    |
//+------------------------------------------------------------------+
bool DDBreached()
{
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);

   // Cập nhật HWM
   if(eq > g_hwm) g_hwm = eq;

   // Daily reset
   MqlDateTime dt; TimeCurrent(dt);
   if(dt.day != g_lastDay)
   {
      g_lastDay  = dt.day;
      g_dayStart = eq;
      Print("NEW DAY equity start=$", DoubleToString(eq,2));
   }

   // Kiểm tra Daily DD
   if(InpDailyDD > 0 && (g_dayStart - eq) >= InpDailyDD)
   {
      Print("!!! DAILY DD BREACH: lỗ $", DoubleToString(g_dayStart-eq,2));
      CloseAll(POSITION_TYPE_BUY); CloseAll(POSITION_TYPE_SELL);
      ExpertRemove(); return true;
   }

   // Kiểm tra Max DD từ HWM (Trailing DD chuẩn FTMO)
   if(InpMaxDD > 0)
   {
      double floor = g_hwm - InpStartBal * InpMaxDD / 100.0;
      if(eq <= floor)
      {
         Print("!!! MAX DD BREACH: eq=", eq, " floor=", floor, " HWM=", g_hwm);
         CloseAll(POSITION_TYPE_BUY); CloseAll(POSITION_TYPE_SELL);
         ExpertRemove(); return true;
      }
   }
   return false;
}

//+------------------------------------------------------------------+
//| KIỂM TRA VÀ CHỐT TP CHUỖI - Gọi mỗi tick                      |
//+------------------------------------------------------------------+
void CheckTP()
{
   double pip = PipPoint();

   // --- BUY chain ---
   int buyN = CountPos(POSITION_TYPE_BUY);
   if(buyN > 0)
   {
      double avg = AvgEntry(POSITION_TYPE_BUY);
      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      if((bid - avg) / pip >= InpTPPips)
      {
         Print(">>> TP BUY: avg=", avg, " bid=", bid, " profit=", DoubleToString((bid-avg)/pip,1), "p");
         CloseAll(POSITION_TYPE_BUY);
      }
   }

   // --- SELL chain ---
   int sellN = CountPos(POSITION_TYPE_SELL);
   if(sellN > 0)
   {
      double avg = AvgEntry(POSITION_TYPE_SELL);
      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      if((avg - ask) / pip >= InpTPPips)
      {
         Print(">>> TP SELL: avg=", avg, " ask=", ask, " profit=", DoubleToString((avg-ask)/pip,1), "p");
         CloseAll(POSITION_TYPE_SELL);
      }
   }
}

//+------------------------------------------------------------------+
//| DCA - Chỉ gọi khi có nến mới                                    |
//+------------------------------------------------------------------+
void CheckDCA()
{
   if(!InpUseDCA) return;
   double pip = PipPoint();

   // DCA BUY
   int buyN = CountPos(POSITION_TYPE_BUY);
   if(buyN > 0 && buyN <= InpMaxDCA)
   {
      double ask  = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double last = LastEntry(POSITION_TYPE_BUY);
      if(last - ask >= InpDCADist * pip)
      {
         double lots = InpLots;
         for(int i=0; i<buyN; i++) lots *= InpDCALotMult;
         Print(">>> DCA BUY #", buyN+1, " lots=", NormLot(lots));
         OpenOrder(POSITION_TYPE_BUY, lots);
      }
   }

   // DCA SELL
   int sellN = CountPos(POSITION_TYPE_SELL);
   if(sellN > 0 && sellN <= InpMaxDCA)
   {
      double bid  = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double last = LastEntry(POSITION_TYPE_SELL);
      if(bid - last >= InpDCADist * pip)
      {
         double lots = InpLots;
         for(int i=0; i<sellN; i++) lots *= InpDCALotMult;
         Print(">>> DCA SELL #", sellN+1, " lots=", NormLot(lots));
         OpenOrder(POSITION_TYPE_SELL, lots);
      }
   }
}

//+------------------------------------------------------------------+
//| ENTRY - Chỉ gọi khi có nến mới                                  |
//+------------------------------------------------------------------+
void CheckEntry()
{
   // Không mở lệnh mới nếu đang có chuỗi nào
   if(CountPos(POSITION_TYPE_BUY) > 0 || CountPos(POSITION_TYPE_SELL) > 0) return;

   int sig = IchiSignal();
   if(sig == +1)
   {
      Print(">>> SIGNAL BUY: Ichimoku Cloud Break Up");
      OpenOrder(POSITION_TYPE_BUY, InpLots);
   }
   else if(sig == -1)
   {
      Print(">>> SIGNAL SELL: Ichimoku Cloud Break Down");
      OpenOrder(POSITION_TYPE_SELL, InpLots);
   }
}

//+------------------------------------------------------------------+
//| ON TICK                                                          |
//+------------------------------------------------------------------+
void OnTick()
{
   // 1. DD Guard - ưu tiên tuyệt đối
   if(DDBreached()) return;

   // 2. TP check - mỗi tick (phản ứng nhanh)
   CheckTP();

   // 3. Chỉ vào lệnh mới / DCA khi có nến M5 mới
   datetime barTime = iTime(_Symbol, PERIOD_M5, 0);
   if(barTime == g_lastBar) return;
   g_lastBar = barTime;

   CheckDCA();
   CheckEntry();
}

//+------------------------------------------------------------------+
//| ON TESTER                                                        |
//+------------------------------------------------------------------+
double OnTester()
{
   double profit = TesterStatistics(STAT_PROFIT);
   double dd     = TesterStatistics(STAT_EQUITY_DD_RELATIVE);
   return dd > 0.0001 ? profit/dd : profit;
}
//+------------------------------------------------------------------+
