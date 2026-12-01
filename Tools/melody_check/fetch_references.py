#!/usr/bin/env python3
"""Download real public-domain / Wikipedia score references and extract melody JSON files."""
from __future__ import annotations

import hashlib
import json
import re
import urllib.request
from pathlib import Path

import mido

ROOT = Path(__file__).resolve().parent
SOURCES_DIR = ROOT / "sources"
REFS_DIR = ROOT / "references"

USER_AGENT = "SakuraGuitarMelodyQA/1.0 (https://github.com/sakura-guitar)"

MIDI_PC = {
    "c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11,
}
DIATONIC_IDX = {"c": 0, "d": 1, "e": 2, "f": 3, "g": 4, "a": 5, "b": 6}
NOTE_NAMES = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]

KEY_SIGNATURES = {
    ("f", "major"): {"b": -1},
    ("es", "major"): {"b": -1, "e": -1, "a": -1},
    ("d", "dorian"): {},
    ("g", "major"): {"f": 1},
    ("c", "major"): {},
}


def download(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=20) as resp:
        return resp.read()


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def extract_midi_melody(
    mid_bytes: bytes,
    track_index: int,
    max_beats: float,
    start_beat: float = 0.0,
    quantize_step: float = 0.125,
) -> list[list]:
    """Extract highest-pitched note at each onset from a MIDI track within [start_beat, start_beat + max_beats)."""
    from io import BytesIO

    mid = mido.MidiFile(file=BytesIO(mid_bytes))
    tpb = mid.ticks_per_beat
    tr = mid.tracks[track_index]

    by_tick: dict[int, list[int]] = {}
    t = 0
    for msg in tr:
        t += msg.time
        if msg.type == "note_on" and msg.velocity > 0:
            by_tick.setdefault(t, []).append(msg.note)

    raw = []
    for tick, notes in sorted(by_tick.items()):
        beat = tick / tpb
        if beat < start_beat - 1e-6:
            continue
        if beat >= start_beat + max_beats - 1e-6:
            break
        q_beat = round((beat - start_beat) / quantize_step) * quantize_step
        raw.append((q_beat, max(notes)))

    # Merge simultaneous quantized onsets (e.g. slight humanization/grace rounding)
    merged: list[tuple[float, int]] = []
    for b, n in raw:
        if merged and abs(merged[-1][0] - b) < 1e-6:
            merged[-1] = (b, max(merged[-1][1], n))
        else:
            merged.append((b, n))

    out: list[list] = []
    for idx, (b, n) in enumerate(merged):
        next_b = merged[idx + 1][0] if idx + 1 < len(merged) else max_beats
        dur = round(next_b - b, 4)
        if dur > 0:
            out.append([int(n), dur])
    return out


def _split_lily_pitch(raw: str) -> tuple[str, int, str]:
    if raw.startswith("eses"):
        return "e", -2, raw[4:]
    if raw.startswith("es"):
        return "e", -1, raw[2:]
    if raw.startswith("ases") or raw.startswith("asas"):
        return "a", -2, raw[4:]
    if raw.startswith("as"):
        return "a", -1, raw[2:]
    m = re.match(r"^([a-g])(isis|eses|is|es)?([',]*)$", raw)
    if not m:
        raise ValueError(f"Bad LilyPond pitch: {raw}")
    letter, acc, oct_marks = m.groups()
    acc_shift = {"isis": 2, "eses": -2, "is": 1, "es": -1, None: 0}[acc]
    return letter, acc_shift, oct_marks


