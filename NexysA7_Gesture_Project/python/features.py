"""Integer window features - MUST stay bit-identical to vivado/src/axis_features.v.

Window = N = 2**LOG2N consecutive samples (32 samples = 0.64 s at 50 Hz).
Per axis: mean, min, max, act (sum of |diff|), trend (first half - second half).
All values are integers, so a threshold test `f <= thr` in the FPGA equals sklearn's.
"""
import numpy as np
import pandas as pd

LOG2N = 5
N = 1 << LOG2N
AXES = "xyz"
STATS = ["mean", "min", "max", "act", "trend"]
FEATURES = [f"{a}_{s}" for a in AXES for s in STATS]          # 15 features, f0..f14
CLASS_CODES = {"IDLE": 0, "LEFT": 1, "RIGHT": 2, "UP": 3, "DOWN": 4, "SHAKE": 5, "CIRCLE": 6}


def window_features(w):
    """w: integer array shape (N,3) -> list of 15 ints (RTL order)."""
    w = np.asarray(w, dtype=np.int64)
    assert w.shape == (N, 3), f"window must be {N}x3, got {w.shape}"
    h = N // 2
    out = []
    for i in range(3):
        s = w[:, i]
        out += [int(s.sum()) >> LOG2N,                       # mean (floor)
                int(s.min()), int(s.max()),
                int(np.abs(np.diff(s)).sum()),               # act
                (int(s[:h].sum()) - int(s[h:].sum())) >> (LOG2N - 1)]   # trend
    return out


def make_windows(df, stride=None):
    """Slide windows inside each recording (never across recordings)."""
    stride = stride or N // 2
    rows = []
    for rid, g in df.groupby("recording_id", sort=False):
        labs = g["label"].astype(str).unique()
        if len(labs) != 1:
            continue
        a = np.rint(g[["x", "y", "z"]].to_numpy(float)).astype(np.int64)
        for s in range(0, len(a) - N + 1, stride):
            rows.append(window_features(a[s:s + N]) + [labs[0], rid])
    return pd.DataFrame(rows, columns=FEATURES + ["label", "recording_id"])
