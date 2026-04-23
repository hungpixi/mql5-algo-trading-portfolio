# 🚀 MQL5 Quantitative & Algo Trading Portfolio
**Author:** Phạm Phú Nguyễn Hưng (`hungpixi`)  
**Email:** [hungphamphunguyen@gmail.com](mailto:hungphamphunguyen@gmail.com)

Welcome to my **MQL5 Algo Trading Portfolio**—a comprehensive collection of 40+ Expert Advisors (EAs), custom indicators, and quantitative tools developed to maximize automated profitability and enforce strict risk management natively on MetaTrader 5.

---

## 🎯 Engineering & Trading Philosophy
Rather than relying on primitive, lagging indicators (e.g., built-in EMAs or RSIs), my systems are engineered around two core principles:

1. **Zero-Lag Market Structure:** Algorithms that dynamically parse raw price action, swing structures, and liquidity pools based on Smart Money Concepts (SMC) and ICT frameworks.
2. **Dynamic Risk Control:** Autonomous risk management systems that process "dynamic averaging" instead of passive grids, enabling the algorithms to actively limit exposure during sudden drawdowns and strictly respect Prop Firm limits.

---

## 📂 Portfolio Highlights

### 1. 🌟 The SMC & ICT Collection (Institution-Grade Logic)
Systems built on decoding institutional order flow and liquidity dynamics.
- **`ICT_SystemEA_v2 / v3`**: Automated execution based on validated Order Blocks and structural trend alignment.
- **`ICT_SSL_PremiumDiscount`**: Hunts for Sell-Side Liquidity (SSL) strictly within algorithmic "Discount" zones to build safe entry models.
- **`BTC_SMC_RL`**: A hybrid architecture bridging Python Reinforcement Learning (PPO) with MT5 execution specifically optimized for Crypto (BTC) volatility characteristics.

### 2. ⚔️ High-Frequency & Prop-Firm Grinders (The IchiDCA Family)
Architectures built aggressively for high-probability averaging while surviving strict Prop Firm drawdown rules.
- **`IchiDCA_Simple / V3`**: Ichimoku Kinko Hyo cloud traversal combined with a dynamic margin injection system logic.
- **`IchiDCA_CCBSN`**: High-frequency lot grinding. Features Python Machine Learning integration (`_ML_`) to predict standard deviation expansions.
- **`IchiDCA_CCBSN_PropFirm`**: Hard-forked for Top-Tier Prop Firm evaluations. Enforces strict daily drawdowns (e.g., 5%) with hard StopOut loops to prevent account violations.

### 3. ⚙️ Semi-Auto Dashboards & GUI Execution
Custom on-chart UI dashboards that grant manual traders access to AI-managed execution pipelines.
- **`ManualDCABot`**: An interactive on-chart graphical panel. Traders issue manual Buy/Sell commands, while the EA asynchronously handles multi-tier averaging, trailing stops, and remote drawdown management.
- **`BanDon_VIP`**: Specialized systematic grid-unloading scripts designed to strategically break down and exit deeply underwater "dead" positions.
- **`SemiAuto_IchiDCA`**: Ichimoku-guided semi-autonomy executed entirely via the dashboard UI elements.

### 4. 💰 Specialized Assets & Indicators
- **`GOLD SCALPER by Zer (v1.0 & v2)`**: Asian-session scalping logic dialed in for XAUUSD's specific micro-volatility during illiquid hours.
- **`WaveCatcher_EA`**: Algorithm that detects multi-timeframe volume exhaustion points to catch trend reversals.
- **`BTC_Pullback_EA`**: Tailored specifically to exploit the massive spreads and flash pullbacks inherent in crypto data feeds.

---

## 🛠 Advanced System Capabilities
Beyond standalone `.mq5` files, my core competency lies in bridging the gap between Data Science, systems automation, and MetaTrader:
- **Headless Pipeline Optimization:** (`ex5-backtest`) Using PowerShell and CLI configurations to run massive parallel backtests, compiling without GUI, and ranking 70+ EAs autonomously.
- **Binary Reverse Engineering:** (`hcc-reader`) Python tools built from scratch to parse raw MT5 `.hcc/.hc` binary tick files directly into NumPy arrays for machine learning ingestion.
- **Machine Learning Integration:** Linking external ML models (`XGBoost`, `DeepSeek`) into algorithmic wrappers, piping Webhooks/Sockets straight to MT5 for sub-second execution.

---
*"Human execution is bounded by emotion and stamina. Scalable leverage is written in code."*
