//+------------------------------------------------------------------+
//| dom_mql5.mq5 - Depth of Market (DOM) [LuxAlgo] - MQL5 port       |
//|                                                                  |
//| This work is licensed under a Attribution-NonCommercial-ShareAlike|
//| 4.0 International (CC BY-NC-SA 4.0)                              |
//| https://creativecommons.org/licenses/by-nc-sa/4.0/               |
//| © LuxAlgo                                                         |
//|                                                                  |
//| Port of the TradingView Pine Script "Depth of Market (DOM)" to   |
//| MetaTrader 5. MQL5 has no table widget, so the DOM is rendered   |
//| as per-price-level labels drawn on the chart (profile blocks,    |
//| volume, inter/intra-level imbalance, depth, buy %, key levels).  |
//|                                                                  |
//| Components: Profile, Volume, Interlevel Imbalance, Depth,        |
//|             Intralevel Imbalance, Buy %, Key Levels, Time&Sales |
//+------------------------------------------------------------------+
#property copyright "LuxAlgo (CC BY-NC-SA 4.0) - MQL5 port"
#property link      "https://creativecommons.org/licenses/by-nc-sa/4.0/"
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

//------------------------------------------------------------------+
//| CONSTANTS & STRINGS
//------------------------------------------------------------------+
#define RED     C'F23645'
#define GREEN   C'089981'
#define BLACK   C'000000'
#define WHITE   C'FFFFFF'
#define BLUE    C'2941A4'
#define YELLOW  C'FFD100'
#define SILVER  C'C0C0C0'

#define PDS   "PDS"
#define PDH   "PDH"
#define PDL   "PDL"
#define PDM   "PDM"
#define PWS   "PWS"
#define PWH   "PWH"
#define PWL   "PWL"
#define PWM   "PWM"
#define OPEN_T "OPEN"
#define HOD   "HOD"
#define MOD_T "MOD"
#define LOD   "LOD"
#define ORH   "ORH"
#define ORL   "ORL"
#define IBH   "IBH"
#define IBL   "IBL"
#define VWAP_PLUS_3SD "+3SD"
#define VWAP_PLUS_2SD "+2SD"
#define VWAP_PLUS_1SD "+1SD"
#define VWAP_TAG      "WVAP"
#define VWAP_MINUS_1SD "-1SD"
#define VWAP_MINUS_2SD "-2SD"
#define VWAP_MINUS_3SD "-3SD"
#define POC_TAG       "POC"

#define DAY_SECONDS 86400
#define HOUR_SECONDS 3600

//------------------------------------------------------------------+
//| INPUTS
//------------------------------------------------------------------+
input string  inp_period          = "SESSIONS";   // Period: DAILY | SESSIONS
input string  inp_tickMode        = "AUTO";       // Mode: AUTO | MANUAL
input string  inp_manualMode      = "TICKS";      // Manual mode: TICKS | POINTS
input int     inp_size            = 30;           // Rows
input bool    inp_dom              = true;         // DOM
input bool    inp_realtimeOnly    = false;        // Realtime only
input double  inp_topPrice        = 0;            // Top Price (0 = dynamic)
input int     inp_maxIterations   = 10;           // Max updates (iteration reset)
input int     inp_profileSize     = 25;           // Profile/Depth size (max block length)

input bool    inp_profile         = true;         // Profile
input color   inp_profileColor    = C'FFFFFF';
input bool    inp_volume           = true;         // Volume
input bool    inp_interLevel       = true;         // Interlevel Imbalance

input bool    inp_depth            = true;         // Depth
input color   inp_depthDemandColor = C'089981';
input color   inp_depthSupplyColor = C'F23645';

input bool    inp_intraLevel       = true;         // Intralevel Imbalance
input bool    inp_buyingPressure   = true;         // Buy Percent
input int     inp_imbalanceThresh = 90;           // Imbalance Threshold %
input color   inp_imbalanceColor  = C'FFD100';
input int     inp_cryptoPrecision = 4;            // Crypto volume precision

