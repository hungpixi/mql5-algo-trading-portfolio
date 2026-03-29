//+------------------------------------------------------------------+
//| bandontulam.mq5 - Grid / Hedge EA Fixed for MQL5                 |
//+------------------------------------------------------------------+
#property strict

#include <Trade/Trade.mqh>

CTrade trade;

//--- Inputs
input int    Magic               = 8386;
input bool   Buy                 = true;
input bool   Sell                = true;
input int    OrderMode           = 0;       // 0: symmetric; 1: buy only; 2: sell only
// Step / lot management
input double FirstStep           = 50;
input double MinDistance         = 100;
input double Step                = 100;
input double MinDistance1        = 50;
input double Step1               = 50;
input int    iCount              = 5;
input double StepTrallOrders     = 100;
input double GridStep2           = 1;
input double lot                 = 0.01;
input double PlusLot             = 0.0;
input double K_Lot               = 1.1;
input double GridStep            = 2;
input bool   EnableMaxLotLimit   = false;
input double MaxLotPerOrder      = 2.5;
input bool   EnableMaxTotalLot   = false;
input double MaxTotalLot         = 18;
input int    DigitsLot           = 2;
// Target loss / trailing
input double CloseAll            = 15;
input double StopProfit          = 50;
input double StopLoss            = 1000000;
input double MaxLoss             = 1000000;
input double MaxLossCloseAll     = 10;
input double TrailingStop        = 200;
input double TrailingStep        = 50;
input double MinProfit           = 1000;
input double EveryTakeProfit     = 1000;
input int    TF_Tralling         = 5;
input double tralingstep1        = 500;
input double tralingstep2        = 500;
// Advanced
input double MarginLevelCut      = 120;
input int    MarginCooldownMinutes = 5;
input bool   EnableDualDirection = true;
input int    DualOpenInterval    = 2;
input bool   prune_Enable        = true;
input bool   prune_PendingOrders = true;
input int    prune_StartOrderCount = 20;
input int    prune_Mode          = 1;
input double prune_ProfitOffset  = 1.5;
input bool   sj                  = false;
input int    star                = 7;
input int    end                 = 23;

//--- Internal state
datetime lastBuyOpen  = 0;
datetime lastSellOpen = 0;
datetime marginPauseUntil = 0;

//--- Structure
struct OrderInfo
{
   ulong    ticket;
   int      type;
   double   price;
   double   volume;
   datetime time;
   double   sl;
};

void RemoveAt(OrderInfo &arr[], int index)
{
   int sz = ArraySize(arr);
   if(index < 0 || index >= sz) return;
   for(int i=index; i<sz-1; i++)
      arr[i] = arr[i+1];
   ArrayResize(arr, sz-1);
}

//--- Helpers
double PointEx() { return _Point; }
double StopBuffer()
{
   int stops_level = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   if(stops_level < 0) stops_level = 0;
   return (stops_level + 2) * PointEx();
}

double NormalizePrice(double price) { return NormalizeDouble(price, _Digits); }

double NormalizeLot(double volume)
{
   double step   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   
   if(step <= 0) step = 0.01;
   if(volume < minLot) volume = minLot;
   if(volume > maxLot) volume = maxLot;
   
   volume = MathFloor(volume / step + 0.5) * step;
   return NormalizeDouble(volume, DigitsLot);
}

bool InSession()
{
   datetime nowTime = TimeCurrent();
   int h = TimeHour(nowTime);
   if(star <= end)
      return (h >= star && h <= end);
   return (h >= star || h <= end);
}

void RefreshMagic()
{
   trade.SetExpertMagicNumber(Magic);
   trade.SetDeviationInPoints(20);
   trade.SetTypeFilling(ORDER_FILLING_IOC);
}

