"""
SMC Full Suite - Python reference implementation.

Mirrors indicators/smc_full_suite.pine so you can test the logic offline
on OHLCV data without TradingView.

Components implemented:
  - Order Block (bull/bear)
  - BOS / CHoCH
  - FVG (Fair Value Gap)
  - Liquidity (Equal Highs / Equal Lows)
  - Premium / Discount

Run:
    python python/smc.py --input examples/sample_ohlcv.csv
    python python/smc.py --demo          # generate a synthetic demo dataset
"""
from __future__ import annotations

import argparse
import os

import numpy as np
import pandas as pd


# ---------------------------------------------------------------------------
# Parameters (match the Pine Script inputs)
# ---------------------------------------------------------------------------
class Params:
    def __init__(
        self,
        swing_len: int = 5,
        ob_min_body: float = 0.4,
        fvg_thresh: float = 0.0,
        liq_tol: float = 0.001,
        liq_len: int = 3,
        pd_use_ema: bool = True,
        pd_len: int = 200,
        pd_range: bool = False,
    ):
        self.swing_len = swing_len
        self.ob_min_body = ob_min_body
        self.fvg_thresh = fvg_thresh
        self.liq_tol = liq_tol
        self.liq_len = liq_len
        self.pd_use_ema = pd_use_ema
        self.pd_len = pd_len
        self.pd_range = pd_range


# ---------------------------------------------------------------------------
# Component 1: Order Block
# Bullish OB = last bearish candle before a strong bullish impulse.
# Bearish OB = last bullish candle before a strong bearish impulse.
# ---------------------------------------------------------------------------
def order_blocks(df: pd.DataFrame, p: Params) -> pd.DataFrame:
    out = df.copy()
    out["bull_ob"] = False
    out["bear_ob"] = False
    rng = (df["high"] - df["low"]).replace(0, np.nan)
    body = (df["close"] - df["open"]).abs() / rng

    bull_impulse = (df["close"] > df["open"]) & (body >= p.ob_min_body)
    bear_impulse = (df["close"] < df["open"]) & (body >= p.ob_min_body)
    prior_bear = df["open"].shift(1) > df["close"].shift(1)
    prior_bull = df["open"].shift(1) < df["close"].shift(1)

    out["bull_ob"] = (bull_impulse & prior_bear).fillna(False)
    out["bear_ob"] = (bear_impulse & prior_bull).fillna(False)
    return out


# ---------------------------------------------------------------------------
# Component 2: FVG
# Bullish FVG: middle candle low is above both neighbours -> gap below.
# Bearish FVG: middle candle high is below both neighbours -> gap above.
# ---------------------------------------------------------------------------
def fair_value_gaps(df: pd.DataFrame, p: Params) -> pd.DataFrame:
    out = df.copy()
    out["fvg_bull"] = False
    out["fvg_bear"] = False

    low = df["low"]
    high = df["high"]

    fvg_bull = (low.shift(1) > low) & (low.shift(1) > low.shift(2))
    gap_bull = low.shift(1) - np.minimum(low, low.shift(2))
    out["fvg_bull"] = (fvg_bull & (gap_bull > p.fvg_thresh)).fillna(False)

    fvg_bear = (high.shift(1) < high) & (high.shift(1) < high.shift(2))
    gap_bear = np.maximum(high, high.shift(2)) - high.shift(1)
    out["fvg_bear"] = (fvg_bear & (gap_bear > p.fvg_thresh)).fillna(False)
    return out


# ---------------------------------------------------------------------------
# Component 3: BOS / CHoCH
# BOS: close breaks the last significant swing high/low.
# CHoCH: the break that reverses the prior market structure.
# ---------------------------------------------------------------------------
def bos_choch(df: pd.DataFrame, p: Params) -> pd.DataFrame:
    out = df.copy()
    out["bos_bull"] = False
    out["bos_bear"] = False
    out["choch"] = False

    sh = (
        df["high"].shift(p.swing_len)
        > df["high"].shift(p.swing_len - 1)
    ) & (
        df["high"].shift(p.swing_len)
        > df["high"].shift(p.swing_len + 1)
    )
    sl = (
        df["low"].shift(p.swing_len)
        < df["low"].shift(p.swing_len - 1)
    ) & (
        df["low"].shift(p.swing_len)
        < df["low"].shift(p.swing_len + 1)
    )

    last_sh = np.full(len(df), np.nan)
    last_sl = np.full(len(df), np.nan)
    structure = 0
    sh_val = np.nan
    sl_val = np.nan

    for i in range(len(df)):
        # update reference swing levels
        if sh.iloc[i]:
            sh_val = df["high"].iloc[i - p.swing_len]
        if sl.iloc[i]:
            sl_val = df["low"].iloc[i - p.swing_len]
        last_sh[i] = sh_val
        last_sl[i] = sl_val

        close = df["close"].iloc[i]
        bos_b = not np.isnan(sh_val) and close > sh_val
        bos_s = not np.isnan(sl_val) and close < sl_val

        if bos_b:
            out.loc[df.index[i], "bos_bull"] = True
            if structure == -1:
                out.loc[df.index[i], "choch"] = True
            structure = 1
        if bos_s:
            out.loc[df.index[i], "bos_bear"] = True
            if structure == 1:
                out.loc[df.index[i], "choch"] = True
            structure = -1

    return out


