"""Record one labelled gesture from the FPGA UART stream (lines like '+0123,-0456,+1000').
Example: python collect_data.py --port COM5 --label LEFT --recording-id left_001
"""
import argparse, csv, time
from pathlib import Path
import serial
from features import CLASS_CODES

SAMPLE_HZ = 50

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", required=True)
    ap.add_argument("--baud", type=int, default=115200)
    ap.add_argument("--label", required=True, choices=list(CLASS_CODES))
    ap.add_argument("--seconds", type=float, default=3.0)
    ap.add_argument("--recording-id", required=True, help="unique per recording, e.g. left_001")
    ap.add_argument("--output", default="dataset/gestures.csv")
    a = ap.parse_args()
    out = Path(a.output); out.parent.mkdir(parents=True, exist_ok=True)
    exists = out.exists() and out.stat().st_size > 0
    if exists:
        with out.open(encoding="utf-8") as f:
            if any(r.split(",")[-1].strip() == a.recording_id for r in f):
                raise SystemExit(f"recording-id '{a.recording_id}' already in {out}; use a new id")

    rows = []
    with serial.Serial(a.port, a.baud, timeout=1) as ser:
        input(f"Ready for {a.label}. Press Enter, then perform the gesture repeatedly for {a.seconds:g} s...")
        for c in (3, 2, 1):
            print(c, end=" ", flush=True); time.sleep(1)
        print("GO")
        ser.reset_input_buffer()          # drop stale samples buffered while waiting for Enter
        ser.readline()                    # discard a possibly partial first line
        t0 = time.monotonic()
        while time.monotonic() - t0 < a.seconds:
            line = ser.readline().decode("ascii", "ignore").strip()
            parts = line.split(",")
            if len(parts) != 3:
                continue
            try:
                x, y, z = (int(p) for p in parts)      # '+0123' parses fine
            except ValueError:
                continue
            rows.append([time.time_ns() // 1_000_000, x, y, z, a.label, a.recording_id])

    expected = int(a.seconds * SAMPLE_HZ)
    if len(rows) < 0.8 * expected:
        raise SystemExit(f"Only {len(rows)} valid samples (expected ~{expected}). Check port/baud/FPGA. Nothing saved.")
    cols = list(zip(*[(r[1], r[2], r[3]) for r in rows]))
    if any(len(set(c)) == 1 for c in cols):
        raise SystemExit("An axis never changed - sensor/SPI looks stuck. Nothing saved.")
    with out.open("a", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        if not exists:
            w.writerow(["timestamp_ms", "x", "y", "z", "label", "recording_id"])
        w.writerows(rows)
    print(f"Saved {len(rows)} samples ({a.label}, {a.recording_id}) to {out}")

if __name__ == "__main__":
    main()