//--- Collections
void CollectPositions(OrderInfo &buyPos[], OrderInfo &sellPos[], double &buyVol, double &sellVol)
{
   ArrayResize(buyPos, 0); ArrayResize(sellPos,0);
   buyVol = sellVol = 0.0;
   int total = PositionsTotal();
   for(int i=0;i<total;i++)
   {
      // MQL5: Dùng PositionGetTicket để lấy ticket và cache dữ liệu
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      
      if(PositionGetInteger(POSITION_MAGIC)!=Magic) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;

      OrderInfo info;
      info.ticket = ticket;
      info.type   = (int)PositionGetInteger(POSITION_TYPE);
      info.price  = PositionGetDouble(POSITION_PRICE_OPEN);
      info.volume = PositionGetDouble(POSITION_VOLUME);
      info.time   = (datetime)PositionGetInteger(POSITION_TIME);
      info.sl     = PositionGetDouble(POSITION_SL);

      if(info.type==POSITION_TYPE_BUY)
      {
         buyVol += info.volume;
         int sz = ArraySize(buyPos); ArrayResize(buyPos, sz+1); buyPos[sz]=info;
      }
      else if(info.type==POSITION_TYPE_SELL)
      {
         sellVol += info.volume;
         int sz = ArraySize(sellPos); ArrayResize(sellPos, sz+1); sellPos[sz]=info;
      }
   }
}

void CollectOrders(OrderInfo &buyPend[], OrderInfo &sellPend[], double &buyVol, double &sellVol)
{
   ArrayResize(buyPend,0); ArrayResize(sellPend,0);
   buyVol = sellVol = 0.0;
   int total = OrdersTotal();
   for(int i=0;i<total;i++)
   {
      // --- FIX: MQL5 dùng OrderGetTicket thay vì OrderSelect(index,...) ---
      ulong ticket = OrderGetTicket(i); 
      if(ticket == 0) continue;

      if(OrderGetInteger(ORDER_MAGIC)!=Magic) continue;
      if(OrderGetString(ORDER_SYMBOL)!=_Symbol) continue;

      int type = (int)OrderGetInteger(ORDER_TYPE);
      if(type!=ORDER_TYPE_BUY_STOP && type!=ORDER_TYPE_SELL_STOP) continue;

      OrderInfo info;
      info.ticket = ticket;
      info.type   = type;
      info.price  = OrderGetDouble(ORDER_PRICE_OPEN);
      info.volume = OrderGetDouble(ORDER_VOLUME_INITIAL);
      info.time   = (datetime)OrderGetInteger(ORDER_TIME_SETUP);
      info.sl     = OrderGetDouble(ORDER_SL);

      if(type==ORDER_TYPE_BUY_STOP)
      {
         buyVol += info.volume;
         int sz = ArraySize(buyPend); ArrayResize(buyPend, sz+1); buyPend[sz]=info;
      }
      else
      {
         sellVol += info.volume;
         int sz = ArraySize(sellPend); ArrayResize(sellPend, sz+1); sellPend[sz]=info;
      }
   }
}

double ComputeLevelLot(int level)
{
   if(level < 1) level = 1;
   double v = lot*MathPow(K_Lot, level-1) + PlusLot;
   if(EnableMaxLotLimit && v > MaxLotPerOrder) v = MaxLotPerOrder;
   return NormalizeLot(v);
}

double TotalExposure(double buyVol, double sellVol, double buyPendVol, double sellPendVol)
{
   return buyVol + sellVol + buyPendVol + sellPendVol;
}

double LevelDistancePoints(int level, bool isBuy)
{
   double baseStep = (level<=iCount) ? Step1 : Step;
   double baseMin  = (level<=iCount) ? MinDistance1 : MinDistance;
   double mult = GridStep;
   if(level>iCount) mult *= GridStep2;
   double distPts = baseStep * mult;
   if(distPts < baseMin) distPts = baseMin;
   return distPts;
}

bool PriceFarEnough(double target, bool isBuy)
{
   double minDist = StopBuffer();
   if(isBuy)
      return (target - SymbolInfoDouble(_Symbol, SYMBOL_ASK)) >= minDist;
   return (SymbolInfoDouble(_Symbol, SYMBOL_BID) - target) >= minDist;
}

