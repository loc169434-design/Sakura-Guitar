#!/usr/bin/env python3
"""Verify song melodies against external references, check playability & strum styles, and render Karplus-Strong WAVs."""
from __future__ import annotations

import argparse
import json
import math
import shutil
import wave
from collections import Counter
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent
REPO_ROOT = ROOT.parents[1]
CURRICULUM_PATH = REPO_ROOT / "Sakura Guitar" / "Resources" / "guitar-curriculum.json"
REFS_DIR = ROOT / "references"
OUT_WAV_DIR = ROOT / "out"
REPORT_PATH = ROOT / "melody-report.json"

PITCH_THRESHOLD = 0.90
RHYTHM_THRESHOLD = 0.75
KEY_THRESHOLD = 0.90

# Documented strum-style stroke sequences (one bar) for the 9 strum-style lessons
STRUM_STYLE_TABLE = {
    "pop": {
        "strokes": ["d", "d", "u", "u", "d", "u"],
        "description": "Pop 4/4 (D - D U - U D U): upbeat eighth-note groove on beats 1, 2, 2&, 3&, 4, 4&.",
    },
    "ballad": {
        "strokes": ["d", "d", "u", "u", "d", "d", "u"],
        "description": "Ballad 4/4 (D_bass - D U - U D d u): warm bass beat 1 with 16th-note turnaround on 4&.",
    },
    "slowrock": {
        "strokes": ["d", "d", "u", "d", "d", "u"],
        "description": "Slow Rock 6/8 (D_bass d u D d u): steady 6-eighth pulse accenting beats 1 and 4.",
    },
    "valse": {
        "strokes": [None, "d", "d"],
        "description": "Valse 3/4 (p - d - d): thumb bass on beat 1 followed by two light treble downstrokes.",
    },
    "bolero": {
        "strokes": [None, "d", "u", None, "d", None, "d", None, "d"],
        "description": "Bolero 4/4 (p d u P2 d p d P2 d): Vietnamese bolero bass-lead with quick 16th D-U pickup.",
    },
    "reggae": {
        "strokes": [None, "d", "d", None, "d", "d"],
        "description": "Reggae 4/4 (p d - d p d - d): bass anchors on 1 & 3 with short staccato offbeat chops on &.",
    },
    "bossa": {
        "strokes": [None, None, None, None, None, None],
        "description": "Bossa Nova 4/4 (p+ima - ima - P2 - ima - p - p+ima): syncopated thumb bass and treble plucks.",
    },
    "rumba": {
        "strokes": ["d", "u", "d", "u", "d", "u", "d", "u"],
        "description": "Rumba Flamenca 4/4: syncopated 16th-note D-U feel accenting the 2& and 3a pushes.",
    },
    "flamenco": {
        "strokes": ["d", "d", "d", "u", "d", "d", "d", "d", "u", "d", "u"],
        "description": "Flamenco Rasgueado 4/4: fast 16th-note 3-finger down roll + upstroke on beats 1 and 3.",
    },
}


def extract_lesson_melody(lesson: dict) -> tuple[list[tuple[int, float]], list[float], float]:
    """Highest-pitched note at each onset, returning (notes, relative_onsets, total_span_beats)."""
    tuning = lesson["tuningMidiByStringFromSixToOne"]
    tpb = lesson["ticksPerBeat"]
    events = lesson["events"]
    if not events:
        return [], [], 0.0
    first_onset = events[0]["startTick"] / tpb
    last_end = (events[-1]["startTick"] + events[-1]["durationTick"]) / tpb
    total_span = last_end - first_onset
    out: list[tuple[int, float]] = []
    onsets: list[float] = []
    for idx, ev in enumerate(events):
        onset_beat = ev["startTick"] / tpb
        next_beat = (
            events[idx + 1]["startTick"] / tpb
            if idx + 1 < len(events)
            else (ev["startTick"] + ev["durationTick"]) / tpb
        )
        dur = round(next_beat - onset_beat, 4)
        midi = max(tuning[6 - n["string"]] + n["fret"] for n in ev["notes"])
        if dur > 0:
            out.append((midi, dur))
            onsets.append(onset_beat - first_onset)
    return out, onsets, total_span


