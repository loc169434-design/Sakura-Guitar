#!/usr/bin/env python3
"""
Extracts real multi-sampled studio Acoustic Steel-String Guitar (GM Program 25)
and Classical Nylon Guitar (GM Program 24) PCM zones from GeneralUser-GS.sf2
into a compact, fast-loading binary wavetable bank for Sakura Guitar:
  Sakura Guitar/Resources/acoustic-guitar-bank.bin

Binary format ("SGAB" v1, little-endian):
  Header (16 bytes):
    magic:      4s   = b"SGAB"
    version:    u16  = 1
    zone_count: u16  = N (22 zones: 10 Acoustic Steel + 12 Classical Nylon)
    pcm_frames: u32  = total int16 samples across all zones
    reserved:   u32  = 0
  Zone table (N * 36 bytes each):
    instrument:  u8   (0 = acoustic steel, 1 = classical nylon)
    key_low:     u8   (0..127)
    key_high:    u8   (0..127)
    loop_mode:   u8   (1 = loop continuous during sustain)
    sample_rate: u32  (Hz, e.g. 24000, 32000, 44100)
    pcm_offset:  u32  (index in int16 pool, already trimmed to exact attack transient!)
    frame_count: u32  (number of int16 samples in this zone)
    loop_start:  u32  (relative to pcm_offset)
    loop_end:    u32  (relative to pcm_offset)
    root_midi:   f32  (exact calibrated fractional MIDI pitch of the raw recording @ A4=440Hz)
    decay_sec:   f32  (natural string sustain decay time constant in seconds at root_midi)
    gain_scale:  f32  (zone level balance normalization so all strings match smoothly)
  PCM pool:
    int16[pcm_frames] little-endian signed 16-bit studio samples
"""

import math
import os
import shutil
import struct
import numpy as np

WORKSPACE = "/Users/loc.nguyen2/Desktop/Sakura Guitar"
SF2_SRC = "/Users/loc.nguyen2/Desktop/PIano for Free/PIano for Free/Sounds/GeneralUser-GS.sf2"
LIC_SRC = "/Users/loc.nguyen2/Desktop/PIano for Free/GeneralUser-GS-LICENSE.txt"
RES_DIR = os.path.join(WORKSPACE, "Sakura Guitar", "Resources")
OUT_BIN = os.path.join(RES_DIR, "acoustic-guitar-bank.bin")
OUT_LIC = os.path.join(RES_DIR, "GeneralUser-GS-LICENSE.txt")


def parse_chunks(buf: bytes, start: int, end: int):
    pos = start
    chunks = {}
    while pos + 8 <= end:
        cid = buf[pos : pos + 4].decode("latin1")
        sz = struct.unpack_from("<I", buf, pos + 4)[0]
        if cid in ("RIFF", "LIST"):
            sub_id = buf[pos + 8 : pos + 12].decode("latin1")
            chunks[sub_id] = (pos + 12, pos + 8 + sz)
        else:
            chunks[cid] = (pos + 8, pos + 8 + sz)
        pos += 8 + sz + (sz & 1)
    return chunks


def timecents_to_seconds(tc: int) -> float:
    return 2.0 ** (tc / 1200.0)


