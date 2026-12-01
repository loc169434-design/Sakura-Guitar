#!/usr/bin/env python3
"""Train Sakura Guitar's level estimation model on IRT-simulated learners (+ optional real JSONL)."""
import argparse
import json
from pathlib import Path

import numpy as np
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, confusion_matrix, f1_score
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


def sigmoid(x: np.ndarray) -> np.ndarray:
    return 1.0 / (1.0 + np.exp(-np.clip(x, -30.0, 30.0)))


def simulate(bank: dict, n: int, seed: int) -> tuple[np.ndarray, np.ndarray]:
    rng = np.random.default_rng(seed)
    levels = rng.choice([0, 1, 2, 3], size=n, p=[0.4, 0.3, 0.2, 0.1])
    mu = np.array([-1.5, -0.3, 0.8, 1.8])[levels]
    theta = rng.normal(mu, 0.45)

    categories = ["fret", "tab", "staff", "chord", "rhythm"]
    theta_cat = {cat: theta + rng.normal(0.0, 0.5, size=n) for cat in categories}

    items_by_cat: dict[str, list[float]] = {cat: [] for cat in categories}
    for item in bank["items"]:
        items_by_cat[item["category"]].append(float(item["difficulty"]))

    quiz_scores = {}
    for cat in categories:
        diffs = items_by_cat[cat]
        acc = np.zeros(n, dtype=np.float64)
        for b in diffs:
            p = 0.25 + 0.75 * sigmoid(1.2 * (theta_cat[cat] - b))
            acc += rng.binomial(1, p)
        quiz_scores[cat] = acc / len(diffs)

    response_time = np.clip(3.0 + 7.0 * sigmoid(-theta) + rng.normal(0.0, 1.5, size=n), 1.0, 15.0) / 15.0
    experience = np.clip(np.round(levels + rng.normal(0.0, 0.7, size=n)), 0, 3) / 3.0
    chords_known = np.clip(np.round(levels + rng.normal(0.0, 0.8, size=n)), 0, 3) / 3.0
    reads_tab = rng.binomial(1, sigmoid(1.5 * theta_cat["tab"])).astype(np.float64)

    mic_tasks = bank["micTasks"]
    mic_taken = rng.binomial(1, 0.75, size=n).astype(np.float64)

    def sim_mic(task_key: str) -> np.ndarray:
        task = mic_tasks[task_key]
        trials = int(task["trials"])
        b = float(task["difficulty"])
        th = theta + rng.normal(0.0, 0.5, size=n)
        p = sigmoid(1.3 * (th - b))
        vals = rng.binomial(trials, p) / float(trials)
        return vals * mic_taken

    mic_open = sim_mic("openStrings")
    mic_fretted = sim_mic("fretted")
    mic_melody = sim_mic("melody")
    mic_strum = sim_mic("strum")

    X = np.column_stack([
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
    ])
    return X, levels


def main() -> None:
    root = Path(__file__).resolve().parents[2]
    parser = argparse.ArgumentParser()
    parser.add_argument("--curriculum", default=str(root / "Sakura Guitar" / "Resources" / "guitar-curriculum.json"))
    parser.add_argument("--out", default=str(root / "Sakura Guitar" / "Resources" / "placement-model.json"))
    parser.add_argument("--n", type=int, default=40_000)
    parser.add_argument("--seed", type=int, default=2026)
    parser.add_argument("--real", default=None)
    args = parser.parse_args()

    curriculum = json.loads(Path(args.curriculum).read_text(encoding="utf-8"))
    X, y = simulate(curriculum["placement"], args.n, args.seed)

    X_train, X_test, y_train, y_test = train_test_split(
        X, y, test_size=0.2, random_state=args.seed, stratify=y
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
                if len(rec["features"]) == len(FEATURES) and rec["level"] in (0, 1, 2, 3):
                    real_X.append(rec["features"])
                    real_y.append(rec["level"])
            if real_X:
                X_train = np.vstack([X_train, np.array(real_X, dtype=np.float64)])
                y_train = np.concatenate([y_train, np.array(real_y, dtype=int)])
                sample_weight = np.concatenate([sample_weight, np.full(len(real_X), 3.0)])

    scaler = StandardScaler()
    X_train_scaled = scaler.fit_transform(X_train)
    X_test_scaled = scaler.transform(X_test)

    clf = LogisticRegression(max_iter=2000, C=1.0)
    clf.fit(X_train_scaled, y_train, sample_weight=sample_weight)

    probs_test = clf.predict_proba(X_test_scaled)
    preds_test = np.argmax(probs_test, axis=1)

    acc = float(accuracy_score(y_test, preds_test))
    macro_f1 = float(f1_score(y_test, preds_test, average="macro"))
    within_one = float(np.mean(np.abs(preds_test - y_test) <= 1))
    cm = confusion_matrix(y_test, preds_test).tolist()

    print(f"accuracy={acc:.4f} macro_f1={macro_f1:.4f} within_one={within_one:.4f}")
    print("confusion_matrix=", cm)

    checks = []
    for lvl in [0, 1, 2, 3]:
        idx = int(np.where((y_test == lvl) & (X_test[:, -1] == 1.0))[0][0])
        checks.append({
            "features": X_test[idx].tolist(),
            "probabilities": probs_test[idx].tolist(),
        })
    no_mic_idx = int(np.where(X_test[:, -1] == 0.0)[0][0])
    checks.append({
        "features": X_test[no_mic_idx].tolist(),
        "probabilities": probs_test[no_mic_idx].tolist(),
    })

    model_doc = {
        "schemaVersion": 1,
        "features": FEATURES,
        "mean": scaler.mean_.tolist(),
        "scale": scaler.scale_.tolist(),
        "weights": clf.coef_.tolist(),
        "bias": clf.intercept_.tolist(),
        "levels": LEVELS,
        "metrics": {
            "accuracy": acc,
            "macroF1": macro_f1,
            "withinOne": within_one,
            "confusionMatrix": cm,
        },
        "trainedOn": f"simulated-v1 n={args.n} seed={args.seed}",
        "checks": checks,
    }
    Path(args.out).write_text(json.dumps(model_doc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Saved {args.out}")


if __name__ == "__main__":
    main()
