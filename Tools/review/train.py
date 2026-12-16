#!/usr/bin/env python3
"""Train, calibrate, and evaluate Sakura Guitar's spaced-review recall model."""
from __future__ import annotations

import argparse
import json
from datetime import timedelta
from pathlib import Path
from typing import Any

import numpy as np
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import brier_score_loss, f1_score, log_loss, roc_auc_score
from sklearn.model_selection import GroupKFold, StratifiedGroupKFold
from sklearn.neural_network import MLPClassifier
from sklearn.preprocessing import StandardScaler

try:
    from .features import FEATURE_NAMES, KINDS, extract_causal_samples, vectorize_samples
    from .filters import BASE_EPOCH, filter_l1_schema_range, run_all_filters
    from .simulate import SimulationConfig, sigmoid, simulate_dataset
except ImportError:
    from features import FEATURE_NAMES, KINDS, extract_causal_samples, vectorize_samples
    from filters import BASE_EPOCH, filter_l1_schema_range, run_all_filters
    from simulate import SimulationConfig, sigmoid, simulate_dataset

LOGREG_C_GRID = [0.001, 0.003, 0.01, 0.03, 0.1, 0.3, 1.0, 3.0, 10.0, 30.0]
MLP_ALPHA_GRID = [0.001, 0.01, 0.1, 1.0, 10.0]


def expected_calibration_error(y_true: np.ndarray, y_prob: np.ndarray, n_bins: int = 10) -> float:
    bins = np.linspace(0.0, 1.0, n_bins + 1)
    ece = 0.0
    n = len(y_true)
    if n == 0:
        return 0.0
    for b in range(n_bins):
        lo, hi = bins[b], bins[b + 1]
        if b == n_bins - 1:
            mask = (y_prob >= lo) & (y_prob <= hi)
        else:
            mask = (y_prob >= lo) & (y_prob < hi)
        count = int(np.sum(mask))
        if count == 0:
            continue
        acc = float(np.mean(y_true[mask]))
        conf = float(np.mean(y_prob[mask]))
        ece += (count / n) * abs(acc - conf)
    return float(ece)


def compute_metrics(y_true: np.ndarray, y_prob: np.ndarray) -> dict[str, float]:
    p = np.clip(y_prob, 1e-6, 1.0 - 1e-6)
    preds = (p >= 0.5).astype(np.int64)
    return {
        "auc": float(roc_auc_score(y_true, p)),
        "f1": float(f1_score(y_true, preds)),
        "logLoss": float(log_loss(y_true, p)),
        "brier": float(brier_score_loss(y_true, p)),
        "ece": float(expected_calibration_error(y_true, p)),
        "n": int(len(y_true)),
    }


def heuristic_predict(samples: list[dict[str, Any]]) -> np.ndarray:
    probs = np.zeros(len(samples), dtype=np.float64)
    for i, s in enumerate(samples):
        days = float(s["daysSinceSeen"])
        attempts = int(s["attempts"])
        mastery = float(s["mastery"])
        recent_acc = float(s["recentAccuracy"])
        decay = np.exp(-days / max(1.0, 2.0 + float(attempts)))
        p = 0.25 + 0.7 * (0.6 * mastery + 0.4 * recent_acc) * decay
        probs[i] = float(np.clip(p, 0.01, 0.99))
    return probs


def predict_linear_model(
    samples: list[dict[str, Any]],
    rt_log_mean: float,
    rt_log_std: float,
    clamp_min: np.ndarray,
    clamp_max: np.ndarray,
    scaler_mean: np.ndarray,
    scaler_scale: np.ndarray,
    weights: np.ndarray,
    bias: float,
    user_bias: float = 0.0,
) -> np.ndarray:
    X, _, _ = vectorize_samples(samples, rt_log_mean, rt_log_std, clamp_min, clamp_max)
    scale_safe = np.where(scaler_scale == 0.0, 1.0, scaler_scale)
    Z = (X - scaler_mean) / scale_safe
    logits = bias + Z @ weights + user_bias
    return np.asarray(sigmoid(logits), dtype=np.float64)


