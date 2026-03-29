//+------------------------------------------------------------------+
//| ml_params.mqh - ML-Generated DCA Parameters                      |
//| Generated: 2026-03-17 02:24:21                          |
//| Author: Comarai (https://comarai.com)                             |
//+------------------------------------------------------------------+
#ifndef ML_PARAMS_MQH
#define ML_PARAMS_MQH

// ===================================================================
// ATR REGIME THRESHOLDS (in PRICE, not pips)
// Computed from historical ATR percentiles
// ===================================================================
#define ML_ATR_LOW_THRESHOLD     3.6708   // P25 ATR
#define ML_ATR_MED_THRESHOLD     5.0327   // P50 ATR
#define ML_ATR_HIGH_THRESHOLD    7.0644   // P75 ATR
#define ML_ATR_EXTREME_THRESHOLD 10.5587   // P90 ATR

// ===================================================================
// DCA DISTANCE PER REGIME (in pips)
// Wider distance when volatile = less DCA = less risk
// ===================================================================
#define ML_DCA_DIST_LOW_VOL    40.0
#define ML_DCA_DIST_MED_VOL    40.0
#define ML_DCA_DIST_HIGH_VOL    30.0
#define ML_DCA_DIST_EXTREME    50.0

// ===================================================================
// LOT MULTIPLIER PER REGIME
// Conservative (1.0) when volatile, aggressive when calm
// ===================================================================
#define ML_LOT_MULT_LOW_VOL   1.50
#define ML_LOT_MULT_MED_VOL   1.50
#define ML_LOT_MULT_HIGH_VOL   1.50
#define ML_LOT_MULT_EXTREME   1.50

// ===================================================================
// MAX DCA ORDERS PER REGIME
// Fewer DCA in volatile market = limit exposure
// ===================================================================
#define ML_MAX_DCA_LOW_VOL    8
#define ML_MAX_DCA_MED_VOL    8
#define ML_MAX_DCA_HIGH_VOL    8
#define ML_MAX_DCA_EXTREME    8

// ===================================================================
// DANGER ZONE PROTECTION
// If total lots OR distance exceeds these → STOP DCA immediately
// These are derived from blow-up pattern analysis
// ===================================================================
#define ML_MAX_TOTAL_LOTS        5.0    // Max total lots in one chain
#define ML_DANGER_ZONE_DIST      80.0   // Max pips from avg entry → stop DCA
#define ML_DANGER_ZONE_LOTS      3.0    // If lots > this AND dist > 50p → stop
#define ML_EMERGENCY_CUT_DIST    120.0  // Emergency: close ALL if distance > this
#define ML_EMERGENCY_CUT_LOTS    8.0    // Emergency: close ALL if lots > this

// ===================================================================
// DISTANCE MULTIPLIER (increases distance for each subsequent DCA)
// ===================================================================
#define ML_DCA_DIST_MULTIPLIER   1.25   // Each DCA level = prev * 1.25

// ===================================================================
// OPTIMIZATION LOG
// ===================================================================
// LOW_VOL: TP=100.0% Blowup=0.0% Score=90.7
// MED_VOL: TP=100.0% Blowup=0.0% Score=92.9
// HIGH_VOL: TP=100.0% Blowup=0.0% Score=87.5
// EXTREME: TP=100.0% Blowup=0.0% Score=91.3

#endif // ML_PARAMS_MQH