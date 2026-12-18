#!/usr/bin/env python3
"""Verify local Google Play delivery bundle (AAB + 40 Screenshots + Voiced 1080p60 Stereo Trailers)."""
from __future__ import annotations

import hashlib
import json
import subprocess
import sys
from io import BytesIO
from pathlib import Path
from zipfile import ZipFile
from PIL import Image

bundle = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("Build/Sakura-Guitar-Google-Play-1.0-1.zip")
with ZipFile(bundle) as package:
    assert not package.testzip()
    names = set(package.namelist())
    assert not any(
        name.lower().endswith((".pem", ".jks", ".keystore", ".env", ".p12", "local.properties"))
        for name in names
    ), "Sensitive file leaked into ZIP!"
    hashes = package.read("SHA256SUMS.txt").decode().splitlines()
    assert len(hashes) == len(names) - 1, f"Hash count {len(hashes)} != {len(names) - 1}"
    for line in hashes:
        digest, path = line.split("  ", 1)
        assert hashlib.sha256(package.read(path)).hexdigest() == digest, f"SHA256 mismatch: {path}"

    aab = package.read("SakuraGuitar-Android-PlayStore.aab")
    assert aab == Path("Build/SakuraGuitar-Android-PlayStore.aab").read_bytes()
    with ZipFile(BytesIO(aab)) as app:
        assert not app.testzip()
        for f in ["guitar-curriculum.json", "guitar-curriculum-en.json"]:
            data = app.read("base/assets/" + f)
            assert (
                data
                == Path("Sakura Guitar/Resources", f).read_bytes()
                == Path("android/app/src/main/assets", f).read_bytes()
            )
        assert any(x.startswith("META-INF/") and x.endswith((".RSA", ".EC", ".DSA")) for x in app.namelist())

    for lang in ["en-US", "vi"]:
        for field, limit in [("title", 30), ("short", 80), ("full", 4000), ("release-notes", 500)]:
            text = package.read(f"Google-PlayStore/Listing/{lang}/{field}.txt").decode("utf8").strip()
            assert 0 < len(text) <= limit, f"{lang}/{field}.txt length {len(text)} > {limit}"

        for form, total, valid_sizes in [
            ("phone", 8, {(1080, 1920), (1920, 1080)}),
            ("tablet-7", 6, {(1920, 1200)}),
            ("tablet-10", 6, {(2560, 1600)}),
        ]:
            shots = sorted(
                p for p in names if p.startswith(f"Google-PlayStore/Screenshots/{lang}/{form}/") and p.endswith(".png")
            )
            assert len(shots) == total, f"{lang}/{form}: expected {total} PNGs, found {len(shots)}"
            assert len({package.read(p) for p in shots}) == total, f"Duplicate screenshot in {lang}/{form}"
            for path in shots:
                with Image.open(BytesIO(package.read(path))) as im:
                    assert im.mode == "RGB" and im.size in valid_sizes, f"{path}: {im.mode} {im.size}"
                    assert 320 <= min(im.size) <= max(im.size) <= 3840 and max(im.size) <= 2 * min(im.size)
                    im.verify()

        v_code = lang[:2]
        video = f"Google-PlayStore/Video/Sakura-Guitar-{v_code}.mp4"
        srt = f"Google-PlayStore/Video/Sakura-Guitar-{v_code}.srt"
        thumb = f"Google-PlayStore/Video/thumbnail-{v_code}-1280x720.png"
        assert srt in names and len(package.read(srt).decode("utf-8").strip()) > 200, f"Missing SRT: {srt}"
        assert thumb in names, f"Missing YouTube thumbnail: {thumb}"
        with Image.open(BytesIO(package.read(thumb))) as tim:
            assert tim.mode == "RGB" and tim.size == (1280, 720)

        path = Path("StoreAssets", video)
        assert package.read(video) == path.read_bytes(), f"ZIP video differs from disk: {video}"
        streams = json.loads(
            subprocess.check_output(["/opt/homebrew/bin/ffprobe", "-v", "error", "-show_streams", "-of", "json", str(path)])
        )["streams"]
        v = next(s for s in streams if s["codec_type"] == "video")
        a = next(s for s in streams if s["codec_type"] == "audio")
        assert v["codec_name"] == "h264" and a["codec_name"] == "aac"
        assert (v["width"], v["height"], v["r_frame_rate"]) == (1920, 1080, "60/1"), f"Unexpected video spec: {v}"
        assert int(a["channels"]) == 2 and int(a["sample_rate"]) == 48000, f"Expected stereo 48kHz audio: {a}"
        assert 35.0 <= float(v["duration"]) <= 60.0 and abs(float(a["duration"]) - float(v["duration"])) < 0.15
        print(f"{lang} OK: 20 screenshots (8 phone + 6 tablet-7 + 6 tablet-10), {v['nb_frames']} frames @ 60fps, {v['duration']}s stereo")

print(f"{bundle.name} OK — {len(hashes)} files verified!")
