#!/usr/bin/env python3
"""
Builds Sakura Guitar's 100% Real Unlooped Studio Guitar + Fret-Slide SoundBank:
  Sakura Guitar/Resources/acoustic-guitar-bank.bin

Sources (100% permissive / open-source commercial-safe licenses):
  1. Acoustic Steel-String Guitar (instrument = 0, 17 unlooped 2.15s @ 32kHz zones E2..G5):
     Frank Wen's FluidR3_GM studio Acoustic Steel Guitar (CC-BY 3.0 / MIT).
  2. Spanish Classical Nylon Guitar (instrument = 1, 16 unlooped 2.15s @ 32kHz zones E2..E5):
     FreePats Spanish Classical Guitar lossless microphone FLACs (CC0-1.0 Public Domain).
  3. Real Guitar Fret-Slide / String-Squeak Bank (instrument = 2, 6 unlooped 44.1kHz recordings, keys 0..5):
     Real wound-string finger-slide squeaks & left-hand shift noises from FluidR3_GM (CC-BY 3.0)
     and GeneralUser GS v2.0.3 (S. Christian Collins permissive license).
"""

import math
import os
import struct
import subprocess
import tempfile
import urllib.request
import wave
import numpy as np

WORKSPACE = "/Users/loc.nguyen2/Desktop/Sakura Guitar"
SF2_SRC = "/Users/loc.nguyen2/Desktop/PIano for Free/PIano for Free/Sounds/GeneralUser-GS.sf2"
RES_DIR = os.path.join(WORKSPACE, "Sakura Guitar", "Resources")
CACHE_DIR = "/tmp/sakura_guitar_real_samples_cache"
OUT_BIN = os.path.join(RES_DIR, "acoustic-guitar-bank.bin")
OUT_LIC = os.path.join(RES_DIR, "GeneralUser-GS-LICENSE.txt")

USER_AGENT = "SakuraGuitarBuilder/2.0"

NOTE_TO_PC = {
    "C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3,
    "E": 4, "F": 5, "F#": 6, "Gb": 6, "G": 7, "G#": 8, "Ab": 8,
    "A": 9, "A#": 10, "Bb": 10, "B": 11,
}


def note_name_to_midi(name: str) -> int:
    # Standard scientific pitch notation: E2 = 40, A2 = 45, C4 = 60, E4 = 64
    if len(name) == 3:
        pc_str, oct_str = name[:2], name[2:]
    else:
        pc_str, oct_str = name[:1], name[1:]
    return (int(oct_str) + 1) * 12 + NOTE_TO_PC[pc_str]


def fetch_cached(url: str, cache_name: str) -> str:
    os.makedirs(CACHE_DIR, exist_ok=True)
    dest = os.path.join(CACHE_DIR, cache_name)
    if not os.path.exists(dest) or os.path.getsize(dest) < 256:
        req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        raw = urllib.request.urlopen(req, timeout=20).read()
        with open(dest, "wb") as f:
            f.write(raw)
    return dest


