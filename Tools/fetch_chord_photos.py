#!/usr/bin/env python3
"""Download and crop CC BY-SA 3.0 real guitarist chord photos from Wikimedia Commons.

Sources:
- Alexander Mikhalenko (`Category:Chords for guitar (Alexander Mikhalenko)`, CC BY-SA 3.0)
- Elenaf (`File:FA con mini barrè - F with mini bar.JPG` &
  `File:DOadd9 accordo chitarra - Cadd9 guitar chord.JPG`, CC BY-SA 3.0)

Writes Xcode asset catalog imagesets under:
  Sakura Guitar/Assets.xcassets/ChordPhotos/chord_photo_<slug>.imageset/
"""

from __future__ import annotations

import argparse
import io
import json
import time
import urllib.parse
import urllib.request
from dataclasses import dataclass
from pathlib import Path
from PIL import Image

ROOT_DIR = Path(__file__).resolve().parent.parent
CHORD_PHOTOS_XCASSETS = ROOT_DIR / "Sakura Guitar" / "Assets.xcassets" / "ChordPhotos"

WIKIMEDIA_API = "https://commons.wikimedia.org/w/api.php"
USER_AGENT = "SakuraGuitarAssetSync/1.0 (https://github.com/locnguyen/sakura-guitar)"
TARGET_WIDTH = 800
TARGET_HEIGHT = 450
JPEG_QUALITY = 76
REQUEST_DELAY_SECONDS = 1.0


@dataclass(frozen=True)
class ChordPhotoSpec:
    slug: str
    chord_name: str
    commons_title: str
    author: str
    # Normalized 16:9 crop box (x0, y0, x1, y1) centered on fretboard + fretting fingers
    crop_box: tuple[float, float, float, float]


CHORD_PHOTO_SPECS: list[ChordPhotoSpec] = [
    ChordPhotoSpec("em", "Em", "File:Accord Em photo.jpg", "Alexander Mikhalenko", (0.20, 0.25, 0.98, 0.835)),
    ChordPhotoSpec("e", "E", "File:Accord E photo.jpg", "Alexander Mikhalenko", (0.20, 0.34, 1.00, 0.94)),
    ChordPhotoSpec("am", "Am", "File:Accord Am photo.jpg", "Alexander Mikhalenko", (0.20, 0.27, 1.00, 0.87)),
    ChordPhotoSpec("a", "A", "File:Accord A photo.jpg", "Alexander Mikhalenko", (0.20, 0.31, 1.00, 0.91)),
    ChordPhotoSpec("c", "C", "File:Accord C photo.jpg", "Alexander Mikhalenko", (0.22, 0.38, 1.00, 0.965)),
    ChordPhotoSpec("g", "G", "File:Accord G photo.jpg", "Alexander Mikhalenko", (0.20, 0.38, 1.00, 0.98)),
    ChordPhotoSpec("d", "D", "File:Accord D photo.jpg", "Alexander Mikhalenko", (0.12, 0.14, 1.00, 0.80)),
    ChordPhotoSpec("dm", "Dm", "File:Accord Dm photo.jpg", "Alexander Mikhalenko", (0.16, 0.23, 1.00, 0.86)),
    ChordPhotoSpec("e7", "E7", "File:Accord E7 photo.jpg", "Alexander Mikhalenko", (0.20, 0.33, 1.00, 0.93)),
    ChordPhotoSpec("a7", "A7", "File:Accord A7 photo.jpg", "Alexander Mikhalenko", (0.20, 0.35, 1.00, 0.95)),
    ChordPhotoSpec("d7", "D7", "File:Accord D7 photo.jpg", "Alexander Mikhalenko", (0.16, 0.20, 1.00, 0.83)),
    ChordPhotoSpec("g7", "G7", "File:Accord G7 photo.jpg", "Alexander Mikhalenko", (0.20, 0.39, 1.00, 0.99)),
    ChordPhotoSpec("f", "F", "File:FA con mini barrè - F with mini bar.JPG", "Elenaf", (0.04, 0.00, 1.00, 0.72)),
    ChordPhotoSpec("f_barre", "F·chặn", "File:Accord F photo.jpg", "Alexander Mikhalenko", (0.14, 0.35, 0.98, 0.98)),
    ChordPhotoSpec("bm", "Bm", "File:Accord Hm photo.jpg", "Alexander Mikhalenko", (0.04, 0.23, 1.00, 0.95)),
    ChordPhotoSpec("cadd9", "Cadd9", "File:DOadd9 accordo chitarra - Cadd9 guitar chord.JPG", "Elenaf", (0.00, 0.14, 1.00, 0.95)),
    ChordPhotoSpec("b7", "B7", "File:Accord H7 photo.jpg", "Alexander Mikhalenko", (0.04, 0.25, 1.00, 0.97)),
    ChordPhotoSpec("fsharp_m", "F#m", "File:Accord F-diese-m photo.jpg", "Alexander Mikhalenko", (0.14, 0.36, 1.00, 1.00)),
    ChordPhotoSpec("am7", "Am7", "File:Accord Am7 photo.jpg", "Alexander Mikhalenko", (0.20, 0.27, 1.00, 0.87)),
]


