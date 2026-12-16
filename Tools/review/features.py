"""Causal feature extraction matching Sakura Guitar's SkillTracker and ReviewFeatures."""
from __future__ import annotations

from collections import defaultdict, deque
from datetime import datetime
from typing import Any

import numpy as np

KINDS = ("tabToFret", "noteName", "chordName", "strumPattern")
CHANCE_BY_KIND = {
    "tabToFret": 0.05,
    "noteName": 0.25,
    "chordName": 0.25,
    "strumPattern": 0.25,
}
FEATURE_NAMES = [
    "mastery",
    "log1pDays",
    "log1pAttempts",
    "recentAccuracy",
    "responseTimeZ",
    "kind_tabToFret",
    "kind_noteName",
    "kind_chordName",
    "kind_strumPattern",
    "masteryXLogDays",
]


def _bkt_update(p: float, correct: bool, guess: float) -> float:
    """Single-step BKT update matching Swift SkillTracker.observe."""
    slip = 0.1
    g = min(max(guess, 0.01), 0.99)
    p = min(max(p, 0.01), 0.99)
    if correct:
        num = p * (1.0 - slip)
        p = num / (num + (1.0 - p) * g)
    else:
        num = p * slip
        p = num / (num + (1.0 - p) * (1.0 - g))
    p = p + (1.0 - p) * 0.1
    return min(max(p, 0.01), 0.99)


def _parse_ts_epoch(ts: str) -> float:
    try:
        return datetime.fromisoformat(ts.replace("Z", "+00:00")).timestamp()
    except Exception:
        return 0.0


def extract_causal_samples(rows: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Build strictly causal ReviewFeatures + metadata from chronologically ordered events.

    Every feature at event t uses ONLY information strictly prior to t (plus daysSinceSeen).
    """
    by_learner: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for idx, row in enumerate(rows):
        learner = str(row.get("learner", "default"))
        copied = dict(row)
        copied["_orig_idx"] = idx
        by_learner[learner].append(copied)

    samples: list[dict[str, Any]] = []
    for learner, l_rows in by_learner.items():
        l_rows.sort(key=lambda r: (int(r.get("day", 0)), _parse_ts_epoch(str(r.get("ts", ""))), int(r.get("attemptIndex", 0))))

        skill_mastery: dict[str, float] = {}
        item_last_day: dict[str, int] = {}
        item_attempts: dict[str, int] = {}
        item_recent: dict[str, deque[int]] = defaultdict(lambda: deque(maxlen=5))
        skill_recent: dict[str, deque[int]] = defaultdict(lambda: deque(maxlen=8))
        learner_rts: deque[float] = deque(maxlen=25)

        for row in l_rows:
            skill = str(row.get("skill") or "")
            item = str(row.get("item") or "")
            kind = str(row.get("kind") or "")
            raw_day = row.get("day")
            day = int(raw_day) if isinstance(raw_day, (int, float)) and not isinstance(raw_day, bool) else 0
            correct = bool(row.get("correct", False))
            raw_rt = row.get("responseMs")
            rt_ms = (
                float(raw_rt)
                if isinstance(raw_rt, (int, float)) and not isinstance(raw_rt, bool) and np.isfinite(float(raw_rt))
                else 2500.0
            )
            skipped = bool(row.get("skipped", False))

            mastery_before = skill_mastery.get(skill, 0.1)
            prev_day = item_last_day.get(item)
            days_since = float(max(0, day - prev_day)) if prev_day is not None else 0.0
            attempts_before = item_attempts.get(item, 0)

            hist = item_recent[item] if len(item_recent[item]) > 0 else skill_recent[skill]
            if len(hist) > 0:
                recent_acc = float(sum(hist) / len(hist))
            else:
                recent_acc = mastery_before

            if len(learner_rts) > 0:
                median_rt = float(np.median(list(learner_rts)))
            else:
                median_rt = 2600.0

            samples.append(
                {
                    "row": row,
                    "learner": learner,
                    "mastery": mastery_before,
                    "daysSinceSeen": days_since,
                    "attempts": attempts_before,
                    "recentAccuracy": recent_acc,
                    "medianResponseMs": median_rt,
                    "kind": kind,
                    "y": 1 if correct else 0,
                    "truthTag": row.get("truthTag", "unknown"),
                }
            )

            if not skipped:
                guess = CHANCE_BY_KIND.get(kind, 0.25)
                skill_mastery[skill] = _bkt_update(mastery_before, correct, guess)
                item_last_day[item] = day
                item_attempts[item] = attempts_before + 1
                item_recent[item].append(1 if correct else 0)
                skill_recent[skill].append(1 if correct else 0)
                learner_rts.append(float(np.clip(rt_ms, 150.0, 60_000.0)))

    samples.sort(key=lambda s: int(s["row"]["_orig_idx"]))
    return samples


def vectorize_samples(
    samples: list[dict[str, Any]],
    rt_log_mean: float,
    rt_log_std: float,
    clamp_min: np.ndarray | None = None,
    clamp_max: np.ndarray | None = None,
) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Convert causal samples into engineered feature matrix X, labels y, and groups."""
    n = len(samples)
    X = np.zeros((n, len(FEATURE_NAMES)), dtype=np.float64)
    y = np.zeros(n, dtype=np.int64)
    groups = np.empty(n, dtype=object)

    std_safe = rt_log_std if rt_log_std > 1e-9 else 1.0
    for i, s in enumerate(samples):
        mastery = float(s["mastery"])
        log_days = float(np.log1p(max(0.0, float(s["daysSinceSeen"]))))
        log_attempts = float(np.log1p(max(0.0, float(s["attempts"]))))
        recent_acc = float(s["recentAccuracy"])
        rt_log = float(np.log1p(max(0.0, float(s["medianResponseMs"]))))
        rt_z = (rt_log - rt_log_mean) / std_safe
        kind = str(s["kind"])
        X[i, 0] = mastery
        X[i, 1] = log_days
        X[i, 2] = log_attempts
        X[i, 3] = recent_acc
        X[i, 4] = rt_z
        X[i, 5] = 1.0 if kind == "tabToFret" else 0.0
        X[i, 6] = 1.0 if kind == "noteName" else 0.0
        X[i, 7] = 1.0 if kind == "chordName" else 0.0
        X[i, 8] = 1.0 if kind == "strumPattern" else 0.0
        X[i, 9] = mastery * log_days
        y[i] = int(s.get("y", 0))
        groups[i] = str(s.get("learner", ""))

    if clamp_min is not None and clamp_max is not None:
        X = np.clip(X, clamp_min, clamp_max)

    return X, y, groups