def nw_align_intervals(ref_ints: list[int], les_ints: list[int]) -> list[tuple[int, int, bool]]:
    """Needleman-Wunsch alignment over octave-folded interval sequences."""
    n, m = len(ref_ints), len(les_ints)
    match_score = 2
    mismatch_penalty = -1
    gap_penalty = -1

    dp = [[0] * (m + 1) for _ in range(n + 1)]
    bt = [[0] * (m + 1) for _ in range(n + 1)]  # 0=diag, 1=up, 2=left
    for i in range(1, n + 1):
        dp[i][0] = i * gap_penalty
        bt[i][0] = 1
    for j in range(1, m + 1):
        dp[0][j] = j * gap_penalty
        bt[0][j] = 2

    for i in range(1, n + 1):
        for j in range(1, m + 1):
            s = match_score if ref_ints[i - 1] == les_ints[j - 1] else mismatch_penalty
            diag = dp[i - 1][j - 1] + s
            up = dp[i - 1][j] + gap_penalty
            left = dp[i][j - 1] + gap_penalty
            best = max(diag, up, left)
            dp[i][j] = best
            if best == diag:
                bt[i][j] = 0
            elif best == up:
                bt[i][j] = 1
            else:
                bt[i][j] = 2

    aligned: list[tuple[int, int, bool]] = []
    i, j = n, m
    while i > 0 or j > 0:
        move = bt[i][j]
        if i > 0 and j > 0 and move == 0:
            aligned.append((i - 1, j - 1, ref_ints[i - 1] == les_ints[j - 1]))
            i -= 1
            j -= 1
        elif i > 0 and (j == 0 or move == 1):
            i -= 1
        else:
            j -= 1
    aligned.reverse()
    return aligned


def score_melody(
    ref_notes: list[tuple[int, float]],
    les_notes: list[tuple[int, float]],
    les_onsets: list[float],
    les_total: float,
) -> tuple[float, float, float, int]:
    """Compute (pitch, rhythm, key, transposition_delta)."""
    ref_ints = [(ref_notes[i + 1][0] - ref_notes[i][0]) % 12 for i in range(len(ref_notes) - 1)]
    les_ints = [(les_notes[i + 1][0] - les_notes[i][0]) % 12 for i in range(len(les_notes) - 1)]

    aligned = nw_align_intervals(ref_ints, les_ints)
    matched_ref_notes: set[int] = set()
    note_pairs: dict[int, int] = {}
    for ri, li, is_match in aligned:
        if is_match:
            matched_ref_notes.add(ri)
            matched_ref_notes.add(ri + 1)
            note_pairs.setdefault(ri, li)
            note_pairs[ri + 1] = li + 1

    pitch_score = len(matched_ref_notes) / max(1, len(ref_notes))

    # Onset times normalized to [0, total]
    ref_onsets = [0.0]
    for _, b in ref_notes[:-1]:
        ref_onsets.append(ref_onsets[-1] + b)
    ref_total = sum(b for _, b in ref_notes)

    scale_factor = ref_total / max(1e-6, les_total)
    rhythm_hits = 0
    for ri, li in note_pairs.items():
        if abs(ref_onsets[ri] - les_onsets[li] * scale_factor) <= 0.125 + 1e-6:
            rhythm_hits += 1
    rhythm_score = rhythm_hits / max(1, len(ref_notes))

    # Key score using modal transposition across matched pairs
    if note_pairs:
        deltas = [(les_notes[li][0] - ref_notes[ri][0]) % 12 for ri, li in note_pairs.items()]
        delta = Counter(deltas).most_common(1)[0][0]
    else:
        delta = 0
    ref_pcs = {(m + delta) % 12 for m, _ in ref_notes}
    in_key = sum(1 for m, _ in les_notes if (m % 12) in ref_pcs)
    key_score = in_key / max(1, len(les_notes))

    return pitch_score, rhythm_score, key_score, delta