def main():
    os.makedirs(RES_DIR, exist_ok=True)
    if os.path.exists(LIC_SRC):
        shutil.copyfile(LIC_SRC, OUT_LIC)

    with open(SF2_SRC, "rb") as f:
        data = f.read()

    top = parse_chunks(data, 12, len(data))
    sdta = parse_chunks(data, *top["sdta"])
    pdta = parse_chunks(data, *top["pdta"])
    smpl_start, smpl_end = sdta["smpl"]
    pcm_all = np.frombuffer(
        data, dtype="<i2", count=(smpl_end - smpl_start) // 2, offset=smpl_start
    )

    inst = [
        (
            data[off : off + 20].split(b"\x00")[0].decode("latin1"),
            struct.unpack_from("<H", data, off + 20)[0],
        )
        for off in range(pdta["inst"][0], pdta["inst"][1], 22)
    ]
    ibag = [
        struct.unpack_from("<HH", data, off)
        for off in range(pdta["ibag"][0], pdta["ibag"][1], 4)
    ]
    igen = [
        struct.unpack_from("<Hh", data, off)
        for off in range(pdta["igen"][0], pdta["igen"][1], 4)
    ]
    shdrs = []
    for off in range(pdta["shdr"][0], pdta["shdr"][1], 46):
        (
            sname,
            st,
            en,
            sl,
            el,
            sr,
            orig_pitch,
            pitch_corr,
            slink,
            stype,
        ) = struct.unpack_from("<20sIIIIIBbHH", data, off)
        shdrs.append(
            {
                "name": sname.split(b"\x00")[0].decode("latin1"),
                "start": st,
                "end": en,
                "startLoop": sl,
                "endLoop": el,
                "sampleRate": sr,
                "origPitch": orig_pitch,
                "pitchCorr": pitch_corr,
                "type": stype,
            }
        )

    # Instrument 255 = Steel Guitar (Acoustic, id=0), Instrument 173 = Nylon Guitar (Classical, id=1)
    specs = [(0, 255, "Acoustic Steel"), (1, 173, "Classical Nylon")]

    zones_meta = []
    pcm_chunks = []
    running_offset = 0

    for inst_enum_id, sf_inst_idx, label in specs:
        iname, ibs = inst[sf_inst_idx]
        ibe = inst[sf_inst_idx + 1][1]
        global_gens = {}

        for bi in range(ibs, ibe):
            gs, ge = ibag[bi][0], ibag[bi + 1][0]
            gens = dict(igen[gs:ge])
            if 53 not in gens and bi == ibs:
                global_gens = gens
                continue
            merged = dict(global_gens)
            merged.update(gens)
            sid = merged.get(53)
            if sid is None:
                continue

            sh = shdrs[sid]
            kr = merged.get(43, 0x7F00) & 0xFFFF
            k_lo, k_hi = kr & 0xFF, (kr >> 8) & 0xFF

            start_off = merged.get(0, 0) + merged.get(4, 0) * 32768
            st_raw = sh["start"] + max(0, start_off)
            en_raw = sh["end"]
            sr = sh["sampleRate"]

            raw_slice = pcm_all[st_raw:en_raw].copy()
            # Also trim any leading digital zeros (< 24 LSB) so pluck transient starts immediately
            nz = np.flatnonzero(np.abs(raw_slice) > 24)
            extra_trim = int(nz[0]) if (len(nz) > 0 and nz[0] < sr // 10) else 0
            if extra_trim > 0:
                raw_slice = raw_slice[extra_trim:]
                st_actual = st_raw + extra_trim
            else:
                st_actual = st_raw

            loop_start = max(0, sh["startLoop"] - st_actual)
            loop_end = min(len(raw_slice), sh["endLoop"] - st_actual)
            frame_count = len(raw_slice)

            root_key = merged.get(58, sh["origPitch"])
            if root_key < 0 or root_key > 127:
                root_key = sh["origPitch"]
            coarse = merged.get(51, 0)
            fine = merged.get(52, 0)
            corr = sh["pitchCorr"]

            nominal_midi = root_key - coarse - (fine + corr) / 100.0
            nominal_hz = 440.0 * (2.0 ** ((nominal_midi - 69.0) / 12.0))

            # Calibrate exact pitch from the integer number of cycles inside the seamless loop!
            # In SF2 wavetables, loop_len is cut at an exact integer multiple of the true fundamental period.
            loop_len = loop_end - loop_start
            cycles = max(1, int(round(loop_len * nominal_hz / sr)))
            exact_loop_hz = (cycles * sr) / float(loop_len)
            exact_root_midi = 69.0 + 12.0 * math.log2(exact_loop_hz / 440.0)
            # Sanity check: only use loop-locked exact_root_midi when within 15 cents of nominal SF2 tuning
            if abs(exact_root_midi - nominal_midi) * 100.0 < 15.0:
                calibrated_midi = exact_root_midi
            else:
                calibrated_midi = nominal_midi

            # Compute SF2 natural decay time constant (in seconds)
            decay_tc = merged.get(36, 3800)
            # SF2 decayVolEnv is time for -100 dB linear-in-dB ramp; 1/e (~8.686 dB) tau is full_decay * (8.686 / 100)
            # However the raw sample itself already decays prior to loop_start, and during sustain loop we apply gentle natural decay!
            full_decay_s = timecents_to_seconds(decay_tc)
            # Guitar sustain time constant (seconds for natural ring-out after entering loop)
            tau_sec = max(1.15, min(4.2, full_decay_s * 0.16))
            if inst_enum_id == 0:
                # Steel-string acoustic has rich, long bronze/steel sustain
                tau_sec = max(1.65, min(4.5, tau_sec * 1.15))

            attenuation_cb = merged.get(48, 0)  # centibels (0.1 dB)
            peak = float(np.max(np.abs(raw_slice))) if len(raw_slice) > 0 else 32767.0
            norm_peak = (30000.0 / peak) if peak > 100 else 1.0
            atten_lin = 10.0 ** (-attenuation_cb / 200.0)
            gain_scale = float(min(1.35, max(0.55, norm_peak * atten_lin)))

            zones_meta.append(
                {
                    "instrument": inst_enum_id,
                    "key_low": k_lo,
                    "key_high": k_hi,
                    "loop_mode": 1 if (loop_end > loop_start + 8) else 0,
                    "sample_rate": sr,
                    "pcm_offset": running_offset,
                    "frame_count": frame_count,
                    "loop_start": loop_start,
                    "loop_end": loop_end,
                    "root_midi": calibrated_midi,
                    "decay_sec": tau_sec,
                    "gain_scale": gain_scale,
                    "name": sh["name"],
                }
            )
            pcm_chunks.append(raw_slice)
            running_offset += frame_count
            print(
                f"[{label:15s}] keys={k_lo:3d}..{k_hi:3d} '{sh['name']:18s}' sr={sr:5d} "
                f"frames={frame_count:5d} loop={loop_start:5d}..{loop_end:5d} "
                f"rootMidi={calibrated_midi:6.3f} (nom={nominal_midi:6.2f}) tau={tau_sec:.2f}s gain={gain_scale:.3f}"
            )

    all_pcm = np.concatenate(pcm_chunks).astype("<i2")
    assert len(all_pcm) == running_offset

    with open(OUT_BIN, "wb") as f:
        # 16-byte header
        f.write(struct.pack("<4sHHII", b"SGAB", 1, len(zones_meta), len(all_pcm), 0))
        # N * 36-byte zone records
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
            assert len(rec) == 36
            f.write(rec)
        f.write(all_pcm.tobytes())

    size_kb = os.path.getsize(OUT_BIN) / 1024.0
    print(f"\nWrote {OUT_BIN}: {size_kb:.1f} KB ({len(zones_meta)} studio zones, {len(all_pcm)} PCM16 frames)")


if __name__ == "__main__":
    main()
