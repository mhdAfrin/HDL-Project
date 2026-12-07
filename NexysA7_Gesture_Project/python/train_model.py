"""Window -> features -> compare several scikit-learn models with recording-grouped CV
-> train the hardware-friendly decision tree -> save model + report.
Usage: python train_model.py --input dataset/gestures.csv --output models
"""
import argparse, json
from pathlib import Path
import joblib, numpy as np, pandas as pd
from sklearn.tree import DecisionTreeClassifier
from sklearn.ensemble import RandomForestClassifier
from sklearn.neighbors import KNeighborsClassifier
from sklearn.svm import SVC
from sklearn.linear_model import LogisticRegression
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import StandardScaler
from sklearn.model_selection import GroupKFold, StratifiedKFold, cross_val_predict, cross_validate
from sklearn.metrics import classification_report, confusion_matrix
from features import FEATURES, CLASS_CODES, N, make_windows

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--input", required=True); p.add_argument("--output", default="models")
    p.add_argument("--max-depth", type=int, default=6)
    a = p.parse_args()

    df = pd.read_csv(a.input).dropna(subset=["x", "y", "z", "label", "recording_id"])
    unknown = set(df.label.unique()) - set(CLASS_CODES)
    if unknown: raise SystemExit(f"Unknown labels {unknown}; allowed {list(CLASS_CODES)}")
    w = make_windows(df)                      # stride N/2 -> windows at all phases
    if w.empty: raise SystemExit("No complete windows; record >= 2 s per gesture.")
    X, y, g = w[FEATURES].to_numpy(), w.label.to_numpy(), w.recording_id.to_numpy()
    print(f"{len(df)} samples -> {len(w)} windows of N={N}, {len(set(g))} recordings")
    print(w.label.value_counts().to_string(), "\n")

    ng = len(set(g))
    if ng >= 3:
        cv = GroupKFold(n_splits=min(5, ng))
        print(f"CV: GroupKFold({cv.n_splits}) - whole recordings held out (honest).")
    else:
        cv = StratifiedKFold(n_splits=3, shuffle=True, random_state=0)
        print("WARNING: <3 recordings, falling back to random window CV: results are OPTIMISTIC.")

    tree = DecisionTreeClassifier(max_depth=a.max_depth, min_samples_leaf=3, class_weight="balanced", random_state=42)
    models = {
        "DecisionTree": tree,
        "RandomForest": RandomForestClassifier(n_estimators=100, random_state=42),
        "kNN(k=5)": make_pipeline(StandardScaler(), KNeighborsClassifier(5)),
        "SVM(rbf)": make_pipeline(StandardScaler(), SVC()),
        "LogReg": make_pipeline(StandardScaler(), LogisticRegression(max_iter=2000)),
    }
    report = {"windows": len(w), "recordings": ng, "window_size": N, "models": {}}
    print(f"{'model':14s} {'accuracy':>16s} {'macro-F1':>16s}")
    for name, m in models.items():
        r = cross_validate(m, X, y, cv=cv, scoring=["accuracy", "f1_macro"], groups=g)
        acc, f1 = r["test_accuracy"], r["test_f1_macro"]
        print(f"{name:14s} {acc.mean():7.3f} +/-{acc.std():.3f} {f1.mean():7.3f} +/-{f1.std():.3f}")
        report["models"][name] = {"accuracy": float(acc.mean()), "f1_macro": float(f1.mean())}

    pred = cross_val_predict(tree, X, y, cv=cv, groups=g)
    labels = [c for c in CLASS_CODES if c in set(y)]
    cm = confusion_matrix(y, pred, labels=labels)
    print("\nDecision tree, out-of-recording predictions:")
    print(classification_report(y, pred, labels=labels, zero_division=0))
    print("Confusion matrix (rows=true, cols=pred):", labels)
    print(pd.DataFrame(cm, index=labels, columns=labels).to_string())

    tree.fit(X, y)                            # final model for the FPGA = trained on all data
    out = Path(a.output); out.mkdir(parents=True, exist_ok=True)
    joblib.dump({"model": tree, "features": FEATURES, "window": N}, out / "gesture_tree.joblib")
    report.update(selected="DecisionTree", leaves=int(tree.get_n_leaves()), depth=int(tree.get_depth()),
                  labels=labels, confusion_matrix=cm.tolist())
    (out / "report.json").write_text(json.dumps(report, indent=2))
    print(f"\nSelected for FPGA: DecisionTree (depth {tree.get_depth()}, {tree.get_n_leaves()} leaves) "
          "- only integer comparisons, no multipliers.")
    print("Saved", out / "gesture_tree.joblib")

if __name__ == "__main__":
    main()
