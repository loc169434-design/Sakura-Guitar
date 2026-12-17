#!/usr/bin/env python3
"""Sync shared iOS Sakura Guitar assets, AI models, composer portraits, chord photos, and app icons into Android."""

from __future__ import annotations

import shutil
import subprocess
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent
IOS_RESOURCES_DIR = ROOT_DIR / "Sakura Guitar" / "Resources"
IOS_ASSETS_DIR = ROOT_DIR / "Sakura Guitar" / "Assets.xcassets"
ANDROID_MAIN_DIR = ROOT_DIR / "android" / "app" / "src" / "main"
ANDROID_ASSETS_DIR = ANDROID_MAIN_DIR / "assets"
ANDROID_COMPOSERS_DIR = ANDROID_ASSETS_DIR / "composers"
ANDROID_CHORD_PHOTOS_DIR = ANDROID_ASSETS_DIR / "chord_photos"
ANDROID_RES_DIR = ANDROID_MAIN_DIR / "res"

RESOURCE_FILES = [
    "guitar-curriculum.json",
    "guitar-curriculum-en.json",
    "guitar-hand-rig.json",
    "acoustic-guitar-bank.bin",
    "placement-model.json",
    "review-model.json",
    "coach-model.json",
    "GeneralUser-GS-LICENSE.txt",
]

MIPMAP_SPECS = [
    ("mipmap-mdpi", 48, 108),
    ("mipmap-hdpi", 72, 162),
    ("mipmap-xhdpi", 96, 216),
    ("mipmap-xxhdpi", 144, 324),
    ("mipmap-xxxhdpi", 192, 432),
]


def sync_core_resources() -> list[str]:
    ANDROID_ASSETS_DIR.mkdir(parents=True, exist_ok=True)
    copied: list[str] = []
    for filename in RESOURCE_FILES:
        src = IOS_RESOURCES_DIR / filename
        if not src.exists():
            if filename.endswith(".txt"):
                continue
            raise FileNotFoundError(f"Missing required iOS resource: {src}")
        dst = ANDROID_ASSETS_DIR / filename
        shutil.copy2(src, dst)
        copied.append(filename)
    return copied


def sync_composer_portraits() -> list[str]:
    ANDROID_COMPOSERS_DIR.mkdir(parents=True, exist_ok=True)
    composers_src = IOS_ASSETS_DIR / "Composers"
    if not composers_src.exists():
        raise FileNotFoundError(f"Missing Composers asset catalog: {composers_src}")

    synced: list[str] = []
    for imageset in sorted(composers_src.glob("*.imageset")):
        jpgs = sorted(imageset.glob("*.jpg")) + sorted(imageset.glob("*.jpeg")) + sorted(imageset.glob("*.png"))
        if not jpgs:
            continue
        src_img = jpgs[0]
        target_name = f"{imageset.stem}.jpg"
        dst_img = ANDROID_COMPOSERS_DIR / target_name
        shutil.copy2(src_img, dst_img)
        synced.append(target_name)
    return synced


def sync_chord_photos() -> list[str]:
    ANDROID_CHORD_PHOTOS_DIR.mkdir(parents=True, exist_ok=True)
    chord_photos_src = IOS_ASSETS_DIR / "ChordPhotos"
    if not chord_photos_src.exists():
        raise FileNotFoundError(f"Missing ChordPhotos asset catalog: {chord_photos_src}")

    synced: list[str] = []
    for imageset in sorted(chord_photos_src.glob("*.imageset")):
        jpgs = sorted(imageset.glob("*.jpg")) + sorted(imageset.glob("*.jpeg")) + sorted(imageset.glob("*.png"))
        if not jpgs:
            continue
        src_img = jpgs[0]
        stem = imageset.stem
        slug = stem[len("chord_photo_") :] if stem.startswith("chord_photo_") else stem
        target_name = f"{slug}.jpg"
        dst_img = ANDROID_CHORD_PHOTOS_DIR / target_name
        shutil.copy2(src_img, dst_img)
        synced.append(target_name)
    return synced


def generate_launcher_icons() -> int:
    icon_src = IOS_ASSETS_DIR / "AppIcon.appiconset" / "Guitar.png"
    if not icon_src.exists():
        raise FileNotFoundError(f"Missing iOS AppIcon source: {icon_src}")

    try:
        from PIL import Image, ImageDraw

        with Image.open(icon_src) as img:
            rgba = img.convert("RGBA")
            count = 0
            for folder_name, legacy_px, adaptive_px in MIPMAP_SPECS:
                out_dir = ANDROID_RES_DIR / folder_name
                out_dir.mkdir(parents=True, exist_ok=True)

                # Legacy square/rounded icon
                legacy_img = rgba.resize((legacy_px, legacy_px), Image.Resampling.LANCZOS)
                round_mask = Image.new("L", (legacy_px, legacy_px), 0)
                draw_sq = ImageDraw.Draw(round_mask)
                radius = max(4, int(round(legacy_px * 0.22)))
                draw_sq.rounded_rectangle((0, 0, legacy_px - 1, legacy_px - 1), radius=radius, fill=255)
                sq_out = Image.new("RGBA", (legacy_px, legacy_px), (0, 0, 0, 0))
                sq_out.paste(legacy_img, (0, 0), round_mask)
                sq_out.save(out_dir / "ic_launcher.png", format="PNG")

                # Legacy circular icon
                circle_mask = Image.new("L", (legacy_px, legacy_px), 0)
                draw_c = ImageDraw.Draw(circle_mask)
                draw_c.ellipse((0, 0, legacy_px - 1, legacy_px - 1), fill=255)
                round_out = Image.new("RGBA", (legacy_px, legacy_px), (0, 0, 0, 0))
                round_out.paste(legacy_img, (0, 0), circle_mask)
                round_out.save(out_dir / "ic_launcher_round.png", format="PNG")

                # Adaptive foreground icon (72/108 safe inset so adaptive mask never clips guitar)
                fg_canvas = Image.new("RGBA", (adaptive_px, adaptive_px), (247, 244, 236, 0))
                inner_px = int(round(adaptive_px * 0.72))
                inner_img = rgba.resize((inner_px, inner_px), Image.Resampling.LANCZOS)
                inset = (adaptive_px - inner_px) // 2
                fg_canvas.paste(inner_img, (inset, inset), inner_img)
                fg_canvas.save(out_dir / "ic_launcher_foreground.png", format="PNG")
                count += 3
            return count
    except ImportError:
        # Fallback to macOS `sips` if Pillow is unavailable
        count = 0
        for folder_name, legacy_px, adaptive_px in MIPMAP_SPECS:
            out_dir = ANDROID_RES_DIR / folder_name
            out_dir.mkdir(parents=True, exist_ok=True)
            for name, px in [
                ("ic_launcher.png", legacy_px),
                ("ic_launcher_round.png", legacy_px),
                ("ic_launcher_foreground.png", adaptive_px),
            ]:
                dst = out_dir / name
                subprocess.run(
                    ["sips", "-z", str(px), str(px), str(icon_src), "--out", str(dst)],
                    check=True,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
                count += 1
        return count


def main() -> None:
    resources = sync_core_resources()
    portraits = sync_composer_portraits()
    chord_photos = sync_chord_photos()
    icons = generate_launcher_icons()
    print(
        f"Synced {len(resources)} core assets, {len(portraits)} composer portraits, "
        f"{len(chord_photos)} chord photos, and {icons} launcher mipmap PNGs into {ANDROID_MAIN_DIR}."
    )


if __name__ == "__main__":
    main()
