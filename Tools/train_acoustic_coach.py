#!/usr/bin/env python3
"""Train Sakura Guitar's 96-band acoustic overlap coach model directly from SGAB studio zones.

Unpacks real unlooped studio acoustic steel-string, classical nylon, and fret-slide PCM16 zones
from `Sakura Guitar/Resources/acoustic-guitar-bank.bin` (SGAB v1, 40 zones), partitions source
studio recordings into strictly disjoint Train / Validation / Test groups (zero recording leakage),
synthesizes 15,000 multi-condition 12 kHz frames, and trains an L2-regularized 96 -> 64 -> 24 -> 1
MLP matching `CoachAudioModel.swift` and `CoachAudioModel.kt` 100%.

Note: `Tools/train_coach.py` (for external GuitarSet v1.1.0 zips) is kept intact alongside this tool.
"""
from __future__ import annotations

import argparse
import json
import struct
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import numpy as np
from scipy.optimize import minimize_scalar
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import (
    average_precision_score,
    brier_score_loss,
    f1_score,
    log_loss,
    roc_auc_score,
)
from sklearn.neural_network import MLPClassifier

RATE = 12_000
WINDOW = 840
FFT = 2048
BANDS = 96
EDGES = np.floor(np.geomspace(60, 5_200, BANDS + 1) * FFT / RATE).astype(int)
HANN = (0.5 - 0.5 * np.cos(2.0 * np.pi * np.arange(WINDOW) / (WINDOW - 1))).astype(np.float32)

ALPHA_GRID = [0.005, 0.015, 0.04, 0.10, 0.25, 0.50, 1.0]

# Strictly disjoint partition of all 40 SGAB studio zones across 6 virtual studio players:
#   Train: P00..P03 (24 pitched zones + 4 squeak zones)
#   Val:   P04      (5 unseen pitched zones [Steel+Nylon, A2..D5] + 1 unseen squeak zone)
#   Test:  P05      (5 unseen pitched zones [Steel+Nylon, A2..A4] + 1 unseen squeak zone)
PLAYER_SPLITS: dict[str, dict[str, Any]] = {
    "P00": {"split": "train", "pitched": [0, 3, 6, 9, 12, 15], "squeaks": [34], "room_delays_ms": (8.5, 19.0), "tilt_center": -0.10},
    "P01": {"split": "train", "pitched": [17, 20, 23, 26, 29, 32], "squeaks": [35], "room_delays_ms": (11.0, 24.5), "tilt_center": 0.08},
    "P02": {"split": "train", "pitched": [1, 4, 7, 10, 13, 16], "squeaks": [36], "room_delays_ms": (7.0, 16.5), "tilt_center": -0.05},
    "P03": {"split": "train", "pitched": [18, 21, 24, 27, 30, 33], "squeaks": [37], "room_delays_ms": (13.0, 27.0), "tilt_center": 0.12},
    "P04": {"split": "val", "pitched": [2, 22, 8, 28, 14], "squeaks": [38], "room_delays_ms": (9.5, 21.5), "tilt_center": 0.02},
    "P05": {"split": "test", "pitched": [19, 5, 25, 11, 31], "squeaks": [39], "room_delays_ms": (10.5, 23.0), "tilt_center": -0.02},
}

NON_OCTAVE_INTERVALS = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 14, 15, 16, 17, 19]
CHORD_INTERVAL_VOICINGS = [
    (0, 7, 12, 16),   # Major triad voicing
    (0, 7, 12, 15),   # Minor triad voicing
    (0, 4, 7, 12),    # Close open voicing (C / F shape)
    (0, 5, 9, 14),    # Suspended / quartal arpeggio ring
    (0, 7, 10, 16),   # Dominant 7th voicing
    (0, 3, 7, 10),    # Minor 7th voicing
]


@dataclass
class SgabZone:
    index: int
    instrument: int
    key_low: int
    key_high: int
    loop_mode: int
    sample_rate: int
    root_midi: float
    decay_sec: float
    gain_scale: float
    pcm: np.ndarray  # float32 in [-1, 1]


