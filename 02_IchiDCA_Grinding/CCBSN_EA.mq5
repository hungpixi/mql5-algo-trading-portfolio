//+------------------------------------------------------------------+
//|                                                     CCBSN_EA.mq5 |
//|                        Can Cu Bu Sieng Nang EA v1.0              |
//|                        DCA + Martingale + Hedging + Sniper       |
//|                                                                  |
//| Cải tiến Module "Mở lệnh ngược chiều":                           |
//| - InpMaxOppOrders: Giới hạn số lệnh ngược chiều tối đa           |
//| - InpTPOpp: TP riêng cho lệnh ngược chiều                        |
//+------------------------------------------------------------------+
#property copyright "CCBSN EA - Based on Can Cu Bu Sieng Nang v2.7.2"
#property link      ""
#property version   "1.00"
#property strict

//+------------------------------------------------------------------+
//| Include modules                                                  |
//+------------------------------------------------------------------+
#include "..\Include\CCBSN_Inputs.mqh"
#include "..\Include\CCBSN_Trading.mqh"
#include "..\Include\CCBSN_DCA.mqh"
#include "..\Include\CCBSN_Indicators.mqh"
#include "..\Include\CCBSN_Hedging.mqh"
#include "..\Include\CCBSN_Sniper.mqh"

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   // Khởi tạo module trading
   InitTrading();
   
   // Khởi tạo indicators
   if(!InitIndicators())
   {
      Print("Failed to initialize indicators!");
      return INIT_FAILED;
   }
   
   // Cập nhật số lệnh ngược chiều hiện có
   CountOppOrders();
   
   Print("===========================================");
   Print("CCBSN EA v1.0 initialized successfully!");
   Print("Symbol: ", _Symbol);
   Print("Magic Number: ", InpMagicID);
   Print("Signal Mode: ", EnumToString(InpIndiMode));
   Print("DCA Mode: ", EnumToString(InpDCAMODE));
   Print("Max Opposite Orders: ", InpMaxOppOrders);
   Print("Opposite Orders TP: ", InpTPOpp, " pips");
   Print("===========================================");
   
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   // Giải phóng indicators
   DeinitIndicators();
   
   // Log summary cuối phiên (event level)
   if(InpLogLevel >= 1)
   {
      double profit = GetFloatingProfit();
      double dd = TesterStatistics(STAT_EQUITY_DD_RELATIVE);
      Print("SUMMARY: profit=$", DoubleToString(profit,2),
            " dca=", g_dcaCount,
            " opp=", g_oppOpened,
            " hedge=", g_hedgeOpened,
            " dd%=", DoubleToString(dd,2));
   }
   
   Print("CCBSN EA deinitialized. Reason: ", reason);
}

//+------------------------------------------------------------------+
//| Check trading time                                               |
//+------------------------------------------------------------------+
bool IsTradingTime()
{
   if(!InpUseTradingTime) return true;
   
   MqlDateTime timeStruct;
   TimeToStruct(TimeCurrent(), timeStruct);
   
   string currentTime = StringFormat("%02d:%02d", timeStruct.hour, timeStruct.min);
   
   bool inTime = false;
   
   // Kiểm tra khoảng thời gian 1
   if(InpUseTime1)
   {
      if(currentTime >= InpStartTime1 && currentTime <= InpEndTime1)
         inTime = true;
   }
   
   // Kiểm tra khoảng thời gian 2
   if(InpUseTime2)
   {
      if(currentTime >= InpStartTime2 && currentTime <= InpEndTime2)
         inTime = true;
   }
   
   // Kiểm tra khoảng thời gian 3
   if(InpUseTime3)
   {
      if(currentTime >= InpStartTime3 && currentTime <= InpEndTime3)
         inTime = true;
   }
   
   // Kiểm tra khoảng thời gian 4
   if(InpUseTime4)
   {
      if(currentTime >= InpStartTime4 && currentTime <= InpEndTime4)
         inTime = true;
   }
   
   return inTime;
}