input bool    inp_keyLevels       = true;         // Key Levels
input bool    inp_prevWeek        = true;         // Previous Week
input bool    inp_prevDay         = true;         // Previous Day
input bool    inp_rangeLevels     = true;         // Current Day/Session
input bool    inp_openRange       = true;         // Open Range
input bool    inp_initialBalance  = true;         // Initial Balance
input bool    inp_vwap            = true;         // VWAP
input bool    inp_poc             = true;         // POC

input bool    inp_timeAndSales    = true;         // Time & Sales
input double  inp_hoursOffset     = 0;            // Timezone offset (hours)
input double  inp_orderSize       = 0;            // Order size filter

//------------------------------------------------------------------+
//| DOM STATE (maps mirror the Pine UDT)
//------------------------------------------------------------------+
std::map<double, double> domTotalVolume;
std::map<double, double> domSellVolume;
std::map<double, double> domBuyVolume;
std::map<double, double> domCurrentSellVolume;
std::map<double, double> domCurrentBuyVolume;
std::map<double, double> domCurrentSellIter;
std::map<double, double> domCurrentBuyIter;
std::map<double, double> domInterLevel;
std::map<double, double> domIntraLevel;
std::map<double, string> domKeyLevels;

// time & sales storage
struct TimeAndSales
{
    datetime timeNow;
    double    price;
    double    size;
    color     colorNow;
};
vector<TimeAndSales> timeSales;

// DOM display state
double domTopLevel        = 0;
double domBottomLevel     = 0;
double parsedMintick      = 1.0;
bool   tickMode            = true;
bool   domExtremeLevel     = false;
bool   notExecutedOnPeriod = true;

// execution state
double currentPrice        = 0;
double lastPrice           = 0;
datetime tickBarTime       = 0;   // time of the bar currently accumulated via OnTick
datetime lastTradePriceTick = 0;
double  lastTradeVol        = 0;
double  lastTradePrice      = 0;

// period tracking
ulong  currentPeriodDay    = 0;
datetime periodStartTime   = 0;

// period accumulators (for key levels)
double periodOpen          = 0;
double periodHigh         = 0;
double periodLow          = 0;
double periodMiddle        = 0;
double orHigh             = 0;
double orLow              = 0;
double ibHigh             = 0;
double ibLow              = 0;
bool   hasPeriodData       = false;

// VWAP running accumulators
double vwapSumP            = 0;   // sum(price * vol)
double vwapSumV            = 0;   // sum(vol)
double vwapSumSq           = 0;   // sum(price^2 * vol)

// previous week/day levels
double prevWeekSettlement = 0;
double prevWeekHigh       = 0;
double prevWeekLow        = 0;
double prevWeekMid        = 0;
double prevDaySettlement  = 0;
double prevDayHigh        = 0;
double prevDayLow         = 0;
double prevDayMid         = 0;

// draw throttle
datetime lastDrawTime      = 0;

const int MAX_MAP_SIZE = 50000;

//------------------------------------------------------------------+
//| MAP HELPERS
//------------------------------------------------------------------+
double MapGetD(const std::map<double, double> &m, double key)
{
    std::map<double, double>::const_iterator it = m.find(key);
    if(it == m.end()) return 0.0;
    return it->second;
}

void MapPutD(std::map<double, double> &m, double key, double val)
{
    m[key] = val;
}

string MapGetS(const std::map<double, string> &m, double key)
{
    std::map<double, string>::const_iterator it = m.find(key);
    if(it == m.end()) return "";
    return it->second;
}

//------------------------------------------------------------------+
//| CLEAR & LIMIT
//------------------------------------------------------------------+
void ClearDom()
{
    domTotalVolume.clear();
    domSellVolume.clear();
    domBuyVolume.clear();
    domCurrentSellVolume.clear();
    domCurrentBuyVolume.clear();
    domCurrentSellIter.clear();
    domCurrentBuyIter.clear();
    domInterLevel.clear();
    domIntraLevel.clear();
    domKeyLevels.clear();
    timeSales.clear();
}

