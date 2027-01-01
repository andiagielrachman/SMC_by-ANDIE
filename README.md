# SMC_by-ANDIE

Smart Money Concepts (SMC) indicator suite — **Order Block, BOS/CHoCH, FVG,
Liquidity, Premium/Discount**.

Dibuat sebagai project indicator baru dari nol. Tersedia dalam dua versi
yang menggunakan logic yang sama:

- **TradingView (Pine Script v5)** — untuk chart langsung di TradingView.
- **Python reference** — untuk test offline / backtest / scanner.

## Komponen

**SMC Full Suite** (TradingView + Python):
- **Order Block** — Candle terakhir berlawanan arah sebelum impulse kuat
- **BOS / CHoCH** — Break of Structure & Change of Character
- **FVG** — Fair Value Gap (3-candle imbalance)
- **Liquidity** — Equal Highs / Equal Lows (liquidity pool)
- **Premium / Discount** — Posisi harga vs level referensi

**Depth of Market (DOM)** — port MQL5 dari LuxAlgo (CC BY-NC-SA 4.0):
- **Profile** — Histogram volume per level
- **Volume** — Total volume per price level
- **Interlevel Imbalance** — Delta volume antar level
- **Depth** — Cumulative supply/demand
- **Intralevel Imbalance** — Delta buy vs sell per level
- **Buy Percent** — Persentase buy volume
- **Key Levels** — Previous Week/Day, Range, Open Range, Initial Balance, VWAP, POC
- **Time & Sales** — Panel trade tick

## Struktur

```
indicators/
  smc_full_suite.pine   # SMC TradingView indicator
  dom_mql5.mq5          # DOM (LuxAlgo port) for MetaTrader 5
python/
  smc.py                # SMC Python reference + CLI
examples/
  sample_ohlcv.csv      # sample data input
docs/
  README.md             # dokumentasi lengkap
requirements.txt
```

## Quick Start

### SMC — TradingView
Salin `indicators/smc_full_suite.pine` ke Pine Editor, `Add to Chart`.

### SMC — Python
```bash
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
python python/smc.py --input examples/sample_ohlcv.csv
```

### DOM — MetaTrader 5
1. Buka MetaTrader 5, buka **File → Manage Components → Import**.
2. Pilih file `indicators/dom_mql5.mq5`, lalu kompilasi.
3. Buka **Navigator → Indicators**, cari `Depth of Market (DOM) [LuxAlgo]`,
   drag ke chart.
4. Sesuaikan input di panel settings (Period, Rows, tick mode, dll).

> Catatan: MQL5 tidak punya widget table seperti Pine Script, jadi tampilan
> DOM ditampilkan sebagai label per level harga di chart (profile block +
> volume + imbalance + key levels) dengan color-coding. Logic datanya
> (DOM maps, imbalance, depth, key levels) port 1:1 dari versi Pine.

Lihat `docs/README.md` untuk penjelasan detail setiap komponen dan parameter.