//+------------------------------------------------------------------+
//| Process first order (new entry)                                  |
//+------------------------------------------------------------------+
void ProcessFirstOrder()
{
   // Kiểm tra đã có lệnh chưa (không tính lệnh ngược chiều)
   int buyOrders = GetTotalOrders(POSITION_TYPE_BUY, false);
   int sellOrders = GetTotalOrders(POSITION_TYPE_SELL, false);

   // Chỉ mở lệnh đầu tiên khi không có chuỗi lệnh nào đang chạy
   if(buyOrders > 0 || sellOrders > 0)
   {
      return;
   }
   
   // DEBUG: Log trạng thái hiện tại
   static datetime lastDebugTime = 0;
   if(TimeCurrent() - lastDebugTime >= 30) // Log thưa hơn
   {
      Print("=== DEBUG ProcessFirstOrder ===");
      Print("Buy orders: ", buyOrders, ", Sell orders: ", sellOrders);
      Print("Spread: ", GetSpreadPips(), " pips, MaxSpread: ", InpMaxSpread);
      Print("TradingTime: ", IsTradingTime() ? "YES" : "NO");
      Print("CanOpenNewOrder: ", CanOpenNewOrder() ? "YES" : "NO");
      lastDebugTime = TimeCurrent();
   }
   
   // Kiểm tra các điều kiện cơ bản
   if(!CanOpenNewOrder()) 
   {
      Print("SKIP: CanOpenNewOrder = false (delay check)");
      return;
   }
   
   if(!CheckSpread()) 
   {
      Print("SKIP: Spread too high! Current: ", GetSpreadPips(), " > Max: ", InpMaxSpread);
      return;
   }
   
   if(!IsTradingTime()) 
   {
      Print("SKIP: Out of trading time");
      return;
   }
   
   // Kiểm tra mục tiêu ngày
   if(CheckDailyTarget()) 
   {
      Print("SKIP: Daily target reached");
      return;
   }
   
   // Lấy tín hiệu
   ENUM_SIGNAL signal = GetSignal();
   // Log signal theo thay đổi hoặc mỗi InpLogSignalInterval giây (log level >=1)
   if(InpLogLevel > 0)
   {
      bool changed = (signal != g_lastSignal);
      bool timeDue = (InpLogSignalInterval > 0 && (TimeCurrent() - g_lastSignalLogTime) >= InpLogSignalInterval);
      if(changed || timeDue)
      {
         Print("Signal: ", (signal == SIGNAL_BUY ? "BUY" : (signal == SIGNAL_SELL ? "SELL" : "NONE")));
         g_lastSignalLogTime = TimeCurrent();
         g_lastSignal = signal;
      }
   }
   
   if(signal == SIGNAL_NONE) 
   {
      g_skipNoSignalCount++;
      // Chỉ log thưa khi debug
      if(InpLogLevel >= 2 && g_skipNoSignalCount % 50 == 0)
         Print("SKIP: No signal from indicator (cnt=", g_skipNoSignalCount, ")");
      return;
   }
   
   // Mở lệnh Buy
   if(signal == SIGNAL_BUY && buyOrders == 0)
   {
      if(InpTypeBuySell == TYPE_BUYSELL_BOTH || InpTypeBuySell == TYPE_BUYSELL_BUY)
      {
         double tp = (InpSingleTP > 0) ? InpSingleTP : InpTP;
         Print(">>> OPENING BUY: Lots=", InpLots, " TP=", tp, " SL=", InpSL);
         OpenBuy(InpLots, tp, InpSL, "CCBSN Buy #1");
      }
      else
      {
         Print("SKIP: Buy signal but InpTypeBuySell does not allow Buy");
      }
   }
   
   // Mở lệnh Sell
   if(signal == SIGNAL_SELL && sellOrders == 0)
   {
      if(InpTypeBuySell == TYPE_BUYSELL_BOTH || InpTypeBuySell == TYPE_BUYSELL_SELL)
      {
         double tp = (InpSingleTP > 0) ? InpSingleTP : InpTP;
         Print(">>> OPENING SELL: Lots=", InpLots, " TP=", tp, " SL=", InpSL);
         OpenSell(InpLots, tp, InpSL, "CCBSN Sell #1");
      }
      else
      {
         Print("SKIP: Sell signal but InpTypeBuySell does not allow Sell");
      }
   }
}

