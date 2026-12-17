#!/usr/bin/env python3
"""
Commercial Broadcast Voiceover & Stereo Auto-Ducking Mixer for Sakura Guitar.

Synthesizes warm, natural commercial voiceovers in Vietnamese (`vi-VN-HoaiMyNeural`)
and US English (`en-US-AvaMultilingualNeural`) via `edge-tts` (with automatic macOS
`say` fallback if offline), applies studio vocal EQ + compression + subtle stereo air,
auto-ducks the 3-movement stereo acoustic guitar soundtrack via smooth cosine envelopes,
masters to -16 LUFS Stereo 48 kHz AAC (256 kbps) on top of the 1080p60 video stream,
and writes synced `.srt` subtitle files.

Usage:
    Tools/.venv/bin/python Tools/store/narrate.py [vi en]
"""
from __future__ import annotations

import asyncio
import math
import shutil
import subprocess as sp
import sys
import tempfile
import wave
from pathlib import Path
import numpy as np

RATE = 48000
TOTAL_DUR = 42.0

# (start_sec, max_slot_sec, display_subtitle, spoken_text)
SCRIPT = {
    "vi": [
        (
            0.22,
            3.10,
            "Sakura Guitar — tự học guitar trực quan từ con số 0 ngay trên điện thoại và tablet!",
            "Sa cu ra ghi ta, tự học đàn ghi ta trực quan từ con số không ngay trên điện thoại và máy tính bảng.",
        ),
        (
            3.72,
            4.95,
            "Lên dây chuẩn phòng thu cho cả đàn Acoustic và Classical — gảy nhẹ là bắt chuẩn tức thì.",
            "Lên dây chuẩn phòng thu cho cả đàn dây sắt và đàn cổ điển, gảy nhẹ là kim bắt chuẩn tức thì.",
        ),
        (
            9.25,
            5.40,
            "Bàn tay 3D xoay 360 độ chỉ rõ từng đốt ngón, kèm nút đổi thế bấm dễ cho hợp âm chặn.",
            "Bàn tay ba chiều xoay ba trăm sáu mươi độ chỉ rõ từng đốt ngón, kèm nút đổi thế bấm dễ cho hợp âm chặn.",
        ),
        (
            15.25,
            5.40,
            "Gia sư AI nghe trực tiếp qua micro, chỉ thẳng dây nào đang bị tịt hay rè phím để bạn sửa ngay.",
            "Gia sư thông minh nghe trực tiếp tiếng đàn, chỉ thẳng dây nào đang bị tịt hay rè phím để bạn sửa ngay.",
        ),
        (
            21.25,
            5.85,
            "Bắt nhịp cực cuốn cùng đường băng nốt 3D 60fps và bản TAB 6 dây chuẩn kỹ thuật Fingerstyle.",
            "Bắt nhịp cực cuốn cùng đường băng nốt ba chiều mượt mà và bản táp sáu dây chuẩn kỹ thuật độc tấu.",
        ),
        (
            27.72,
            4.95,
            "Làm chủ tiết tấu quạt chả từ Ballad, Bolero đến Slow Surf cùng kẹp Capo dịch tông một chạm.",
            "Làm chủ tiết tấu quạt chả từ ba lát, bô lê rô đến điệu xớp chậm, cùng kẹp ca pô dịch tông một chạm.",
        ),
        (
            33.20,
            4.05,
            "Lộ trình 90 ngày, 65 bài học, 32 bản nhạc chọn lọc và quét ảnh tạo TAB tự động.",
            "Lộ trình chín mươi ngày, sáu mươi lăm bài học, ba mươi hai bản nhạc và quét ảnh tạo táp tự động.",
        ),
        (
            37.70,
            3.85,
            "Tải miễn phí Sakura Guitar trên Google Play và đánh vang bản nhạc đầu tiên ngay hôm nay!",
            "Tải miễn phí ứng dụng Sa cu ra ghi ta trên Gu gồ Plây và đánh vang bản nhạc đầu tiên ngay hôm nay.",
        ),
    ],
    "en": [
        (
            0.22,
            3.10,
            "Sakura Guitar — master acoustic and classical guitar step by step on your phone or tablet!",
            "Sakura Guitar! Master acoustic and classical guitar step by step on your phone or tablet.",
        ),
        (
            3.72,
            4.95,
            "Tune Acoustic or Classical strings with luthier precision — pluck once and lock in pitch fast.",
            "Tune Acoustic or Classical strings with luthier precision. Pluck once and lock in pitch fast.",
        ),
        (
            9.25,
            5.40,
            "Rotate the 3D biomechanical hand 360 degrees, with one-tap easy voicings for tough barre chords.",
            "Rotate the 3D biomechanical hand 360 degrees, with one-tap easy voicings for tough barre chords.",
        ),
        (
            15.25,
            5.40,
            "Your offline AI tutor listens live and pinpoints the exact muted or buzzing string in real time.",
            "Your offline AI tutor listens live, and pinpoints the exact muted or buzzing string in real time.",
        ),
        (
            21.25,
            5.85,
            "Play in flow on the 60fps 3D note highway and authentic six-string Fingerstyle TAB.",
            "Play in flow on the 60 frames per second 3D note highway, and authentic six-string Fingerstyle TAB.",
        ),
        (
            27.72,
            4.95,
            "Master right-hand strumming from Ballad to Bolero with percussive mutes and virtual Capo.",
            "Master right-hand strumming from Ballad to Bolero, with percussive mutes and instant virtual Capo.",
        ),
        (
            33.20,
            4.05,
            "Follow a 90-day roadmap across 65 lessons, 32 songs, and instant camera TAB scanning.",
            "Follow a 90-day roadmap across 65 lessons, 32 songs, and instant camera TAB scanning.",
        ),
        (
            37.70,
            3.85,
            "Download Sakura Guitar free on Google Play and play your first song today!",
            "Download Sakura Guitar free on Google Play, and play your first song today!",
        ),
    ],
}