def decode_audio_to_pcm16(src_path: str, target_sr: int) -> np.ndarray:
    wav_path = src_path + f".{target_sr}.wav"
    subprocess.run(
        ["afconvert", "-f", "WAVE", "-d", f"LEI16@{target_sr}", "-c", "1", src_path, wav_path],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    with wave.open(wav_path, "rb") as wf:
        pcm = np.frombuffer(wf.readframes(wf.getnframes()), dtype="<i2").copy()
    os.unlink(wav_path)
    return pcm


def estimate_exact_midi_pitch(pcm: np.ndarray, sr: int, expected_midi: int) -> float:
    """Parabolic-interpolated autocorrelation pitch estimator in steady sustain window."""
    exp_hz = 440.0 * (2.0 ** ((expected_midi - 69.0) / 12.0))
    start = min(len(pcm) // 4, int(0.06 * sr))
    end = min(len(pcm), start + int(0.32 * sr))
    seg = pcm[start:end].astype(np.float64)
    if len(seg) < 512:
        return float(expected_midi)
    seg -= np.mean(seg)
    # Autocorrelation via FFT
    n_fft = 1 << (len(seg) * 2 - 1).bit_length()
    spec = np.fft.rfft(seg, n=n_fft)
    ac = np.fft.irfft(spec * np.conj(spec), n=n_fft)[: len(seg)]
    if ac[0] <= 1e-9:
        return float(expected_midi)
    ac /= ac[0]

    expected_lag = sr / exp_hz
    lag_lo = max(4, int(math.floor(expected_lag * 0.92)))
    lag_hi = min(len(ac) - 2, int(math.ceil(expected_lag * 1.08)))
    if lag_hi <= lag_lo:
        return float(expected_midi)

    best_lag = lag_lo + int(np.argmax(ac[lag_lo : lag_hi + 1]))
    # Parabolic refinement
    y0, y1, y2 = ac[best_lag - 1], ac[best_lag], ac[best_lag + 1]
    denom = (y0 - 2.0 * y1 + y2)
    delta = 0.5 * (y0 - y2) / denom if abs(denom) > 1e-12 else 0.0
    refined_lag = best_lag + max(-0.5, min(0.5, delta))
    meas_hz = sr / refined_lag
    meas_midi = 69.0 + 12.0 * math.log2(meas_hz / 440.0)
    if abs(meas_midi - expected_midi) * 100.0 < 35.0:
        return float(meas_midi)
    return float(expected_midi)


def trim_and_normalize_note(pcm: np.ndarray, sr: int, max_seconds: float = 2.15) -> np.ndarray:
    peak_raw = float(np.max(np.abs(pcm))) if len(pcm) > 0 else 1.0
    thresh = max(18.0, peak_raw * 0.012)
    nz = np.flatnonzero(np.abs(pcm) >= thresh)
    st = max(0, int(nz[0]) - 6) if len(nz) > 0 else 0
    sliced = pcm[st : st + int(max_seconds * sr)].astype(np.float64)
    # Remove any DC offset
    sliced -= np.mean(sliced)
    # Smooth 45ms tail fade-out at end of 2.15s window so unlooped decay never clicks
    fade_len = min(len(sliced) // 4, int(0.045 * sr))
    if fade_len > 8:
        ramp = np.linspace(1.0, 0.0, fade_len) ** 1.5
        sliced[-fade_len:] *= ramp
    peak = float(np.max(np.abs(sliced))) if len(sliced) > 0 else 1.0
    norm = (30500.0 / peak) if peak > 10.0 else 1.0
    return np.clip(np.round(sliced * norm), -32767, 32767).astype("<i2")


def extract_sf2_named_samples(sf2_path: str, wanted_names: list[str]) -> dict[str, tuple[np.ndarray, int]]:
    with open(sf2_path, "rb") as f:
        data = f.read()

    def parse_chunks(buf, s, e):
        p = s
        out = {}
        while p + 8 <= e:
            cid = buf[p : p + 4].decode("latin1")
            sz = struct.unpack_from("<I", buf, p + 4)[0]
            if cid in ("RIFF", "LIST"):
                out[buf[p + 8 : p + 12].decode("latin1")] = (p + 12, p + 8 + sz)
            else:
                out[cid] = (p + 8, p + 8 + sz)
            p += 8 + sz + (sz & 1)
        return out

    top = parse_chunks(data, 12, len(data))
    sdta = parse_chunks(data, *top["sdta"])
    pdta = parse_chunks(data, *top["pdta"])
    smpl_s, smpl_e = sdta["smpl"]
    pcm_all = np.frombuffer(data, dtype="<i2", count=(smpl_e - smpl_s) // 2, offset=smpl_s)

    found = {}
    for off in range(pdta["shdr"][0], pdta["shdr"][1], 46):
        sname, st, en, sl, el, sr, orig_p, p_corr, slink, stype = struct.unpack_from("<20sIIIIIBbHH", data, off)
        nm = sname.split(b"\x00")[0].decode("latin1").strip()
        if nm in wanted_names:
            found[nm] = (pcm_all[st:en].copy(), sr)
    return found


def build_key_ranges(midis: list[int]) -> list[tuple[int, int]]:
    ranges = []
    for i, m in enumerate(midis):
        lo = 0 if i == 0 else ((midis[i - 1] + m) // 2 + 1)
        hi = 127 if i == len(midis) - 1 else ((m + midis[i + 1]) // 2)
        ranges.append((lo, hi))
    return ranges


def main():
    os.makedirs(RES_DIR, exist_ok=True)
    note_sr = 32000

    zones_meta = []
    pcm_chunks = []
    running_offset = 0

    # 1. REAL STUDIO ACOUSTIC STEEL-STRING GUITAR (17 unlooped 2.15s zones E2..G5 from FluidR3_GM CC-BY 3.0)
    steel_notes = [
        ("E2", "E2"), ("Gb2", "Gb2"), ("A2", "A2"), ("B2", "B2"),
        ("D3", "D3"), ("E3", "E3"), ("G3", "G3"), ("A3", "A3"),
        ("B3", "B3"), ("Db4", "Db4"), ("E4", "E4"), ("Gb4", "Gb4"),
        ("A4", "A4"), ("B4", "B4"), ("D5", "D5"), ("E5", "E5"), ("G5", "G5"),
    ]
    steel_midis = [note_name_to_midi(n) for n, _ in steel_notes]
    steel_ranges = build_key_ranges(steel_midis)

    print("=== 1. Building Unlooped Real Studio Acoustic Steel-String Guitar Zones ===")
    for (n_label, url_note), midi_num, (k_lo, k_hi) in zip(steel_notes, steel_midis, steel_ranges):
        url = f"https://gleitz.github.io/midi-js-soundfonts/FluidR3_GM/acoustic_guitar_steel-mp3/{url_note}.mp3"
        src = fetch_cached(url, f"fluid_steel_{url_note}.mp3")
        raw_pcm = decode_audio_to_pcm16(src, note_sr)
        clean_pcm = trim_and_normalize_note(raw_pcm, note_sr, max_seconds=2.15)
        cal_midi = estimate_exact_midi_pitch(clean_pcm, note_sr, midi_num)
        zones_meta.append({
            "instrument": 0,
            "key_low": k_lo,
            "key_high": k_hi,
            "loop_mode": 0,  # UNLOOPED real studio full decay!
            "sample_rate": note_sr,
            "pcm_offset": running_offset,
            "frame_count": len(clean_pcm),
            "loop_start": 0,
            "loop_end": len(clean_pcm),
            "root_midi": cal_midi,
            "decay_sec": 2.4,
            "gain_scale": 1.0,
        })
        pcm_chunks.append(clean_pcm)
        running_offset += len(clean_pcm)
        print(f"  [Acoustic Steel] {n_label:4s} (MIDI {midi_num:2d}) keys={k_lo:3d}..{k_hi:3d} frames={len(clean_pcm)} ({len(clean_pcm)/note_sr:.2f}s) calMidi={cal_midi:.3f}")

    # 2. REAL LOSSLESS CC0 SPANISH CLASSICAL NYLON GUITAR (16 unlooped 2.15s zones E2..E5 from FreePats CC0-1.0)
    nylon_notes = [
        "E2", "G2", "A2", "B2", "C3", "D3", "E3", "G3",
        "A3", "B3", "C4", "D4", "E4", "G4", "A4", "C5", "E5",
    ]
    nylon_midis = [note_name_to_midi(n) for n in nylon_notes]
    nylon_ranges = build_key_ranges(nylon_midis)

    print("\n=== 2. Building Unlooped Real CC0 Spanish Classical Nylon Guitar Zones ===")
    for n_label, midi_num, (k_lo, k_hi) in zip(nylon_notes, nylon_midis, nylon_ranges):
        url = f"https://raw.githubusercontent.com/freepats/spanish-classical-guitar/master/samples/{n_label}.flac"
        src = fetch_cached(url, f"freepats_nylon_{n_label}.flac")
        raw_pcm = decode_audio_to_pcm16(src, note_sr)
        clean_pcm = trim_and_normalize_note(raw_pcm, note_sr, max_seconds=2.15)
        cal_midi = estimate_exact_midi_pitch(clean_pcm, note_sr, midi_num)
        zones_meta.append({
            "instrument": 1,
            "key_low": k_lo,
            "key_high": k_hi,
            "loop_mode": 0,  # UNLOOPED real microphone recording!
            "sample_rate": note_sr,
            "pcm_offset": running_offset,
            "frame_count": len(clean_pcm),
            "loop_start": 0,
            "loop_end": len(clean_pcm),
            "root_midi": cal_midi,
            "decay_sec": 2.3,
            "gain_scale": 0.96,
        })
        pcm_chunks.append(clean_pcm)
        running_offset += len(clean_pcm)
        print(f"  [Classical CC0 ] {n_label:4s} (MIDI {midi_num:2d}) keys={k_lo:3d}..{k_hi:3d} frames={len(clean_pcm)} ({len(clean_pcm)/note_sr:.2f}s) calMidi={cal_midi:.3f}")

    # 3. REAL RECORDED GUITAR FRET-SLIDE / STRING-SQUEAK BANK (instrument = 2, variants 0..5 @ 44.1 kHz!)
    print("\n=== 3. Building Real Recorded Acoustic Guitar Fret-Slide Squeak Samples (inst=2) ===")
    squeak_sr = 44100
    squeak_records = []

    # 4 distinct pitch/character wound-string slides from FluidR3_GM guitar_fret_noise
    for fn_note in ["G2", "E3", "C4", "G4"]:
        url = f"https://gleitz.github.io/midi-js-soundfonts/FluidR3_GM/guitar_fret_noise-mp3/{fn_note}.mp3"
        src = fetch_cached(url, f"fluid_fretnoise_{fn_note}.mp3")
        raw_pcm = decode_audio_to_pcm16(src, squeak_sr)
        nz = np.flatnonzero(np.abs(raw_pcm) > 35)
        if len(nz) > 200:
            s0 = max(0, int(nz[0]) - 32)
            s1 = min(len(raw_pcm), int(nz[-1]) + 64)
            slc = raw_pcm[s0:s1].astype(np.float64)
            slc -= np.mean(slc)
            # Gentle 8ms fade-in & 18ms fade-out so fret squeaks blend organically before any chord!
            fi = min(len(slc) // 4, int(0.008 * squeak_sr))
            fo = min(len(slc) // 3, int(0.018 * squeak_sr))
            slc[:fi] *= np.linspace(0.0, 1.0, fi)
            slc[-fo:] *= np.linspace(1.0, 0.0, fo)
            pk = float(np.max(np.abs(slc)))
            slc = np.clip(np.round(slc * (28000.0 / max(10.0, pk))), -32767, 32767).astype("<i2")
            squeak_records.append((f"FluidR3_FretSqueak_{fn_note}", slc))

    # Plus lossless 44.1kHz 'Fret Slide' and 'Gtr Cut Down' from GeneralUser-GS.sf2!
    if os.path.exists(SF2_SRC):
        sf2_fx = extract_sf2_named_samples(SF2_SRC, ["Fret Slide", "Gtr Cut Down"])
        for fx_name in ["Fret Slide", "Gtr Cut Down"]:
            if fx_name in sf2_fx:
                raw_fx, fx_sr = sf2_fx[fx_name]
                slc = raw_fx.astype(np.float64)
                slc -= np.mean(slc)
                fi = min(len(slc) // 4, int(0.006 * fx_sr))
                fo = min(len(slc) // 3, int(0.015 * fx_sr))
                slc[:fi] *= np.linspace(0.0, 1.0, fi)
                slc[-fo:] *= np.linspace(1.0, 0.0, fo)
                pk = float(np.max(np.abs(slc)))
                slc = np.clip(np.round(slc * (28000.0 / max(10.0, pk))), -32767, 32767).astype("<i2")
                squeak_records.append((f"GeneralUser_{fx_name}", slc))

    for idx_sq, (sq_name, sq_pcm) in enumerate(squeak_records):
        zones_meta.append({
            "instrument": 2,  # 2 = Real Fret-Slide String Squeak!
            "key_low": idx_sq,
            "key_high": idx_sq,
            "loop_mode": 0,
            "sample_rate": squeak_sr,
            "pcm_offset": running_offset,
            "frame_count": len(sq_pcm),
            "loop_start": 0,
            "loop_end": len(sq_pcm),
            "root_midi": 60.0,
            "decay_sec": 0.35,
            "gain_scale": 1.0,
        })
        pcm_chunks.append(sq_pcm)
        running_offset += len(sq_pcm)
        print(f"  [Fret Squeak #{idx_sq}] '{sq_name:26s}': {len(sq_pcm):5d} frames ({len(sq_pcm)/squeak_sr:.3f}s @ {squeak_sr}Hz)")

    all_pcm = np.concatenate(pcm_chunks).astype("<i2")
    assert len(all_pcm) == running_offset

    with open(OUT_BIN, "wb") as f:
        f.write(struct.pack("<4sHHII", b"SGAB", 1, len(zones_meta), len(all_pcm), 0))
        for z in zones_meta:
            rec = struct.pack(
                "<BBBBIIIIIfff",
                z["instrument"],
                z["key_low"],
                z["key_high"],
                z["loop_mode"],
                z["sample_rate"],
                z["pcm_offset"],
                z["frame_count"],
                z["loop_start"],
                z["loop_end"],
                z["root_midi"],
                z["decay_sec"],
                z["gain_scale"],
            )
            f.write(rec)
        f.write(all_pcm.tobytes())

    # Update bundled sound bank license attribution file
    license_text = """=== Sakura Guitar Real Studio SoundBank Attribution ===

1. Acoustic Steel-String Guitar & Guitar Fret Noise Recordings:
   Source: FluidR3_GM SoundFont by Frank Wen (pre-rendered via gleitz/midi-js-soundfonts)
   License: Creative Commons Attribution 3.0 (CC-BY 3.0) / MIT

2. Spanish Classical Nylon Guitar Recordings:
   Source: FreePats Spanish Classical Guitar (https://github.com/freepats/spanish-classical-guitar)
   License: Creative Commons CC0 1.0 Universal (Public Domain Dedication)

3. Supplemental Fret Slide & String Articulation Recordings:
   Source: GeneralUser GS v2.0.3 by S. Christian Collins (http://www.schristiancollins.com)
   License: GeneralUser GS License v2.0 (Permissive free commercial & non-commercial use)
"""
    with open(OUT_LIC, "w", encoding="utf-8") as lf:
        lf.write(license_text)

    size_mb = os.path.getsize(OUT_BIN) / (1024.0 * 1024.0)
    print(f"\nWrote {OUT_BIN}: {size_mb:.2f} MB ({len(zones_meta)} unlooped real studio zones, {len(all_pcm)} PCM16 frames)")


if __name__ == "__main__":
    main()