//+------------------------------------------------------------------+
//| Process existing orders                                          |
//+------------------------------------------------------------------+
void ProcessExistingOrders()
{
   int buyOrders = GetTotalOrders(POSITION_TYPE_BUY, false);
   int sellOrders = GetTotalOrders(POSITION_TYPE_SELL, false);
   int oppOrders = CountOppOrders();
   
   if(buyOrders == 0 && sellOrders == 0)
   {
      // Reset trạng thái khi không còn lệnh
      ResetHedgingState();
      ResetSniperState();
      return;
   }
   
   // 1. Kiểm tra Money TP/SL trước
   if(CheckMoneyTPSL()) return;
   
   // 2. Kiểm tra TP chuỗi
   if(buyOrders > 1) CheckTPChain(POSITION_TYPE_BUY);
   if(sellOrders > 1) CheckTPChain(POSITION_TYPE_SELL);
   
   // 3. Xử lý DCA (nếu trong thời gian giao dịch hoặc cho phép DCA ngoài giờ)
   bool canDCA = IsTradingTime() || InpDCAOutTime;
   if(g_isHedging && InpHybridStopDCAWhenHedging)
      canDCA = false;
   if(InpPauseDCAWhenOpp && oppOrders > 0)
      canDCA = false;
   if(canDCA && CheckSpread())
   {
      // Kiểm tra DCA filter
      if(buyOrders > 0 && CheckDCAFilter(POSITION_TYPE_BUY))
         ProcessDCABuy();
      
      if(sellOrders > 0 && CheckDCAFilter(POSITION_TYPE_SELL))
         ProcessDCASell();
   }
   
   // 4. Xử lý mở lệnh ngược chiều (với giới hạn mới)
   ProcessAllHedging();
   
   // 5. Xử lý tỉa lệnh
   if(!g_isHedging || !InpStopSniperWhenHedging)
   {
      ProcessAllSniperLogic();
      
      // Cập nhật TP sau khi tỉa
      if(g_sniperTriggered)
      {
         UpdateTPAfterSniper(POSITION_TYPE_BUY);
         UpdateTPAfterSniper(POSITION_TYPE_SELL);
      }
   }
   
   // 6. Xử lý trailing (nếu bật)
   if(InpUseTrailing)
   {
      ProcessTrailing();
   }
}

//+------------------------------------------------------------------+
//| Process trailing stop                                            |
//+------------------------------------------------------------------+
void ProcessTrailing()
{
   if(!InpUseTrailing) return;
   
   // Xử lý trailing cho Buy
   int buyOrders = GetTotalOrders(POSITION_TYPE_BUY, false);
   if(buyOrders > 0)
   {
      ProcessTrailingForType(POSITION_TYPE_BUY);
   }
   
   // Xử lý trailing cho Sell
   int sellOrders = GetTotalOrders(POSITION_TYPE_SELL, false);
   if(sellOrders > 0)
   {
      ProcessTrailingForType(POSITION_TYPE_SELL);
   }
}