NEURAL_VOICES = {
    "vi": ("en-US-AvaMultilingualNeural", "+4%"),
    "en": ("en-US-AvaMultilingualNeural", "+6%"),
}

MACOS_FALLBACK_VOICES = {
    "vi": ("Linh", "188"),
    "en": ("Samantha", "184"),
}


def ff_bytes(args: list[str]) -> bytes:
    return sp.run(
        ["/opt/homebrew/bin/ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y", *map(str, args)],
        check=True,
        stdout=sp.PIPE,
    ).stdout


def read_stereo(path: Path, af: str = "anull") -> np.ndarray:
    raw = ff_bytes(["-i", str(path), "-vn", "-af", af, "-ac", "2", "-ar", str(RATE), "-f", "f32le", "-"])
    arr = np.frombuffer(raw, dtype="<f4").copy()
    return arr.reshape(-1, 2)


def read_mono(path: Path, af: str = "anull") -> np.ndarray:
    raw = ff_bytes(["-i", str(path), "-vn", "-af", af, "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"])
    return np.frombuffer(raw, dtype="<f4").copy()


def write_wav_mono(path: Path, samples: np.ndarray):
    pcm = (np.clip(samples, -1.0, 1.0) * 32767.0).astype("<i2")
    with wave.open(str(path), "wb") as wf:
        wf.setparams((1, 2, RATE, len(pcm), "NONE", "not compressed"))
        wf.writeframes(pcm.tobytes())


def write_wav_stereo(path: Path, stereo: np.ndarray):
    pcm = (np.clip(stereo, -1.0, 1.0) * 32767.0).astype("<i2")
    with wave.open(str(path), "wb") as wf:
        wf.setparams((2, 2, RATE, stereo.shape[0], "NONE", "not compressed"))
        wf.writeframes(pcm.tobytes())


async def synth_neural_line(text: str, voice: str, rate_str: str, out_mp3: Path):
    import edge_tts

    comm = edge_tts.Communicate(text=text, voice=voice, rate=rate_str)
    await asyncio.wait_for(comm.save(str(out_mp3)), timeout=8.0)