def check_playability(lessons: list[dict], credited_ids: set[str]) -> list[str]:
    errors = []
    for lesson in lessons:
        lid = lesson["id"]
        is_credited = lid in credited_ids
        for ev_idx, ev in enumerate(lesson["events"]):
            frets = [n["fret"] for n in ev["notes"]]
            if any(f < 0 or f > 24 for f in frets):
                errors.append(f"{lid} ev {ev_idx}: fret out of 0..24: {frets}")
            if is_credited and any(f > 5 for f in frets):
                errors.append(f"{lid} ev {ev_idx}: credited first-position fret > 5: {frets}")
            pressed = [f for f in frets if f > 0]
            if pressed and max(pressed) - min(pressed) > 4:
                errors.append(f"{lid} ev {ev_idx}: simultaneous span > 4 frets: {pressed}")
    return errors


def check_strum_styles(lessons: list[dict]) -> list[str]:
    errors = []
    styled = [l for l in lessons if l.get("style")]
    if len(styled) < 8:
        errors.append(f"Expected >= 8 styled lessons, got {len(styled)}")
    for lesson in styled:
        style = lesson["style"]
        if style not in STRUM_STYLE_TABLE:
            errors.append(f"{lesson['id']}: undocumented style {style}")
            continue
        expected = STRUM_STYLE_TABLE[style]["strokes"]
        tpb = lesson["ticksPerBeat"]
        bar_ticks = tpb * lesson["meter"][0] * 4 // lesson["meter"][1]
        bar1 = [ev for ev in lesson["events"] if ev["startTick"] < bar_ticks]
        actual = [ev.get("stroke") for ev in bar1]
        if actual != expected:
            errors.append(f"{lesson['id']} ({style}): strokes {actual} != expected {expected}")
    return errors


