#!/usr/bin/env python3
"""Simulate heterogeneous guitar learners and noisy review event logs."""
from __future__ import annotations

import argparse
import json
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

import numpy as np

KINDS = ("tabToFret", "noteName", "chordName", "strumPattern")
SKILLS = (
    "openStrings",
    "fretNotes",
    "tabReading",
    "sheetReading",
    "openChords",
    "rhythm",
    "melody",
    "strumming",
)
KIND_TO_SKILLS = {
    "tabToFret": ("fretNotes", "tabReading"),
    "noteName": ("openStrings", "fretNotes", "sheetReading"),
    "chordName": ("openChords",),
    "strumPattern": ("rhythm", "strumming"),
}
CHANCE_BY_KIND = {
    "tabToFret": 0.05,
    "noteName": 0.25,
    "chordName": 0.25,
    "strumPattern": 0.25,
}
BASE_EPOCH = datetime(2026, 1, 1, 8, 0, 0, tzinfo=timezone.utc)


def sigmoid(x: float | np.ndarray) -> float | np.ndarray:
    return 1.0 / (1.0 + np.exp(-np.clip(x, -30.0, 30.0)))


@dataclass
class SimulationConfig:
    n_learners: int = 800
    seed: int = 2026
    reference_day: int = 120
    shift: bool = False


def _format_ts(dt: datetime) -> str:
    return dt.strftime("%Y-%m-%dT%H:%M:%SZ")


def _inject_malformed_row(
    rng: np.random.Generator,
    base_row: dict[str, Any],
    ref_dt: datetime,
) -> tuple[dict[str, Any], str]:
    row = dict(base_row)
    mode = str(rng.choice(["too_fast", "too_slow", "future_ts", "unknown_kind"]))
    if mode == "too_fast":
        row["responseMs"] = int(rng.integers(10, 140))
    elif mode == "too_slow":
        row["responseMs"] = int(rng.integers(65_000, 180_000))
    elif mode == "future_ts":
        future_days = int(rng.integers(2, 30))
        future_dt = ref_dt + timedelta(days=future_days, hours=int(rng.integers(1, 12)))
        row["ts"] = _format_ts(future_dt)
        row["day"] = int((future_dt - BASE_EPOCH).days)
    else:
        row["kind"] = str(rng.choice(["unknownKind", "pitchMatch", ""]))
    row["truthTag"] = "malformed"
    row["noiseCategory"] = "row"
    return row, mode