def synth_all_lines_consistent(lang: str, items: list[tuple], work: Path) -> list[Path]:
    """Synthesize all 8 cues with 100% single-speaker consistency (Neural first, uniform fallback if offline)."""
    import time

    voice, rate_str = NEURAL_VOICES[lang]
    neural_files: list[Path] = []
    neural_ok = True
    for idx, (_st, _slot, sub_line, spoken_line) in enumerate(items, start=1):
        mp3_path = work / f"{lang}_neural_{idx}.mp3"
        text_for_neural = sub_line.replace("—", ",").replace("60fps", "mượt mà" if lang == "vi" else "sixty frames")
        succeeded = False
        for attempt in range(2):
            try:
                if attempt > 0:
                    time.sleep(0.4)
                mp3_path.unlink(missing_ok=True)
                asyncio.run(synth_neural_line(text_for_neural, voice, rate_str, mp3_path))
                if mp3_path.exists() and mp3_path.stat().st_size > 400:
                    succeeded = True
                    break
            except Exception:
                pass
        if not succeeded:
            neural_ok = False
            break
        neural_files.append(mp3_path)

    if neural_ok and len(neural_files) == len(items):
        print(f"[narrate] {lang}: 100% uniform Neural voiceover ({voice}) across all {len(items)} cues!", flush=True)
        return neural_files

    fb_voice, fb_rate = MACOS_FALLBACK_VOICES[lang]
    print(f"[narrate] {lang}: Using 100% uniform macOS voice ({fb_voice}) across all {len(items)} cues.", flush=True)
    fb_files: list[Path] = []
    for idx, (_st, _slot, _sub_line, spoken_line) in enumerate(items, start=1):
        aiff_path = work / f"{lang}_fb_{idx}.aiff"
        sp.run(["say", "-v", fb_voice, "-r", fb_rate, "-o", str(aiff_path), spoken_line], check=True)
        fb_files.append(aiff_path)
    return fb_files


def fmt_srt_time(seconds: float) -> str:
    ms = int(round(max(0.0, seconds) * 1000))
    s, ms = divmod(ms, 1000)
    m, s = divmod(s, 60)
    h, m = divmod(m, 60)
    return f"{h:02d}:{m:02d}:{s:02d},{ms:03d}"