void CheckDomLimit()
{
    if(domTotalVolume.size() >= MAX_MAP_SIZE)
    {
        double key = domTotalVolume.begin()->first;
        domTotalVolume.erase(key);
        domSellVolume.erase(key);
        domBuyVolume.erase(key);
        domCurrentSellVolume.erase(key);
        domCurrentBuyVolume.erase(key);
        domCurrentSellIter.erase(key);
        domCurrentBuyIter.erase(key);
        domInterLevel.erase(key);
        domIntraLevel.erase(key);
        domKeyLevels.erase(key);
    }
}

void CheckMapLimit(std::map<double, double> &m)
{
    if(m.size() >= MAX_MAP_SIZE)
    {
        m.erase(m.begin()->first);
    }
}

//------------------------------------------------------------------+
//| ROUNDING
//------------------------------------------------------------------+
double RoundValue(double value)
{
    if(tickMode) return MathRoundToMintick(value);
    return MathRound(value);
}

double MathRoundToMintick(double value)
{
    double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
    if(point <= 0) point = 1.0;
    return MathRound(value / point) * point;
}

// MQL5 has no direct "is crypto" flag like Pine's syminfo.type.
// Detect crypto by common base-coin name prefixes (approximate).
bool IsCryptoSymbol()
{
    string name = StringUpper(SymbolInfoString(_Symbol, SYMBOL_NAME));
    string cryptos[] = {"BTC", "ETH", "BNB", "XRP", "ADA", "SOL", "DOGE",
                        "LTC", "DOT", "MATIC", "AVAX", "LINK", "XLM", "ATOM",
                        "UNI", "ETC", "TRX", "NEAR", "APT", "ARB", "OP", "FIL"};
    for(int i = 0; i < ArraySize(cryptos); i++)
        if(StringFind(name, cryptos[i]) == 0) return true;
    return false;
}

// global flag set once in OnInit
bool cryptoSymbol = false;

//------------------------------------------------------------------+
//| KEY LEVEL HELPERS
//------------------------------------------------------------------+
void AddKeyLevel(double level, const string &tag)
{
    string parsed = MapGetS(domKeyLevels, level);
    if(StringLen(parsed) > 0) parsed += " ";
    parsed += tag;
    domKeyLevels[level] = parsed;
}

// previous week high/low/close via CopyRates
bool GetPreviousWeekLevels(double &settlement, double &high, double &low)
{
    datetime now   = TimeCurrent();
    datetime start = now - 7 * DAY_SECONDS;
    MqlRates rates[];
    int cnt = CopyRates(_Symbol, _Period, start, now, rates);
    if(cnt == 0) return false;
    high = rates[0].high;
    low  = rates[0].low;
    for(int i = 0; i < cnt; i++)
    {
        if(rates[i].high > high) high = rates[i].high;
        if(rates[i].low  < low)  low  = rates[i].low;
    }
    settlement = rates[cnt - 1].close;
    return true;
}

bool GetPreviousDayLevels(double &settlement, double &high, double &low)
{
    datetime now   = TimeCurrent();
    datetime start = now - DAY_SECONDS;
    MqlRates rates[];
    int cnt = CopyRates(_Symbol, _Period, start, now, rates);
    if(cnt == 0) return false;
    high = rates[0].high;
    low  = rates[0].low;
    for(int i = 0; i < cnt; i++)
    {
        if(rates[i].high > high) high = rates[i].high;
        if(rates[i].low  < low)  low  = rates[i].low;
    }
    settlement = rates[cnt - 1].close;
    return true;
}

// VWAP bands from running accumulators (weighted std dev approximation)
void GetVWAPLevels(double &plus3, double &plus2, double &plus1,
                   double &vwap, double &minus1, double &minus2, double &minus3)
{
    if(vwapSumV <= 0)
    {
        vwap = currentPrice;
        plus1 = minus1 = currentPrice;
        plus2 = minus2 = currentPrice;
        plus3 = minus3 = currentPrice;
        return;
    }
    vwap      = vwapSumP / vwapSumV;
    double var = vwapSumSq / vwapSumV - vwap * vwap;
    double sd  = MathSqrt(MathMax(0.0, var));
    plus1  = vwap + sd;
    minus1 = vwap - sd;
    plus2  = vwap + 2.0 * sd;
    minus2 = vwap - 2.0 * sd;
    plus3  = vwap + 3.0 * sd;
    minus3 = vwap - 3.0 * sd;
}

