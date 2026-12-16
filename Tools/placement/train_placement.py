#!/usr/bin/env python3
"""Train Sakura Guitar's 14-feature 2PL-IRT placement model with anti-memorization & L2 tuning."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any

import numpy as np
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, confusion_matrix, f1_score, log_loss, roc_auc_score
from sklearn.model_selection import train_test_split
from sklearn.preprocessing import StandardScaler

FEATURES = [
    "experience",
    "chordsKnown",
    "readsTab",
    "quizFret",
    "quizTab",
    "quizStaff",
    "quizChord",
    "quizRhythm",
    "responseTime",
    "micOpenStrings",
    "micFretted",
    "micMelody",
    "micStrum",
    "micTaken",
]

LEVELS = ["Mới bắt đầu", "Cơ bản", "Trung cấp", "Khá"]
C_GRID = [0.003, 0.01, 0.03, 0.1, 0.3, 1.0, 3.0, 10.0]


def sigmoid(x: np.ndarray | float) -> np.ndarray | float:
    return 1.0 / (1.0 + np.exp(-np.clip(x, -30.0, 30.0)))


def multiclass_brier(y_true: np.ndarray, probs: np.ndarray) -> float:
    n, k = probs.shape
    one_hot = np.zeros((n, k), dtype=np.float64)
    one_hot[np.arange(n), y_true] = 1.0
    return float(np.mean(np.sum((probs - one_hot) ** 2, axis=1)))


def multiclass_ece(y_true: np.ndarray, probs: np.ndarray, n_bins: int = 10) -> float:
    conf = np.max(probs, axis=1)
    preds = np.argmax(probs, axis=1)
    correct = (preds == y_true).astype(np.float64)
    bins = np.linspace(0.0, 1.0, n_bins + 1)
    ece = 0.0
    n = len(y_true)
    if n == 0:
        return 0.0
    for b in range(n_bins):
        lo, hi = bins[b], bins[b + 1]
        mask = (conf >= lo) & (conf <= hi if b == n_bins - 1 else conf < hi)
        cnt = int(np.sum(mask))
        if cnt == 0:
            continue
        ece += (cnt / n) * abs(float(np.mean(correct[mask])) - float(np.mean(conf[mask])))
    return float(ece)


def predict_softmax(
    X: np.ndarray,
    mean: np.ndarray,
    scale: np.ndarray,
    weights: np.ndarray,
    bias: np.ndarray,
) -> np.ndarray:
    s_safe = np.where(scale == 0.0, 1.0, scale)
    Z = (X - mean) / s_safe
    logits = Z @ weights.T + bias
    max_l = np.max(logits, axis=1, keepdims=True)
    exps = np.exp(logits - max_l)
    return exps / np.sum(exps, axis=1, keepdims=True)


def simulate(
    bank: dict[str, Any],
    n: int,
    seed: int,
) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Simulate 30,000 heterogeneous 2PL-IRT learner profiles with mic-skipped & inconsistent self-reports."""
    rng = np.random.default_rng(seed)
    levels = rng.choice([0, 1, 2, 3], size=n, p=[0.36, 0.30, 0.21, 0.13])
    mu = np.array([-1.55, -0.30, 0.82, 1.88])[levels]
    theta = rng.normal(mu, 0.40)

    categories = ["fret", "tab", "staff", "chord", "rhythm"]
    cat_disc_base = {"fret": 1.45, "tab": 1.55, "staff": 1.40, "chord": 1.55, "rhythm": 1.45}
    theta_cat = {cat: theta + rng.normal(0.0, 0.38, size=n) for cat in categories}

    items_by_cat: dict[str, list[tuple[float, float]]] = {cat: [] for cat in categories}
    for idx, item in enumerate(bank["items"]):
        cat = str(item["category"])
        b_val = float(item["difficulty"])
        # 2PL item discrimination a_j in [1.25, 1.85]
        a_val = float(np.clip(cat_disc_base.get(cat, 1.45) + 0.12 * ((idx % 3) - 1), 1.20, 1.90))
        items_by_cat[cat].append((a_val, b_val))

    quiz_scores: dict[str, np.ndarray] = {}
    slip_quiz = 0.035
    chance_quiz = 0.25
    for cat in categories:
        item_specs = items_by_cat[cat]
        acc = np.zeros(n, dtype=np.float64)
        for a_j, b_j in item_specs:
            retrieval = sigmoid(a_j * (theta_cat[cat] - b_j))
            p = chance_quiz + (1.0 - chance_quiz - slip_quiz) * retrieval
            acc += rng.binomial(1, p)
        quiz_scores[cat] = acc / float(len(item_specs))

    # Realistic log-normal response-time distribution (normalized by 15.0s cap to match runtime [0, 1])
    median_rt_sec = 2.4 + 6.8 * sigmoid(-0.95 * theta)
    rt_sec = rng.lognormal(mean=np.log(median_rt_sec), sigma=0.29)
    response_time = np.clip(rt_sec, 1.0, 15.0) / 15.0

    # Self-report derived from continuous theta PLUS 22% inconsistent self-reporters
    # (12% over-claimers + 10% modest under-claimers) so the model cannot blindly memorize self-report!
    theta_self = np.clip(1.15 + 0.92 * theta, -0.5, 3.5)
    experience = np.clip(np.round(theta_self + rng.normal(0.0, 0.65, size=n)), 0, 3) / 3.0
    chords_known = np.clip(np.round(theta_self + rng.normal(0.0, 0.72, size=n)), 0, 3) / 3.0
    reads_tab = rng.binomial(1, sigmoid(1.45 * theta_cat["tab"])).astype(np.float64)

    profile_mode = rng.choice(
        ["honest", "overclaim", "modest"],
        size=n,
        p=[0.78, 0.12, 0.10],
    )
    over_mask = profile_mode == "overclaim"
    modest_mask = profile_mode == "modest"

    n_over = int(np.sum(over_mask))
    if n_over > 0:
        experience[over_mask] = rng.choice([2.0 / 3.0, 1.0], size=n_over, p=[0.45, 0.55])
        chords_known[over_mask] = rng.choice([2.0 / 3.0, 1.0], size=n_over, p=[0.40, 0.60])
        reads_tab[over_mask] = rng.binomial(1, 0.85, size=n_over).astype(np.float64)

    n_modest = int(np.sum(modest_mask))
    if n_modest > 0:
        experience[modest_mask] = rng.choice([0.0, 1.0 / 3.0], size=n_modest, p=[0.60, 0.40])
        chords_known[modest_mask] = rng.choice([0.0, 1.0 / 3.0], size=n_modest, p=[0.55, 0.45])
        reads_tab[modest_mask] = rng.binomial(1, 0.20, size=n_modest).astype(np.float64)

    # Mic tasks: 65% micTaken=1, 35% micTaken=0 (mic-skipped across all levels)
    mic_tasks = bank["micTasks"]
    mic_taken = rng.binomial(1, 0.65, size=n).astype(np.float64)
    mic_disc = {"openStrings": 1.55, "fretted": 1.65, "melody": 1.70, "strum": 1.60}

    def sim_mic(task_key: str) -> np.ndarray:
        task = mic_tasks[task_key]
        trials = int(task["trials"])
        b = float(task["difficulty"])
        a = mic_disc.get(task_key, 1.55)
        th = theta + rng.normal(0.0, 0.36, size=n)
        p = np.clip(0.03 + 0.93 * sigmoid(a * (th - b)), 0.01, 0.99)
        vals = rng.binomial(trials, p) / float(trials)
        return vals * mic_taken

    mic_open = sim_mic("openStrings")
    mic_fretted = sim_mic("fretted")
    mic_melody = sim_mic("melody")
    mic_strum = sim_mic("strum")

    X = np.column_stack(
        [
            experience,
            chords_known,
            reads_tab,
            quiz_scores["fret"],
            quiz_scores["tab"],
            quiz_scores["staff"],
            quiz_scores["chord"],
            quiz_scores["rhythm"],
            response_time,
            mic_open,
            mic_fretted,
            mic_melody,
            mic_strum,
            mic_taken,
        ]
    )
    assert not np.isnan(X).any() and np.isfinite(X).all(), "Simulated PlacementFeatures contain NaN/Inf!"
    return X, levels, profile_mode