def lily_relative_to_notes(
    body: str,
    rel_pitch: str,
    key_tuple: tuple[str, str],
    max_beats: float | None = None,
) -> list[list]:
    """Parse a monophonic \\relative LilyPond melody block into [[midi, beats], ...]."""
    key_acc = KEY_SIGNATURES[key_tuple]

    # Reference pitch for \relative
    r_letter, _, r_marks = _split_lily_pitch(rel_pitch)
    # In LilyPond, c is C3 (48), c' is C4 (60)
    prev_octave = 3 + r_marks.count("'") - r_marks.count(",")
    prev_letter_idx = DIATONIC_IDX[r_letter]

    # Clean comments, commands, beams, slurs, dynamics, ties markers (handle ~ carefully)
    cleaned = re.sub(r"%[^\n]*", "", body)
    cleaned = re.sub(r"\\set\s+\S+\s*=\s*(?:#?\"[^\"]*\"|\S+)", " ", cleaned)
    for cmd in [
        r"\\new\s+\S+",
        r"\\relative\s+[a-z]+[',]*",
        r"\\clef\s+\"[^\"]+\"",
        r"\\key\s+\S+\s+\\\S+",
        r"\\time\s+\d+/\d+",
        r"\\partial\s+\d+\.?",
        r"\\bar\s+\"[^\"]+\"",
        r"\\break",
        r"\\barNumberCheck\s+#\d+",
        r"\\global",
        r"\\autoBeamOff",
    ]:
        cleaned = re.sub(cmd, " ", cleaned)

    tokens = re.findall(
        r"(?:eses|es|asas|ases|as|[a-gr](?:isis|eses|is|es)?)[',]*\d*\.*~?|\d+\.*~?|[~\[\]()]",
        cleaned,
    )
    last_dur = 4.0
    notes: list[list] = []
    tie_next = False
    elapsed = 0.0

    for tok in tokens:
        if tok in ("[", "]", "(", ")"):
            continue
        if tok == "~":
            tie_next = True
            continue
        # Bare duration token like "4" after a pitch or standalone (LilyPond allows `d2 4`)
        m_bare = re.match(r"^(\d+)(\.*)(~?)$", tok)
        if m_bare:
            denom = int(m_bare.group(1))
            dots = len(m_bare.group(2))
            dur = 4.0 / denom
            if dots == 1:
                dur *= 1.5
            elif dots == 2:
                dur *= 1.75
            last_dur = dur
            if max_beats is not None and elapsed >= max_beats - 1e-6:
                break
            if notes:
                midi = notes[-1][0]
                notes.append([midi, round(dur, 4)])
                elapsed += dur
                tie_next = bool(m_bare.group(3))
            continue

        m = re.match(r"^((?:eses|es|asas|ases|as|[a-gr](?:isis|eses|is|es)?)[',]*)(\d*)(\.*)(~?)$", tok)
        if not m:
            continue
        pitch_tok, dur_str, dots_str, tie_str = m.groups()
        if dur_str:
            dur = 4.0 / int(dur_str)
            if len(dots_str) == 1:
                dur *= 1.5
            elif len(dots_str) == 2:
                dur *= 1.75
            last_dur = dur
        else:
            dur = last_dur

        if max_beats is not None and elapsed >= max_beats - 1e-6:
            break

        if pitch_tok.startswith("r"):
            # Rest: extend previous note or skip if leading rest
            if notes:
                notes[-1][1] = round(notes[-1][1] + dur, 4)
            elapsed += dur
            tie_next = False
            continue

        letter, explicit_acc, oct_marks = _split_lily_pitch(pitch_tok)
        has_explicit_acc = pitch_tok not in ("c", "d", "e", "f", "g", "a", "b") and (
            pitch_tok.rstrip("',") != letter
        )

        # Relative octave calculation
        cur_idx = DIATONIC_IDX[letter]
        diff = cur_idx - prev_letter_idx
        octave = prev_octave
        if diff > 3:
            octave -= 1
        elif diff < -3:
            octave += 1
        octave += oct_marks.count("'") - oct_marks.count(",")
        prev_octave = octave
        prev_letter_idx = cur_idx

        acc_shift = explicit_acc if has_explicit_acc else key_acc.get(letter, 0)

        midi = (octave + 1) * 12 + MIDI_PC[letter] + acc_shift
        if tie_next and notes and notes[-1][0] == midi:
            notes[-1][1] = round(notes[-1][1] + dur, 4)
        else:
            notes.append([midi, round(dur, 4)])
        elapsed += dur
        tie_next = bool(tie_str)

    return notes


def extract_wikipedia_score(raw_bytes: bytes, block_index: int) -> str:
    txt = raw_bytes.decode("utf-8", "ignore")
    blocks = re.findall(r"<score[^>]*>(.*?)</score>", txt, flags=re.S)
    return blocks[block_index]