double GetPOC()
{
    if(domTotalVolume.empty()) return 0.0;
    double maxV = -1.0;
    double pocKey = 0.0;
    for(std::map<double, double>::const_iterator it = domTotalVolume.begin();
        it != domTotalVolume.end(); it++)
    {
        if(it->second > maxV)
        {
            maxV  = it->second;
            pocKey = it->first;
        }
    }
    return pocKey;
}

//------------------------------------------------------------------+
//| PERIOD TRACKING
//------------------------------------------------------------------+
ulong GetPeriodDay(datetime t)
{
    return (ulong)(t / DAY_SECONDS);
}

bool CheckPeriod(datetime t)
{
    ulong day = GetPeriodDay(t);
    if(day != currentPeriodDay)
    {
        currentPeriodDay = day;
        periodStartTime  = t;
        periodOpen       = 0;
        periodHigh       = 0;
        periodLow        = 0;
        periodMiddle     = 0;
        orHigh           = 0;
        orLow            = 0;
        ibHigh           = 0;
        ibLow            = 0;
        hasPeriodData    = false;
        vwapSumP         = 0;
        vwapSumV         = 0;
        vwapSumSq        = 0;
        tickBarTime      = 0;
        ClearDom();
        GatherPreviousLevels();
        return true;
    }
    return false;
}

void GatherPreviousLevels()
{
    if(inp_prevWeek)
    {
        double s, h, l;
        if(GetPreviousWeekLevels(s, h, l))
        {
            prevWeekSettlement = RoundValue(s);
            prevWeekHigh       = RoundValue(h);
            prevWeekLow        = RoundValue(l);
            prevWeekMid        = RoundValue((h + l) / 2.0);
        }
    }
    if(inp_prevDay)
    {
        double s, h, l;
        if(GetPreviousDayLevels(s, h, l))
        {
            prevDaySettlement = RoundValue(s);
            prevDayHigh       = RoundValue(h);
            prevDayLow        = RoundValue(l);
            prevDayMid        = RoundValue((h + l) / 2.0);
        }
    }
}

//------------------------------------------------------------------+
//| PERIOD ACCUMULATORS (range, open range, initial balance, vwap)
//------------------------------------------------------------------+
void UpdatePeriodAccumulators(datetime t, double o, double h, double l, double c, double vol)
{
    if(!hasPeriodData)
    {
        hasPeriodData    = true;
        periodOpen       = o;
        periodHigh       = h;
        periodLow        = l;
        orHigh           = h;
        orLow            = l;
        ibHigh           = h;
        ibLow            = l;
        periodStartTime  = t;
    }
    else
    {
        if(h > periodHigh) periodHigh = h;
        if(l < periodLow)  periodLow  = l;
        if(h > orHigh)     orHigh    = h;   // open range keeps first-bar extent
        if(l < orLow)      orLow     = l;
    }
    periodMiddle = RoundValue((periodHigh + periodLow) / 2.0);

    // initial balance: high/low within first hour of period
    if(t < (periodStartTime + HOUR_SECONDS))
    {
        if(h > ibHigh) ibHigh = h;
        if(l < ibLow)  ibLow  = l;
    }

    // VWAP running stats using typical price
    double tp = (h + l + c) / 3.0;
    double v  = vol;
    vwapSumP  += tp * v;
    vwapSumV  += v;
    vwapSumSq += tp * tp * v;
}

//------------------------------------------------------------------+
//| INTER / INTRA LEVEL IMBALANCE
//------------------------------------------------------------------+
void GetInterLevelImbalance(double level)
{
    double above = MathAbs(MapGetD(domTotalVolume, level) -
                           MapGetD(domTotalVolume, level + parsedMintick));
    CheckMapLimit(domInterLevel);
    domInterLevel[level] = above;

    double below = MathAbs(MapGetD(domTotalVolume, level - parsedMintick) -
                           MapGetD(domTotalVolume, level));
    CheckMapLimit(domInterLevel);
    domInterLevel[level - parsedMintick] = below;
}

