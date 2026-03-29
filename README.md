# 🚀 MQL5 Algo Trading Portfolio
**Tác giả:** Phạm Phú Nguyễn Hưng (`hungpixi`)  
**Liên hệ / Dịch vụ:** [Comarai Agency](https://comarai.com) | **Zalo:** [0834422439](https://zalo.me/0834422439)

Chào mừng bạn đến với **MQL5 Algo Trading Portfolio**! Đây là bộ sưu tập hơn 40+ hệ thống Giao dịch Khép kín (Expert Advisors / Trading Bots) được phát triển độc lập, nhắm tối đa hoá năng lực sinh lời tự động và quản trị rủi ro trên nền tảng MetaTrader 5 (MT5).

---

## 🎯 Triết Lý Giao Dịch & Lập Trình
Khác với các hệ thống Bot đại trà sử dụng chỉ báo "đóng cặn" và lag như EMA, RSI nguyên thủy, các hệ thống tại đây tập trung vào 2 triết lý cốt lõi:
1. **Zero-Lag Market Structure (Cấu trúc thị trường):** Đọc nến trần, đọc Cấu trúc Swing High/Low chuẩn Smart Money Concepts (SMC) & ICT để tìm thanh khoản (Liquidity).
2. **Dynamic Risk Control (Quản trị vốn tĩnh/động):** Lưới DCA không thụ động. Bot tự nhận diện nhịp Rút râu, Bắt dao rơi để thu/dãn các bước lệnh linh hoạt nhằm gồng lỗ chủ động và thoát lệnh sớm nhất.

---

## 📂 Danh Mục Hệ Thống (Mới Nhất)

### 1. 🌟 The SMC & ICT Collection (Dòng Bot Tư Duy Rút Cốt)
Tập hợp các siêu Bot giao dịch dựa trên khái niệm dòng tiền thông minh.
- **`ICT_SystemEA_v2 / v3`**: Đánh Order Block, giao dịch thuận xu hướng cấu trúc.
- **`ICT_SSL_PremiumDiscount`**: Lùng sục vùng thanh khoản Sell-Side Liquidity (SSL) tại khu vực Discount để quăng lưới an toàn.
- **`BTC_SMC_RL`**: Giao hợp giữa lý thuyết SMC của ICT và mô hình máy học tăng cường (Reinforcement Learning - RL) chuyên biệt dành cho Crypto (BTC).

### 2. ⚔️ Quái Vật Nhồi Lệnh - The IchiDCA Family
Nhánh sản phẩm mạnh nhất về Grinding (Cày Lot) và vượt các bài quỹ Prop Firm siêu nhỏ.
- **`IchiDCA_Simple / V3`**: Giao dịch quét mây Ichimoku Kinko Hyo, thả lưới DCA động không dùng Stoploss để bù Margin tĩnh.
- **`IchiDCA_CCBSN (Cần Cù Bù Siêng Năng)`**: Biến thể chuyên cày Lot/Com, nã khối lượng siêu lớn trên biên độ ngắn. Có tích hợp Machine Learning (`_ML_`) để đoán độ lệch chuẩn.
- **`IchiDCA_CCBSN_PropFirm (Audit/Fixed)`**: Bản đóng gói cực biên dành cho các kỳ thi cấp vốn (Prop Firm) với Drawdown cứng khắc nghiệt (VD: 5%), cài StopOut cứng để không vi phạm luật quỹ.

### 3. ⚙️ Bán Tự Động & Tiện Ích (Semi-Auto & Manual Grinders)
Công cụ "lái bằng tay" cho các Trader thủ công nhưng cần AI quản trị nhồi lệnh.
- **`ManualDCABot`**: Bảng điều khiển (Dashboard) UI tích hợp ngay trên Chart - Bấm Buy/Sell, Bot sẽ tự lo khâu Nhồi Lệnh phụ, tự ngắt lệnh xa bờ, đọc Cấu Trúc thị trường Time-Real.
- **`bandontulam / BanDon_VIP`**: Bot bán tự động chuyên biệt giúp rải lưới lệnh "Bán Đơn", gỡ lệnh câm nhanh chóng.
- **`SemiAuto_IchiDCA`**: Lái DCA kết hợp đám mây Ichimoku trên Dashboard.

### 4. 💰 Đặc Nhiệm Chuyên Biệt (Specialized Assets)
- **`GOLD SCALPER by Zer (v1.0 & v2)`**: Quái thú đánh đêm (Asian Session) với khung giá vàng dao động siêu thanh.
- **`WaveCatcher_EA`**: Thuật toán bắt chân sóng khi thị trường cạn cung (Exhaustion point).
- **`BTC_Pullback_EA`**: Hệ thống cày chênh lệch giá (Pullback) đặc thù riêng cho Spread khổng lồ của Bitcoin.

---

## 🤝 Bạn muốn xây dựng Bot/Tool tương tự?

> **Bạn cần tự động hóa một ý tưởng giao dịch? Khách hàng của bạn cần một EA độc quyền?**  
> 👉 Chúng tôi đã làm! ✅

Đừng lãng phí thời gian tự code và dập lỗi chia Margin hay kẹt thanh khoản. Giao trọng trách đó cho **Comarai Agency**. Chúng tôi sẽ lập trình chiến lược của bạn thành AI 24/7.
* Đặt lịch Demo & Tư vấn tại: [https://comarai.com](https://comarai.com)
* Email trực tiếp: [hungphamphunguyen@gmail.com](mailto:hungphamphunguyen@gmail.com)

**"Sức người là hữu hạn. Lãi suất kép là vô hạn. Hãy để Code làm việc thay bạn."** — *hungpixi*
