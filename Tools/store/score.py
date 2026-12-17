#!/usr/bin/env python3
"""
3-Movement Stereo Commercial Acoustic Guitar Score (42.5s, 48 kHz Stereo WAV).
Synthesized 100% from Sakura Guitar's authentic CC0 acoustic/nylon sample bank
(`Sakura Guitar/Resources/acoustic-guitar-bank.bin`) with stereo double-tracking,
Haas body width, subtle warm wooden body percussion in the upbeat groove section,
and studio early reflections.

Usage:
    Tools/.venv/bin/python Tools/store/score.py OUTPUT.wav
"""
from __future__ import annotations

import array
import math
import struct
import sys
import wave
from pathlib import Path
import numpy as np

RATE = 48000
DURATION_SEC = 42.6


def load_sample_bank(bank_path: Path):
    raw = bank_path.read_bytes()
    magic, version, num_zones, _frames, _ = struct.unpack_from("<4sHHII", raw, 0)
    assert (magic, version) == (b"SGAB", 1), f"Unexpected bank header: {magic} v{version}"
    all_zones = [struct.unpack_from("<BBBBIIIIIfff", raw, 16 + i * 36) for i in range(num_zones)]
    steel_zones = [z for z in all_zones if z[0] == 0] or all_zones
    nylon_zones = [z for z in all_zones if z[0] == 1] or all_zones
    pcm = np.frombuffer(raw, dtype="<i2", offset=16 + 36 * num_zones).astype(np.float32) / 32768.0
    return steel_zones, nylon_zones, pcm