# ---------------------------------------------------------------------------
# Component 4: Liquidity (Equal Highs / Equal Lows)
# ---------------------------------------------------------------------------
def liquidity(df: pd.DataFrame, p: Params) -> pd.DataFrame:
    out = df.copy()
    out["eqh"] = False
    out["eql"] = False

    sh = (
        df["high"].shift(p.swing_len)
        > df["high"].shift(p.swing_len - 1)
    ) & (
        df["high"].shift(p.swing_len)
        > df["high"].shift(p.swing_len + 1)
    )
    sl = (
        df["low"].shift(p.swing_len)
        < df["low"].shift(p.swing_len - 1)
    ) & (
        df["low"].shift(p.swing_len)
        < df["low"].shift(p.swing_len + 1)
    )

    sh_vals: list[float] = []
    sl_vals: list[float] = []

    for i in range(len(df)):
        if sh.iloc[i]:
            sh_vals.append(df["high"].iloc[i - p.swing_len])
        if sl.iloc[i]:
            sl_vals.append(df["low"].iloc[i - p.swing_len])

        if len(sh_vals) >= 2 and abs(sh_vals[-1] - sh_vals[-2]) <= p.liq_tol:
            out.loc[df.index[i], "eqh"] = True
        if len(sl_vals) >= 2 and abs(sl_vals[-1] - sl_vals[-2]) <= p.liq_tol:
            out.loc[df.index[i], "eql"] = True

    return out


# ---------------------------------------------------------------------------
# Component 5: Premium / Discount
# ---------------------------------------------------------------------------
def premium_discount(df: pd.DataFrame, p: Params) -> pd.DataFrame:
    out = df.copy()
    if p.pd_use_ema and not p.pd_range:
        level = df["close"].ewm(span=p.pd_len, adjust=False).mean()
    else:
        rng_high = df["high"].rolling(p.pd_len).max()
        rng_low = df["low"].rolling(p.pd_len).min()
        level = (rng_high + rng_low) / 2
    out["pd_level"] = level
    out["premium"] = df["close"] > level
    out["discount"] = df["close"] < level
    return out


# ---------------------------------------------------------------------------
# Pipeline
# ---------------------------------------------------------------------------
def run(df: pd.DataFrame, p: Params | None = None) -> pd.DataFrame:
    p = p or Params()
    out = order_blocks(df, p)
    out = fair_value_gaps(out, p)
    out = bos_choch(out, p)
    out = liquidity(out, p)
    out = premium_discount(out, p)
    return out


def summary(df: pd.DataFrame) -> str:
    sig_cols = [
        "bull_ob", "bear_ob", "fvg_bull", "fvg_bear",
        "bos_bull", "bos_bear", "choch", "eqh", "eql",
    ]
    lines = ["SMC signal summary", "-" * 40]
    for c in sig_cols:
        if c in df.columns:
            lines.append(f"{c:12s}: {int(df[c].sum())}")
    prem = df["premium"].sum() if "premium" in df.columns else 0
    disc = df["discount"].sum() if "discount" in df.columns else 0
    lines.append(f"{'premium':12s}: {int(prem)}")
    lines.append(f"{'discount':12s}: {int(disc)}")
    return "\n".join(lines)


def make_demo(n: int = 300, seed: int = 42) -> pd.DataFrame:
    rng = np.random.default_rng(seed)
    ret = rng.normal(0, 0.002, n)
    close = 100 * np.exp(np.cumsum(ret))
    open_ = np.concatenate([[close[0]], close[:-1]])
    span = np.abs(rng.normal(0, 0.003, n))
    high = np.maximum(open_, close) * (1 + span)
    low = np.minimum(open_, close) * (1 - span)
    idx = pd.date_range("2024-01-01", periods=n, freq="D")
    return pd.DataFrame(
        {"open": open_, "high": high, "low": low, "close": close}, index=idx
    )


def main():
    ap = argparse.ArgumentParser(description="SMC Full Suite Python reference")
    ap.add_argument("--input", help="Path to OHLCV csv (open,high,low,close)")
    ap.add_argument("--demo", action="store_true", help="Run on synthetic data")
    ap.add_argument("--out", default="examples/smc_output.csv",
                    help="Where to write the signal output")
    args = ap.parse_args()

    if args.demo:
        df = make_demo()
        print("Using synthetic demo data.")
    else:
        if not args.input:
            ap.error("Provide --input or --demo")
        if not os.path.exists(args.input):
            ap.error(f"Input not found: {args.input}")
        df = pd.read_csv(args.input, index_col=0, parse_dates=True)
        df = df[["open", "high", "low", "close"]].dropna()
        print(f"Loaded {len(df)} rows from {args.input}")

    result = run(df)
    print()
    print(summary(result))

    os.makedirs(os.path.dirname(args.out), exist_ok=True)
    result.to_csv(args.out)
    print(f"\nSignal output written to: {args.out}")


if __name__ == "__main__":
    main()