def verify_placement_contracts(
    mean: np.ndarray,
    scale: np.ndarray,
    weights: np.ndarray,
    bias: np.ndarray,
) -> dict[str, Any]:
    """Verify beginner, advanced, mic-skipped, contradictory self-report, and monotonic quiz progression."""
    # 1. Canonical beginner (micTaken = 1)
    x_beg = np.array([[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.33, 0.0, 0.82, 0.17, 0.0, 0.0, 0.0, 1.0]])
    p_beg = predict_softmax(x_beg, mean, scale, weights, bias)[0]
    lvl_beg = int(np.argmax(p_beg))
    assert lvl_beg == 0, f"Expected beginner level 0, got {lvl_beg} ({p_beg})"

    # 2. Canonical advanced (micTaken = 1)
    x_adv = np.array([[1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.22, 1.0, 1.0, 1.0, 1.0, 1.0]])
    p_adv = predict_softmax(x_adv, mean, scale, weights, bias)[0]
    lvl_adv = int(np.argmax(p_adv))
    assert lvl_adv == 3, f"Expected advanced level 3, got {lvl_adv} ({p_adv})"

    # 3. Mic-skipped beginner (micTaken = 0)
    x_skip_beg = np.array([[0.0, 0.0, 0.0, 0.0, 0.33, 0.0, 0.0, 0.33, 0.80, 0.0, 0.0, 0.0, 0.0, 0.0]])
    p_skip_beg = predict_softmax(x_skip_beg, mean, scale, weights, bias)[0]
    lvl_skip_beg = int(np.argmax(p_skip_beg))
    assert lvl_skip_beg == 0, f"Expected mic-skipped beginner level 0, got {lvl_skip_beg} ({p_skip_beg})"

    # 4. Mic-skipped advanced (micTaken = 0, strong quiz + fast RT)
    x_skip_adv = np.array([[1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.20, 0.0, 0.0, 0.0, 0.0, 0.0]])
    p_skip_adv = predict_softmax(x_skip_adv, mean, scale, weights, bias)[0]
    lvl_skip_adv = int(np.argmax(p_skip_adv))
    assert lvl_skip_adv >= 2, f"Expected mic-skipped strong quiz level >= 2, got {lvl_skip_adv} ({p_skip_adv})"

    # 5. Contradictory over-claimer (claims 100% experience/chords/tab, fails quiz & mic) -> NOT placed advanced/intermediate!
    x_overclaim = np.array([[1.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.33, 0.0, 0.85, 0.17, 0.0, 0.0, 0.0, 1.0]])
    p_overclaim = predict_softmax(x_overclaim, mean, scale, weights, bias)[0]
    lvl_overclaim = int(np.argmax(p_overclaim))
    assert lvl_overclaim <= 1, (
        f"Over-claimer with poor quiz/mic should be <= 1 (anti-memorization), got {lvl_overclaim} ({p_overclaim})"
    )

    # 6. Contradictory modest master (claims 0 experience/chords/tab, aces quiz & mic) -> recognized >= 2!
    x_modest = np.array([[0.0, 0.0, 0.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.22, 1.0, 1.0, 1.0, 1.0, 1.0]])
    p_modest = predict_softmax(x_modest, mean, scale, weights, bias)[0]
    lvl_modest = int(np.argmax(p_modest))
    assert lvl_modest >= 2, (
        f"Modest master with 100% quiz/mic should be >= 2 (anti-memorization), got {lvl_modest} ({p_modest})"
    )

    # 7. Strict monotonic quiz progression (for both micTaken=0 and micTaken=1)
    quiz_grid = [0.0, 0.25, 0.50, 0.75, 1.0]
    levels_idx = np.arange(4, dtype=np.float64)
    for mic_flag in (0.0, 1.0):
        expected_levels = []
        for q in quiz_grid:
            mic_val = q * mic_flag
            vec = np.array([[0.33, 0.33, 0.0, q, q, q, q, q, 0.50, mic_val, mic_val, mic_val, mic_val, mic_flag]])
            probs = predict_softmax(vec, mean, scale, weights, bias)[0]
            expected_levels.append(float(np.sum(levels_idx * probs)))
        for idx in range(1, len(expected_levels)):
            assert expected_levels[idx] > expected_levels[idx - 1], (
                f"Monotonic quiz progression violated (micTaken={mic_flag}): {expected_levels}"
            )

    return {
        "beginnerLevel": lvl_beg,
        "advancedLevel": lvl_adv,
        "micSkippedBeginnerLevel": lvl_skip_beg,
        "micSkippedAdvancedLevel": lvl_skip_adv,
        "overclaimerLevel": lvl_overclaim,
        "modestMasterLevel": lvl_modest,
        "monotonicQuizVerified": True,
    }


