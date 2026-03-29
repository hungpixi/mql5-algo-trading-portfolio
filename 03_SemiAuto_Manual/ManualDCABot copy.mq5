//+------------------------------------------------------------------+
//|                                                ManualDCABot.mq5  |
//|                                  Copyright 2026, Hungpixi        |
//|                                       https://comarai.com        |
//+------------------------------------------------------------------+
#property copyright "Hungpixi"
#property link      "https://comarai.com"
#property version   "1.01"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>

//--- global variables
CTrade g_trade;
CPositionInfo g_pos_info;

//--- inputs
input double   InpInitialLot    = 0.01;         // Khởi đầu (Lot)
input double   InpLotMultiplier = 1.5;          // Hệ số nhân DCA (Lot)
input int      InpDcaStepPips   = 20;           // Khoảng cách tối thiểu nhồi lệnh (Pips)
input double   InpTpMoney       = 5.0;          // Chốt lời chung rổ lệnh ($)
input bool     InpAutoDCA       = true;         // Cho phép tự động DCA 
input bool     InpTesterAuto    = false;        // [Backtest] Tự động vào lệnh khởi đầu
input int      InpTesterDir     = 1;            // [Backtest] Hướng khởi đầu (1=Buy, -1=Sell)

//--- SMC + BB config
input int      InpBBPeriod      = 20;           // Chu kỳ Bollinger Bands
input double   InpBBDeviation   = 2.0;          // Độ lệch Bollinger Bands
input int      InpSwingPeriod   = 5;            // Số nến kiểm tra Swing High/Low (SMC)
input bool     InpDynamicDCA    = true;         // Bật DCA Thông minh kiểm soát Trend

//--- panel vars
string pnl_prefix = "MDCA_";
double g_pip_point;

enum ENUM_MARKET_PHASE {
   PHASE_UPTREND,
   PHASE_DOWNTREND,
   PHASE_SIDEWAYS
};

int h_bb;
ENUM_MARKET_PHASE g_current_phase = PHASE_SIDEWAYS;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   g_trade.SetExpertMagicNumber(199697);
   g_trade.SetTypeFilling(GetFillingType());
   g_pip_point = GetPipPoint();
   
   h_bb = iBands(_Symbol, PERIOD_CURRENT, InpBBPeriod, 0, InpBBDeviation, PRICE_CLOSE);
   if(h_bb == INVALID_HANDLE) {
      Print("Error creating BB indicator");
      return(INIT_FAILED);
   }
   
   CreateDashboard();
   EventSetTimer(1);
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0, pnl_prefix);
   if(h_bb != INVALID_HANDLE) IndicatorRelease(h_bb);
}

//+------------------------------------------------------------------+
//| Market Structure Logic (SMC)                                     |
//+------------------------------------------------------------------+
void UpdateMarketStructure()
{
   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   int copied = CopyRates(_Symbol, PERIOD_CURRENT, 0, 200, rates);
   if(copied < 200) return;
   
   int n = InpSwingPeriod;
   
   double sh[2] = {0, 0}; 
   int sh_idx = 0;
   for(int i = n; i < copied - n && sh_idx < 2; i++) {
      bool is_sh = true;
      for(int j = 1; j <= n; j++) {
         if(rates[i].high <= rates[i-j].high || rates[i].high <= rates[i+j].high) { is_sh = false; break; }
      }
      if(is_sh) { sh[sh_idx++] = rates[i].high; i += n; }
   }
   
   double sl[2] = {0, 0}; 
   int sl_idx = 0;
   for(int i = n; i < copied - n && sl_idx < 2; i++) {
      bool is_sl = true;
      for(int j = 1; j <= n; j++) {
         if(rates[i].low >= rates[i-j].low || rates[i].low >= rates[i+j].low) { is_sl = false; break; }
      }
      if(is_sl) { sl[sl_idx++] = rates[i].low; i += n; }
   }
   
   if(sh_idx == 2 && sl_idx == 2) {
      if(sh[0] > sh[1] && sl[0] > sl[1]) g_current_phase = PHASE_UPTREND;
      else if(sh[0] < sh[1] && sl[0] < sl[1]) g_current_phase = PHASE_DOWNTREND;
      else g_current_phase = PHASE_SIDEWAYS;
   }
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   UpdateMarketStructure();
   
   // Tự động nhồi lệnh khởi đầu nêú chạy Backtest để test DCA Mode
   if(InpTesterAuto && MQLInfoInteger(MQL_TESTER) && PositionsTotal() == 0) {
      if(InpTesterDir == 1) OpenTrade(ORDER_TYPE_BUY, CalculateNextLot(ORDER_TYPE_BUY));
      else OpenTrade(ORDER_TYPE_SELL, CalculateNextLot(ORDER_TYPE_SELL));
   }

   ManageAutoDCA();
   ManageTakeProfit();
   UpdateDashboard();
}