//+------------------------------------------------------------------+
//| Process trailing for specific type                               |
//+------------------------------------------------------------------+
void ProcessTrailingForType(ENUM_POSITION_TYPE type)
{
   double avgPrice = CalculateAveragePrice(type);
   if(avgPrice <= 0) return;
   
   double currentPrice = (type == POSITION_TYPE_BUY) ? 
                         SymbolInfoDouble(_Symbol, SYMBOL_BID) : 
                         SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   
   double point = GetPoint();
   double trailingStartPrice = 0;
   double pipsProfit = 0;
   
   if(type == POSITION_TYPE_BUY)
   {
      pipsProfit = (currentPrice - avgPrice) / point;
      trailingStartPrice = avgPrice + InpTrailingStart * point;
   }
   else
   {
      pipsProfit = (avgPrice - currentPrice) / point;
      trailingStartPrice = avgPrice - InpTrailingStart * point;
   }
   
   // Kiểm tra đã đạt mức bắt đầu trailing chưa
   if(pipsProfit < InpTrailingStart) return;
   
   // Tính SL mới
   double newSL = 0;
   
   if(type == POSITION_TYPE_BUY)
   {
      // Lần đầu kích hoạt trailing
      if(g_trailingActivatedPrice == 0 || g_trailingActivatedPrice < trailingStartPrice)
      {
         newSL = avgPrice + InpInitialSLTrailing * point;
         g_trailingActivatedPrice = currentPrice;
      }
      else
      {
         // Dời SL theo giá
         double priceMove = currentPrice - g_trailingActivatedPrice;
         if(priceMove >= InpTrailingStep * point)
         {
            newSL = currentPrice - InpTrailingStep * point;
            g_trailingActivatedPrice = currentPrice;
         }
      }
   }
   else
   {
      if(g_trailingActivatedPrice == 0 || g_trailingActivatedPrice > trailingStartPrice)
      {
         newSL = avgPrice - InpInitialSLTrailing * point;
         g_trailingActivatedPrice = currentPrice;
      }
      else
      {
         double priceMove = g_trailingActivatedPrice - currentPrice;
         if(priceMove >= InpTrailingStep * point)
         {
            newSL = currentPrice + InpTrailingStep * point;
            g_trailingActivatedPrice = currentPrice;
         }
      }
   }
   
   // Cập nhật SL cho tất cả lệnh
   if(newSL > 0)
   {
      ModifyAllSL(type, newSL);
   }
}

//+------------------------------------------------------------------+
//| Modify SL for all orders of a type                               |
//+------------------------------------------------------------------+
bool ModifyAllSL(ENUM_POSITION_TYPE type, double newSL)
{
   bool result = true;
   
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(g_positionInfo.SelectByIndex(i))
      {
         if(g_positionInfo.Symbol() != _Symbol) continue;
         if(InpMagicID > 0 && g_positionInfo.Magic() != InpMagicID) continue;
         if(g_positionInfo.PositionType() != type) continue;
         
         // Bỏ qua lệnh ngược chiều
         string comment = g_positionInfo.Comment();
         if(StringFind(comment, "Opp") >= 0) continue;
         
         double currentTP = g_positionInfo.TakeProfit();
         double currentSL = g_positionInfo.StopLoss();
         
         // Chỉ cập nhật nếu SL mới tốt hơn
         bool shouldModify = false;
         if(type == POSITION_TYPE_BUY)
         {
            shouldModify = (currentSL == 0 || newSL > currentSL);
         }
         else
         {
            shouldModify = (currentSL == 0 || newSL < currentSL);
         }
         
         if(shouldModify && MathAbs(currentSL - newSL) > _Point)
         {
            if(!g_trade.PositionModify(g_positionInfo.Ticket(), newSL, currentTP))
            {
               Print("Failed to modify SL for ticket ", g_positionInfo.Ticket());
               result = false;
            }
         }
      }
   }
   
   return result;
}

//+------------------------------------------------------------------+
//| Process lottery mode                                             |
//+------------------------------------------------------------------+
void ProcessLotteryMode()
{
   if(!InpUseLottery) return;
   
   // Kiểm tra lệnh vừa đóng do SL
   // Logic xổ số sẽ được xử lý trong OnTradeTransaction
}

//+------------------------------------------------------------------+
//| Display panel info                                               |
//+------------------------------------------------------------------+
void DisplayInfo()
{
   // Giảm tần suất update Comment để nhẹ hơn
   if(TimeCurrent() - g_lastInfoTime < 5) return;
   g_lastInfoTime = TimeCurrent();

   string info = "";
   info += "CCBSN v1.0 | " + _Symbol + "\n";
   info += "Magic: " + IntegerToString(InpMagicID) + " | Spread: " + DoubleToString(GetSpreadPips(), 1) + "p\n";
   info += "Buy: " + IntegerToString(GetTotalOrders(POSITION_TYPE_BUY, false)) +
           " | Sell: " + IntegerToString(GetTotalOrders(POSITION_TYPE_SELL, false)) +
           " | " + GetOppOrdersInfo() + "\n";
   info += "Float: $" + DoubleToString(GetFloatingProfit(), 2) +
           " | Daily: $" + DoubleToString(g_dailyProfit, 2) + "\n";
   if(g_isHedging)      info += "[HEDGING]\n";
   if(!IsTradingTime()) info += "[OUT OF TIME]\n";

   Comment(info);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   // Hiển thị thông tin
   DisplayInfo();
   
   // Xử lý lệnh hiện có
   ProcessExistingOrders();
   
   // Xử lý mở lệnh mới
   ProcessFirstOrder();
}