//--- Risk / CloseAll
void CloseAllPositions()
{
   OrderInfo buys[], sells[];
   double bv, sv;
   CollectPositions(buys, sells, bv, sv);
   for(int i=0;i<ArraySize(buys);i++)
      trade.PositionClose(buys[i].ticket);
   for(int i=0;i<ArraySize(sells);i++)
      trade.PositionClose(sells[i].ticket);

   OrderInfo bp[], sp[];
   double bvp, svp;
   CollectOrders(bp, sp, bvp, svp);
   for(int i=0;i<ArraySize(bp);i++)  trade.OrderDelete(bp[i].ticket);
   for(int i=0;i<ArraySize(sp);i++)  trade.OrderDelete(sp[i].ticket);
}

void CheckEquityStops()
{
   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double equity  = AccountInfoDouble(ACCOUNT_EQUITY);
   double profit  = equity - balance;
   double ddPct   = (balance<=0)?0: (profit<0 ? (-profit*100.0/balance) : 0);

   if(profit >= StopProfit || profit >= CloseAll || (EveryTakeProfit>0 && profit>=EveryTakeProfit))
   {
      CloseAllPositions();
      return;
   }
   if(profit <= -StopLoss || profit <= -MaxLoss || ddPct >= MaxLossCloseAll)
   {
      CloseAllPositions();
   }
}

//--- Margin guard
bool MarginGuard()
{
   datetime now = TimeCurrent();
   if(now < marginPauseUntil)
      return false;

   double margin      = AccountInfoDouble(ACCOUNT_MARGIN);
   double marginLevel = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   if(margin <= 0) return true;

   if(marginLevel > 0 && marginLevel < MarginLevelCut)
   {
      Print("Low margin detected. Closing all and pausing.");
      CloseAllPositions();
      marginPauseUntil = now + MarginCooldownMinutes*60;
      return false;
   }
   return true;
}

//--- Trailing
void ApplyTrailing()
{
   OrderInfo buys[], sells[];
   double bv, sv;
   CollectPositions(buys, sells, bv, sv);
   
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double point = PointEx();
   
   double buf1 = tralingstep1*point;
   double buf2 = tralingstep2*point;
   double minDiffToUpdate = point * 10; 

   // Trailing BUY
   for(int i=0;i<ArraySize(buys);i++)
   {
      double profitPts = (bid - buys[i].price)/point;
      if(profitPts * point * buys[i].volume < MinProfit) continue;
      if(profitPts < TrailingStop) continue;

      double newSL = bid - TrailingStep*point;
      if(profitPts*point > tralingstep1) newSL = bid - buf1;
      if(profitPts*point > tralingstep2) newSL = bid - buf2;
      
      newSL = NormalizePrice(newSL);
      
      if(newSL > buys[i].sl + minDiffToUpdate && newSL < bid - StopBuffer())
      {
         trade.PositionModify(buys[i].ticket, newSL, buys[i].price + EveryTakeProfit*point);
      }
   }

   // Trailing SELL
   for(int i=0;i<ArraySize(sells);i++)
   {
      double profitPts = (sells[i].price - ask)/point;
      if(profitPts * point * sells[i].volume < MinProfit) continue;
      if(profitPts < TrailingStop) continue;

      double newSL = ask + TrailingStep*point;
      if(profitPts*point > tralingstep1) newSL = ask + buf1;
      if(profitPts*point > tralingstep2) newSL = ask + buf2;
      
      newSL = NormalizePrice(newSL);

      if((sells[i].sl == 0 || newSL < sells[i].sl - minDiffToUpdate) && newSL > ask + StopBuffer())
      {
         trade.PositionModify(sells[i].ticket, newSL, sells[i].price - EveryTakeProfit*point);
      }
   }
}