def render_pluck(
    mix_l: np.ndarray,
    mix_r: np.ndarray,
    zones,
    pcm: np.ndarray,
    midi_key: float,
    start_sec: float,
    amp: float = 1.0,
    dur_sec: float = 1.8,
    pan: float = 0.0,
    bright: float = 1.0,
):
    if start_sec >= DURATION_SEC or start_sec < 0.0:
        return
    zone = min(zones, key=lambda z: abs(z[9] - midi_key))
    src_sr, offset, length = zone[4], zone[5], zone[6]
    root_midi = zone[9]
    speed = (src_sr / RATE) * (2.0 ** ((midi_key - root_midi) / 12.0))
    start_idx = int(round(start_sec * RATE))
    max_out = min(int((length - 3) / speed), int(dur_sec * RATE), len(mix_l) - start_idx)
    if max_out <= 32:
        return

    idx_f = np.arange(max_out, dtype=np.float32) * np.float32(speed)
    idx_0 = idx_f.astype(np.int32)
    frac = idx_f - idx_0
    seg = pcm[offset + idx_0] * (1.0 - frac) + pcm[offset + idx_0 + 1] * frac

    # Attack & smooth release envelope
    env = np.ones(max_out, dtype=np.float32)
    att = min(96, max_out // 4)
    if att > 1:
        env[:att] = np.linspace(0.0, 1.0, att, dtype=np.float32)
    rel = min(int(0.16 * RATE), max_out // 2)
    if rel > 1:
        env[-rel:] *= np.linspace(1.0, 0.0, rel, dtype=np.float32)

    if bright != 1.0 and max_out > 4:
        diff = np.empty_like(seg)
        diff[0] = seg[0]
        diff[1:] = seg[1:] - seg[:-1]
        seg = seg + (bright - 1.0) * 0.35 * diff

    sig = seg * env * np.float32(amp)
    angle = (np.clip(pan, -1.0, 1.0) + 1.0) * (math.pi / 4.0)
    gl = math.cos(angle)
    gr = math.sin(angle)

    # Subtle 11ms Haas stereo body width on opposite channel
    haas = int(0.011 * RATE)
    mix_l[start_idx : start_idx + max_out] += sig * gl
    mix_r[start_idx : start_idx + max_out] += sig * gr
    if pan <= 0.0 and start_idx + haas + max_out < len(mix_r):
        mix_r[start_idx + haas : start_idx + haas + max_out] += sig * 0.22
    elif pan > 0.0 and start_idx + haas + max_out < len(mix_l):
        mix_l[start_idx + haas : start_idx + haas + max_out] += sig * 0.22


def add_wood_tap(mix_l: np.ndarray, mix_r: np.ndarray, start_sec: float, amp: float = 0.16, low: bool = True):
    start_idx = int(round(start_sec * RATE))
    n = int(0.085 * RATE)
    if start_idx < 0 or start_idx + n >= len(mix_l):
        return
    t = np.arange(n, dtype=np.float32) / RATE
    freq = 92.0 if low else 215.0
    sweep = freq * (1.0 + 1.4 * np.exp(-t * 95.0))
    body = np.sin(2.0 * math.pi * sweep * t) * np.exp(-t * (42.0 if low else 75.0))
    rng = np.random.default_rng(int(start_sec * 1000) + (1 if low else 7))
    click = rng.normal(0.0, 0.28, n).astype(np.float32) * np.exp(-t * 190.0)
    tap = (body + click) * np.float32(amp)
    mix_l[start_idx : start_idx + n] += tap * 0.96
    mix_r[start_idx : start_idx + n] += tap * 1.04


def strum_chord(
    mix_l: np.ndarray,
    mix_r: np.ndarray,
    zones,
    pcm: np.ndarray,
    notes: list[int],
    start_sec: float,
    down: bool = True,
    amp: float = 0.85,
    dur_sec: float = 1.35,
    pan: float = 0.0,
    spread_ms: float = 18.0,
):
    ordered = notes if down else list(reversed(notes))
    for i, note in enumerate(ordered):
        vel = amp * (1.06 if i == 0 else (0.86 + 0.04 * (i % 3)))
        render_pluck(
            mix_l,
            mix_r,
            zones,
            pcm,
            note,
            start_sec + i * (spread_ms / 1000.0),
            amp=vel,
            dur_sec=dur_sec,
            pan=pan + (i - 2.5) * 0.05,
            bright=1.12 if not down else 1.02,
        )


def build_commercial_score(out_wav: Path):
    steel, nylon, pcm = load_sample_bank(Path("Sakura Guitar/Resources/acoustic-guitar-bank.bin"))
    total_frames = int(DURATION_SEC * RATE)
    mix_l = np.zeros(total_frames, dtype=np.float32)
    mix_r = np.zeros(total_frames, dtype=np.float32)

    # -------------------------------------------------------------------------
    # Movement 1 (0.0s - 9.0s): Bright Commercial Hook & Sparkling Arpeggio (104 BPM)
    # -------------------------------------------------------------------------
    beat1 = 60.0 / 104.0  # 0.5769s
    # Opening Cadd9 rolled flourish + harmonic sparkle
    strum_chord(mix_l, mix_r, steel, pcm, [48, 55, 62, 64, 67, 72], 0.05, down=True, amp=0.95, dur_sec=2.6, pan=-0.15, spread_ms=28.0)
    render_pluck(mix_l, mix_r, nylon, pcm, 76, 0.36, amp=0.82, dur_sec=1.9, pan=0.35, bright=1.25)
    render_pluck(mix_l, mix_r, nylon, pcm, 79, 0.58, amp=0.88, dur_sec=2.1, pan=-0.25, bright=1.25)

    intro_bars = [
        ([48, 55, 60, 64, 67, 72], [64, 67, 72, 74, 72, 67, 64, 60]),  # Cadd9
        ([43, 50, 55, 59, 62, 67], [62, 67, 71, 74, 71, 67, 62, 59]),  # G
        ([45, 52, 57, 60, 64, 69], [60, 64, 69, 72, 71, 69, 64, 60]),  # Am7
        ([41, 48, 53, 57, 60, 64], [57, 60, 64, 69, 67, 64, 60, 57]),  # Fmaj7
    ]
    t_cursor = 1.15
    for chord_notes, arp in intro_bars:
        render_pluck(mix_l, mix_r, steel, pcm, chord_notes[0], t_cursor, amp=0.95, dur_sec=2.0, pan=-0.18)
        for step_idx, midi in enumerate(arp):
            t_note = t_cursor + step_idx * (beat1 * 0.42)
            if t_note >= 8.95:
                break
            render_pluck(
                mix_l,
                mix_r,
                nylon if step_idx % 2 else steel,
                pcm,
                midi,
                t_note,
                amp=0.72 if step_idx % 2 else 0.84,
                dur_sec=1.25,
                pan=-0.30 if step_idx % 2 == 0 else 0.30,
                bright=1.15,
            )
        t_cursor += beat1 * 3.35

    # -------------------------------------------------------------------------
    # Movement 2 (9.0s - 27.5s): Upbeat 112 BPM Commercial Acoustic Groove
    # Strumming guitar L (-0.38) + Fingerstyle melody guitar R (+0.36) + Wood Taps
    # -------------------------------------------------------------------------
    beat2 = 60.0 / 112.0  # 0.5357s -> 1 bar = 2.1428s
    prog2 = [
        ([48, 52, 55, 60, 64], [72, 74, 76, 72, 67]),  # C
        ([43, 47, 50, 55, 59, 67], [71, 72, 74, 71, 67]),  # G
        ([45, 52, 57, 60, 64], [69, 71, 72, 76, 72]),  # Am
        ([41, 48, 53, 57, 60, 64], [69, 67, 65, 64, 67]),  # Fmaj7
        ([48, 52, 55, 60, 64], [76, 74, 72, 79, 76]),  # C
        ([43, 50, 55, 59, 62, 67], [74, 76, 79, 74, 71]),  # G
        ([50, 57, 62, 65, 69], [69, 72, 74, 76, 74]),  # Dm7
        ([43, 50, 55, 59, 65, 67], [71, 74, 76, 77, 79]),  # G7 -> lift
        ([48, 55, 60, 64, 67, 72], [76, 74, 72, 67, 72]),  # Cadd9
    ]
    t_bar = 9.0
    for bar_i, (voicing, melody) in enumerate(prog2):
        if t_bar >= 27.4:
            break
        # Surf/Ballad commercial strumming pattern: D - D u - u D u
        strum_offsets = [
            (0.00, True, 0.88),
            (1.00, True, 0.78),
            (1.50, False, 0.64),
            (2.50, False, 0.68),
            (3.00, True, 0.80),
            (3.50, False, 0.62),
        ]
        for b_off, is_down, s_amp in strum_offsets:
            ts = t_bar + b_off * beat2
            if ts < 27.5:
                strum_chord(mix_l, mix_r, steel, pcm, voicing, ts, down=is_down, amp=s_amp, dur_sec=0.95, pan=-0.36)

        # Warm acoustic guitar body percussion (kick on 1 & 3, rim/slap on 2 & 4)
        for b_idx in range(4):
            tp = t_bar + b_idx * beat2
            if tp < 27.5:
                add_wood_tap(mix_l, mix_r, tp, amp=0.17 if b_idx % 2 == 0 else 0.13, low=(b_idx % 2 == 0))

        # Singing nylon fingerstyle melody on right channel
        mel_beats = [0.0, 0.75, 1.5, 2.5, 3.25]
        for m_note, m_off in zip(melody, mel_beats):
            tm = t_bar + m_off * beat2
            if tm < 27.5:
                render_pluck(mix_l, mix_r, nylon, pcm, m_note, tm, amp=0.90, dur_sec=1.1, pan=0.35, bright=1.2)

        t_bar += 4.0 * beat2

    # -------------------------------------------------------------------------
    # Movement 3 (27.5s - 42.2s): Driving Rhythm Climax -> Warm Major-9 Finale
    # -------------------------------------------------------------------------
    beat3 = 60.0 / 114.0  # 0.5263s
    prog3 = [
        ([45, 52, 57, 60, 64, 69], [72, 76, 79, 76]),  # Am
        ([41, 48, 53, 57, 60, 65], [77, 76, 72, 69]),  # F
        ([48, 55, 60, 64, 67, 72], [72, 74, 76, 79]),  # C
        ([43, 50, 55, 59, 62, 67], [79, 77, 76, 74]),  # G
        ([41, 48, 53, 57, 60, 64], [72, 76, 79, 81]),  # Fmaj7
    ]
    t_bar = 27.55
    for voicing, melody in prog3:
        if t_bar >= 37.6:
            break
        for b_off, is_down, s_amp in [(0.0, True, 0.90), (0.75, False, 0.65), (1.5, True, 0.82), (2.0, True, 0.75), (2.75, False, 0.68), (3.5, False, 0.64)]:
            ts = t_bar + b_off * beat3
            if ts < 37.8:
                strum_chord(mix_l, mix_r, steel, pcm, voicing, ts, down=is_down, amp=s_amp, dur_sec=0.92, pan=-0.32)
        for b_idx in range(4):
            tp = t_bar + b_idx * beat3
            if tp < 37.8:
                add_wood_tap(mix_l, mix_r, tp, amp=0.16 if b_idx % 2 == 0 else 0.13, low=(b_idx % 2 == 0))
        for m_idx, m_note in enumerate(melody):
            tm = t_bar + m_idx * beat3
            if tm < 37.8:
                render_pluck(mix_l, mix_r, nylon, pcm, m_note, tm, amp=0.92, dur_sec=1.15, pan=0.32, bright=1.22)
        t_bar += 4.0 * beat3

    # Finale resolving Cmaj9 flourish (37.8s -> 42.0s)
    strum_chord(mix_l, mix_r, steel, pcm, [41, 48, 55, 59, 62, 67], 37.80, down=True, amp=0.84, dur_sec=1.6, pan=-0.25, spread_ms=24.0)
    strum_chord(mix_l, mix_r, steel, pcm, [36, 48, 55, 59, 62, 64, 72], 39.05, down=True, amp=1.02, dur_sec=3.3, pan=-0.12, spread_ms=34.0)
    for k_i, h_note in enumerate([72, 74, 76, 79, 84]):
        render_pluck(mix_l, mix_r, nylon, pcm, h_note, 39.25 + k_i * 0.14, amp=0.78, dur_sec=2.9, pan=0.28 - k_i * 0.08, bright=1.25)

    # Studio warm early-reflection reverb tail (37ms & 79ms cross-stereo taps)
    for delay_ms, gain in [(37, 0.15), (79, 0.09), (131, 0.05)]:
        d = int(delay_ms * RATE / 1000)
        refl_l = np.zeros_like(mix_l)
        refl_r = np.zeros_like(mix_r)
        refl_l[d:] = mix_r[:-d] * gain
        refl_r[d:] = mix_l[:-d] * gain
        mix_l += refl_l
        mix_r += refl_r

    # Smooth end fade out (41.0s -> 42.5s)
    fade_start = int(41.0 * RATE)
    fade_len = total_frames - fade_start
    if fade_len > 0:
        fade_curve = np.linspace(1.0, 0.0, fade_len, dtype=np.float32) ** 1.5
        mix_l[fade_start:] *= fade_curve
        mix_r[fade_start:] *= fade_curve

    peak = max(float(np.max(np.abs(mix_l))), float(np.max(np.abs(mix_r))), 1e-6)
    scale = 0.88 / peak
    stereo = np.empty(total_frames * 2, dtype="<i2")
    stereo[0::2] = np.clip(mix_l * scale * 32767.0, -32767, 32767).astype("<i2")
    stereo[1::2] = np.clip(mix_r * scale * 32767.0, -32767, 32767).astype("<i2")

    out_wav.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(out_wav), "wb") as wf:
        wf.setparams((2, 2, RATE, total_frames, "NONE", "not compressed"))
        wf.writeframes(stereo.tobytes())
    print(f"[score] Wrote stereo 48kHz commercial score -> {out_wav} ({DURATION_SEC:.1f}s)")


if __name__ == "__main__":
    target = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("StoreAssets/Master/TrailerSources/commercial_score_stereo.wav")
    build_commercial_score(target)
