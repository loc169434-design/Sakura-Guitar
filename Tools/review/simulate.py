#!/usr/bin/env python3
"""Simulate 2,400 heterogeneous guitar learners across the 62-lesson / 8-skill curriculum."""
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
SKILL_NORMALIZATION = {
    "openStrings": "openStrings",
    "fretNotes": "fretNotes",
    "tabReading": "tabReading",
    "sheetReading": "sheetReading",
    "openChords": "openChords",
    "chordChanges": "openChords",
    "barreChords": "openChords",
    "rhythm": "rhythm",
    "melody": "melody",
    "strumming": "strumming",
    "fingerpicking": "strumming",
}
SKILL_TO_KIND = {
    "openStrings": "tabToFret",
    "fretNotes": "tabToFret",
    "tabReading": "tabToFret",
    "sheetReading": "noteName",
    "melody": "noteName",
    "openChords": "chordName",
    "rhythm": "strumPattern",
    "strumming": "strumPattern",
}
KIND_TO_SKILLS = {
    "tabToFret": ("openStrings", "fretNotes", "tabReading"),
    "noteName": ("sheetReading", "melody"),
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
    n_learners: int = 2400
    seed: int = 2026
    reference_day: int = 150
    shift: bool = False
    curriculum_path: str | None = None


def _format_ts(dt: datetime) -> str:
    return dt.strftime("%Y-%m-%dT%H:%M:%SZ")


def _load_curriculum_items_pool(
    rng: np.random.Generator,
    curriculum_path: str | None = None,
) -> list[tuple[str, str, str, float, int]]:
    """Build review item pool from the 62-lesson / 29-song / 15-drill curriculum across 8 skills."""
    root = Path(__file__).resolve().parents[2]
    cand = Path(curriculum_path) if curriculum_path else (root / "Sakura Guitar" / "Resources" / "guitar-curriculum.json")

    by_kind: dict[str, list[tuple[str, str, str, float, int]]] = {k: [] for k in KINDS}
    if cand.exists():
        doc = json.loads(cand.read_text(encoding="utf-8"))
        stage_by_item: dict[str, int] = {}
        for st in doc.get("stages", []):
            st_idx = int(st.get("index", 1))
            for item_id in st.get("items", []):
                stage_by_item[str(item_id)] = st_idx

        for lesson in doc.get("lessons", []):
            lid = str(lesson["id"])
            st_idx = int(lesson.get("stage") or stage_by_item.get(lid, 5))
            raw_skills = lesson.get("skills") or ["openStrings"]
            mapped_skills = []
            for rs in raw_skills:
                ms = SKILL_NORMALIZATION.get(str(rs), "openStrings")
                if ms not in mapped_skills:
                    mapped_skills.append(ms)
            for ms in mapped_skills:
                kind = SKILL_TO_KIND[ms]
                stage_center = (st_idx - 5.5) * 0.16
                diff = float(np.clip(stage_center + rng.normal(0.0, 0.38), -1.45, 1.65))
                by_kind[kind].append((lid, ms, kind, diff, st_idx))

        for drill in doc.get("drills", []):
            did = str(drill["id"])
            st_idx = int(stage_by_item.get(did, 4))
            ms = SKILL_NORMALIZATION.get(str(drill.get("skill", "openStrings")), "openStrings")
            kind = SKILL_TO_KIND[ms]
            stage_center = (st_idx - 5.5) * 0.15
            diff = float(np.clip(stage_center + rng.normal(0.0, 0.35), -1.45, 1.55))
            by_kind[kind].append((did, ms, kind, diff, st_idx))

    # Ensure every kind has adequate items (fallback if standalone without curriculum JSON)
    for kind in KINDS:
        if len(by_kind[kind]) < 8:
            skills = KIND_TO_SKILLS[kind]
            for idx in range(16):
                skill = skills[idx % len(skills)]
                st_idx = 1 + (idx % 12)
                diff = float((st_idx - 5.5) * 0.15 + rng.normal(0.0, 0.38))
                by_kind[kind].append((f"{kind}-{skill}-{idx:02d}", skill, kind, diff, st_idx))

    pool: list[tuple[str, str, str, float, int]] = []
    for kind in KINDS:
        pool.extend(by_kind[kind])
    return pool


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
        # Shifted population: higher noise rate, longer irregular/Tet breaks, higher fatigue/slips
        p_masher = 0.14
        p_afk = 0.10
        p_malformed = 0.04
        p_dup = 0.04
        p_skew = 0.03
        p_label_noise = 0.045
        p_rapid_burst_session = 0.14
        p_tet_break = 0.55
        gap_scale = 1.9
        base_slip_mean = 0.085
        half_life_mult = 0.72
        diff_shift = 0.32
        rt_shift = 1.24
    else:
        p_masher = 0.07
        p_afk = 0.05
        p_malformed = 0.015
        p_dup = 0.015
        p_skew = 0.012
        p_label_noise = 0.015
        p_rapid_burst_session = 0.07
        p_tet_break = 0.32
        gap_scale = 1.0
        base_slip_mean = 0.016
        half_life_mult = 1.0
        diff_shift = 0.0
        rt_shift = 1.0

    p_clean = 1.0 - p_masher - p_afk
    rows: list[dict[str, Any]] = []

    items_pool = _load_curriculum_items_pool(rng, config.curriculum_path)
    items_by_kind: dict[str, list[tuple[str, str, str, float, int]]] = {k: [] for k in KINDS}
    for it in items_pool:
        items_by_kind[it[2]].append(it)

    for l_idx in range(config.n_learners):
        learner_id = f"L{l_idx:04d}"
        learner_type = str(
            rng.choice(["clean", "button_masher", "afk"], p=[p_clean, p_masher, p_afk])
        )

        # Latent learner ability & per-skill offset across the 8 skills
        theta_global = float(rng.normal(0.28, 1.45))
        theta_skill = {s: theta_global + float(rng.normal(0.0, 0.45)) for s in SKILLS}
        base_half_life = float(
            np.clip(
                np.exp(0.75 + 0.44 * theta_global + rng.normal(0.0, 0.26)) * half_life_mult,
                0.8,
                18.0,
            )
        )
        learner_rt_scale = float(np.exp(rng.normal(0.0, 0.28)) * rt_shift)
        learner_slip = float(np.clip(rng.normal(base_slip_mean, 0.009), 0.003, 0.16))
        learner_guess_mult = float(np.clip(rng.normal(1.0, 0.08), 0.82, 1.18))
        weekend_warrior = bool(rng.random() < 0.28)
        takes_tet_break = bool(rng.random() < p_tet_break)
        tet_break_session = int(rng.integers(4, 10))

        # Start day early enough that sessions fit within reference_day
        start_day = int(rng.integers(0, max(10, config.reference_day // 5)))
        current_day = start_day
        n_sessions = int(rng.integers(10, 19))

        # Per-(item, skill) memory state
        item_last_day: dict[str, int] = {}
        item_successes: dict[str, int] = {}
        item_attempts: dict[str, int] = {}

        # Choose balanced active curriculum items across all 4 prompt kinds tailored to learner stage reach
        max_stage = int(np.clip(np.round(5.5 + 3.2 * theta_global), 2, 12))
        active_items: list[tuple[str, str, str, float, int]] = []
        for kind in KINDS:
            eligible = [it for it in items_by_kind[kind] if it[4] <= max_stage]
            if len(eligible) < 3:
                eligible = items_by_kind[kind]
            k_pick = min(len(eligible), int(rng.integers(3, 5)))
            pick_idx = rng.choice(len(eligible), size=k_pick, replace=False)
            for pi in pick_idx:
                active_items.append(eligible[int(pi)])

        for sess_idx in range(n_sessions):
            if sess_idx > 0:
                if takes_tet_break and sess_idx == tet_break_session:
                    # 7-18 day Tet / holiday break
                    gap = int(rng.integers(7, 19))
                elif weekend_warrior and (sess_idx % 2 == 1):
                    # Practice Sat & Sun (1d gap), then 5-6d weekday break
                    gap = int(rng.integers(5, 7))
                elif rng.random() < (0.22 if not config.shift else 0.42):
                    gap = int(np.clip(np.round(rng.lognormal(mean=1.85, sigma=0.72) * gap_scale), 3, 65))
                else:
                    gap = int(np.clip(np.round(rng.exponential(1.75 * gap_scale)), 1, 9))
                current_day += gap

            if current_day > config.reference_day - 2:
                break

            session_hour = int(rng.integers(7, 22))
            session_min = int(rng.integers(0, 50))
            session_dt = BASE_EPOCH + timedelta(days=current_day, hours=session_hour, minutes=session_min)
            session_trials = int(rng.integers(6, 11))
            elapsed_sec = 0

            # Optional transient rapid-guess bot burst inside a clean learner session (3-4 consecutive trials)
            burst_range: set[int] = set()
            if learner_type == "clean" and session_trials >= 7 and rng.random() < p_rapid_burst_session:
                b_start = int(rng.integers(1, session_trials - 4))
                b_len = int(rng.integers(3, 5))
                burst_range = set(range(b_start, min(session_trials, b_start + b_len)))
            burst_base_ms = int(rng.integers(205, 275))

            for trial_idx in range(session_trials):
                item_id, skill, kind, item_diff, _ = active_items[int(rng.integers(0, len(active_items)))]
                prev_day = item_last_day.get(item_id)
                days_since = float(current_day - prev_day) if prev_day is not None else 0.0
                succ = item_successes.get(item_id, 0)
                att_idx = item_attempts.get(item_id, 0)
                base_chance = CHANCE_BY_KIND[kind]
                chance = float(np.clip(base_chance * learner_guess_mult, 0.02, 0.35))

                # Forgetting curve: half-life grows with successful spaced reviews
                half_life = base_half_life * (1.0 + 0.88 * succ)
                eff_diff = item_diff + diff_shift
                if prev_day is None:
                    retrieval = float(sigmoid(2.0 * (theta_skill[skill] - eff_diff)))
                else:
                    decay = 0.5 ** (days_since / max(0.5, half_life))
                    base_strength = float(
                        sigmoid(2.0 * (theta_skill[skill] - eff_diff) + 0.60 * np.log1p(succ))
                    )
                    retrieval = base_strength * decay

                fatigue_penalty = 0.007 * trial_idx
                slip = float(np.clip(learner_slip + fatigue_penalty, 0.004, 0.25))
                p_true = chance + (1.0 - slip - chance) * retrieval
                p_true = float(np.clip(p_true, base_chance * 0.85, 0.99))

                skipped = bool(rng.random() < 0.032)
                if learner_type == "button_masher":
                    response_ms = int(np.clip(rng.normal(290.0, 62.0), 160, 465))
                    correct = bool(rng.random() < base_chance)
                    truth_tag = "button_masher"
                elif learner_type == "afk":
                    if rng.random() < 0.15:
                        response_ms = int(rng.integers(61_000, 95_000))
                    else:
                        response_ms = int(np.clip(rng.lognormal(np.log(28_000), 0.32), 16_000, 59_500))
                    correct = bool(rng.random() < p_true * 0.85)
                    truth_tag = "afk"
                elif trial_idx in burst_range and not skipped:
                    # Transient mechanical rapid-guess burst (cadence std < 20ms)
                    response_ms = int(np.clip(burst_base_ms + rng.normal(0.0, 11.0), 175, 315))
                    correct = bool(rng.random() < base_chance)
                    truth_tag = "rapid_burst"
                else:
                    log_rt = (
                        np.log(2550.0 * learner_rt_scale)
                        + 0.55 * (1.0 - retrieval)
                        + 0.028 * trial_idx
                    )
                    response_ms = int(np.clip(np.exp(log_rt + rng.normal(0.0, 0.27)), 450, 14_800))
                    correct = bool(rng.random() < p_true)
                    truth_tag = "clean"

                elapsed_sec += max(2, int(round(response_ms / 1000.0)) + int(rng.integers(1, 4)))
                event_dt = session_dt + timedelta(seconds=elapsed_sec)

                # Row-level label noise on non-skipped clean trials
                if truth_tag == "clean" and not skipped and rng.random() < p_label_noise:
                    correct = not correct
                    truth_tag = "label_noise"

                if skipped:
                    correct = False
                    if truth_tag in ("clean", "rapid_burst"):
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
                        skew_row["attemptIndex"] = att_idx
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
    parser.add_argument("--n-learners", type=int, default=2400)
    parser.add_argument("--seed", type=int, default=2026)
    parser.add_argument("--reference-day", type=int, default=150)
    parser.add_argument("--curriculum", default=None)
    parser.add_argument("--shift", action="store_true")
    args = parser.parse_args()

    cfg = SimulationConfig(
        n_learners=args.n_learners,
        seed=args.seed,
        reference_day=args.reference_day,
        shift=args.shift,
        curriculum_path=args.curriculum,
    )
    rows = simulate_dataset(cfg)
    out_path = Path(args.out)
    write_jsonl(rows, out_path)
    print(f"Simulated {len(rows)} rows for {args.n_learners} learners (shift={args.shift}) -> {out_path}")


if __name__ == "__main__":
    main()