def fetch_commons_thumbnail(commons_title: str) -> tuple[bytes, str]:
    params = urllib.parse.urlencode(
        {
            "action": "query",
            "titles": commons_title,
            "prop": "imageinfo",
            "iiprop": "url|extmetadata",
            "iiurlwidth": "960",
            "format": "json",
        }
    )
    req = urllib.request.Request(f"{WIKIMEDIA_API}?{params}", headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=30) as resp:
        payload = json.loads(resp.read().decode("utf-8"))

    pages = payload.get("query", {}).get("pages", {})
    page = next(iter(pages.values()))
    if "imageinfo" not in page or not page["imageinfo"]:
        raise RuntimeError(f"Wikimedia Commons imageinfo missing for {commons_title}")

    info = page["imageinfo"][0]
    thumb_url = info.get("thumburl") or info["url"]
    extmeta = info.get("extmetadata", {})
    license_short = extmeta.get("LicenseShortName", {}).get("value", "CC BY-SA 3.0")

    img_req = urllib.request.Request(thumb_url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(img_req, timeout=30) as img_resp:
        raw_bytes = img_resp.read()
    return raw_bytes, license_short


def crop_to_16_9(raw_bytes: bytes, norm_box: tuple[float, float, float, float]) -> bytes:
    with Image.open(io.BytesIO(raw_bytes)) as src:
        im = src.convert("RGB")
        w, h = im.size
        x0 = max(0, min(w - 1, int(round(w * norm_box[0]))))
        y0 = max(0, min(h - 1, int(round(h * norm_box[1]))))
        x1 = max(x0 + 1, min(w, int(round(w * norm_box[2]))))
        y1 = max(y0 + 1, min(h, int(round(h * norm_box[3]))))

        bw = x1 - x0
        bh = y1 - y0
        target_ratio = TARGET_WIDTH / TARGET_HEIGHT

        if (bw / bh) > target_ratio:
            needed_h = int(round(bw / target_ratio))
            if needed_h <= h:
                cy = (y0 + y1) // 2
                y0 = max(0, min(h - needed_h, cy - needed_h // 2))
                y1 = y0 + needed_h
            else:
                needed_w = int(round(bh * target_ratio))
                x0 = max(0, x1 - needed_w)
        else:
            needed_w = int(round(bh * target_ratio))
            if needed_w <= w:
                # Anchor right side (nut/headstock) when possible so we don't pull left hoodie into frame
                x0 = max(0, x1 - needed_w)
                x1 = x0 + needed_w
            else:
                needed_h = int(round(bw / target_ratio))
                cy = (y0 + y1) // 2
                y0 = max(0, min(h - needed_h, cy - needed_h // 2))
                y1 = y0 + needed_h

        cropped = im.crop((x0, y0, x1, y1)).resize(
            (TARGET_WIDTH, TARGET_HEIGHT),
            Image.Resampling.LANCZOS,
        )
        out = io.BytesIO()
        cropped.save(out, format="JPEG", quality=JPEG_QUALITY, optimize=True)
        return out.getvalue()


def write_imageset(slug: str, jpg_bytes: bytes) -> Path:
    CHORD_PHOTOS_XCASSETS.mkdir(parents=True, exist_ok=True)
    catalog_contents = CHORD_PHOTOS_XCASSETS / "Contents.json"
    if not catalog_contents.exists():
        catalog_contents.write_text(
            json.dumps({"info": {"author": "xcode", "version": 1}}, indent=2) + "\n",
            encoding="utf-8",
        )

    asset_name = f"chord_photo_{slug}"
    imageset_dir = CHORD_PHOTOS_XCASSETS / f"{asset_name}.imageset"
    imageset_dir.mkdir(parents=True, exist_ok=True)

    jpg_filename = f"{asset_name}.jpg"
    jpg_path = imageset_dir / jpg_filename
    jpg_path.write_bytes(jpg_bytes)

    contents_json = {
        "images": [
            {
                "filename": jpg_filename,
                "idiom": "universal",
            }
        ],
        "info": {
            "author": "xcode",
            "version": 1,
        },
    }
    (imageset_dir / "Contents.json").write_text(
        json.dumps(contents_json, indent=2) + "\n",
        encoding="utf-8",
    )
    return jpg_path


def main() -> None:
    parser = argparse.ArgumentParser(description="Fetch & crop CC BY-SA 3.0 real guitar chord photos.")
    parser.add_argument(
        "--only",
        nargs="*",
        help="Optional subset of chord slugs to fetch (defaults to all 19).",
    )
    parser.add_argument(
        "--raw-cache-dir",
        type=Path,
        default=None,
        help="Optional local cache directory for raw Wikimedia thumbnails.",
    )
    args = parser.parse_args()

    selected = (
        [s for s in CHORD_PHOTO_SPECS if s.slug in set(args.only)]
        if args.only
        else CHORD_PHOTO_SPECS
    )
    if not selected:
        raise SystemExit("No matching chord slugs selected.")

    if args.raw_cache_dir:
        args.raw_cache_dir.mkdir(parents=True, exist_ok=True)

    total_bytes = 0
    for idx, spec in enumerate(selected):
        cached_file = args.raw_cache_dir / f"raw_{spec.slug}.jpg" if args.raw_cache_dir else None
        if cached_file and cached_file.exists():
            raw_bytes = cached_file.read_bytes()
            license_short = "CC BY-SA 3.0 (cached)"
            did_network = False
        else:
            raw_bytes, license_short = fetch_commons_thumbnail(spec.commons_title)
            if cached_file:
                cached_file.write_bytes(raw_bytes)
            did_network = True

        cropped_bytes = crop_to_16_9(raw_bytes, spec.crop_box)
        out_path = write_imageset(spec.slug, cropped_bytes)
        kb = len(cropped_bytes) / 1024.0
        total_bytes += len(cropped_bytes)
        print(
            f"[{idx + 1:02d}/{len(selected):02d}] {spec.slug:9s} ({spec.chord_name:6s}) "
            f"<- {spec.commons_title} [{license_short}] -> {out_path.name} ({kb:.1f} KB)"
        )

        if did_network and idx + 1 < len(selected):
            time.sleep(REQUEST_DELAY_SECONDS)

    print(
        f"Done: wrote {len(selected)} chord photo imagesets "
        f"({total_bytes / 1024.0:.1f} KB total) to {CHORD_PHOTOS_XCASSETS}."
    )


if __name__ == "__main__":
    main()
