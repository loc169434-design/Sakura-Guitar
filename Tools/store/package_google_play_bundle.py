#!/usr/bin/env python3
"""Package Build/Sakura-Guitar-Google-Play-2.0.2-22.zip with SHA256SUMS.txt."""
from __future__ import annotations

import hashlib
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

REPO = Path(__file__).resolve().parents[2]
OUT_ZIP = REPO / "Build" / "Sakura-Guitar-Google-Play-2.0.2-22.zip"


def main():
    entries: list[tuple[str, Path]] = [
        ("SakuraGuitar-Android-PlayStore.aab", REPO / "Build" / "SakuraGuitar-Android-PlayStore.aab"),
        ("Docs/GOOGLE_PLAY_UPLOAD_TODAY.md", REPO / "Docs" / "GOOGLE_PLAY_UPLOAD_TODAY.md"),
    ]
    gp = REPO / "StoreAssets" / "Google-PlayStore"
    for f in sorted(gp.rglob("*")):
        if f.is_file() and not f.name.startswith("."):
            rel = f.relative_to(REPO / "StoreAssets").as_posix()
            entries.append((rel, f))

    priv = REPO / "StoreAssets" / "Privacy"
    if priv.exists():
        for f in sorted(priv.rglob("*")):
            if f.is_file() and not f.name.startswith("."):
                rel = f.relative_to(REPO / "StoreAssets").as_posix()
                entries.append((rel, f))

    hashes = []
    OUT_ZIP.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(OUT_ZIP, "w", compression=ZIP_DEFLATED) as zf:
        for arc_name, src_path in entries:
            data = src_path.read_bytes()
            digest = hashlib.sha256(data).hexdigest()
            hashes.append(f"{digest}  {arc_name}")
            zf.writestr(arc_name, data)
        zf.writestr("SHA256SUMS.txt", "\n".join(hashes) + "\n")

    print(f"[package] Wrote {OUT_ZIP} ({len(entries)} files + SHA256SUMS.txt, {OUT_ZIP.stat().st_size / (1024*1024):.1f} MB)")


if __name__ == "__main__":
    main()