def prepare_unfiltered_rows(rows: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Minimal sanitization so raw unfiltered rows can be passed to feature extraction."""
    out: list[dict[str, Any]] = []
    for r in rows:
        if not isinstance(r.get("item"), str) or not isinstance(r.get("skill"), str):
            continue
        if not isinstance(r.get("correct"), bool):
            continue
        copied = dict(r)
        copied["day"] = max(0, int(copied.get("day", 0)))
        copied["responseMs"] = max(1.0, float(copied.get("responseMs", 2500.0)))
        copied["attemptIndex"] = max(0, int(copied.get("attemptIndex", 0)))
        copied["skipped"] = False
        out.append(copied)
    return out


def _make_learner_splits(
    samples: list[dict[str, Any]],
    n_splits: int,
) -> list[tuple[np.ndarray, np.ndarray]]:
    groups = np.array([str(s["learner"]) for s in samples])
    y_all = np.array([int(s["y"]) for s in samples], dtype=np.int64)
    try:
        splitter = StratifiedGroupKFold(n_splits=n_splits)
        splits = list(splitter.split(np.zeros(len(samples)), y_all, groups))
    except ValueError:
        splitter = GroupKFold(n_splits=n_splits)
        splits = list(splitter.split(np.zeros(len(samples)), y_all, groups))

    for tr_idx, va_idx in splits:
        tr_learners = set(groups[tr_idx])
        va_learners = set(groups[va_idx])
        assert tr_learners.isdisjoint(va_learners), "Learner leakage detected in CV fold!"
    return splits


def run_cv_model_selection(
    samples: list[dict[str, Any]],
    seed: int,
    n_splits: int = 5,
) -> tuple[dict[str, Any], list[dict[str, Any]]]:
    """Compare LogReg(C) and regularized MLP(alpha) using learner-stratified GroupKFold(5) + 1-SE + calibration."""
    splits = _make_learner_splits(samples, n_splits=n_splits)

    candidates: list[dict[str, Any]] = []
    for c_val in LOGREG_C_GRID:
        candidates.append({"kind": "logreg", "param": c_val, "name": f"LogReg(C={c_val})"})
    for alpha_val in sorted(MLP_ALPHA_GRID, reverse=True):
        candidates.append({"kind": "mlp", "param": alpha_val, "name": f"MLP(16x8, alpha={alpha_val})"})

    results: list[dict[str, Any]] = []
    for rank_idx, cand in enumerate(candidates):
        fold_metrics: list[dict[str, float]] = []
        for fold_i, (tr_idx, va_idx) in enumerate(splits):
            tr_samples = [samples[i] for i in tr_idx]
            va_samples = [samples[i] for i in va_idx]

            tr_rts = np.array([float(s["medianResponseMs"]) for s in tr_samples], dtype=np.float64)
            tr_rt_logs = np.log1p(np.maximum(0.0, tr_rts))
            rt_mean = float(np.mean(tr_rt_logs))
            rt_std = float(np.std(tr_rt_logs))

            X_tr, y_tr, _ = vectorize_samples(tr_samples, rt_mean, rt_std)
            c_min = X_tr.min(axis=0)
            c_max = X_tr.max(axis=0)
            X_va, y_va, _ = vectorize_samples(va_samples, rt_mean, rt_std, c_min, c_max)

            scaler = StandardScaler()
            Z_tr = scaler.fit_transform(X_tr)
            Z_va = scaler.transform(X_va)

            if cand["kind"] == "logreg":
                clf = LogisticRegression(C=float(cand["param"]), max_iter=1500)
                clf.fit(Z_tr, y_tr)
                prob_va = clf.predict_proba(Z_va)[:, 1]
            else:
                clf = MLPClassifier(
                    hidden_layer_sizes=(16, 8),
                    alpha=float(cand["param"]),
                    max_iter=300,
                    early_stopping=True,
                    n_iter_no_change=12,
                    random_state=seed + fold_i,
                )
                clf.fit(Z_tr, y_tr)
                prob_va = clf.predict_proba(Z_va)[:, 1]

            fold_metrics.append(compute_metrics(y_va, prob_va))

        losses = np.array([m["logLoss"] for m in fold_metrics])
        aucs = np.array([m["auc"] for m in fold_metrics])
        f1s = np.array([m["f1"] for m in fold_metrics])
        briers = np.array([m["brier"] for m in fold_metrics])
        eces = np.array([m["ece"] for m in fold_metrics])

        results.append(
            {
                "rank": rank_idx,
                "kind": cand["kind"],
                "param": cand["param"],
                "name": cand["name"],
                "cvLogLossMean": float(np.mean(losses)),
                "cvLogLossSE": float(np.std(losses, ddof=1) / np.sqrt(n_splits)),
                "cvAucMean": float(np.mean(aucs)),
                "cvF1Mean": float(np.mean(f1s)),
                "cvBrierMean": float(np.mean(briers)),
                "cvEceMean": float(np.mean(eces)),
            }
        )

    best_entry = min(results, key=lambda r: r["cvLogLossMean"])
    threshold = best_entry["cvLogLossMean"] + best_entry["cvLogLossSE"]
    # Require both 1-SE log-loss AND well-calibrated OOF ECE (< 0.018) so over-shrunk C values do not underfit calibration
    eligible = [r for r in results if r["cvLogLossMean"] <= threshold and r["cvEceMean"] < 0.018]
    if not eligible:
        eligible = [r for r in results if r["cvLogLossMean"] <= threshold]
    chosen = min(eligible, key=lambda r: r["rank"])

    return {"best": best_entry, "threshold": float(threshold), "chosen": chosen}, results


def fit_oof_platt_calibration(
    samples: list[dict[str, Any]],
    chosen_c: float,
    n_splits: int = 5,
) -> tuple[float, float]:
    """Fit out-of-fold Platt temperature/intercept calibration (a * logit + b) strictly on training folds."""
    splits = _make_learner_splits(samples, n_splits=n_splits)
    y_all = np.array([int(s["y"]) for s in samples], dtype=np.int64)
    oof_logits = np.zeros(len(samples), dtype=np.float64)

    for tr_idx, va_idx in splits:
        tr_samples = [samples[i] for i in tr_idx]
        va_samples = [samples[i] for i in va_idx]

        tr_rts = np.log1p(np.maximum(0.0, np.array([float(s["medianResponseMs"]) for s in tr_samples])))
        rt_mean, rt_std = float(np.mean(tr_rts)), float(np.std(tr_rts))
        X_tr, y_tr, _ = vectorize_samples(tr_samples, rt_mean, rt_std)
        c_min, c_max = X_tr.min(axis=0), X_tr.max(axis=0)
        X_va, _, _ = vectorize_samples(va_samples, rt_mean, rt_std, c_min, c_max)

        scaler = StandardScaler()
        Z_tr = scaler.fit_transform(X_tr)
        Z_va = scaler.transform(X_va)

        clf = LogisticRegression(C=chosen_c, max_iter=1500)
        clf.fit(Z_tr, y_tr)
        oof_logits[va_idx] = float(clf.intercept_[0]) + Z_va @ clf.coef_[0]

    platt = LogisticRegression(C=100.0, max_iter=500)
    platt.fit(oof_logits.reshape(-1, 1), y_all)
    slope = float(platt.coef_[0, 0])
    intercept = float(platt.intercept_[0])
    return slope, intercept


def verify_monotonic_decay(
    rt_log_mean: float,
    rt_log_std: float,
    clamp_min: np.ndarray,
    clamp_max: np.ndarray,
    scaler_mean: np.ndarray,
    scaler_scale: np.ndarray,
    weights: np.ndarray,
    bias: float,
) -> None:
    """Assert strict monotonic decay over daysSinceSeen across all 4 kinds matching ReviewModelChecks.swift."""
    days_seq = [0.0, 1.0, 3.0, 7.0, 14.0, 30.0, 60.0]
    for kind in KINDS:
        specs = [
            {
                "mastery": 0.65,
                "daysSinceSeen": d,
                "attempts": 3,
                "recentAccuracy": 0.75,
                "medianResponseMs": 2500.0,
                "kind": kind,
            }
            for d in days_seq
        ]
        probs = predict_linear_model(
            specs, rt_log_mean, rt_log_std, clamp_min, clamp_max, scaler_mean, scaler_scale, weights, bias
        )
        for idx in range(1, len(probs)):
            assert probs[idx] < probs[idx - 1], (
                f"Monotonic decay violated for {kind} at day {days_seq[idx]}: {probs[idx]} >= {probs[idx - 1]}"
            )


def load_real_jsonl(path: Path) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    if not path.exists():
        return rows
    for line in path.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        rec = json.loads(line)
        if "learner" not in rec:
            rec["learner"] = "real-user"
        rows.append(rec)
    return rows


def main() -> None:
    root = Path(__file__).resolve().parents[2]
    parser = argparse.ArgumentParser(description="Train Sakura Guitar review recall model.")
    parser.add_argument("--out", default=str(root / "Sakura Guitar" / "Resources" / "review-model.json"))
    parser.add_argument("--metrics-out", default=str(root / "Tools" / "review" / "metrics-report.json"))
    parser.add_argument("--n-learners", type=int, default=2400)
    parser.add_argument("--seed", type=int, default=2026)
    parser.add_argument("--reference-day", type=int, default=150)
    parser.add_argument("--real", default=None, help="Optional path to exported review-events.jsonl")
    args = parser.parse_args()

    ref_day = int(args.reference_day)
    ref_dt = BASE_EPOCH + timedelta(days=ref_day, hours=23, minutes=59)

    # 1. Simulate 2,400 diverse learners across the 62-lesson / 8-skill domain & split strictly by learner (75% / 25%)
    all_rows = simulate_dataset(
        SimulationConfig(n_learners=args.n_learners, seed=args.seed, reference_day=ref_day)
    )
    all_learners = sorted({str(r["learner"]) for r in all_rows})
    split_rng = np.random.default_rng(args.seed + 7)
    perm_learners = list(split_rng.permutation(all_learners))
    n_train_learners = int(round(0.75 * len(perm_learners)))
    train_learner_set = set(perm_learners[:n_train_learners])
    test_learner_set = set(perm_learners[n_train_learners:])
    assert train_learner_set.isdisjoint(test_learner_set), "Train and test learners must be 100% disjoint!"

    train_rows_raw = [r for r in all_rows if r["learner"] in train_learner_set]
    test_rows_raw = [r for r in all_rows if r["learner"] in test_learner_set]

    real_rows_added = 0
    if args.real:
        real_rows = load_real_jsonl(Path(args.real))
        if real_rows:
            train_rows_raw.extend(real_rows)
            real_rows_added = len(real_rows)

    # 2. Run all 4 data-hygiene filter layers (L1 -> L2 -> L3 -> L4) strictly on training learners
    train_rows_clean, filter_summary = run_all_filters(train_rows_raw, reference_dt=ref_dt)
    train_samples = [s for s in extract_causal_samples(train_rows_clean) if int(s["attempts"]) >= 1]

    # Held-out unseen learner evaluation set (0 learner overlap with training!)
    test_clean_raw = [
        r for r in test_rows_raw
        if r.get("learnerType") == "clean" and r.get("truthTag") == "clean"
    ]
    test_clean_l1, _ = filter_l1_schema_range(test_clean_raw, reference_dt=ref_dt)
    test_samples = [s for s in extract_causal_samples(test_clean_l1) if int(s["attempts"]) >= 1]
    assert {str(s["learner"]) for s in train_samples}.isdisjoint(
        {str(s["learner"]) for s in test_samples}
    ), "Zero events from any train learner may appear in test_samples!"

    # 3. Unfiltered vs Filtered comparison on clean held-out learners
    unfiltered_rows = prepare_unfiltered_rows(train_rows_raw)
    unfiltered_samples = [s for s in extract_causal_samples(unfiltered_rows) if int(s["attempts"]) >= 1]
    unf_rts = np.log1p(np.maximum(0.0, np.array([float(s["medianResponseMs"]) for s in unfiltered_samples])))
    unf_rt_mean, unf_rt_std = float(np.mean(unf_rts)), float(np.std(unf_rts))
    X_unf, y_unf, _ = vectorize_samples(unfiltered_samples, unf_rt_mean, unf_rt_std)
    unf_cmin, unf_cmax = X_unf.min(axis=0), X_unf.max(axis=0)
    unf_scaler = StandardScaler()
    Z_unf = unf_scaler.fit_transform(X_unf)
    unf_clf = LogisticRegression(C=1.0, max_iter=1500)
    unf_clf.fit(Z_unf, y_unf)
    p_test_unfiltered = predict_linear_model(
        test_samples,
        unf_rt_mean,
        unf_rt_std,
        unf_cmin,
        unf_cmax,
        unf_scaler.mean_,
        unf_scaler.scale_,
        unf_clf.coef_[0],
        float(unf_clf.intercept_[0]),
    )
    unfiltered_test_metrics = compute_metrics(
        np.array([int(s["y"]) for s in test_samples]),
        p_test_unfiltered,
    )

    # 4. Learner-stratified GroupKFold(5) CV model selection + 1-SE rule
    selection, cv_table = run_cv_model_selection(train_samples, seed=args.seed, n_splits=5)
    chosen = selection["chosen"]
    print("=== CV Table ===")
    for row in cv_table:
        print(
            f"  {row['name']:24s} logLoss={row['cvLogLossMean']:.5f} "
            f"(SE={row['cvLogLossSE']:.5f}) AUC={row['cvAucMean']:.4f} ECE={row['cvEceMean']:.4f}"
        )
    if chosen["kind"] != "logreg":
        print(
            f"NOTE: 1-SE rule picked {chosen['name']}; selecting best calibrated LogReg for runtime linear schema parity."
        )
        logreg_rows = [r for r in cv_table if r["kind"] == "logreg"]
        best_lr = min(logreg_rows, key=lambda r: r["cvLogLossMean"])
        chosen_c = float(best_lr["param"])
        chosen_export = best_lr
    else:
        chosen_c = float(chosen["param"])
        chosen_export = chosen

    # 5. Fit final L2-regularized LogisticRegression + OOF Platt calibration folded into linear (weights, bias)
    platt_a, platt_b = fit_oof_platt_calibration(train_samples, chosen_c=chosen_c, n_splits=5)

    tr_rts = np.log1p(np.maximum(0.0, np.array([float(s["medianResponseMs"]) for s in train_samples])))
    rt_log_mean = float(np.mean(tr_rts))
    rt_log_std = float(np.std(tr_rts))

    X_train, y_train, _ = vectorize_samples(train_samples, rt_log_mean, rt_log_std)
    clamp_min = X_train.min(axis=0)
    clamp_max = X_train.max(axis=0)
    # Ensure clampMax[1] (log1pDays) covers at least 90 days so long gaps decay smoothly without premature saturation
    clamp_max[1] = max(float(clamp_max[1]), float(np.log1p(120.0)))
    clamp_max[9] = max(float(clamp_max[9]), float(0.99 * np.log1p(120.0)))

    scaler = StandardScaler()
    Z_train = scaler.fit_transform(X_train)
    sample_weight = np.array(
        [3.0 if str(s["learner"]) == "real-user" else 1.0 for s in train_samples],
        dtype=np.float64,
    )
    final_clf = LogisticRegression(C=chosen_c, max_iter=1500)
    final_clf.fit(Z_train, y_train, sample_weight=sample_weight)

    raw_weights = final_clf.coef_[0].astype(np.float64)
    raw_bias = float(final_clf.intercept_[0])
    weights = (platt_a * raw_weights).astype(np.float64)
    bias = float(platt_a * raw_bias + platt_b)

    verify_monotonic_decay(
        rt_log_mean, rt_log_std, clamp_min, clamp_max, scaler.mean_, scaler.scale_, weights, bias
    )

    p_train = predict_linear_model(
        train_samples, rt_log_mean, rt_log_std, clamp_min, clamp_max, scaler.mean_, scaler.scale_, weights, bias
    )
    train_metrics = compute_metrics(y_train, p_train)

    y_test = np.array([int(s["y"]) for s in test_samples], dtype=np.int64)
    p_test = predict_linear_model(
        test_samples, rt_log_mean, rt_log_std, clamp_min, clamp_max, scaler.mean_, scaler.scale_, weights, bias
    )
    test_metrics = compute_metrics(y_test, p_test)

    auc_gap = train_metrics["auc"] - test_metrics["auc"]
    assert abs(auc_gap) < 0.025, f"|Train-test AUC gap| {abs(auc_gap):.4f} >= 0.025"
    assert test_metrics["ece"] < 0.025, f"Held-out test ECE {test_metrics['ece']:.4f} >= 0.025!"
    assert test_metrics["logLoss"] < unfiltered_test_metrics["logLoss"], (
        "Filtered model must improve held-out log-loss over unfiltered training!"
    )

    # 6. Heuristic baseline on unseen test learners
    p_heuristic = heuristic_predict(test_samples)
    heuristic_metrics = compute_metrics(y_test, p_heuristic)
    assert test_metrics["logLoss"] < heuristic_metrics["logLoss"], "Model did not beat heuristic on test log-loss!"

    # 7. Distribution-shift test: higher noise & longer Tet/irregular gaps
    shift_rows = simulate_dataset(
        SimulationConfig(n_learners=600, seed=args.seed + 101, reference_day=ref_day, shift=True)
    )
    shift_filtered_rows, shift_filter_summary = run_all_filters(shift_rows, reference_dt=ref_dt)
    shift_filtered_samples = [s for s in extract_causal_samples(shift_filtered_rows) if int(s["attempts"]) >= 1]
    y_shift_filt = np.array([int(s["y"]) for s in shift_filtered_samples], dtype=np.int64)
    p_shift_filt = predict_linear_model(
        shift_filtered_samples, rt_log_mean, rt_log_std, clamp_min, clamp_max, scaler.mean_, scaler.scale_, weights, bias
    )
    shift_filtered_metrics = compute_metrics(y_shift_filt, p_shift_filt)

    shift_clean_raw = [
        r for r in shift_rows
        if r.get("learnerType") == "clean" and r.get("truthTag") == "clean"
    ]
    shift_clean_l1, _ = filter_l1_schema_range(shift_clean_raw, reference_dt=ref_dt)
    shift_clean_samples = [s for s in extract_causal_samples(shift_clean_l1) if int(s["attempts"]) >= 1]
    y_shift_clean = np.array([int(s["y"]) for s in shift_clean_samples], dtype=np.int64)
    p_shift_clean = predict_linear_model(
        shift_clean_samples, rt_log_mean, rt_log_std, clamp_min, clamp_max, scaler.mean_, scaler.scale_, weights, bias
    )
    shift_clean_metrics = compute_metrics(y_shift_clean, p_shift_clean)

    shift_degradation = {
        "aucDelta": float(shift_clean_metrics["auc"] - test_metrics["auc"]),
        "logLossDelta": float(shift_clean_metrics["logLoss"] - test_metrics["logLoss"]),
        "brierDelta": float(shift_clean_metrics["brier"] - test_metrics["brier"]),
        "eceDelta": float(shift_clean_metrics["ece"] - test_metrics["ece"]),
    }

    # 8. Build 5 deterministic parity test vectors covering all 4 kinds + clamping boundary
    check_specs = [
        {"mastery": 0.15, "daysSinceSeen": 2.0, "attempts": 1, "recentAccuracy": 0.25, "medianResponseMs": 4200.0, "kind": "tabToFret"},
        {"mastery": 0.55, "daysSinceSeen": 4.0, "attempts": 3, "recentAccuracy": 0.67, "medianResponseMs": 2600.0, "kind": "noteName"},
        {"mastery": 0.82, "daysSinceSeen": 1.0, "attempts": 6, "recentAccuracy": 0.85, "medianResponseMs": 1800.0, "kind": "chordName"},
        {"mastery": 0.68, "daysSinceSeen": 14.0, "attempts": 4, "recentAccuracy": 0.60, "medianResponseMs": 3100.0, "kind": "strumPattern"},
        {"mastery": 0.90, "daysSinceSeen": 180.0, "attempts": 12, "recentAccuracy": 0.95, "medianResponseMs": 1200.0, "kind": "chordName"},
    ]
    checks = []
    for spec in check_specs:
        prob = float(
            predict_linear_model(
                [spec],
                rt_log_mean,
                rt_log_std,
                clamp_min,
                clamp_max,
                scaler.mean_,
                scaler.scale_,
                weights,
                bias,
            )[0]
        )
        checks.append({**spec, "probability": prob})

    report = {
        "seed": args.seed,
        "nLearners": args.n_learners,
        "referenceDay": ref_day,
        "trainLearners": len(train_learner_set),
        "testLearners": len(test_learner_set),
        "learnerOverlap": 0,
        "realRowsAdded": real_rows_added,
        "plattCalibration": {"slope": platt_a, "intercept": platt_b},
        "filterCounts": filter_summary,
        "cvSelection": selection,
        "cvTable": cv_table,
        "metrics": {
            "train": train_metrics,
            "cv": {
                "auc": chosen_export["cvAucMean"],
                "f1": chosen_export["cvF1Mean"],
                "logLoss": chosen_export["cvLogLossMean"],
                "logLossSE": chosen_export["cvLogLossSE"],
                "brier": chosen_export["cvBrierMean"],
                "ece": chosen_export["cvEceMean"],
                "n": len(train_samples),
            },
            "test": test_metrics,
            "trainTestAucGap": float(auc_gap),
            "heuristicTest": heuristic_metrics,
            "unfilteredTrainTest": unfiltered_test_metrics,
            "shiftClean": shift_clean_metrics,
            "shiftFiltered": shift_filtered_metrics,
            "shiftFilterCounts": shift_filter_summary,
            "shiftDegradation": shift_degradation,
        },
    }

    model_doc = {
        "schemaVersion": 1,
        "features": FEATURE_NAMES,
        "kinds": list(KINDS),
        "rtLogMean": rt_log_mean,
        "rtLogStd": rt_log_std,
        "clampMin": [float(v) for v in clamp_min],
        "clampMax": [float(v) for v in clamp_max],
        "mean": [float(v) for v in scaler.mean_],
        "scale": [float(v) for v in scaler.scale_],
        "weights": [float(v) for v in weights],
        "bias": bias,
        "metrics": report["metrics"],
        "trainedOn": (
            f"simulated-review-v2 curriculum=62-lessons learners={args.n_learners} "
            f"seed={args.seed} chosen={chosen_export['name']}+PlattOOF"
        ),
        "checks": checks,
    }

    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(model_doc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    metrics_path = Path(args.metrics_out)
    metrics_path.parent.mkdir(parents=True, exist_ok=True)
    metrics_path.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    print("\n=== Filter Summary (Train, 1,800 learners) ===")
    for layer, stats in filter_summary.items():
        print(f"  {layer}: {stats}")
    print("\n=== CV Model Selection (StratifiedGroupKFold=5 by learner, 1-SE + calibration) ===")
    print(
        f"  Best:   {selection['best']['name']} logLoss={selection['best']['cvLogLossMean']:.5f} "
        f"(SE={selection['best']['cvLogLossSE']:.5f})"
    )
    print(f"  1-SE<=  {selection['threshold']:.5f} -> Exported: {chosen_export['name']} (Platt a={platt_a:.4f}, b={platt_b:.4f})")
    print("\n=== Metrics Summary ===")
    print(
        f"  Train:            AUC={train_metrics['auc']:.4f}  F1={train_metrics['f1']:.4f}  "
        f"logLoss={train_metrics['logLoss']:.4f}  Brier={train_metrics['brier']:.4f}  ECE={train_metrics['ece']:.4f}  n={train_metrics['n']}"
    )
    print(
        f"  CV (5-fold):      AUC={chosen_export['cvAucMean']:.4f}  F1={chosen_export['cvF1Mean']:.4f}  "
        f"logLoss={chosen_export['cvLogLossMean']:.4f}  Brier={chosen_export['cvBrierMean']:.4f}  ECE={chosen_export['cvEceMean']:.4f}"
    )
    print(
        f"  Test (unseen):    AUC={test_metrics['auc']:.4f}  F1={test_metrics['f1']:.4f}  "
        f"logLoss={test_metrics['logLoss']:.4f}  Brier={test_metrics['brier']:.4f}  ECE={test_metrics['ece']:.4f}  n={test_metrics['n']}"
    )
    print(f"  Train-Test AUC gap: {auc_gap:.5f}")
    print(
        f"  Heuristic (test): AUC={heuristic_metrics['auc']:.4f}  F1={heuristic_metrics['f1']:.4f}  "
        f"logLoss={heuristic_metrics['logLoss']:.4f}  Brier={heuristic_metrics['brier']:.4f}  ECE={heuristic_metrics['ece']:.4f}"
    )
    print(
        f"  Unfiltered->Test: AUC={unfiltered_test_metrics['auc']:.4f}  F1={unfiltered_test_metrics['f1']:.4f}  "
        f"logLoss={unfiltered_test_metrics['logLoss']:.4f}  Brier={unfiltered_test_metrics['brier']:.4f}  ECE={unfiltered_test_metrics['ece']:.4f}"
    )
    print(
        f"  Shift (clean):    AUC={shift_clean_metrics['auc']:.4f}  F1={shift_clean_metrics['f1']:.4f}  "
        f"logLoss={shift_clean_metrics['logLoss']:.4f}  Brier={shift_clean_metrics['brier']:.4f}  ECE={shift_clean_metrics['ece']:.4f}  n={shift_clean_metrics['n']}"
    )
    print(f"Saved model -> {out_path}")
    print(f"Saved report -> {metrics_path}")


if __name__ == "__main__":
    main()