//+------------------------------------------------------------------+
//| Trade transaction handler                                        |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction& trans,
                        const MqlTradeRequest& request,
                        const MqlTradeResult& result)
{
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;
   if(!(trans.deal_type == DEAL_TYPE_SELL || trans.deal_type == DEAL_TYPE_BUY)) return;
   
   // Xử lý lottery mode khi lệnh đóng do SL
   // Kiểm tra nếu là đóng lệnh (DEAL_ENTRY_OUT)
   if(HistoryDealSelect(trans.deal))
   {
      ENUM_DEAL_ENTRY entry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(trans.deal, DEAL_ENTRY);
      
      if(entry == DEAL_ENTRY_OUT)
      {
         // Lệnh đã đóng
         string comment = HistoryDealGetString(trans.deal, DEAL_COMMENT);
         double profit = HistoryDealGetDouble(trans.deal, DEAL_PROFIT);
         
         // Xử lý lottery mode
         if(InpUseLottery && profit < 0)
         {
            // Lệnh bị SL - mở lệnh mới với lot lớn hơn
            ProcessLotteryAfterSL(trans);
         }
         
         // Cập nhật số lệnh ngược chiều
         if(StringFind(comment, "Opp") >= 0)
         {
            CountOppOrders();
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Process lottery after SL                                         |
//+------------------------------------------------------------------+
void ProcessLotteryAfterSL(const MqlTradeTransaction& trans)
{
   if(!InpUseLottery) return;
   
   // Kiểm tra delay
   if(InpMinuteDelayAfterClose > 0)
   {
      datetime lastClose = (datetime)HistoryDealGetInteger(trans.deal, DEAL_TIME);
      if(TimeCurrent() - lastClose < InpMinuteDelayAfterClose * 60)
         return;
   }
   
   // Kiểm tra giới hạn cắt lỗ để reset
   double profit = HistoryDealGetDouble(trans.deal, DEAL_PROFIT);
   if(InpMoneySL2Reset > 0 && profit <= -InpMoneySL2Reset)
   {
      Print("Lottery: Reset due to large loss: ", profit);
      return; // Reset về lot ban đầu
   }
   
   // Lấy thông tin lệnh cũ
   double oldVolume = HistoryDealGetDouble(trans.deal, DEAL_VOLUME);
   ENUM_DEAL_TYPE dealType = (ENUM_DEAL_TYPE)HistoryDealGetInteger(trans.deal, DEAL_TYPE);
   
   // Tính lot mới
   double newLots = oldVolume * InpMultiplierLottery;
   newLots = NormalizeLots(newLots);
   
   // Mở lệnh mới cùng hướng
   string comment = "CCBSN Lottery";
   
   if(dealType == DEAL_TYPE_SELL) // Đóng Buy -> mở Buy mới
   {
      OpenBuy(newLots, InpTP, InpSL, comment);
      Print("Lottery: Opened Buy with ", newLots, " lots after SL");
   }
   else if(dealType == DEAL_TYPE_BUY) // Đóng Sell -> mở Sell mới
   {
      OpenSell(newLots, InpTP, InpSL, comment);
      Print("Lottery: Opened Sell with ", newLots, " lots after SL");
   }
}

//+------------------------------------------------------------------+
//| Tester function                                                  |
//+------------------------------------------------------------------+
double OnTester()
{
   // An toàn: chỉ chạy trong tester
   if(!MQLInfoInteger(MQL_TESTER))
      return 0;

   double profit = TesterStatistics(STAT_PROFIT);
   double drawdown = TesterStatistics(STAT_EQUITY_DD_RELATIVE);
   if(drawdown > 0.0001)
      return profit / drawdown;
   return profit;
}