def narrate_language(lang: str, sources_dir: Path, out_dir: Path):
    music_video = sources_dir / "music-only" / f"Sakura-Guitar-{lang}.mp4"
    score_wav = sources_dir / "commercial_score_stereo.wav"
    assert music_video.exists(), f"Missing music-only video: {music_video}"

    total_frames = int(TOTAL_DUR * RATE)
    bed_src = score_wav if score_wav.exists() else music_video
    bed = read_stereo(bed_src)
    if bed.shape[0] < total_frames:
        pad = np.zeros((total_frames - bed.shape[0], 2), dtype=np.float32)
        bed = np.vstack([bed, pad])
    else:
        bed = bed[:total_frames]

    voice_track = np.zeros((total_frames, 2), dtype=np.float32)
    bed_gain = np.full(total_frames, 0.56, dtype=np.float32)
    cues = []

    vocal_af = (
        "highpass=f=85,"
        "equalizer=f=220:width_type=o:width=1.2:g=1.4,"
        "equalizer=f=3400:width_type=o:width=1.4:g=2.2,"
        "lowpass=f=12500,"
        "acompressor=threshold=0.14:ratio=2.6:attack=8:release=115"
    )

    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        raw_files = synth_all_lines_consistent(lang, SCRIPT[lang], work)
        for idx, ((start_sec, max_slot_sec, subtitle_line, _spoken_line), raw_audio) in enumerate(
            zip(SCRIPT[lang], raw_files), start=1
        ):
            x = read_mono(raw_audio, af=vocal_af)

            peak = float(np.max(np.abs(x)))
            valid = np.flatnonzero(np.abs(x) > peak * 0.016)
            assert len(valid) > 100, f"Empty TTS synthesis for {lang} line {idx}"
            x = x[max(0, valid[0] - int(0.05 * RATE)) : min(len(x), valid[-1] + int(0.10 * RATE))]

            # Fit comfortably inside scene cue slot while preserving natural pitch
            if len(x) > int(max_slot_sec * RATE):
                speed = min(1.26, len(x) / (max_slot_sec * RATE))
                tmp_wav = work / f"{lang}_{idx}_trim.wav"
                write_wav_mono(tmp_wav, x)
                x = read_mono(tmp_wav, af=f"atempo={speed:.5f}")
                if len(x) > int(max_slot_sec * RATE):
                    x = x[: int(max_slot_sec * RATE)]

            # Smooth 15ms micro-fades on speech clip
            f_len = min(int(0.015 * RATE), len(x) // 6)
            if f_len > 2:
                x[:f_len] *= np.linspace(0.0, 1.0, f_len, dtype=np.float32)
                x[-f_len:] *= np.linspace(1.0, 0.0, f_len, dtype=np.float32)

            rms = float(np.sqrt(np.mean(x * x)))
            x = x * np.float32(0.185 / max(rms, 1e-4))

            s_i = int(round(start_sec * RATE))
            e_i = min(total_frames, s_i + len(x))
            seg = x[: e_i - s_i]

            # Center vocal + subtle 14ms stereo studio room air (-18dB)
            voice_track[s_i:e_i, 0] += seg
            voice_track[s_i:e_i, 1] += seg
            air_d = int(0.014 * RATE)
            if e_i + air_d < total_frames:
                voice_track[s_i + air_d : e_i + air_d, 0] += seg * 0.08
                voice_track[s_i + air_d + 110 : min(total_frames, e_i + air_d + 110), 1] -= seg[: max(0, min(len(seg), total_frames - (s_i + air_d + 110)))] * 0.08

            # Smooth cosine sidechain ducking on stereo guitar score
            duck_floor = 0.165
            pre = max(0, s_i - int(0.26 * RATE))
            post = min(total_frames, e_i + int(0.52 * RATE))
            if s_i > pre:
                curve = duck_floor + (0.56 - duck_floor) * 0.5 * (1.0 + np.cos(np.linspace(0.0, math.pi, s_i - pre, dtype=np.float32)))
                bed_gain[pre:s_i] = np.minimum(bed_gain[pre:s_i], curve)
            bed_gain[s_i:e_i] = np.minimum(bed_gain[s_i:e_i], duck_floor)
            if post > e_i:
                curve_up = duck_floor + (0.56 - duck_floor) * 0.5 * (1.0 - np.cos(np.linspace(0.0, math.pi, post - e_i, dtype=np.float32)))
                bed_gain[e_i:post] = np.minimum(bed_gain[e_i:post], curve_up)

            end_sec = e_i / RATE
            cues.append(f"{idx}\n{fmt_srt_time(start_sec)} --> {fmt_srt_time(end_sec)}\n{subtitle_line}\n")
            print(f"[narrate] {lang} cue {idx}: {start_sec:.2f}s -> {end_sec:.2f}s", flush=True)

        mixed = voice_track + bed * bed_gain[:, None]
        peak_mix = float(np.max(np.abs(mixed)))
        mixed = mixed * np.float32(0.92 / max(peak_mix, 1e-5))

        mix_wav = work / f"master_{lang}.wav"
        write_wav_stereo(mix_wav, mixed)

        final_mp4 = work / f"Sakura-Guitar-{lang}.mp4"
        sp.run(
            [
                "/opt/homebrew/bin/ffmpeg",
                "-nostdin",
                "-hide_banner",
                "-loglevel",
                "error",
                "-y",
                "-i",
                str(music_video),
                "-i",
                str(mix_wav),
                "-map",
                "0:v:0",
                "-map",
                "1:a:0",
                "-c:v",
                "copy",
                "-af",
                f"loudnorm=I=-16:TP=-1.5:LRA=7,aresample={RATE},apad=whole_dur={TOTAL_DUR}",
                "-ar",
                str(RATE),
                "-ac",
                "2",
                "-c:a",
                "aac",
                "-b:a",
                "256k",
                "-t",
                f"{TOTAL_DUR}",
                "-movflags",
                "+faststart",
                str(final_mp4),
            ],
            check=True,
        )

        out_dir.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(final_mp4, out_dir / final_mp4.name)
        (out_dir / f"Sakura-Guitar-{lang}.srt").write_text("\n".join(cues), encoding="utf-8")
        print(f"[narrate] Completed voiced 1080p60 stereo commercial -> {out_dir / final_mp4.name}", flush=True)


def main():
    langs = sys.argv[1:] or ["vi", "en"]
    sources = Path("StoreAssets/Master/TrailerSources")
    out_dir = Path("StoreAssets/Google-PlayStore/Video")
    for lang in langs:
        narrate_language(lang, sources, out_dir)


if __name__ == "__main__":
    main()