def karplus_strong(freq: float, duration_s: float, sr: int = 22050, decay: float = 0.996) -> np.ndarray:
    n_samples = max(1, int(duration_s * sr))
    period = max(2, int(round(sr / max(20.0, freq))))
    rng = np.random.default_rng(int(round(freq * 100)))
    buf = rng.uniform(-0.5, 0.5, period).astype(np.float64)
    out = np.empty(n_samples, dtype=np.float64)
    for i in range(n_samples):
        idx = i % period
        nxt = (idx + 1) % period
        val = 0.5 * (buf[idx] + buf[nxt]) * decay
        buf[idx] = val
        out[i] = val
    fade = min(220, n_samples // 4)
    if fade > 0:
        out[-fade:] *= np.linspace(1.0, 0.0, fade)
    return out


def render_notes_wav(events_list: list[tuple[float, list[int], float]], tempo: int, out_path: Path, sr: int = 22050) -> None:
    sec_per_beat = 60.0 / tempo
    total_beats = max((start + dur for start, _, dur in events_list), default=1.0)
    total_samples = int((total_beats * sec_per_beat + 0.5) * sr)
    mix = np.zeros(total_samples, dtype=np.float64)
    for start_b, midis, dur_b in events_list:
        start_idx = int(start_b * sec_per_beat * sr)
        ring_s = max(0.25, dur_b * sec_per_beat + 0.15)
        gain = 0.45 / math.sqrt(max(1, len(midis)))
        for midi in midis:
            freq = 440.0 * (2.0 ** ((midi - 69) / 12.0))
            tone = karplus_strong(freq, ring_s, sr=sr) * gain
            end_idx = min(total_samples, start_idx + len(tone))
            mix[start_idx:end_idx] += tone[: end_idx - start_idx]
    peak = np.max(np.abs(mix))
    if peak > 0.95:
        mix = mix * (0.95 / peak)
    pcm = np.clip(mix * 32767.0, -32767, 32767).astype(np.int16)
    with wave.open(str(out_path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())


def render_song_wavs(lesson: dict, ref_notes: list[tuple[int, float]], delta: int, out_dir: Path, artifact_dir: Path | None) -> None:
    tuning = lesson["tuningMidiByStringFromSixToOne"]
    tpb = lesson["ticksPerBeat"]
    tempo = lesson["tempo"]
    les_events = [
        (
            ev["startTick"] / tpb,
            [tuning[6 - n["string"]] + n["fret"] for n in ev["notes"]],
            ev["durationTick"] / tpb,
        )
        for ev in lesson["events"]
    ]
    # Transpose reference to lesson register
    les_midis = [max(m) for _, m, _ in les_events]
    ref_mean = sum(m for m, _ in ref_notes) / max(1, len(ref_notes))
    les_mean = sum(les_midis) / max(1, len(les_midis))
    shift = round((les_mean - ref_mean - delta) / 12.0) * 12 + delta

    ref_events = []
    t = 0.0
    for m, dur in ref_notes:
        ref_events.append((t, [m + shift], dur))
        t += dur

    les_wav = out_dir / f"{lesson['id']}.wav"
    ref_wav = out_dir / f"{lesson['id']}-ref.wav"
    render_notes_wav(les_events, tempo, les_wav)
    render_notes_wav(ref_events, tempo, ref_wav)
    if artifact_dir is not None:
        artifact_dir.mkdir(parents=True, exist_ok=True)
        shutil.copy2(les_wav, artifact_dir / les_wav.name)
        shutil.copy2(ref_wav, artifact_dir / ref_wav.name)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--artifact-dir", type=Path, default=None)
    parser.add_argument("--no-wav", action="store_true")
    args = parser.parse_args()

    curriculum = json.loads(CURRICULUM_PATH.read_text(encoding="utf-8"))
    lessons = curriculum["lessons"]
    credited = [l for l in lessons if l.get("credit")]
    credited_ids = {l["id"] for l in credited}

    play_errors = check_playability(lessons, credited_ids)
    strum_errors = check_strum_styles(lessons)
    if play_errors:
        print("PLAYABILITY ERRORS:")
        for e in play_errors:
            print(" ", e)
    if strum_errors:
        print("STRUM STYLE ERRORS:")
        for e in strum_errors:
            print(" ", e)

    OUT_WAV_DIR.mkdir(parents=True, exist_ok=True)
    report: dict[str, dict] = {}
    all_passed = not play_errors and not strum_errors

    for lesson in credited:
        lid = lesson["id"]
        ref_path = REFS_DIR / f"{lid}.json"
        if not ref_path.exists():
            print(f"{lid:24s} | MISSING REFERENCE")
            report[lid] = {"pitch": 0.0, "rhythm": 0.0, "key": 0.0, "passed": False, "source_url": None}
            all_passed = False
            continue
        ref_doc = json.loads(ref_path.read_text(encoding="utf-8"))
        ref_notes = [(int(m), float(b)) for m, b in ref_doc["notes"]]
        les_notes, les_onsets, les_total = extract_lesson_melody(lesson)
        pitch_s, rhythm_s, key_s, delta = score_melody(ref_notes, les_notes, les_onsets, les_total)
        passed = pitch_s >= PITCH_THRESHOLD and rhythm_s >= RHYTHM_THRESHOLD and key_s >= KEY_THRESHOLD
        if not passed:
            all_passed = False
        report[lid] = {
            "pitch": round(pitch_s, 4),
            "rhythm": round(rhythm_s, 4),
            "key": round(key_s, 4),
            "passed": passed,
            "source_url": ref_doc["source_url"],
        }
        status = "PASS" if passed else "FAIL"
        print(f"{lid:24s} | pitch={pitch_s:.3f} rhythm={rhythm_s:.3f} key={key_s:.3f} | {status}")
        if not args.no_wav:
            render_song_wavs(lesson, ref_notes, delta, OUT_WAV_DIR, args.artifact_dir)

    REPORT_PATH.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(f"\nWrote {REPORT_PATH} ({sum(1 for r in report.values() if r['passed'])}/{len(report)} passed)")
    if not all_passed:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
