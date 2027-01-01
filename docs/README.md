# SMC Full Suite — Documentation

Smart Money Concepts (SMC) indicator suite. Tersedia dalam dua bentuk:

| Versi | File | Gunakan untuk |
|-------|------|---------------|
| TradingView | `indicators/smc_full_suite.pine` | Chart di TradingView (Pine Script v5) |
| Python | `python/smc.py` | Test offline / backtest / scanner |

Keduanya mengimplementasikan logic yang sama, jadi hasil Pine dan Python
sejalan.

## Komponen

### 1. Order Block (OB)
Candle terakhir yang bergerak **berlawanan** arah sebelum sebuah impulse
kuat.
- **Bullish OB** = candle bearish terakhir sebelum impulse bullish kuat.
- **Bearish OB** = candle bullish terakhir sebelum impulse bearish kuat.

Kekuatan impulse diukur dari rasio body candle (`OB Min Body Ratio`).

### 2. BOS / CHoCH
- **BOS (Break of Structure)** = close melewati swing high/low terakhir yang
  signifikan.
- **CHoCH (Change of Character)** = BOS yang **membalik** struktur pasar
  sebelumnya (dari naik jadi turun, atau sebaliknya).

### 3. FVG (Fair Value Gap)
Kesenjangan 3 candle.
- **Bullish FVG** = low candle tengah lebih tinggi dari low kedua tetangganya
  → ada gap di bawah.
- **Bearish FVG** = high candle tengah lebih rendah dari high kedua tetangganya
  → ada gap di atas.

### 4. Liquidity (Equal Highs / Equal Lows)
Dua swing high/low yang nilainya hampir sama (dalam `Liquidity Tolerance`)
membentuk *liquidity pool*.
- **EQH** = dua swing high yang selevel → liquidity di atas.
- **EQL** = dua swing low yang selevel → liquidity di bawah.

### 5. Premium / Discount
Posisi harga relatif terhadap level referensi.
- **Premium** = harga di atas level referensi.
- **Discount** = harga di bawah level referensi.

Level referensi bisa EMA (`Premium/Discount = EMA`) atau midpoint range
(`Premium/Discount = Range Midpoint`).

## Input Parameter

| Parameter | Default | Keterangan |
|-----------|---------|------------|
| Swing Length | 5 | Panjang swing untuk deteksi swing high/low |
| OB Min Body Ratio | 0.4 | Rasio body minimal untuk impulse OB |
| FVG Min Gap | 0.0 | Gap minimal FVG (dalam poin) |
| Liquidity Tolerance | 0.001 | Toleransi kesenjangan EQH/EQL |
| Liquidity Group Len | 3 | Jumlah swing untuk deteksi liquidity |
| Premium/Discount = EMA | true | Pakai EMA sebagai level PD |
| EMA / Range Length | 200 | Panjang EMA / range |

## Cara Pakai

### TradingView
1. Buka chart, klik `Pine Editor`.
2. Salin isi `indicators/smc_full_suite.pine`.
3. Paste, lalu `Add to Chart`.
4. Sesuaikan input di panel settings.
5. Untuk alert: buat alert baru, pilih indicator `SMC Full Suite`,
   gunakan kondisi `SMC Signal`.

### Python
```bash
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt

# pakai data sample
python python/smc.py --input examples/sample_ohlcv.csv

# pakai data demo acak
python python/smc.py --demo
```

Output ditulis ke `examples/smc_output.csv` dengan kolom boolean signal
per baris.

## Struktur Repo
```
indicators/
  smc_full_suite.pine   # TradingView indicator
python/
  smc.py                # Python reference + CLI
examples/
  sample_ohlcv.csv      # sample data input
  smc_output.csv        # output signal (generated)
docs/
  README.md             # dokumentasi ini
```