void GetIntraLevelImbalance(double level)
{
    double imb = MapGetD(domBuyVolume, level) - MapGetD(domSellVolume, level);
    domIntraLevel[level] = imb;
}

//------------------------------------------------------------------+
//| HISTORICAL BAR DISTRIBUTION (mirrors gatherHistoricalData)
//------------------------------------------------------------------+
void GatherHistoricalBar(double high, double low, double open, double close, double vol, double tickVol)
{
    double size = (high - low) / parsedMintick + 1.0;
    if(size <= 0) size = 1.0;
    bool   bull = close >= open;
    double volPerLevel = cryptoSymbol ? (vol / size) : ((double)((long)vol / (long)size));

    std::map<double, double> &volumeMap = bull ? domBuyVolume : domSellVolume;

    double pHigh = RoundValue(high);
    double pLow  = RoundValue(low);
    double step  = RoundValue(parsedMintick);

    for(double price = pHigh; price >= pLow; price -= step)
    {
        double lvl = RoundValue(price);
        CheckDomLimit();
        MapPutD(domTotalVolume, lvl, MapGetD(domTotalVolume, lvl) + volPerLevel);
        MapPutD(volumeMap, lvl, MapGetD(volumeMap, lvl) + volPerLevel);

        if(inp_interLevel)   GetInterLevelImbalance(lvl);
        if(inp_intraLevel)   GetIntraLevelImbalance(lvl);
    }
}

//------------------------------------------------------------------+
//| REALTIME TICK DISTRIBUTION (mirrors gatherRealTimeData)
//------------------------------------------------------------------+
void GatherRealTimeTick(double tradePrice, double tradeVol)
{
    double delta = tradeVol - lastTradeVol;
    if(delta <= 0) return;

    double direction = 0.0;
    if(tradePrice != lastTradePrice) direction = MathSign(tradePrice - lastTradePrice);

    if(inp_dom)
    {
        CheckDomLimit();
        std::map<double, double> &volumeMap         = (direction < 0) ? domSellVolume  : domBuyVolume;
        std::map<double, double> &currentVolumeMap  = (direction < 0) ? domCurrentSellVolume : domCurrentBuyVolume;
        std::map<double, double> &currentIterMap    = (direction < 0) ? domCurrentSellIter  : domCurrentBuyIter;

        double curPrice = RoundValue(tradePrice);

        MapPutD(volumeMap, curPrice, MapGetD(volumeMap, curPrice) + delta);
        MapPutD(domTotalVolume, curPrice, MapGetD(domTotalVolume, curPrice) + delta);

        double curIter = MapGetD(currentIterMap, curPrice);
        double curVol  = (curIter <= inp_maxIterations) ? MapGetD(currentVolumeMap, curPrice) : 0.0;
        double baseIter = (curIter <= inp_maxIterations) ? curIter : 0.0;
        MapPutD(currentVolumeMap, curPrice, curVol + delta);
        MapPutD(currentIterMap, curPrice, baseIter + 1.0);

        if(inp_interLevel)   GetInterLevelImbalance(curPrice);
        if(inp_intraLevel)   GetIntraLevelImbalance(curPrice);
    }

    if(inp_timeAndSales && delta >= inp_orderSize)
    {
        if(timeSales.size() >= (size_t)inp_size) timeSales.erase(timeSales.begin());
        TimeAndSales tas;
        tas.timeNow  = TimeCurrent() + (datetime)(inp_hoursOffset * HOUR_SECONDS);
        tas.price    = tradePrice;
        tas.size     = delta;
        tas.colorNow = (direction < 0) ? RED : GREEN;
        timeSales.insert(timeSales.begin(), tas);
    }

    // VWAP realtime accumulation
    vwapSumP  += tradePrice * delta;
    vwapSumV  += delta;
    vwapSumSq += tradePrice * tradePrice * delta;

    lastTradeVol    = tradeVol;
    lastTradePrice  = tradePrice;
}