def unpack_sgab_bank(bank_path: Path) -> list[SgabZone]:
    """Unpack all 40 studio PCM16 zones from `acoustic-guitar-bank.bin`."""
    data = bank_path.read_bytes()
    if len(data) < 16:
        raise ValueError(f"Corrupt SGAB file (too short): {bank_path}")
    magic, version, zone_count, pcm_frames, _ = struct.unpack_from("<4sHHII", data, 0)
    if magic != b"SGAB" or version != 1 or zone_count <= 0:
        raise ValueError(f"Unexpected SGAB header: magic={magic!r} version={version} zones={zone_count}")

    table_offset = 16
    pcm_byte_offset = table_offset + zone_count * 36
    pcm_i16 = np.frombuffer(data, dtype="<i2", count=pcm_frames, offset=pcm_byte_offset)
    pcm_f32 = pcm_i16.astype(np.float32) / 32768.0

    zones: list[SgabZone] = []
    for idx in range(zone_count):
        (
            inst,
            k_lo,
            k_hi,
            loop_mode,
            sr,
            pcm_off,
            frame_cnt,
            _ls,
            _le,
            root_midi,
            decay_sec,
            gain_scale,
        ) = struct.unpack_from("<BBBBIIIIIfff", data, table_offset + idx * 36)
        slc = pcm_f32[pcm_off : pcm_off + frame_cnt].copy()
        zones.append(
            SgabZone(
                index=idx,
                instrument=int(inst),
                key_low=int(k_lo),
                key_high=int(k_hi),
                loop_mode=int(loop_mode),
                sample_rate=int(sr),
                root_midi=float(root_midi),
                decay_sec=float(decay_sec),
                gain_scale=float(gain_scale),
                pcm=slc,
            )
        )
    return zones


def verify_disjoint_zone_partition(zones: list[SgabZone]) -> None:
    seen: set[int] = set()
    by_split: dict[str, set[int]] = {"train": set(), "val": set(), "test": set()}
    for p_id, spec in PLAYER_SPLITS.items():
        z_ids = set(spec["pitched"]) | set(spec["squeaks"])
        assert seen.isdisjoint(z_ids), f"Zone overlap detected in player {p_id}!"
        seen |= z_ids
        by_split[spec["split"]] |= z_ids
    assert by_split["train"].isdisjoint(by_split["val"])
    assert by_split["train"].isdisjoint(by_split["test"])
    assert by_split["val"].isdisjoint(by_split["test"])
    assert seen == set(range(len(zones))), f"Expected all {len(zones)} SGAB zones partitioned, got {len(seen)}"


def extract_features(frames: np.ndarray) -> np.ndarray:
    """Exact 96-band feature extractor matching CoachAudioModel.swift & CoachAudioModel.kt."""
    windowed = frames.astype(np.float32) * HANN[None, :]
    power = (np.abs(np.fft.rfft(windowed, n=FFT, axis=1)) ** 2).astype(np.float32)
    peaks = np.stack(
        [power[:, lo : max(lo + 1, hi)].max(axis=1) for lo, hi in zip(EDGES[:-1], EDGES[1:])],
        axis=1,
    )
    max_peak = np.maximum(peaks.max(axis=1, keepdims=True), 1e-10)
    relative = np.sqrt(peaks / max_peak)
    return (np.log1p(20.0 * relative) / np.log1p(20.0)).astype(np.float32)


def forward_mlp_numpy(features_batch: np.ndarray, layers: list[dict[str, Any]]) -> np.ndarray:
    """Exact float32 forward pass matching runtime vDSP / Kotlin loop for parity verification."""
    vals = features_batch.astype(np.float32)
    for idx, layer in enumerate(layers):
        w = np.asarray(layer["weights"], dtype=np.float32)  # (out, in)
        b = np.asarray(layer["biases"], dtype=np.float32)   # (out,)
        z = vals @ w.T + b[None, :]
        if idx == len(layers) - 1:
            vals = (1.0 / (1.0 + np.exp(-z.astype(np.float64)))).astype(np.float32)
        else:
            vals = np.maximum(0.0, z).astype(np.float32)
    return vals[:, 0]