def main() -> None:
    SOURCES_DIR.mkdir(parents=True, exist_ok=True)
    REFS_DIR.mkdir(parents=True, exist_ok=True)

    specs = [
        {
            "id": "song-greensleeves",
            "url": "https://www.mutopiaproject.org/ftp/Traditional/greensleeves/greensleeves.mid",
            "license": "Public Domain",
            "save_source": "greensleeves.mid",
            "kind": "midi",
            "track": 1,
            "start_beat": 0.5,
            "max_beats": 47.5,  # 16 bars of 6/8 starting on bar 1 downbeat
            "excerpt_note": "Bars 1–16 (A and B sections from bar 1 downbeat, 6/8 in E minor)",
        },
        {
            "id": "song-brahms-lullaby",
            "url": "https://www.mutopiaproject.org/ftp/BrahmsJ/LullabyBrahms-C/LullabyBrahms-C.mid",
            "license": "Public Domain",
            "save_source": "LullabyBrahms-C.mid",
            "kind": "midi",
            "track": 1,
            "start_beat": 0.0,
            "max_beats": 24.0,  # 8 bars of 3/4 (pickup + 8 bars = 24 beats)
            "excerpt_note": "Bars 1–8 (opening phrase in C major, 3/4)",
        },
        {
            "id": "song-minuet-in-g",
            "url": "https://www.mutopiaproject.org/ftp/BachJS/BWVAnh114/anna-magdalena-04/anna-magdalena-04.mid",
            "license": "Public Domain",
            "save_source": "anna-magdalena-04.mid",
            "kind": "midi",
            "track": 1,
            "start_beat": 0.0,
            "max_beats": 48.0,  # 16 bars of 3/4
            "excerpt_note": "Bars 1–16 (complete Part A in G major, 3/4)",
        },
        {
            "id": "song-fur-elise",
            "url": "https://www.mutopiaproject.org/ftp/BeethovenLv/WoO59/fur_Elise_WoO59/fur_Elise_WoO59.mid",
            "license": "Public Domain",
            "save_source": "fur_Elise_WoO59.mid",
            "kind": "midi",
            "track": 1,
            "start_beat": 0.0,
            "max_beats": 12.5,  # pickup (0.5 beat) + bars 1–8 of 3/8 (12 beats)
            "excerpt_note": "Pickup + Bars 1–8 (opening theme in A minor, 3/8)",
        },
        {
            "id": "song-lagrima",
            "url": "https://www.mutopiaproject.org/ftp/TarregaF/lagrima-duo/lagrima-duo.mid",
            "license": "Public Domain",
            "save_source": "lagrima-duo.mid",
            "kind": "midi",
            "track": 1,
            "start_beat": 0.0,
            "max_beats": 24.0,  # Bars 1–8 in 3/4
            "excerpt_note": "Bars 1–8 (Part A in E major, 3/4)",
        },
        {
            "id": "song-adelita",
            "url": "https://www.mutopiaproject.org/ftp/TarregaF/adelita-duo/adelita-duo.mid",
            "license": "Public Domain",
            "save_source": "adelita-duo.mid",
            "kind": "midi",
            "track": 1,
            "start_beat": 0.0,
            "max_beats": 24.0,  # Bars 1–8 in 3/4
            "excerpt_note": "Bars 1–8 (Part A in E minor, 3/4)",
        },
        {
            "id": "song-silent-night",
            "url": "https://www.mutopiaproject.org/ftp/GruberFX/stille-orig/stille-orig.mid",
            "license": "Public Domain",
            "save_source": "stille-orig.mid",
            "kind": "midi",
            "track": 1,
            "start_beat": 0.0,
            "max_beats": 36.0,  # Bars 1–12 in 6/8 (3 beats/bar = 36 beats)
            "excerpt_note": "Bars 1–12 (complete melody in D major, 6/8)",
        },
        {
            "id": "song-first-noel",
            "url": "https://www.mutopiaproject.org/ftp/Traditional/first_noel/first_noel.mid",
            "license": "Public Domain",
            "save_source": "first_noel.mid",
            "kind": "midi",
            "track": 1,
            "start_beat": 0.0,
            "max_beats": 25.0,  # Pickup (1 beat) + Bars 1–8 (24 beats)
            "excerpt_note": "Pickup + Bars 1–8 (opening phrase in D major, 3/4)",
        },
        {
            "id": "song-pachelbel-canon",
            "url": "https://www.mutopiaproject.org/ftp/PachelbelJ/CanonInD/CanonInD.mid",
            "license": "CC-BY-3.0",
            "save_source": None,  # Do not commit CC-BY source file
            "kind": "midi",
            "track": 1,
            "start_beat": 0.0,
            "max_beats": 32.0,  # Bars 1–8 in 4/4 (32 beats)
            "excerpt_note": "Bars 1–8 (first 8 bars of Violin melody in D major, 4/4)",
        },
        {
            "id": "song-auld-lang-syne",
            "url": "https://en.wikipedia.org/w/index.php?title=Auld_Lang_Syne&oldid=1387840666&action=raw",
            "license": "CC-BY-SA-4.0 (Wikipedia factual PD melody score)",
            "save_source": None,
            "kind": "wiki_lily",
            "block_index": 0,
            "rel_pitch": "c'",
            "key_tuple": ("f", "major"),
            "max_beats": 32.0,  # Pickup (1 beat) + 7.75 bars = 32 beats (verse)
            "excerpt_note": "Verse (pickup + bars 1–8 in F major, 4/4)",
        },
        {
            "id": "song-londonderry-air",
            "url": "https://en.wikipedia.org/w/index.php?title=Londonderry_Air&oldid=1388242190&action=raw",
            "license": "CC-BY-SA-4.0 (Wikipedia factual PD melody score)",
            "save_source": None,
            "kind": "wiki_lily",
            "block_index": 0,
            "rel_pitch": "d'",
            "key_tuple": ("es", "major"),
            "max_beats": 31.5,  # Pickup (1.5 beats) + bars 1–8 (ending on es2)
            "excerpt_note": "Part A (pickup + bars 1–8 in Eb major, 4/4)",
        },
        {
            "id": "song-scarborough-fair",
            "url": "https://en.wikipedia.org/w/index.php?title=Scarborough_Fair_(ballad)&oldid=1388692810&action=raw",
            "license": "CC-BY-SA-4.0 (Wikipedia factual PD melody score)",
            "save_source": None,
            "kind": "wiki_lily",
            "block_index": 2,
            "rel_pitch": "c'",
            "key_tuple": ("d", "dorian"),
            "max_beats": 48.0,  # 16 bars of 3/4
            "excerpt_note": "Bars 1–16 (complete melody in D Dorian, 3/4)",
        },
    ]

    for spec in specs:
        data = download(spec["url"])
        sha = sha256_bytes(data)
        if spec["save_source"]:
            (SOURCES_DIR / spec["save_source"]).write_bytes(data)

        if spec["kind"] == "midi":
            notes = extract_midi_melody(
                data,
                track_index=spec["track"],
                max_beats=spec["max_beats"],
                start_beat=spec["start_beat"],
            )
        else:
            block = extract_wikipedia_score(data, spec["block_index"])
            if spec["id"] == "song-scarborough-fair":
                m = re.search(r"sopranoVoice\s*=\s*\\relative\s+[a-g][',]*\s*\{(.*?)\n\}", block, flags=re.S)
                assert m, "Could not locate sopranoVoice in Scarborough Fair"
                body = m.group(1)
            elif spec["id"] == "song-auld-lang-syne":
                m = re.search(r"\\relative\s+[a-g][',]*\s*\{(.*?)\}", block, flags=re.S)
                assert m, "Could not locate melody in Auld Lang Syne"
                body = m.group(1)
            else:
                body = block
            notes = lily_relative_to_notes(
                body,
                rel_pitch=spec["rel_pitch"],
                key_tuple=spec["key_tuple"],
                max_beats=spec["max_beats"],
            )

        ref_doc = {
            "source_url": spec["url"],
            "source_license": spec["license"],
            "sha256_of_downloaded_file": sha,
            "excerpt_note": spec["excerpt_note"],
            "notes": notes,
        }
        out_path = REFS_DIR / f"{spec['id']}.json"
        out_path.write_text(json.dumps(ref_doc, indent=2) + "\n", encoding="utf-8")
        print(f"{spec['id']:22s} | {len(notes):3d} notes | total_beats={sum(b for _, b in notes):5.2f} | sha={sha[:12]}")


if __name__ == "__main__":
    main()