//------------------------------------------------------------------+
//| DRAWING - PROFILE STRING & FORMATTING
//------------------------------------------------------------------+
string BuildProfile(double vol, double maxVol)
{
    if(maxVol <= 0.0) return "";
    int count = (int)MathRound(MathMax(1.0, vol * inp_profileSize / maxVol));
    if(count > inp_profileSize) count = inp_profileSize;
    string blocks = "";
    for(int i = 0; i < count; i++) blocks += "█";
    return blocks;
}

string FormatVol(double v)
{
    if(v == 0.0) return "";
    if(cryptoSymbol) return StringFormat("%." + IntegerToString(inp_cryptoPrecision) + "f", v);
    return StringFormat("%.0f", v);
}

string FormatPrice(double p)
{
    int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
    if(digits < 0) digits = 1;
    return StringFormat("%." + IntegerToString(digits) + "f", p);
}

double GetPercentile(double &arr, double pct)
{
    int size = ArraySize(arr);
    if(size == 0) return 0.0;
    ArraySort(arr, 0, 0, WHOLE_ARRAY);
    int rank = (int)MathCeil(pct / 100.0 * size);
    if(rank < 1) rank = 1;
    if(rank > size) rank = size;
    return arr[rank - 1];
}

double MapMax(const std::map<double, double> &m)
{
    double maxV = 0.0;
    for(std::map<double, double>::const_iterator it = m.begin(); it != m.end(); it++)
        if(it->second > maxV) maxV = it->second;
    return maxV;
}

void CollectMapValues(const std::map<double, double> &m, double &arr)
{
    int n = (int)m.size();
    if(n == 0) { ArrayResize(arr, 0); return; }
    ArrayResize(arr, n);
    int i = 0;
    for(std::map<double, double>::const_iterator it = m.begin(); it != m.end(); it++)
        arr[i++] = it->second;
}

//------------------------------------------------------------------+
//| DOM BOUNDS
//------------------------------------------------------------------+
void SetupDOMBounds(double price)
{
    if(inp_topPrice != 0)
    {
        domTopLevel    = RoundValue(inp_topPrice);
    }
    else
    {
        domTopLevel    = price + (inp_size / 2) * parsedMintick;
    }
    domBottomLevel = domTopLevel - inp_size * parsedMintick + parsedMintick;
}

//------------------------------------------------------------------+
//| DRAWING - OBJECTS
//------------------------------------------------------------------+
void DeleteDomObjects()
{
    string names[];
    int total = ObjectFindAll(_ChartID, names);
    for(int i = 0; i < total; i++)
        if(StringFind(names[i], "DOM_") == 0)
            ObjectDelete(_ChartID, names[i]);
}

string DomLabelName(int row)
{
    return "DOM_LBL_" + IntegerToString(row);
}

void CreateDomLabels()
{
    DeleteDomObjects();
    for(int row = 1; row <= inp_size; row++)
    {
        double y = domTopLevel - (row - 1) * parsedMintick;
        string name = DomLabelName(row);
        ObjectCreate(_ChartID, name, OBJ_LABEL, 0, y, 10.0);
        ObjectSetInteger(_ChartID, name, P_BORDER_TYPE, BORDER_NONE);
        ObjectSetString(_ChartID, name, P_TEXT, "");
    }
}