//--- Prune pending orders
void PrunePendings(OrderInfo &pend[], bool isBuy, int keepCount)
{
   if(ArraySize(pend) <= keepCount) return;
   for(int pass=ArraySize(pend)-1; pass>=keepCount; pass--)
   {
      int victim = 0;
      if(prune_Mode==0)
      { 
         datetime oldest = pend[0].time;
         for(int i=1;i<ArraySize(pend);i++) if(pend[i].time < oldest){ oldest=pend[i].time; victim=i; }
      }
      else
      { 
         double ref = isBuy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
         double farDist = MathAbs(pend[0].price - ref);
         for(int i=1;i<ArraySize(pend);i++)
         {
            double d = MathAbs(pend[i].price - ref);
            if(d > farDist){ farDist = d; victim=i; }
         }
      }
      trade.OrderDelete(pend[victim].ticket);
      RemoveAt(pend, victim);
   }
}

//--- Grid maintenance
void MaintainSide(bool isBuy)
{
   if(!InSession()) return;
   if(isBuy && !Buy) return;
   if(!isBuy && !Sell) return;
   if(OrderMode==1 && !isBuy) return;
   if(OrderMode==2 && isBuy)  return;

   OrderInfo buys[], sells[], buyPend[], sellPend[];
   double buyVol, sellVol, buyPendVol, sellPendVol;
   CollectPositions(buys, sells, buyVol, sellVol);
   CollectOrders(buyPend, sellPend, buyPendVol, sellPendVol);

   if(!EnableDualDirection)
   {
      if(isBuy && (sellVol+sellPendVol)>0) return;
      if(!isBuy && (buyVol+buyPendVol)>0) return;
   }

   datetime now = TimeCurrent();
   if(isBuy && (now - lastBuyOpen) < DualOpenInterval) return;
   if(!isBuy && (now - lastSellOpen) < DualOpenInterval) return;

   int level = (isBuy ? ArraySize(buys)+ArraySize(buyPend)+1 : ArraySize(sells)+ArraySize(sellPend)+1);
   double spacingPts = LevelDistancePoints(level, isBuy);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   
   double target = isBuy ? ask + spacingPts*PointEx() : bid - spacingPts*PointEx();
   target = NormalizePrice(target);

   if(!PriceFarEnough(target, isBuy)) return;

   double newLot = ComputeLevelLot(level);
   if(EnableMaxTotalLot && (TotalExposure(buyVol, sellVol, buyPendVol, sellPendVol) + newLot > MaxTotalLot))
      return;

   RefreshMagic();
   bool sent=false;
   
   if(isBuy)
      sent = trade.BuyStop(newLot, target, _Symbol, 0.0, 0.0, ORDER_TIME_GTC, 0, "bandontulam buy stop");
   else
      sent = trade.SellStop(newLot, target, _Symbol, 0.0, 0.0, ORDER_TIME_GTC, 0, "bandontulam sell stop");

   if(sent)
   {
      if(isBuy) lastBuyOpen = now; else lastSellOpen = now;
   }

   if(prune_Enable && prune_PendingOrders)
   {
      if(isBuy) PrunePendings(buyPend, true, prune_StartOrderCount);
      else      PrunePendings(sellPend,false, prune_StartOrderCount);
   }
}

//--- Panel
void Panel()
{
   OrderInfo buys[], sells[], buyPend[], sellPend[];
   double bv, sv, bpv, spv;
   CollectPositions(buys, sells, bv, sv);
   CollectOrders(buyPend, sellPend, bpv, spv);
   double profit = AccountInfoDouble(ACCOUNT_EQUITY) - AccountInfoDouble(ACCOUNT_BALANCE);
   bool paused = TimeCurrent() < marginPauseUntil;
   string suffix = paused ? " | PAUSED low margin" : "";
   string txt;
   txt = StringFormat("GEMINI FIX V2 | Buy pos %.2f pend %.2f | Sell pos %.2f pend %.2f | Profit %.2f | Session %02d-%02d%s",
                      bv, bpv, sv, spv, profit, star, end,
                      suffix);
   Comment(txt);
}

//--- Standard handlers
int OnInit()
{
   RefreshMagic();
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   Comment("");
}

void OnTick()
{
   CheckEquityStops();
   ApplyTrailing();
   if(!MarginGuard()){ Panel(); return; }
   MaintainSide(true);
   MaintainSide(false);
   Panel();
}