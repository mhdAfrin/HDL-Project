"""SYNTHETIC data to smoke-test the training/export/RTL pipeline before the board works.
NOT real sensor data - never report results from it. Units: ADXL362 +/-2 g -> 1 g ~ 1000 counts.
"""
import argparse
import numpy as np, pandas as pd

def lobe(t, t0, dur, amp):
    """accelerate-then-decelerate pulse (one sine period)."""
    m = (t >= t0) & (t < t0 + dur)
    return np.where(m, amp * np.sin(2 * np.pi * (t - t0) / dur), 0.0)

def gen(label, rng, fs=50, secs=3.0):
    t = np.arange(int(fs * secs)) / fs
    x = np.zeros_like(t); y = np.zeros_like(t); z = np.full_like(t, 1000.0)
    A = rng.uniform(600, 1100)
    if label in ("LEFT", "RIGHT", "UP", "DOWN"):
        sgn = {"LEFT": -1, "RIGHT": 1, "UP": 1, "DOWN": -1}[label]
        for t0 in np.arange(0.2, secs - 0.5, 1.0) + rng.uniform(0, 0.3):
            p = sgn * lobe(t, t0, 0.5, A)
            if label in ("LEFT", "RIGHT"): x += p
            else: z += p
    elif label == "SHAKE":
        f = rng.uniform(4, 7)
        x += A * np.sin(2*np.pi*f*t + rng.uniform(0, 6)); y += A * np.sin(2*np.pi*f*t + rng.uniform(0, 6))
        z += A * np.sin(2*np.pi*f*t + rng.uniform(0, 6))
    elif label == "CIRCLE":
        f = rng.uniform(1.0, 2.0); ph = rng.uniform(0, 6)
        x += 0.6*A*np.cos(2*np.pi*f*t + ph); y += 0.6*A*np.sin(2*np.pi*f*t + ph)
    x, y, z = (np.clip(np.rint(v + rng.normal(0, 12, len(t))), -2048, 2047).astype(int) for v in (x, y, z))
    return t, x, y, z

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--output", default="dataset/gestures_synthetic.csv")
    ap.add_argument("--per-class", type=int, default=12)
    ap.add_argument("--seed", type=int, default=1)
    a = ap.parse_args()
    rng = np.random.default_rng(a.seed); rows = []
    for label in ["IDLE", "LEFT", "RIGHT", "UP", "DOWN", "SHAKE", "CIRCLE"]:
        for i in range(a.per_class):
            t, x, y, z = gen(label, rng)
            rows += [[int(tt*1000), xx, yy, zz, label, f"{label.lower()}_{i:03d}"] for tt, xx, yy, zz in zip(t, x, y, z)]
    import pathlib; pathlib.Path(a.output).parent.mkdir(parents=True, exist_ok=True)
    pd.DataFrame(rows, columns=["timestamp_ms","x","y","z","label","recording_id"]).to_csv(a.output, index=False)
    print("wrote", a.output, "(SYNTHETIC - pipeline test only)")

if __name__ == "__main__":
    main()