//+------------------------------------------------------------------+
//| UI Events                                                        |
//+------------------------------------------------------------------+
void OnChartEvent(const int id,
                  const long &lparam,
                  const double &dparam,
                  const string &sparam)
{
   if(id == CHARTEVENT_OBJECT_CLICK)
   {
      if(sparam == pnl_prefix + "btnBuy")
      {
         OpenTrade(ORDER_TYPE_BUY, CalculateNextLot(ORDER_TYPE_BUY));
         ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      }
      else if(sparam == pnl_prefix + "btnSell")
      {
         OpenTrade(ORDER_TYPE_SELL, CalculateNextLot(ORDER_TYPE_SELL));
         ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      }
      else if(sparam == pnl_prefix + "btnClsBuy")
      {
         CloseAllPositions(POSITION_TYPE_BUY);
         ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      }
      else if(sparam == pnl_prefix + "btnClsSell")
      {
         CloseAllPositions(POSITION_TYPE_SELL);
         ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      }
      else if(sparam == pnl_prefix + "btnClsAll")
      {
         CloseAllPositions(-1);
         ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      }
   }
}

//+------------------------------------------------------------------+
//| Helper API: Filling & Pips                                       |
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
   if(d <= 3) return 0.1;       // XAUUSD, XAGUSD, JPY pairs
   if(d == 5) return _Point*10; // Forex 5-digit
   return _Point;
}

//+------------------------------------------------------------------+
//| Trading Logic                                                    |
//+------------------------------------------------------------------+
double CalculateNextLot(int type)
{
   double total_cnt = 0;
   for(int i = 0; i < PositionsTotal(); i++) {
      if(g_pos_info.SelectByIndex(i) && g_pos_info.Symbol() == _Symbol) {
         if((int)g_pos_info.PositionType() == type) total_cnt++;
      }
   }
   if(total_cnt == 0 || InpLotMultiplier <= 1.0) return InpInitialLot;
   
   double next_lot = InpInitialLot * MathPow(InpLotMultiplier, total_cnt);
   // Normalize lot
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(stepLot <= 0) stepLot = 0.01;
   return MathRound(next_lot / stepLot) * stepLot;
}

bool OpenTrade(ENUM_ORDER_TYPE type, double vol)
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double price = (type == ORDER_TYPE_BUY) ? ask : bid;
   
   return g_trade.PositionOpen(_Symbol, type, vol, price, 0, 0);
}

void CloseAllPositions(int type = -1)
{
   for(int retry = 0; retry < 3; retry++) {
      int rem = 0;
      for(int i = PositionsTotal()-1; i >= 0; i--) {
         if(!g_pos_info.SelectByIndex(i)) continue;
         if(g_pos_info.Symbol() != _Symbol) continue;
         
         if(type == -1 || (int)g_pos_info.PositionType() == type) {
            if(!g_trade.PositionClose(g_pos_info.Ticket())) rem++;
         }
      }
      if(rem == 0) break;
      Sleep(200);
   }
}

