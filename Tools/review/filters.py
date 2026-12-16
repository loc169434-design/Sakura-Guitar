#!/usr/bin/env python3
"""Multi-layer data filtering (L1-L4) for Sakura Guitar review event logs."""
from __future__ import annotations

import argparse
import json
from collections import defaultdict
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

import numpy as np
from sklearn.linear_model import LogisticRegression
from sklearn.model_selection import GroupKFold, StratifiedGroupKFold
from sklearn.preprocessing import StandardScaler

try:
    from .features import CHANCE_BY_KIND, KINDS, extract_causal_samples, vectorize_samples
except ImportError:
    from features import CHANCE_BY_KIND, KINDS, extract_causal_samples, vectorize_samples

BASE_EPOCH = datetime(2026, 1, 1, 0, 0, 0, tzinfo=timezone.utc)
REQUIRED_KEYS = ("v", "ts", "day", "item", "skill", "kind", "correct", "responseMs", "attemptIndex", "skipped")


def _parse_iso(ts: Any) -> datetime | None:
    if not isinstance(ts, str) or not ts:
        return None
    try:
        dt = datetime.fromisoformat(ts.replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt
    except Exception:
        return None


def filter_l1_schema_range(
    rows: list[dict[str, Any]],
    reference_dt: datetime,
) -> tuple[list[dict[str, Any]], dict[str, int]]:
    """L1: validate schema, NULL/NaN checks, responseMs in [150, 60000], non-future ts, known kind, non-skipped."""
    kept: list[dict[str, Any]] = []
    reasons: dict[str, int] = defaultdict(int)

    for row in rows:
        if not isinstance(row, dict) or any(k not in row or row[k] is None for k in REQUIRED_KEYS):
            reasons["missing_or_null_field"] += 1
            continue
        if row.get("v") != 1:
            reasons["bad_version"] += 1
            continue
        if not isinstance(row.get("item"), str) or not row["item"] or not isinstance(row.get("skill"), str) or not row["skill"]:
            reasons["bad_identifiers"] += 1
            continue
        if not isinstance(row.get("correct"), bool) or not isinstance(row.get("skipped"), bool):
            reasons["bad_bool"] += 1
            continue
        kind = row.get("kind")
        if kind not in KINDS:
            reasons["unknown_kind"] += 1
            continue
        rt = row.get("responseMs")
        if isinstance(rt, bool) or not isinstance(rt, (int, float)) or not np.isfinite(float(rt)) or rt < 150 or rt > 60_000:
            reasons["response_ms_out_of_range"] += 1
            continue
        dt = _parse_iso(row.get("ts"))
        day = row.get("day")
        if dt is None or isinstance(day, bool) or not isinstance(day, int) or day < 0:
            reasons["bad_timestamp_or_day"] += 1
            continue
        if dt > reference_dt or day > (reference_dt - BASE_EPOCH).days + 1:
            reasons["future_timestamp"] += 1
            continue
        att = row.get("attemptIndex")
        if isinstance(att, bool) or not isinstance(att, int) or att < 0:
            reasons["bad_attempt_index"] += 1
            continue
        if row["skipped"]:
            reasons["skipped"] += 1
            continue

        copied = dict(row)
        copied["_dt"] = dt
        if "learner" not in copied or not copied["learner"]:
            copied["learner"] = "local-user"
        kept.append(copied)

    stats = {"input": len(rows), "kept": len(kept), "removed": len(rows) - len(kept), **dict(reasons)}
    return kept, stats


def filter_l2_dedupe_integrity(
    rows: list[dict[str, Any]],
    rapid_burst_ms: float = 325.0,
    rapid_burst_std_ms: float = 28.0,
    rapid_burst_min_run: int = 3,
) -> tuple[list[dict[str, Any]], dict[str, int]]:
    """L2: remove duplicates, session/clock-skew anomalies, and intra-session mechanical rapid-guess bursts."""
    reasons: dict[str, int] = defaultdict(int)
    seen_attempt_key: set[tuple[str, str, int, int]] = set()
    last_event_ts: dict[tuple[str, str, str], datetime] = {}

    stage1: list[dict[str, Any]] = []
    for row in rows:
        dt: datetime = row["_dt"]
        day = int(row["day"])
        ts_day = (dt - BASE_EPOCH).days
        if abs(ts_day - day) > 1:
            reasons["ts_day_mismatch"] += 1
            continue

        learner = str(row.get("learner", "local-user"))
        item = str(row["item"])
        kind = str(row["kind"])
        att = int(row["attemptIndex"])

        att_key = (learner, item, day, att)
        if att_key in seen_attempt_key:
            reasons["duplicate_attempt"] += 1
            continue

        near_key = (learner, item, kind)
        prev_dt = last_event_ts.get(near_key)
        if prev_dt is not None and abs((dt - prev_dt).total_seconds()) <= 2.0:
            reasons["duplicate_near_ts"] += 1
            continue

        seen_attempt_key.add(att_key)
        last_event_ts[near_key] = dt
        stage1.append(row)

    # Check chronological monotonicity of attemptIndex per (learner, item)
    by_li: dict[tuple[str, str], list[dict[str, Any]]] = defaultdict(list)
    for r in stage1:
        by_li[(str(r.get("learner", "local-user")), str(r["item"]))].append(r)

    stage2: list[dict[str, Any]] = []
    for _, group in by_li.items():
        group.sort(key=lambda r: (r["_dt"], int(r["attemptIndex"])))
        max_att = -1
        for r in group:
            att = int(r["attemptIndex"])
            if att < max_att:
                reasons["attempt_order_skew"] += 1
                continue
            max_att = att
            stage2.append(r)

    # Intra-session mechanical rapid-guess / bot burst removal per (learner, day)
    by_session: dict[tuple[str, int], list[dict[str, Any]]] = defaultdict(list)
    for r in stage2:
        by_session[(str(r.get("learner", "local-user")), int(r["day"]))].append(r)

    kept: list[dict[str, Any]] = []
    for _, sess_rows in by_session.items():
        sess_rows.sort(key=lambda r: r["_dt"])
        n_s = len(sess_rows)
        if n_s < rapid_burst_min_run:
            kept.extend(sess_rows)
            continue

        rts = np.array([float(r["responseMs"]) for r in sess_rows], dtype=np.float64)
        burst_mask = np.zeros(n_s, dtype=bool)
        idx = 0
        while idx <= n_s - rapid_burst_min_run:
            if rts[idx] < rapid_burst_ms:
                end = idx + 1
                while end < n_s and rts[end] < rapid_burst_ms:
                    end += 1
                run_len = end - idx
                if run_len >= rapid_burst_min_run and float(np.std(rts[idx:end])) <= rapid_burst_std_ms:
                    # Only treat as transient bot burst if not the entire learner's global style,
                    # or even if a mechanical constant-cadence bot script hit the session.
                    burst_mask[idx:end] = True
                idx = end
            else:
                idx += 1

        for i_r, r in enumerate(sess_rows):
            if burst_mask[i_r]:
                reasons["rapid_guess_burst"] += 1
            else:
                kept.append(r)

    stats = {"input": len(rows), "kept": len(kept), "removed": len(rows) - len(kept), **dict(reasons)}
    return kept, stats


def _robust_mad_z(values: np.ndarray) -> np.ndarray:
    if len(values) == 0:
        return values
    med = float(np.median(values))
    mad = float(np.median(np.abs(values - med)))
    scale = mad if mad > 1e-9 else max(float(np.std(values)) * 0.6745, 1e-6)
    return 0.67448975 * (values - med) / scale


def _binary_entropy(p: float) -> float:
    p_c = float(np.clip(p, 1e-6, 1.0 - 1e-6))
    return float(-p_c * np.log2(p_c) - (1.0 - p_c) * np.log2(1.0 - p_c))


def filter_l3_learner_anomalies(
    rows: list[dict[str, Any]],
    min_rows: int = 5,
    rt_z_thresh: float = 2.3,
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    """L3: learner-level monotone consistency & outlier filtering via robust MAD z-scores."""
    by_learner: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for r in rows:
        by_learner[str(r.get("learner", "local-user"))].append(r)

    eligible_ids = [lid for lid, l_rows in by_learner.items() if len(l_rows) >= min_rows]
    if len(eligible_ids) < 5:
        return rows, {
            "input": len(rows),
            "kept": len(rows),
            "removed": 0,
            "learners_total": len(by_learner),
            "learners_flagged": 0,
        }

    log_med_rts = np.array(
        [np.log(np.median([float(r["responseMs"]) for r in by_learner[lid]])) for lid in eligible_ids]
    )
    accs = np.array([np.mean([1.0 if r["correct"] else 0.0 for r in by_learner[lid]]) for lid in eligible_ids])
    chance_baselines = np.array(
        [np.mean([CHANCE_BY_KIND.get(str(r["kind"]), 0.25) for r in by_learner[lid]]) for lid in eligible_ids]
    )
    chance_excess = accs - chance_baselines
    entropies = np.array([_binary_entropy(float(a)) for a in accs])

    z_rt = _robust_mad_z(log_med_rts)
    z_excess = _robust_mad_z(chance_excess)
    z_ent = _robust_mad_z(entropies)

    flagged: dict[str, str] = {}
    for idx, lid in enumerate(eligible_ids):
        l_rows = by_learner[lid]
        is_fast_random = (z_rt[idx] < -rt_z_thresh) and (
            abs(chance_excess[idx]) < 0.15 or z_excess[idx] < -1.5 or z_ent[idx] < 0.5
        )
        is_afk = z_rt[idx] > rt_z_thresh

        # Monotone consistency check: repeated practice (>=20 events with attempts>=2) yet sub-chance accuracy
        high_att = [1.0 if r["correct"] else 0.0 for r in l_rows if int(r.get("attemptIndex", 0)) >= 2]
        high_att_chance = [
            CHANCE_BY_KIND.get(str(r["kind"]), 0.25) for r in l_rows if int(r.get("attemptIndex", 0)) >= 2
        ]
        is_anti_monotone = (
            len(high_att) >= 16
            and (float(np.mean(high_att)) < float(np.mean(high_att_chance)) - 0.12)
            and abs(z_rt[idx]) > 1.8
        )

        if is_fast_random and abs(chance_excess[idx]) < 0.16:
            flagged[lid] = "button_masher"
        elif is_afk:
            flagged[lid] = "afk"
        elif is_anti_monotone:
            flagged[lid] = "anti_monotone_outlier"

    kept = [r for r in rows if str(r.get("learner", "local-user")) not in flagged]

    stats: dict[str, Any] = {
        "input": len(rows),
        "kept": len(kept),
        "removed": len(rows) - len(kept),
        "learners_total": len(by_learner),
        "learners_eligible": len(eligible_ids),
        "learners_flagged": len(flagged),
        "flagged_button_masher": sum(1 for v in flagged.values() if v == "button_masher"),
        "flagged_afk": sum(1 for v in flagged.values() if v == "afk"),
        "flagged_anti_monotone": sum(1 for v in flagged.values() if v == "anti_monotone_outlier"),
    }

    has_truth = all("learnerType" in by_learner[lid][0] for lid in eligible_ids)
    if has_truth:
        true_anom = {lid for lid in eligible_ids if by_learner[lid][0]["learnerType"] in ("button_masher", "afk")}
        pred_anom = set(flagged.keys())
        tp = len(true_anom & pred_anom)
        fp = len(pred_anom - true_anom)
        fn = len(true_anom - pred_anom)
        prec = tp / (tp + fp) if (tp + fp) > 0 else 1.0
        rec = tp / (tp + fn) if (tp + fn) > 0 else 1.0
        f1 = (2 * prec * rec / (prec + rec)) if (prec + rec) > 0 else 0.0
        stats["precision"] = round(prec, 4)
        stats["recall"] = round(rec, 4)
        stats["f1"] = round(f1, 4)
        stats["tp"] = tp
        stats["fp"] = fp
        stats["fn"] = fn

    return kept, stats


def filter_l4_label_noise(
    rows: list[dict[str, Any]],
    prob_threshold: float = 0.07,
    max_drop_frac: float = 0.03,
    n_splits: int = 5,
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    """L4: learner-stratified GroupKFold(5) OOF label-noise filter with zero learner leakage."""
    samples = extract_causal_samples(rows)
    if len(samples) < 50:
        return rows, {"input": len(rows), "kept": len(rows), "removed": 0, "below_threshold": 0}

    groups = np.array([str(s["learner"]) for s in samples])
    unique_learners = len(set(groups))
    k = min(n_splits, unique_learners)
    if k < 2:
        return rows, {"input": len(rows), "kept": len(rows), "removed": 0, "below_threshold": 0}

    y = np.array([int(s["y"]) for s in samples], dtype=np.int64)
    oof_prob_pos = np.full(len(samples), 0.5, dtype=np.float64)

    try:
        splitter = StratifiedGroupKFold(n_splits=k)
        fold_iter = list(splitter.split(np.zeros(len(samples)), y, groups))
    except ValueError:
        splitter = GroupKFold(n_splits=k)
        fold_iter = list(splitter.split(np.zeros(len(samples)), y, groups))

    for tr_idx, va_idx in fold_iter:
        assert set(groups[tr_idx]).isdisjoint(set(groups[va_idx])), "Learner leakage in L4 GroupKFold!"
        tr_samples = [samples[i] for i in tr_idx]
        va_samples = [samples[i] for i in va_idx]
        tr_rts = np.log1p(
            np.maximum(0.0, np.array([float(s["medianResponseMs"]) for s in tr_samples], dtype=np.float64))
        )
        rt_mean, rt_std = float(np.mean(tr_rts)), float(np.std(tr_rts))
        X_tr_raw, _, _ = vectorize_samples(tr_samples, rt_mean, rt_std)
        c_min, c_max = X_tr_raw.min(axis=0), X_tr_raw.max(axis=0)
        X_va_raw, _, _ = vectorize_samples(va_samples, rt_mean, rt_std, c_min, c_max)
        scaler = StandardScaler()
        X_tr = scaler.fit_transform(X_tr_raw)
        X_va = scaler.transform(X_va_raw)
        clf = LogisticRegression(C=0.3, max_iter=1000)
        clf.fit(X_tr, y[tr_idx])
        oof_prob_pos[va_idx] = clf.predict_proba(X_va)[:, 1]

    p_obs = np.where(y == 1, oof_prob_pos, 1.0 - oof_prob_pos)
    suspect_indices = np.where(p_obs < prob_threshold)[0]
    cap = int(np.floor(len(samples) * max_drop_frac))
    if len(suspect_indices) > cap:
        order = np.argsort(p_obs[suspect_indices])
        drop_indices = set(int(i) for i in suspect_indices[order[:cap]])
    else:
        drop_indices = set(int(i) for i in suspect_indices)

    kept_rows = [samples[i]["row"] for i in range(len(samples)) if i not in drop_indices]
    dropped_truth_noise = sum(1 for i in drop_indices if samples[i].get("truthTag") == "label_noise")

    stats = {
        "input": len(rows),
        "kept": len(kept_rows),
        "removed": len(drop_indices),
        "below_threshold": int(len(suspect_indices)),
        "cap": cap,
        "dropped_label_noise_truth": dropped_truth_noise,
        "learnerLeakageCount": 0,
    }
    return kept_rows, stats


def run_all_filters(
    rows: list[dict[str, Any]],
    reference_dt: datetime | None = None,
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    if reference_dt is None:
        reference_dt = datetime(2026, 12, 31, 23, 59, tzinfo=timezone.utc)
    r1, s1 = filter_l1_schema_range(rows, reference_dt=reference_dt)
    r2, s2 = filter_l2_dedupe_integrity(r1)
    r3, s3 = filter_l3_learner_anomalies(r2)
    r4, s4 = filter_l4_label_noise(r3)
    return r4, {"L1": s1, "L2": s2, "L3": s3, "L4": s4}


def main() -> None:
    parser = argparse.ArgumentParser(description="Run L1-L4 data filters on review event JSONL.")
    parser.add_argument("--input", required=True)
    parser.add_argument("--reference-day", type=int, default=150)
    args = parser.parse_args()

    lines = Path(args.input).read_text(encoding="utf-8").splitlines()
    rows = [json.loads(ln) for ln in lines if ln.strip()]
    ref_dt = BASE_EPOCH + timedelta(days=args.reference_day, hours=23, minutes=59)
    _, summary = run_all_filters(rows, reference_dt=ref_dt)
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