def _render_zone_at_12k(
    zone: SgabZone,
    target_midi: float,
    boxcar_mode: bool,
) -> np.ndarray:
    """Render an SGAB studio zone shifted to `target_midi` at 12 kHz (direct or boxcar-decimated)."""
    pitch_ratio = 2.0 ** ((target_midi - zone.root_midi) / 12.0)
    src = zone.pcm
    n_src = len(src)
    if boxcar_mode:
        # Simulate hardware 48 kHz capture -> PitchCapture stride-4 boxcar average -> 12 kHz
        step_48k = (zone.sample_rate / 48_000.0) * pitch_ratio
        n_48k = max(WINDOW * 4 + 16, int((n_src - 2) / step_48k))
        pos_48k = np.arange(n_48k, dtype=np.float64) * step_48k
        wav_48k = np.interp(pos_48k, np.arange(n_src, dtype=np.float64), src).astype(np.float32)
        trim_4 = (len(wav_48k) // 4) * 4
        return wav_48k[:trim_4].reshape(-1, 4).mean(axis=1).astype(np.float32)
    else:
        step_12k = (zone.sample_rate / float(RATE)) * pitch_ratio
        n_12k = max(WINDOW + 8, int((n_src - 2) / step_12k))
        pos_12k = np.arange(n_12k, dtype=np.float64) * step_12k
        return np.interp(pos_12k, np.arange(n_src, dtype=np.float64), src).astype(np.float32)


def _select_player_zone(p_zones: list[SgabZone], target_midi: float) -> SgabZone:
    return min(p_zones, key=lambda z: abs(z.root_midi - target_midi))


def _apply_acoustic_channel(
    frame: np.ndarray,
    rng: np.random.Generator,
    delays_ms: tuple[float, float],
    tilt_center: float,
    full_buf: np.ndarray | None = None,
    start_idx: int = 0,
) -> np.ndarray:
    """Apply subtle body/mic spectral tilt, early room reflections, gain scaling, and mic noise floor."""
    out = frame.copy()

    # Early room reflections if full buffer prior history is available
    if full_buf is not None:
        for d_ms, base_g in zip(delays_ms, (0.14, 0.08)):
            d_samp = int(round((d_ms + rng.uniform(-1.5, 1.5)) * RATE / 1000.0))
            g = float(base_g * rng.uniform(0.5, 1.25))
            r_start = start_idx - d_samp
            if r_start >= 0 and r_start + WINDOW <= len(full_buf):
                out = out + g * full_buf[r_start : r_start + WINDOW]

    # First-order spectral tilt (pick vs thumb warmth / tablet mic response)
    tilt = float(np.clip(rng.normal(tilt_center, 0.16), -0.42, 0.42))
    tilted = np.empty_like(out)
    tilted[0] = out[0]
    tilted[1:] = out[1:] - tilt * out[:-1]

    # Normalize & scale to realistic microphone dynamics (power > 0.000_004)
    rms = float(np.sqrt(np.mean(tilted * tilted)) + 1e-9)
    target_rms = float(np.exp(rng.uniform(np.log(0.012), np.log(0.26))))
    scaled = tilted * (target_rms / rms)

    # Subtle ambient room/mic noise floor (SNR ~ 28..54 dB)
    snr_db = float(rng.uniform(28.0, 54.0))
    noise_rms = target_rms * (10.0 ** (-snr_db / 20.0))
    noise = rng.normal(0.0, noise_rms, size=WINDOW).astype(np.float32)
    if rng.random() < 0.5:
        # Pink-ish low-frequency room rumble component
        noise = 0.65 * noise + 0.35 * np.convolve(noise, np.ones(5, dtype=np.float32) / 5.0, mode="same")

    return (scaled + noise).astype(np.float32)


def _harmonic_pluck_frame(
    freq_hz: float,
    rng: np.random.Generator,
    n_harmonics: int | None = None,
) -> np.ndarray:
    t = np.arange(WINDOW, dtype=np.float64) / float(RATE)
    k_max = min(n_harmonics or int(rng.integers(3, 14)), int(5_100.0 // max(freq_hz, 40.0)))
    k_max = max(3, k_max)
    decay = float(rng.uniform(1.8, 5.5))
    sig = np.zeros(WINDOW, dtype=np.float64)
    rolloff = float(rng.uniform(0.95, 1.55))
    for h in range(1, k_max + 1):
        amp = (1.0 / (h ** rolloff)) * float(rng.uniform(0.65, 1.35))
        phase = float(rng.uniform(0.0, 2.0 * np.pi))
        sig += amp * np.sin(2.0 * np.pi * (h * freq_hz) * t + phase) * np.exp(-decay * (1.0 + 0.12 * h) * t)
    return sig.astype(np.float32)


def synthesize_player_examples(
    zones: list[SgabZone],
    player_id: str,
    n_frames: int,
    seed: int,
) -> tuple[np.ndarray, np.ndarray]:
    """Synthesize balanced single-string vs overlapping-string 12 kHz frames for one player."""
    rng = np.random.default_rng(seed)
    spec = PLAYER_SPLITS[player_id]
    p_zones = [zones[i] for i in spec["pitched"]]
    sq_zones = [zones[i] for i in spec["squeaks"]]
    delays_ms: tuple[float, float] = spec["room_delays_ms"]
    tilt_center: float = float(spec["tilt_center"])

    # Pre-render pitched cache at integer MIDIs 40..78 for both decimation modes (fast & deterministic)
    rendered_cache: dict[tuple[int, bool], np.ndarray] = {}
    for midi in range(40, 79):
        z = _select_player_zone(p_zones, float(midi))
        for b_mode in (False, True):
            rendered_cache[(midi, b_mode)] = _render_zone_at_12k(z, float(midi), boxcar_mode=b_mode)

    squeak_12k: list[np.ndarray] = []
    for sz in sq_zones:
        step = sz.sample_rate / float(RATE)
        n_12 = max(WINDOW, int((len(sz.pcm) - 2) / step))
        pos = np.arange(n_12, dtype=np.float64) * step
        squeak_12k.append(np.interp(pos, np.arange(len(sz.pcm), dtype=np.float64), sz.pcm).astype(np.float32))

    n_neg = n_frames // 2
    n_pos = n_frames - n_neg
    frames_out = np.zeros((n_frames, WINDOW), dtype=np.float32)
    labels_out = np.zeros(n_frames, dtype=np.int32)

    def slice_note_window(wav: np.ndarray, cents: float, min_ms: float = 8.0, max_ms: float = 920.0) -> tuple[np.ndarray, np.ndarray, int]:
        ratio = 2.0 ** (cents / 1200.0)
        if abs(cents) > 0.4:
            n_det = max(WINDOW + 16, int((len(wav) - 2) / ratio))
            pos = np.arange(n_det, dtype=np.float64) * ratio
            buf = np.interp(pos, np.arange(len(wav), dtype=np.float64), wav).astype(np.float32)
        else:
            buf = wav
        lo = min(int(min_ms * RATE / 1000.0), max(0, len(buf) - WINDOW - 1))
        hi = min(int(max_ms * RATE / 1000.0), max(lo + 1, len(buf) - WINDOW))
        for _ in range(6):
            st = int(rng.integers(lo, max(lo + 1, hi)))
            seg = buf[st : st + WINDOW]
            if float(np.mean(seg * seg)) > 1e-5:
                return seg, buf, st
        st = lo
        return buf[st : st + WINDOW], buf, st

    # 1. Negative examples (y = 0): Single clean fretted/open string plucks across dynamics/EQ/reverb/noise
    for i in range(n_neg):
        if rng.random() < 0.08:
            # Clean damped harmonic single tone (covers pure/low-harmonic test tones cleanly)
            midi_f = float(rng.uniform(40.0, 77.0))
            freq = 440.0 * (2.0 ** ((midi_f - 69.0) / 12.0))
            raw_seg = _harmonic_pluck_frame(freq, rng, n_harmonics=int(rng.integers(3, 12)))
            ch_frame = _apply_acoustic_channel(raw_seg, rng, delays_ms, tilt_center)
        else:
            midi = int(rng.integers(40, 79))
            b_mode = bool(rng.random() < 0.5)
            cents = float(rng.uniform(-18.0, 18.0))
            seg, full_buf, st = slice_note_window(rendered_cache[(midi, b_mode)], cents)
            if rng.random() < 0.14 and squeak_12k:
                # Faint decaying fret-shift squeak under a single clean string
                sq = squeak_12k[int(rng.integers(0, len(squeak_12k)))]
                sq_st = int(rng.integers(0, max(1, len(sq) - WINDOW)))
                sq_seg = sq[sq_st : sq_st + WINDOW]
                if len(sq_seg) == WINDOW:
                    seg = seg + float(rng.uniform(0.015, 0.065)) * sq_seg
            ch_frame = _apply_acoustic_channel(seg, rng, delays_ms, tilt_center, full_buf=full_buf, start_idx=st)
        frames_out[i] = ch_frame
        labels_out[i] = 0

    # 2. Positive examples (y = 1): 2-string & 3/4-string overlapping sympathetic bleed & muted buzz
    for j in range(n_pos):
        idx = n_neg + j
        b_mode = bool(rng.random() < 0.5)
        mode_roll = rng.random()

        if mode_roll < 0.08:
            # Clean 2-pitch or 3-pitch damped harmonic overlap
            m1 = float(rng.uniform(40.0, 70.0))
            interval = int(rng.choice(NON_OCTAVE_INTERVALS))
            m2 = min(79.0, m1 + interval + float(rng.uniform(-0.15, 0.15)))
            f1 = 440.0 * (2.0 ** ((m1 - 69.0) / 12.0))
            f2 = 440.0 * (2.0 ** ((m2 - 69.0) / 12.0))
            nh = int(rng.integers(3, 12))
            s1 = _harmonic_pluck_frame(f1, rng, n_harmonics=nh)
            s2 = _harmonic_pluck_frame(f2, rng, n_harmonics=nh)
            ratio_amp = float(rng.uniform(0.32, 1.0))
            mix = s1 + ratio_amp * s2
            frames_out[idx] = _apply_acoustic_channel(mix, rng, delays_ms, tilt_center)
            labels_out[idx] = 1
            continue

        if mode_roll < 0.62:
            # 2-string asynchronous ring-over / sympathetic neighbor bleed
            m1 = int(rng.integers(40, 74))
            candidates = [m1 + iv for iv in NON_OCTAVE_INTERVALS if 40 <= m1 + iv <= 78] + [
                m1 - iv for iv in NON_OCTAVE_INTERVALS if 40 <= m1 - iv <= 78
            ]
            m2 = int(rng.choice(candidates))
            # Newly plucked note + previously ringing unmuted string
            seg_new, buf_new, st_new = slice_note_window(
                rendered_cache[(m2, b_mode)], float(rng.uniform(-16.0, 16.0)), min_ms=5.0, max_ms=320.0
            )
            seg_bleed, _, _ = slice_note_window(
                rendered_cache[(m1, b_mode)], float(rng.uniform(-18.0, 18.0)), min_ms=45.0, max_ms=780.0
            )
            e_new = float(np.sqrt(np.mean(seg_new * seg_new)) + 1e-8)
            e_bleed = float(np.sqrt(np.mean(seg_bleed * seg_bleed)) + 1e-8)
            bleed_ratio = float(rng.uniform(0.26, 0.98))
            mix = (seg_new / e_new) + bleed_ratio * (seg_bleed / e_bleed)
            frames_out[idx] = _apply_acoustic_channel(mix, rng, delays_ms, tilt_center, full_buf=buf_new, start_idx=st_new)
        elif mode_roll < 0.88:
            # 3-string or 4-string chord / arpeggio ring-over
            root = int(rng.integers(40, 62))
            voicing = CHORD_INTERVAL_VOICINGS[int(rng.integers(0, len(CHORD_INTERVAL_VOICINGS)))]
            n_notes = int(rng.choice([3, 4]))
            mix = np.zeros(WINDOW, dtype=np.float32)
            for v_i in range(n_notes):
                m_v = min(78, root + voicing[v_i])
                seg_v, _, _ = slice_note_window(
                    rendered_cache[(m_v, b_mode)],
                    float(rng.uniform(-15.0, 15.0)),
                    min_ms=10.0 + 35.0 * v_i,
                    max_ms=520.0 + 40.0 * v_i,
                )
                e_v = float(np.sqrt(np.mean(seg_v * seg_v)) + 1e-8)
                w_v = float(rng.uniform(0.35, 1.0))
                mix += w_v * (seg_v / e_v)
            frames_out[idx] = _apply_acoustic_channel(mix, rng, delays_ms, tilt_center)
        else:
            # Open bass string sympathetic hum + nonlinear muted fret-buzz clash
            open_bass = int(rng.choice([40, 45, 50, 55]))
            fretted = int(rng.choice([m for m in range(46, 78) if (m - open_bass) % 12 != 0]))
            seg_fret, _, _ = slice_note_window(
                rendered_cache[(fretted, b_mode)], float(rng.uniform(-15.0, 15.0)), min_ms=8.0, max_ms=420.0
            )
            seg_bass, _, _ = slice_note_window(
                rendered_cache[(open_bass, b_mode)], float(rng.uniform(-18.0, 18.0)), min_ms=30.0, max_ms=700.0
            )
            e_f = float(np.sqrt(np.mean(seg_fret * seg_fret)) + 1e-8)
            e_b = float(np.sqrt(np.mean(seg_bass * seg_bass)) + 1e-8)
            buzz_bass = np.tanh(2.4 * (seg_bass / e_b)).astype(np.float32)
            mix = (seg_fret / e_f) + float(rng.uniform(0.30, 0.85)) * buzz_bass
            frames_out[idx] = _apply_acoustic_channel(mix, rng, delays_ms, tilt_center)

        labels_out[idx] = 1

    # Shuffle within player deterministically
    perm = rng.permutation(n_frames)
    frames_out = frames_out[perm]
    labels_out = labels_out[perm]

    # Assert every synthesized frame passes CoachAudioModel audible gate (> 0.000_004) & has no NaNs
    powers = np.mean(frames_out * frames_out, axis=1)
    assert np.all(np.isfinite(frames_out)) and np.all(powers > 0.000_004)
    return extract_features(frames_out), labels_out


def expected_calibration_error(y_true: np.ndarray, y_prob: np.ndarray, n_bins: int = 10) -> float:
    bins = np.linspace(0.0, 1.0, n_bins + 1)
    ece = 0.0
    n = len(y_true)
    if n == 0:
        return 0.0
    for b in range(n_bins):
        lo, hi = bins[b], bins[b + 1]
        mask = (y_prob >= lo) & (y_prob <= hi if b == n_bins - 1 else y_prob < hi)
        cnt = int(np.sum(mask))
        if cnt == 0:
            continue
        ece += (cnt / n) * abs(float(np.mean(y_true[mask])) - float(np.mean(y_prob[mask])))
    return float(ece)


def compute_split_metrics(labels: np.ndarray, probabilities: np.ndarray, threshold: float) -> dict[str, Any]:
    predicted = (probabilities >= threshold).astype(np.int32)
    return {
        "frames": int(len(labels)),
        "overlapFrames": int(labels.sum()),
        "rocAuc": round(float(roc_auc_score(labels, probabilities)), 4),
        "averagePrecision": round(float(average_precision_score(labels, probabilities)), 4),
        "f1": round(float(f1_score(labels, predicted)), 4),
        "brier": round(float(brier_score_loss(labels, probabilities)), 4),
        "ece": round(float(expected_calibration_error(labels, probabilities)), 4),
        "oneNoteFalseAlarmRate": round(float(predicted[labels == 0].mean()), 4),
        "overlapRecall": round(float(predicted[labels == 1].mean()), 4),
    }


def make_test_tone(frequencies: list[float]) -> np.ndarray:
    """Deterministic test tone matching Tests/GuitarCoreChecks.swift `tone(_:)` formula."""
    t = np.arange(WINDOW, dtype=np.float64) / float(RATE)
    total = np.zeros(WINDOW, dtype=np.float32)
    for freq in frequencies:
        phase = 2.0 * np.pi * freq * t
        sig = (0.22 * np.sin(phase) + 0.11 * np.sin(2.0 * phase) + 0.064 * np.sin(3.0 * phase)) * np.exp(-3.0 * t)
        total += sig.astype(np.float32)
    return total


def main() -> None:
    root = Path(__file__).resolve().parents[1]
    parser = argparse.ArgumentParser(description="Train 96-band acoustic overlap coach model from SGAB studio bank.")
    parser.add_argument(
        "--bank",
        type=Path,
        default=root / "Sakura Guitar" / "Resources" / "acoustic-guitar-bank.bin",
    )
    parser.add_argument(
        "--out",
        type=Path,
        default=root / "Sakura Guitar" / "Resources" / "coach-model.json",
    )
    parser.add_argument("--train-frames", type=int, default=10_000)
    parser.add_argument("--val-frames", type=int, default=2_500)
    parser.add_argument("--test-frames", type=int, default=2_500)
    parser.add_argument("--seed", type=int, default=2026)
    args = parser.parse_args()

    zones = unpack_sgab_bank(args.bank)
    verify_disjoint_zone_partition(zones)
    print(f"Unpacked {len(zones)} studio SGAB zones from {args.bank} (zero zone overlap across Train/Val/Test).")

    per_train_player = args.train_frames // 4
    X_tr_parts, y_tr_parts = [], []
    for p_idx, pid in enumerate(["P00", "P01", "P02", "P03"]):
        Xp, yp = synthesize_player_examples(zones, pid, per_train_player, seed=args.seed + p_idx * 37)
        X_tr_parts.append(Xp)
        y_tr_parts.append(yp)
    X_train = np.concatenate(X_tr_parts, axis=0)
    y_train = np.concatenate(y_tr_parts, axis=0)

    X_val, y_val = synthesize_player_examples(zones, "P04", args.val_frames, seed=args.seed + 501)
    X_test, y_test = synthesize_player_examples(zones, "P05", args.test_frames, seed=args.seed + 907)

    total_frames = len(X_train) + len(X_val) + len(X_test)
    print(
        f"Synthesized {total_frames} zone-disjoint 12 kHz frames: "
        f"train={len(X_train)}, val={len(X_val)}, test={len(X_test)}"
    )

    # L2 weight-decay sweep on held-out studio-zone validation set P04
    best_model: MLPClassifier | None = None
    best_alpha = ALPHA_GRID[0]
    best_val_brier = 1e9
    print("=== Coach MLP (96 -> 64 -> 24 -> 1) L2 Weight-Decay Sweep ===")
    for alpha in ALPHA_GRID:
        cand = MLPClassifier(
            hidden_layer_sizes=(64, 24),
            activation="relu",
            alpha=alpha,
            max_iter=180,
            early_stopping=True,
            n_iter_no_change=16,
            batch_size=128,
            random_state=args.seed,
        )
        cand.fit(X_train, y_train)
        tr_p = cand.predict_proba(X_train)[:, 1]
        va_p = cand.predict_proba(X_val)[:, 1]
        tr_auc = float(roc_auc_score(y_train, tr_p))
        va_auc = float(roc_auc_score(y_val, va_p))
        va_brier = float(brier_score_loss(y_val, va_p))
        va_ece = expected_calibration_error(y_val, va_p)
        print(
            f"  alpha={alpha:<6g} trainAUC={tr_auc:.4f} valAUC={va_auc:.4f} "
            f"(gap={tr_auc - va_auc:+.4f}) valBrier={va_brier:.4f} valECE={va_ece:.4f}"
        )
        # Prefer well-regularized model minimizing validation Brier without train-val overfitting gap
        score = va_brier + max(0.0, (tr_auc - va_auc) - 0.015) * 0.5
        if score < best_val_brier:
            best_val_brier = score
            best_alpha = alpha
            best_model = cand

    assert best_model is not None

    # Temperature calibration on held-out Validation (P04) logits folded directly into output layer (24 -> 1)
    def pre_output_logits(X_batch: np.ndarray, mlp: MLPClassifier) -> np.ndarray:
        h = X_batch.astype(np.float64)
        for c_w, c_b in zip(mlp.coefs_[:-1], mlp.intercepts_[:-1]):
            h = np.maximum(0.0, h @ c_w + c_b)
        return (h @ mlp.coefs_[-1] + mlp.intercepts_[-1]).ravel()

    val_raw_logits = pre_output_logits(X_val, best_model)
    res_t = minimize_scalar(
        lambda temp: float(
            log_loss(y_val, 1.0 / (1.0 + np.exp(-np.clip(val_raw_logits / temp, -30.0, 30.0))))
        ),
        bounds=(0.35, 3.5),
        method="bounded",
    )
    opt_temp = float(res_t.x) if res_t.success else 1.0

    calibrated_coefs = [c.copy() for c in best_model.coefs_]
    calibrated_intercepts = [b.copy() for b in best_model.intercepts_]
    calibrated_coefs[-1] = calibrated_coefs[-1] / opt_temp
    calibrated_intercepts[-1] = calibrated_intercepts[-1] / opt_temp

    layers = [
        {
            "weights": np.round(coefficients.T.astype(np.float64), 7).tolist(),
            "biases": np.round(biases.astype(np.float64), 7).tolist(),
        }
        for coefficients, biases in zip(calibrated_coefs, calibrated_intercepts)
    ]

    # Compute exact float32 rounded-weight probabilities on Train, Val, and Test
    train_scores = forward_mlp_numpy(X_train, layers)
    val_scores = forward_mlp_numpy(X_val, layers)
    test_scores = forward_mlp_numpy(X_test, layers)

    # Calibrate high-precision decision threshold on held-out validation single-note distribution (<= 2% false alarm)
    val_neg_q98 = float(np.quantile(val_scores[y_val == 0], 0.98))
    threshold = float(np.clip(val_neg_q98 + 1e-4, 0.55, 0.98))

    train_m = compute_split_metrics(y_train, train_scores, threshold)
    val_m = compute_split_metrics(y_val, val_scores, threshold)
    test_m = compute_split_metrics(y_test, test_scores, threshold)

    auc_gap = train_m["rocAuc"] - test_m["rocAuc"]
    assert test_m["rocAuc"] > 0.94, f"Expected held-out test ROC-AUC > 0.94, got {test_m['rocAuc']}"
    assert abs(auc_gap) < 0.035, f"Overfitting detected: train-test ROC-AUC gap {auc_gap:.4f} >= 0.035"

    # Build deterministic DSP + MLP parity checks for Swift & Kotlin runtime verification
    check_specs = [
        {"id": "single_a2_110", "frequencies": [110.0], "expectOverlap": False},
        {"id": "single_e4_329", "frequencies": [329.6276], "expectOverlap": False},
        {"id": "overlap_a2_d3", "frequencies": [110.0, 146.8324], "expectOverlap": True},
        {"id": "overlap_em_triad", "frequencies": [82.4069, 123.4708, 195.9977], "expectOverlap": True},
    ]
    tone_frames = np.stack([make_test_tone(c["frequencies"]) for c in check_specs], axis=0)
    tone_feats = extract_features(tone_frames)
    tone_probs = forward_mlp_numpy(tone_feats, layers)

    checks_out = []
    for spec_c, prob_c in zip(check_specs, tone_probs):
        checks_out.append(
            {
                "id": spec_c["id"],
                "frequencies": spec_c["frequencies"],
                "probability": round(float(prob_c), 7),
            }
        )

    assert checks_out[0]["probability"] < checks_out[2]["probability"], (
        f"Expected single A2 ({checks_out[0]['probability']}) < overlap A2+D3 ({checks_out[2]['probability']})"
    )
    assert checks_out[1]["probability"] < checks_out[3]["probability"], (
        f"Expected single E4 ({checks_out[1]['probability']}) < overlap Em triad ({checks_out[3]['probability']})"
    )

    result = {
        "schemaVersion": 1,
        "threshold": round(threshold, 7),
        "bands": EDGES.tolist(),
        "layers": layers,
        "source": (
            "Sakura Guitar SGAB Studio Bank v1 (FluidR3_GM Acoustic Steel CC-BY 3.0 + "
            "FreePats Spanish Classical Guitar CC0-1.0 + GeneralUser GS Fret Squeaks)"
        ),
        "trainedOn": (
            f"sgab-zone-disjoint-v2 frames={total_frames} alpha={best_alpha} seed={args.seed}"
        ),
        "zoneSplits": {
            pid: {"split": s["split"], "pitchedZones": s["pitched"], "squeakZones": s["squeaks"]}
            for pid, s in PLAYER_SPLITS.items()
        },
        "train": train_m,
        "validation": val_m,
        "test": test_m,
        "checks": checks_out,
    }

    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(result, separators=(",", ":")) + "\n", encoding="utf-8")
    print(f"\nSelected alpha={best_alpha}, threshold={result['threshold']}")
    print("Train:", json.dumps(train_m))
    print("Validation:", json.dumps(val_m))
    print("Test:", json.dumps(test_m))
    print("Checks:", json.dumps(checks_out))
    print(f"Saved {args.out} ({args.out.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