def main() -> None:
    root = Path(__file__).resolve().parents[2]
    parser = argparse.ArgumentParser(description="Train 14-feature 2PL-IRT placement model.")
    parser.add_argument("--curriculum", default=str(root / "Sakura Guitar" / "Resources" / "guitar-curriculum.json"))
    parser.add_argument("--out", default=str(root / "Sakura Guitar" / "Resources" / "placement-model.json"))
    parser.add_argument("--n", type=int, default=30_000)
    parser.add_argument("--seed", type=int, default=2026)
    parser.add_argument("--real", default=None)
    args = parser.parse_args()

    curriculum = json.loads(Path(args.curriculum).read_text(encoding="utf-8"))
    X, y, profile_modes = simulate(curriculum["placement"], args.n, args.seed)

    # Strict 3-way split: 64% train / 16% validation / 20% untouched test BEFORE fitting StandardScaler
    X_dev, X_test, y_dev, y_test, modes_dev, modes_test = train_test_split(
        X, y, profile_modes, test_size=0.20, random_state=args.seed, stratify=y
    )
    X_train, X_val, y_train, y_val, _, _ = train_test_split(
        X_dev, y_dev, modes_dev, test_size=0.20, random_state=args.seed + 11, stratify=y_dev
    )
    sample_weight = np.ones(len(X_train), dtype=np.float64)

    if args.real:
        real_path = Path(args.real)
        if real_path.exists():
            real_X, real_y = [], []
            for line in real_path.read_text(encoding="utf-8").splitlines():
                if not line.strip():
                    continue
                rec = json.loads(line)
                if (
                    isinstance(rec.get("features"), list)
                    and len(rec["features"]) == len(FEATURES)
                    and rec.get("level") in (0, 1, 2, 3)
                    and all(np.isfinite(float(v)) for v in rec["features"])
                ):
                    real_X.append([float(v) for v in rec["features"]])
                    real_y.append(int(rec["level"]))
            if real_X:
                X_train = np.vstack([X_train, np.array(real_X, dtype=np.float64)])
                y_train = np.concatenate([y_train, np.array(real_y, dtype=int)])
                sample_weight = np.concatenate([sample_weight, np.full(len(real_X), 3.0)])

    # Fit StandardScaler ONLY on training split (zero leakage!)
    scaler = StandardScaler()
    X_train_scaled = scaler.fit_transform(X_train)
    X_val_scaled = scaler.transform(X_val)
    X_test_scaled = scaler.transform(X_test)

    # L2 Regularization Grid Search on Validation Split
    val_records: list[dict[str, Any]] = []
    models_by_c: dict[float, LogisticRegression] = {}
    print("=== Placement L2 Grid Search (Held-Out Validation) ===")
    for c_val in C_GRID:
        cand_clf = LogisticRegression(C=c_val, max_iter=2000, l1_ratio=0.0) if False else LogisticRegression(C=c_val, max_iter=2000)
        cand_clf.fit(X_train_scaled, y_train, sample_weight=sample_weight)
        models_by_c[c_val] = cand_clf
        val_probs = cand_clf.predict_proba(X_val_scaled)
        val_preds = np.argmax(val_probs, axis=1)
        rec = {
            "C": c_val,
            "valLogLoss": float(log_loss(y_val, val_probs)),
            "valAcc": float(accuracy_score(y_val, val_preds)),
            "valMacroF1": float(f1_score(y_val, val_preds, average="macro")),
            "valEce": multiclass_ece(y_val, val_probs),
        }
        val_records.append(rec)
        print(
            f"  C={c_val:<6g} valLogLoss={rec['valLogLoss']:.5f} "
            f"valAcc={rec['valAcc']:.4f} valMacroF1={rec['valMacroF1']:.4f} valECE={rec['valEce']:.4f}"
        )

    best_val = min(val_records, key=lambda r: r["valLogLoss"])
    # Parismonious tie-break within 0.0005 validation log-loss toward stronger L2 regularization (smaller C)
    near_best = [r for r in val_records if r["valLogLoss"] <= best_val["valLogLoss"] + 0.0005 and r["valEce"] < 0.020]
    chosen_rec = min(near_best, key=lambda r: r["C"]) if near_best else best_val
    chosen_c = float(chosen_rec["C"])
    clf = models_by_c[chosen_c]

    probs_train = clf.predict_proba(X_train_scaled)
    preds_train = np.argmax(probs_train, axis=1)
    train_acc = float(accuracy_score(y_train, preds_train))

    probs_test = clf.predict_proba(X_test_scaled)
    preds_test = np.argmax(probs_test, axis=1)

    acc = float(accuracy_score(y_test, preds_test))
    macro_f1 = float(f1_score(y_test, preds_test, average="macro"))
    within_one = float(np.mean(np.abs(preds_test - y_test) <= 1))
    macro_auc = float(roc_auc_score(y_test, probs_test, multi_class="ovr", average="macro"))
    test_logloss = float(log_loss(y_test, probs_test))
    test_brier = multiclass_brier(y_test, probs_test)
    test_ece = multiclass_ece(y_test, probs_test)
    cm = confusion_matrix(y_test, preds_test).tolist()

    assert abs(train_acc - acc) < 0.02, f"Placement train-test accuracy gap {abs(train_acc - acc):.4f} >= 0.02!"
    assert test_ece < 0.025, f"Placement held-out ECE {test_ece:.4f} >= 0.025!"

    # Slice evaluation: micTaken=1, micTaken=0 (mic-skipped), and inconsistent self-reporters
    mic_yes = X_test[:, -1] == 1.0
    mic_no = X_test[:, -1] == 0.0
    inconsistent_mask = modes_test != "honest"

    slice_metrics = {
        "micTaken": {
            "n": int(np.sum(mic_yes)),
            "accuracy": float(accuracy_score(y_test[mic_yes], preds_test[mic_yes])),
            "macroF1": float(f1_score(y_test[mic_yes], preds_test[mic_yes], average="macro")),
            "withinOne": float(np.mean(np.abs(preds_test[mic_yes] - y_test[mic_yes]) <= 1)),
        },
        "micSkipped": {
            "n": int(np.sum(mic_no)),
            "accuracy": float(accuracy_score(y_test[mic_no], preds_test[mic_no])),
            "macroF1": float(f1_score(y_test[mic_no], preds_test[mic_no], average="macro")),
            "withinOne": float(np.mean(np.abs(preds_test[mic_no] - y_test[mic_no]) <= 1)),
        },
        "inconsistentSelfReport": {
            "n": int(np.sum(inconsistent_mask)),
            "accuracy": float(accuracy_score(y_test[inconsistent_mask], preds_test[inconsistent_mask])),
            "macroF1": float(f1_score(y_test[inconsistent_mask], preds_test[inconsistent_mask], average="macro")),
            "withinOne": float(np.mean(np.abs(preds_test[inconsistent_mask] - y_test[inconsistent_mask]) <= 1)),
        },
    }

    contract_report = verify_placement_contracts(
        scaler.mean_, scaler.scale_, clf.coef_, clf.intercept_
    )

    print(
        f"\nChosen C={chosen_c}: test_acc={acc:.4f} (train_acc={train_acc:.4f}) "
        f"macro_f1={macro_f1:.4f} macro_auc={macro_auc:.4f} within_one={within_one:.4f} "
        f"logLoss={test_logloss:.4f} brier={test_brier:.4f} ece={test_ece:.4f}"
    )
    print("Slices:", json.dumps(slice_metrics))
    print("Contracts:", json.dumps(contract_report))
    print("confusion_matrix=", cm)

    # Export exact 5 golden parity vectors (Levels 0, 1, 2, 3 with mic + 1 mic-skipped) matching checkPlacementModel()
    checks = []
    for lvl in [0, 1, 2, 3]:
        idx = int(np.where((y_test == lvl) & (preds_test == lvl) & (X_test[:, -1] == 1.0))[0][0])
        checks.append(
            {
                "features": X_test[idx].tolist(),
                "probabilities": probs_test[idx].tolist(),
            }
        )
    no_mic_idx = int(np.where((y_test == 2) & (preds_test == 2) & (X_test[:, -1] == 0.0))[0][0])
    checks.append(
        {
            "features": X_test[no_mic_idx].tolist(),
            "probabilities": probs_test[no_mic_idx].tolist(),
        }
    )

    model_doc = {
        "schemaVersion": 1,
        "features": FEATURES,
        "mean": scaler.mean_.tolist(),
        "scale": scaler.scale_.tolist(),
        "weights": clf.coef_.tolist(),
        "bias": clf.intercept_.tolist(),
        "levels": LEVELS,
        "metrics": {
            "chosenC": chosen_c,
            "trainSize": int(len(X_train)),
            "valSize": int(len(X_val)),
            "testSize": int(len(X_test)),
            "trainAccuracy": train_acc,
            "accuracy": acc,
            "macroF1": macro_f1,
            "macroRocAuc": macro_auc,
            "withinOne": within_one,
            "logLoss": test_logloss,
            "brier": test_brier,
            "ece": test_ece,
            "slices": slice_metrics,
            "contracts": contract_report,
            "confusionMatrix": cm,
        },
        "trainedOn": f"simulated-2pl-irt-v2 n={args.n} seed={args.seed} C={chosen_c}",
        "checks": checks,
    }
    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(model_doc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Saved {out_path}")


if __name__ == "__main__":
    main()