void UpdateDomLabels()
{
    if(domTotalVolume.empty())
    {
        for(int row = 1; row <= inp_size; row++)
        {
            string name = DomLabelName(row);
            if(ObjectFind(_ChartID, name) >= 0)
                ObjectSetString(_ChartID, name, P_TEXT, "");
        }
        return;
    }

    double maxVol = MapMax(domTotalVolume);

    // inter-level imbalance percentile
    double ilArr[];
    CollectMapValues(domInterLevel, ilArr);
    double ilPct = GetPercentile(ilArr, inp_imbalanceThresh);

    // intra-level imbalance percentiles
    double ilArr2[];
    CollectMapValues(domIntraLevel, ilArr2);
    double ilPos = GetPercentile(ilArr2, inp_imbalanceThresh);
    double ilNeg = GetPercentile(ilArr2, 100.0 - inp_imbalanceThresh);

    double step = parsedMintick;
    for(int row = 1; row <= inp_size; row++)
    {
        double level = RoundValue(domTopLevel - (row - 1) * step);
        string name = DomLabelName(row);
        if(ObjectFind(_ChartID, name) < 0) continue;

        string text = "";
        color  bg   = BLACK;
        color  fg   = WHITE;

        if(inp_dom)
        {
            // profile
            string prof = inp_profile ? BuildProfile(MapGetD(domTotalVolume, level), maxVol) : "";

            // price
            string priceStr = FormatPrice(level);

            // current price highlight
            if(level == currentPrice)
            {
                double dir = (currentPrice > lastPrice) ? 1.0 : (currentPrice < lastPrice) ? -1.0 : 0.0;
                bg = (dir < 0) ? RED : GREEN;
            }

            text = prof + " " + priceStr;

            if(inp_volume)
                text += " " + FormatVol(MapGetD(domTotalVolume, level));

            if(inp_interLevel)
            {
                double il = MapGetD(domInterLevel, level);
                if(il > ilPct && ilPct > 0) bg = inp_imbalanceColor;
                text += " " + FormatVol(il);
            }

            if(inp_intraLevel)
            {
                double il = MapGetD(domIntraLevel, level);
                bool beyond = false;
                if(il > 0.0)      beyond = il > ilPos;
                else if(il < 0.0) beyond = il < ilNeg;
                if(beyond) bg = inp_imbalanceColor;
                text += " " + FormatVol(il);
            }

            if(inp_buyingPressure)
            {
                double tv = MapGetD(domTotalVolume, level);
                if(tv > 0)
                {
                    double bp = MathRound(MapGetD(domBuyVolume, level) * 100.0 / tv);
                    text += " " + IntegerToString((int)bp) + "%";
                }
            }

            // key levels
            if(inp_keyLevels)
            {
                string key = MapGetS(domKeyLevels, level);
                if(StringLen(key) > 0) text += " " + key;
            }
        }

        ObjectSetString(_ChartID, name, P_TEXT, text);
        ObjectSetInteger(_ChartID, name, P_COLOR, fg);
        ObjectSetInteger(_ChartID, name, P_BGCOLOR, bg);
    }

    // key level horizontal lines within range
    if(inp_keyLevels)
    {
        for(std::map<double, string>::const_iterator it = domKeyLevels.begin();
            it != domKeyLevels.end(); it++)
        {
            double lvl = it->first;
            if(lvl < domBottomLevel || lvl > domTopLevel) continue;
            string name = "DOM_KL_" + DoubleToString(lvl, 0);
            if(ObjectFind(_ChartID, name) < 0)
            {
                ObjectCreate(_ChartID, name, OBJ_HLINE, 0, lvl, 0);
                ObjectSetInteger(_ChartID, name, P_BORDER_TYPE, BORDER_UP);
                ObjectSetInteger(_ChartID, name, P_COLOR, YELLOW);
            }
        }
    }

    // current price line
    if(currentPrice > 0)
    {
        string name = "DOM_CP";
        if(ObjectFind(_ChartID, name) < 0)
            ObjectCreate(_ChartID, name, OBJ_HLINE, 0, currentPrice, 0);
        ObjectSetInteger(_ChartID, name, P_BORDER_TYPE, BORDER_UP);
        ObjectSetInteger(_ChartID, name, P_COLOR, WHITE);
    }

    ChartRedraw(_ChartID);
}

void RedrawDom()
{
    // throttle to ~10fps to avoid heavy object churn per tick
    if(TimeCurrent() - lastDrawTime < 0.1) return;
    lastDrawTime = TimeCurrent();

    // shift DOM bounds if price escapes the range (dynamic mode)
    if(inp_dom && inp_topPrice == 0 &&
       (currentPrice > domTopLevel || currentPrice < domBottomLevel))
    {
        domExtremeLevel = true;
        SetupDOMBounds(currentPrice);
        CreateDomLabels();
    }
    else
    {
        domExtremeLevel = false;
    }

    UpdateDomLabels();
}