def simulate_dataset(config: SimulationConfig) -> list[dict[str, Any]]:
    """Generate review event rows with interface-7 schema plus learner & truth tags."""
    rng = np.random.default_rng(config.seed)
    ref_dt = BASE_EPOCH + timedelta(days=config.reference_day, hours=23, minutes=59)

    if config.shift:
        # Shifted population: higher noise rate, longer irregular day gaps, higher fatigue/slips
        p_masher = 0.14
        p_afk = 0.10
        p_malformed = 0.04
        p_dup = 0.04
        p_skew = 0.03
        p_label_noise = 0.05
        gap_scale = 2.0
        base_slip_mean = 0.09
        half_life_mult = 0.70
        diff_shift = 0.35
        rt_shift = 1.25
    else:
        p_masher = 0.07
        p_afk = 0.05
        p_malformed = 0.015
        p_dup = 0.015
        p_skew = 0.012
        p_label_noise = 0.02
        gap_scale = 1.0
        base_slip_mean = 0.015
        half_life_mult = 1.0
        diff_shift = 0.0
        rt_shift = 1.0

    p_clean = 1.0 - p_masher - p_afk
    rows: list[dict[str, Any]] = []

    items_pool: list[tuple[str, str, str, float]] = []
    for kind in KINDS:
        skills = KIND_TO_SKILLS[kind]
        for idx in range(12):
            skill = skills[idx % len(skills)]
            diff = float(rng.normal(0.0, 0.55))
            items_pool.append((f"{kind}-{skill}-{idx:02d}", skill, kind, diff))

    for l_idx in range(config.n_learners):
        learner_id = f"L{l_idx:04d}"
        learner_type = str(
            rng.choice(["clean", "button_masher", "afk"], p=[p_clean, p_masher, p_afk])
        )

        # Latent learner ability & per-skill offset
        theta_global = float(rng.normal(0.30, 1.50))
        theta_skill = {s: theta_global + float(rng.normal(0.0, 0.45)) for s in SKILLS}
        base_half_life = float(np.clip(np.exp(0.75 + 0.45 * theta_global + rng.normal(0, 0.25)) * half_life_mult, 0.8, 16.0))
        learner_rt_scale = float(np.exp(rng.normal(0.0, 0.28)) * rt_shift)
        learner_slip = float(np.clip(rng.normal(base_slip_mean, 0.008), 0.003, 0.16))

        # Start day early enough that sessions fit within reference_day
        start_day = int(rng.integers(0, max(10, config.reference_day // 4)))
        current_day = start_day
        n_sessions = int(rng.integers(10, 19))

        # Per-item memory state
        item_last_day: dict[str, int] = {}
        item_successes: dict[str, int] = {}
        item_attempts: dict[str, int] = {}

        # Choose subset of active items for this learner
        n_items = int(rng.integers(8, 15))
        chosen_indices = rng.choice(len(items_pool), size=n_items, replace=False)
        active_items = [items_pool[i] for i in chosen_indices]

        for sess_idx in range(n_sessions):
            if sess_idx > 0:
                # Irregular day gaps: mixture of short (1-3d) and longer absences
                if rng.random() < (0.25 if not config.shift else 0.45):
                    gap = int(np.clip(np.round(rng.lognormal(mean=1.9, sigma=0.75) * gap_scale), 3, 65))
                else:
                    gap = int(np.clip(np.round(rng.exponential(1.8 * gap_scale)), 1, 10))
                current_day += gap

            if current_day > config.reference_day - 2:
                break

            session_hour = int(rng.integers(7, 22))
            session_min = int(rng.integers(0, 50))
            session_dt = BASE_EPOCH + timedelta(days=current_day, hours=session_hour, minutes=session_min)
            session_trials = int(rng.integers(5, 10))
            elapsed_sec = 0

            for trial_idx in range(session_trials):
                item_id, skill, kind, item_diff = active_items[int(rng.integers(0, len(active_items)))]
                prev_day = item_last_day.get(item_id)
                days_since = float(current_day - prev_day) if prev_day is not None else 0.0
                succ = item_successes.get(item_id, 0)
                att_idx = item_attempts.get(item_id, 0)
                chance = CHANCE_BY_KIND[kind]

                # Forgetting curve: half-life grows with successful reviews
                half_life = base_half_life * (1.0 + 0.90 * succ)
                eff_diff = item_diff + diff_shift
                if prev_day is None:
                    # First exposure: ability vs item difficulty
                    retrieval = float(sigmoid(2.0 * (theta_skill[skill] - eff_diff)))
                else:
                    decay = 0.5 ** (days_since / max(0.5, half_life))
                    base_strength = float(sigmoid(2.0 * (theta_skill[skill] - eff_diff) + 0.60 * np.log1p(succ)))
                    retrieval = base_strength * decay

                fatigue_penalty = 0.008 * trial_idx
                slip = float(np.clip(learner_slip + fatigue_penalty, 0.005, 0.25))
                p_true = chance + (1.0 - slip - chance) * retrieval
                p_true = float(np.clip(p_true, chance * 0.9, 0.99))

                # Determine behavior based on learner type
                skipped = bool(rng.random() < 0.035)
                if learner_type == "button_masher":
                    # Fast (160-430ms) & random guessing at chance accuracy
                    response_ms = int(np.clip(rng.normal(275.0, 55.0), 160, 460))
                    correct = bool(rng.random() < chance)
                    truth_tag = "button_masher"
                elif learner_type == "afk":
                    # Very slow response times (18s - 58s, occasionally >60s)
                    if rng.random() < 0.15:
                        response_ms = int(rng.integers(61_000, 95_000))
                    else:
                        response_ms = int(np.clip(rng.lognormal(np.log(28_000), 0.32), 16_000, 59_500))
                    correct = bool(rng.random() < p_true * 0.85)
                    truth_tag = "afk"
                else:
                    # Clean learner: response time correlates with retrieval difficulty & fatigue
                    log_rt = np.log(2600.0 * learner_rt_scale) + 0.55 * (1.0 - retrieval) + 0.03 * trial_idx
                    response_ms = int(np.clip(np.exp(log_rt + rng.normal(0.0, 0.28)), 450, 14_500))
                    correct = bool(rng.random() < p_true)
                    truth_tag = "clean"

                elapsed_sec += max(2, int(round(response_ms / 1000.0)) + int(rng.integers(1, 4)))
                event_dt = session_dt + timedelta(seconds=elapsed_sec)

                # Row-level label noise on non-skipped clean learners
                if learner_type == "clean" and not skipped and rng.random() < p_label_noise:
                    # Only flip strong-signal rows or arbitrary label corruption
                    correct = not correct
                    truth_tag = "label_noise"

                if skipped:
                    correct = False
                    if truth_tag == "clean":
                        truth_tag = "skipped"

                row: dict[str, Any] = {
                    "v": 1,
                    "ts": _format_ts(event_dt),
                    "day": int(current_day),
                    "item": item_id,
                    "skill": skill,
                    "kind": kind,
                    "correct": correct,
                    "responseMs": response_ms,
                    "attemptIndex": att_idx,
                    "skipped": skipped,
                    "learner": learner_id,
                    "learnerType": learner_type,
                    "truthTag": truth_tag,
                }

                # Inject malformed row noise
                if rng.random() < p_malformed:
                    bad_row, _ = _inject_malformed_row(rng, row, ref_dt)
                    rows.append(bad_row)
                    continue

                # Inject clock skew (timestamp/day mismatch or backward attempt order)
                if rng.random() < p_skew and att_idx > 0:
                    skew_row = dict(row)
                    skew_days = int(rng.choice([-45, -15, -7, 15]))
                    skew_dt = event_dt + timedelta(days=skew_days)
                    skew_row["ts"] = _format_ts(skew_dt)
                    if skew_days < 0 and rng.random() < 0.5:
                        skew_row["day"] = max(0, current_day + skew_days)
                        skew_row["attemptIndex"] = att_idx  # timestamp went backwards while attemptIndex rose
                    skew_row["truthTag"] = "clock_skew"
                    rows.append(skew_row)
                    continue

                rows.append(row)

                # Inject duplicated event
                if rng.random() < p_dup:
                    dup_row = dict(row)
                    dup_dt = event_dt + timedelta(milliseconds=int(rng.integers(100, 900)))
                    dup_row["ts"] = _format_ts(dup_dt)
                    dup_row["truthTag"] = "duplicate"
                    rows.append(dup_row)

                if not skipped:
                    item_last_day[item_id] = current_day
                    item_attempts[item_id] = att_idx + 1
                    if correct:
                        item_successes[item_id] = succ + 1

    return rows


def write_jsonl(rows: list[dict[str, Any]], path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8") as fh:
        for row in rows:
            fh.write(json.dumps(row, ensure_ascii=False) + "\n")


def main() -> None:
    parser = argparse.ArgumentParser(description="Simulate heterogeneous review event logs.")
    parser.add_argument("--out", default="Tools/review/sim-events.jsonl")
    parser.add_argument("--n-learners", type=int, default=800)
    parser.add_argument("--seed", type=int, default=2026)
    parser.add_argument("--reference-day", type=int, default=120)
    parser.add_argument("--shift", action="store_true")
    args = parser.parse_args()

    cfg = SimulationConfig(
        n_learners=args.n_learners,
        seed=args.seed,
        reference_day=args.reference_day,
        shift=args.shift,
    )
    rows = simulate_dataset(cfg)
    out_path = Path(args.out)
    write_jsonl(rows, out_path)
    print(f"Simulated {len(rows)} rows for {args.n_learners} learners (shift={args.shift}) -> {out_path}")


if __name__ == "__main__":
    main()