void ManageAutoDCA()
{
   if(!InpAutoDCA) return;
   
   double buy_profit=0, sell_profit=0;
   int buy_count=0, sell_count=0;
   double lowest_buy=999999, highest_sell=0;
   
   for(int i = 0; i < PositionsTotal(); i++) {
      if(g_pos_info.SelectByIndex(i) && g_pos_info.Symbol() == _Symbol) {
         double price = g_pos_info.PriceOpen();
         if(g_pos_info.PositionType() == POSITION_TYPE_BUY) {
            buy_count++;
            if(price < lowest_buy) lowest_buy = price;
         } else {
            sell_count++;
            if(price > highest_sell) highest_sell = price;
         }
      }
   }
   
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   
   // Bollinger Bands Data Read
   double bb_up[1], bb_dn[1];
   if(CopyBuffer(h_bb, 1, 0, 1, bb_up) <= 0) return;
   if(CopyBuffer(h_bb, 2, 0, 1, bb_dn) <= 0) return;
   
   double req_step_buy_dist = InpDcaStepPips * g_pip_point;
   double req_step_sell_dist = InpDcaStepPips * g_pip_point;
   
   // Dynamic DCA Protection Rules (Kìm Hãm Ngược Trend)
   if(InpDynamicDCA) {
      if(g_current_phase == PHASE_DOWNTREND) req_step_buy_dist *= 1.5; // Kéo dãn khoảng cách DCA Buy nếu Cấu trúc Đang Phân Phối (BOS giảm)
      if(g_current_phase == PHASE_UPTREND) req_step_sell_dist *= 1.5;  // Kéo dãn khoảng cách DCA Sell nếu Cấu trúc Đang Tăng giá (BOS tăng)
   }
   
   // Trigger Buy DCA: Phải qua X Pips khoảng cách + Chạm Lower Band
   if(buy_count > 0 && (lowest_buy - ask) >= req_step_buy_dist) {
      if(ask <= bb_dn[0]) {
         OpenTrade(ORDER_TYPE_BUY, CalculateNextLot(ORDER_TYPE_BUY));
      }
   }
   
   // Trigger Sell DCA: Phải qua X Pips khoảng cách + Chạm Upper Band
   if(sell_count > 0 && (bid - highest_sell) >= req_step_sell_dist) {
      if(bid >= bb_up[0]) {
         OpenTrade(ORDER_TYPE_SELL, CalculateNextLot(ORDER_TYPE_SELL));
      }
   }
}

void ManageTakeProfit()
{
   double buy_profit = 0, sell_profit = 0;
   for(int i = 0; i < PositionsTotal(); i++) {
      if(g_pos_info.SelectByIndex(i) && g_pos_info.Symbol() == _Symbol) {
         if(g_pos_info.PositionType() == POSITION_TYPE_BUY) buy_profit += g_pos_info.Profit() + g_pos_info.Swap() + g_pos_info.Commission();
         else sell_profit += g_pos_info.Profit() + g_pos_info.Swap() + g_pos_info.Commission();
      }
   }
   
   if(buy_profit >= InpTpMoney && InpTpMoney > 0.0) CloseAllPositions(POSITION_TYPE_BUY);
   if(sell_profit >= InpTpMoney && InpTpMoney > 0.0) CloseAllPositions(POSITION_TYPE_SELL);
}

//+------------------------------------------------------------------+
//| Calculations: Endurance & Max DCA                                |
//+------------------------------------------------------------------+
double CalculateEndurancePips()
{
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   double so_level = AccountInfoDouble(ACCOUNT_MARGIN_SO_SO);
   double stopout_money = 0;
   
   if(AccountInfoInteger(ACCOUNT_MARGIN_SO_MODE) == ACCOUNT_STOPOUT_MODE_PERCENT) {
      stopout_money = AccountInfoDouble(ACCOUNT_MARGIN) * so_level / 100.0;
   } else {
      stopout_money = so_level; // Mode is money
   }
   
   double available_loss = eq - stopout_money;
   if(available_loss <= 0) return 0.0;
   
   double total_lot = 0;
   for(int i = 0; i < PositionsTotal(); i++) {
      if(g_pos_info.SelectByIndex(i) && g_pos_info.Symbol() == _Symbol) {
         total_lot += g_pos_info.Volume();
      }
   }
   
   if(total_lot == 0) return 999999.0;
   
   double tick_value = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tick_size = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tick_size <= 0) tick_size = _Point; // Phong ngua chia bang 0 trong Backtest
   double loss_per_pip = total_lot * (g_pip_point / tick_size) * tick_value;
   
   if(loss_per_pip <= 0) return 999999.0;
   
   return available_loss / loss_per_pip;
}

int CalculateMaxDCA()
{
   double free_margin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double margin_sim = 0;
   double current_price = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   
   int steps = 0;
   int current_orders = 0;
   for(int i = 0; i < PositionsTotal(); i++) {
      if(g_pos_info.SelectByIndex(i) && g_pos_info.Symbol() == _Symbol) {
         current_orders++;
      }
   }
   
   while(true) {
      double next_vol = InpInitialLot * MathPow(InpLotMultiplier, current_orders + steps);
      double req_margin;
      if(!OrderCalcMargin(ORDER_TYPE_BUY, _Symbol, next_vol, current_price, req_margin)) break;
      
      margin_sim += req_margin;
      if(margin_sim > free_margin) break;
      steps++;
      
      if(steps > 50) break;
   }
   
   return steps;
}