//------------------------------------------------------------------+
//| TICK MODE (AUTO)
//------------------------------------------------------------------+
bool EnableTickMode()
{
    double point    = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
    if(point <= 0) point = 1.0;
    double atr      = iATR(_Symbol, 0, 10, 0);
    double ticks    = atr / point + 1.0;
    return ticks <= 5000.0;
}

void SetupTickMode()
{
    if(inp_tickMode == "AUTO")
        tickMode = EnableTickMode();
    else
        tickMode = (inp_manualMode == "TICKS");
    parsedMintick = tickMode ? SymbolInfoDouble(_Symbol, SYMBOL_POINT) : 1.0;
    if(parsedMintick <= 0) parsedMintick = 1.0;
}

//------------------------------------------------------------------+
//| INITIALIZATION / DEINITIALIZATION
//------------------------------------------------------------------+
int OnInit()
{
    cryptoSymbol  = IsCryptoSymbol();
    SetupTickMode();
    SetupDOMBounds(SymbolInfoDouble(_Symbol, SYMBOL_LAST_PRICE));
    CreateDomLabels();
    return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
    DeleteDomObjects();
}

//------------------------------------------------------------------+
//| CALCULATE (history + newly closed bars)
//------------------------------------------------------------------+
int OnCalculate(int rates_total, int prev_calculated,
                const datetime &time[], const double &open[],
                const double &high[], const double &low[],
                const double &close[], const long &tick_volume[],
                const long &volume[], const int &spread[])
{
    if(rates_total <= 1) return 0;

    int start = (prev_calculated > 0) ? prev_calculated : 0;

    // check period on the forming bar (last)
    CheckPeriod(time[rates_total - 1]);

    // process closed bars [start .. rates_total-2]
    for(int i = start; i <= rates_total - 2; i++)
    {
        datetime t = time[i];

        // period state is always tracked (needed for accumulators + key levels)
        CheckPeriod(t);

        if(inp_dom)
        {
            // skip the bar accumulated via OnTick (avoid double count)
            if(t == tickBarTime) continue;

            if(!inp_realtimeOnly)
                GatherHistoricalBar(high[i], low[i], open[i], close[i],
                                    (double)volume[i], (double)tick_volume[i]);
        }

        // period accumulators (range, open range, IB, vwap) - all bars
        if(inp_keyLevels)
        {
            double vol = (double)(tick_volume[i] > 0 ? tick_volume[i] : volume[i]);
            UpdatePeriodAccumulators(t, open[i], high[i], low[i], close[i], vol);
        }
    }

    // first call: establish DOM bounds from last price
    if(prev_calculated == 0)
    {
        currentPrice = close[rates_total - 1];
        SetupDOMBounds(currentPrice);
        CreateDomLabels();
    }

    return rates_total;
}

//------------------------------------------------------------------+
//| TICK (realtime)
//------------------------------------------------------------------+
void OnTick()
{
    if(!inp_dom && !inp_timeAndSales && !inp_keyLevels)
        return;

    double tradePrice = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_PRICE);
    double tradeVol   = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_VOLUME);

    if(tradePrice == 0.0) tradePrice = SymbolInfoDouble(_Symbol, SYMBOL_LAST_PRICE);

    // detect new bar -> update period accumulators from bar close via OnCalculate
    // (OnCalculate already handles closed bars; here we just track current bar time)
    datetime barTime = (datetime)iTime(_Symbol, _Period, 0);
    if(barTime != tickBarTime && barTime > 0)
    {
        tickBarTime = barTime;
    }

    if(inp_dom)
    {
        CheckPeriod(barTime);

        // shift current price & bounds
        lastPrice   = currentPrice;
        currentPrice = tickMode ? tradePrice : MathRound(tradePrice);

        if(inp_realtimeOnly)
        {
            GatherRealTimeTick(tradePrice, tradeVol);
        }
    }

    // time & sales can run independently
    if(inp_timeAndSales && !inp_dom)
    {
        GatherRealTimeTick(tradePrice, tradeVol);
    }

    RedrawDom();
}
//+------------------------------------------------------------------+
//| EOF
//+------------------------------------------------------------------+