//+------------------------------------------------------------------+
//| Dashboard Graphics                                               |
//+------------------------------------------------------------------+
void CreateButton(string name, int x, int y, int w, int h, string text, color bg)
{
   string id = pnl_prefix + name;
   ObjectCreate(0, id, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, id, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, id, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, id, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, id, OBJPROP_YSIZE, h);
   ObjectSetString(0, id, OBJPROP_TEXT, text);
   ObjectSetInteger(0, id, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, id, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, id, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, id, OBJPROP_SELECTABLE, false);
}

void CreateLabel(string name, int x, int y, string text, color clr, int fontsize=10)
{
   string id = pnl_prefix + name;
   ObjectCreate(0, id, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, id, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, id, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, id, OBJPROP_TEXT, text);
   ObjectSetInteger(0, id, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, id, OBJPROP_FONTSIZE, fontsize);
   ObjectSetString(0, id, OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, id, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, id, OBJPROP_SELECTABLE, false);
}

void CreateDashboard()
{
   string bg = pnl_prefix + "bg";
   ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, 10);
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, 220);
   ObjectSetInteger(0, bg, OBJPROP_YSIZE, 280);
   ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, clrBlack);
   ObjectSetInteger(0, bg, OBJPROP_COLOR, clrGray);
   ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
   
   CreateLabel("title", 20, 20, "DCA BOT CONTROLLER", clrGold, 12);
   
   CreateButton("btnBuy",  20, 50, 85, 30, "BUY", clrGreen);
   CreateButton("btnSell", 115, 50, 85, 30, "SELL", clrFireBrick);
   CreateButton("btnClsBuy", 20, 90, 85, 25, "Cls BUY", clrTeal);
   CreateButton("btnClsSell", 115, 90, 85, 25, "Cls SELL", clrMaroon);
   CreateButton("btnClsAll", 20, 120, 180, 25, "CLOSE ALL (EMERGENCY)", clrRed);
   
   CreateLabel("lblDca", 20, 160, "Max DCA Khả dụng:", clrLightGray);
   CreateLabel("valDca", 150, 160, "...", clrLime);
   
   CreateLabel("lblPips", 20, 180, "Pips Gồng (Cháy):", clrLightGray);
   CreateLabel("valPips", 150, 180, "...", clrOrange);
   
   CreateLabel("lblGia", 20, 200, "Giá Gồng (XAU):", clrLightGray);
   CreateLabel("valGia", 150, 200, "...", clrYellow);
   
   CreateLabel("lblStatus", 20, 230, "AutoDCA: " + (InpAutoDCA ? "ON" : "OFF"), InpAutoDCA ? clrLime : clrGray);
   
   // Hien thi Market Structure label
   CreateLabel("lblPhase", 20, 250, "Cấu Trúc (SMC):", clrLightGray);
   CreateLabel("valPhase", 110, 250, "Đang Phân Tích...", clrYellow);
   
   ChartRedraw();
}

void UpdateDashboard()
{
   int dca = CalculateMaxDCA();
   double end_pips = CalculateEndurancePips();
   
   ObjectSetString(0, pnl_prefix + "valDca", OBJPROP_TEXT, IntegerToString(dca) + " lệnh");
   
   if(end_pips >= 999999.0) {
      ObjectSetString(0, pnl_prefix + "valPips", OBJPROP_TEXT, "Safe (No open)");
      ObjectSetString(0, pnl_prefix + "valGia", OBJPROP_TEXT, "Safe (No open)");
   } else {
      ObjectSetString(0, pnl_prefix + "valPips", OBJPROP_TEXT, DoubleToString(end_pips, 1) + " pip");
      ObjectSetString(0, pnl_prefix + "valGia", OBJPROP_TEXT, DoubleToString(end_pips / 10.0, 2) + " giá");
   }
   
   // Update SMC
   string phase_str = "TÍCH LUỸ (DCA KHỞI Chạy)";
   color phase_clr = clrCyan;
   if(g_current_phase == PHASE_UPTREND) { phase_str = "TĂNG GIÁ (BOS Bullish)"; phase_clr = clrLime; }
   if(g_current_phase == PHASE_DOWNTREND) { phase_str = "GIẢM GIÁ (BOS Bearish)"; phase_clr = clrRed; }
   
   ObjectSetString(0, pnl_prefix + "valPhase", OBJPROP_TEXT, phase_str);
   ObjectSetInteger(0, pnl_prefix + "valPhase", OBJPROP_COLOR, phase_clr);
   
   ChartRedraw();
}

//+------------------------------------------------------------------+
