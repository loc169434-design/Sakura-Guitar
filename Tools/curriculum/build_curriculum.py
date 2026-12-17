#!/usr/bin/env python3
"""Generate Sakura Guitar's curriculum JSON from compact lesson/theory/quiz definitions."""
import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LEGACY_PATH = ROOT / "Tools" / "curriculum" / "legacy-lessons.json"
OUT_PATH = ROOT / "Sakura Guitar" / "Resources" / "guitar-curriculum.json"
OUT_EN_PATH = ROOT / "Sakura Guitar" / "Resources" / "guitar-curriculum-en.json"

STANDARD_TUNING = [40, 45, 50, 55, 59, 64]
TICKS_PER_BEAT = 480

NOTE_OFFSETS = {
    "C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3,
    "E": 4, "F": 5, "F#": 6, "Gb": 6, "G": 7, "G#": 8,
    "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11,
}

DURATIONS = {
    "1": 1920,
    "2": 960,
    "4": 480,
    "8": 240,
    "16": 120,
    "8t": 160,
}


def parse_note_midi(name: str) -> int:
    for idx in range(len(name)):
        if name[idx].isdigit() or (name[idx] == "-" and idx > 0):
            pitch = name[:idx]
            octave = int(name[idx:])
            return (octave + 1) * 12 + NOTE_OFFSETS[pitch]
    raise ValueError(f"Bad note name: {name}")


def first_position(midi: int, tuning=STANDARD_TUNING, forced_string: int | None = None) -> tuple[int, int]:
    if forced_string is not None:
        fret = midi - tuning[6 - forced_string]
        if not (0 <= fret <= 20):
            raise ValueError(f"Forced string {forced_string} invalid for midi {midi}")
        return (forced_string, fret)
    candidates = []
    for string in range(1, 7):
        fret = midi - tuning[6 - string]
        if 0 <= fret <= 20:
            candidates.append((string, fret))
    if not candidates:
        raise ValueError(f"No guitar position for midi {midi}")
    low = [c for c in candidates if c[1] <= 4]
    pool = low if low else candidates
    return min(pool, key=lambda c: (c[1], c[0]))


def ticks_per_bar(meter: list[int]) -> int:
    return TICKS_PER_BEAT * meter[0] * 4 // meter[1]


def build_chords() -> list[dict]:
    specs = [
        ("Em", [0, 2, 2, 0, 0, 0], [0, 2, 3, 0, 0, 0], 6, None),
        ("E", [0, 2, 2, 1, 0, 0], [0, 2, 3, 1, 0, 0], 6, None),
        ("Am", [None, 0, 2, 2, 1, 0], [0, 0, 2, 3, 1, 0], 5, None),
        ("A", [None, 0, 2, 2, 2, 0], [0, 0, 1, 2, 3, 0], 5, None),
        ("C", [None, 3, 2, 0, 1, 0], [0, 3, 2, 0, 1, 0], 5, None),
        ("G", [3, 2, 0, 0, 0, 3], [2, 1, 0, 0, 0, 3], 6, None),
        ("D", [None, None, 0, 2, 3, 2], [0, 0, 0, 1, 3, 2], 4, None),
        ("Dm", [None, None, 0, 2, 3, 1], [0, 0, 0, 2, 3, 1], 4, None),
        ("E7", [0, 2, 0, 1, 0, 0], [0, 2, 0, 1, 0, 0], 6, None),
        ("A7", [None, 0, 2, 0, 2, 0], [0, 0, 2, 0, 3, 0], 5, None),
        ("D7", [None, None, 0, 2, 1, 2], [0, 0, 0, 2, 1, 3], 4, None),
        ("G7", [3, 2, 0, 0, 0, 1], [3, 2, 0, 0, 0, 1], 6, None),
        ("F", [None, None, 3, 2, 1, 1], [0, 0, 3, 2, 1, 1], 4, {"fret": 1, "from": 1, "to": 2}),
        ("F·chặn", [1, 3, 3, 2, 1, 1], [1, 3, 4, 2, 1, 1], 6, {"fret": 1, "from": 1, "to": 6}),
        ("Bm", [None, 2, 4, 4, 3, 2], [0, 1, 3, 4, 2, 1], 5, {"fret": 2, "from": 1, "to": 5}),
        ("Cadd9", [None, 3, 2, 0, 3, 3], [0, 2, 1, 0, 3, 4], 5, None),
        ("B7", [None, 2, 1, 2, 0, 2], [0, 2, 1, 3, 0, 4], 5, None),
        ("F#m", [2, 4, 4, 2, 2, 2], [1, 3, 4, 1, 1, 1], 6, {"fret": 2, "from": 1, "to": 6}),
    ]
    return [
        {"name": n, "frets": fr, "fingers": fg, "root": r, "barre": b}
        for n, fr, fg, r, b in specs
    ]


CHORD_MAP = {c["name"]: c for c in build_chords()}


def melody_events(dsl: str, meter: list[int]) -> list[dict]:
    bar_ticks = ticks_per_bar(meter)
    bars = [b.strip() for b in dsl.split("|")]
    events = []
    tick = 0
    for bar_idx, bar in enumerate(bars):
        bar_start = bar_idx * bar_ticks
        bar_elapsed = 0
        for tok in bar.split():
            forced_string = None
            if "@" in tok:
                tok, s_str = tok.split("@", 1)
                forced_string = int(s_str)
            dotted = tok.endswith(".")
            if dotted:
                tok = tok[:-1]
            pitch_str, dur_str = tok.split("/", 1)
            dur = DURATIONS[dur_str]
            if dotted:
                dur = dur * 3 // 2
            if pitch_str != "r":
                midi = parse_note_midi(pitch_str)
                string, fret = first_position(midi, STANDARD_TUNING, forced_string)
                note = {"string": string, "fret": fret}
                if 1 <= fret <= 4:
                    note["finger"] = fret
                events.append({
                    "startTick": tick,
                    "durationTick": dur,
                    "notes": [note],
                })
            tick += dur
            bar_elapsed += dur
        assert bar_elapsed == bar_ticks, f"Bar {bar_idx + 1} ticks {bar_elapsed} != {bar_ticks} in {dsl}"
        assert tick == bar_start + bar_ticks
    return events


STRUM_PATTERNS = {
    "quarters": [(0, "d"), (2, "d"), (4, "d"), (6, "d")],
    "folk": [(0, "d"), (2, "d"), (3, "u"), (5, "u"), (6, "d"), (7, "u")],
    "eighths": [(i, "d" if i % 2 == 0 else "u") for i in range(8)],
    "waltz": [(0, "d"), (2, "d"), (4, "d")],
}

# (start_offset_ticks, duration_ticks, action)
# Actions: d, u, d_bass, d_treble, u_treble, p, P2, ima, p+ima
STYLE_PATTERNS = {
    "pop": [
        (0, 480, "d"), (480, 240, "d"), (720, 480, "u"),
        (1200, 240, "u"), (1440, 240, "d"), (1680, 240, "u"),
    ],
    "ballad": [
        (0, 480, "d_bass"), (480, 240, "d"), (720, 480, "u"),
        (1200, 240, "u"), (1440, 240, "d"), (1680, 120, "d_treble"), (1800, 120, "u"),
    ],
    "slowrock": [
        (0, 240, "d_bass"), (240, 240, "d_treble"), (480, 240, "u"),
        (720, 240, "d"), (960, 240, "d_treble"), (1200, 240, "u"),
    ],
    "valse": [
        (0, 480, "p"), (480, 480, "d_treble"), (960, 480, "d_treble"),
    ],
    "bolero": [
        (0, 240, "p"), (240, 120, "d_treble"), (360, 120, "u"),
        (480, 240, "P2"), (720, 240, "d_treble"),
        (960, 240, "p"), (1200, 240, "d_treble"),
        (1440, 240, "P2"), (1680, 240, "d_treble"),
    ],
    "rumba": [
        (0, 360, "d"), (360, 360, "u"), (720, 240, "d"), (960, 240, "u"),
        (1200, 120, "d_treble"), (1320, 120, "u"), (1440, 240, "d"), (1680, 240, "u"),
    ],
    "flamenco": [
        (0, 120, "d"), (120, 120, "d"), (240, 120, "d"), (360, 120, "u"),
        (480, 480, "d"),
        (960, 120, "d"), (1080, 120, "d"), (1200, 120, "d"), (1320, 120, "u"),
        (1440, 240, "d"), (1680, 240, "u"),
    ],
    "reggae": [
        (0, 240, "p"), (240, 120, "d_treble"),
        (720, 120, "d_treble"),
        (960, 240, "p"), (1200, 120, "d_treble"),
        (1680, 120, "d_treble"),
    ],
    "bossa": [
        (0, 240, "p+ima"), (240, 240, "ima"), (480, 240, "P2"),
        (720, 240, "ima"), (960, 480, "p"), (1440, 480, "p+ima"),
    ],
}


def _chord_note(shape: dict, string: int, pluck: str | None = None) -> dict:
    fret = shape["frets"][6 - string]
    assert fret is not None, f"Inactive string {string} on chord {shape['name']}"
    note = {"string": string, "fret": fret}
    finger = shape["fingers"][6 - string]
    if finger > 0:
        note["finger"] = finger
    if pluck is not None:
        note["pluck"] = pluck
    return note


def style_strum_events(chords_per_bar: list[str], style_name: str, meter: list[int], repeats: int = 1) -> list[dict]:
    bar_ticks = ticks_per_bar(meter)
    steps = STYLE_PATTERNS[style_name]
    events = []
    for bar_idx, chord_name in enumerate(chords_per_bar * repeats):
        shape = CHORD_MAP[chord_name]
        root = shape["root"]
        alt_bass = 4 if root in (6, 5) else 3
        if shape["frets"][6 - alt_bass] is None:
            alt_bass = root
        bar_start = bar_idx * bar_ticks
        for offset, dur, action in steps:
            assert offset + dur <= bar_ticks, f"Step overflows bar in {style_name}"
            stroke = None
            notes = []
            if action == "d":
                stroke = "d"
                for s in range(6, 0, -1):
                    if shape["frets"][6 - s] is not None:
                        notes.append(_chord_note(shape, s))
            elif action == "u":
                stroke = "u"
                for s in (1, 2, 3):
                    if shape["frets"][6 - s] is not None:
                        notes.append(_chord_note(shape, s))
            elif action == "d_bass":
                stroke = "d"
                for s in range(6, 3, -1):
                    if shape["frets"][6 - s] is not None:
                        notes.append(_chord_note(shape, s))
                if not notes:
                    notes.append(_chord_note(shape, root))
            elif action == "d_treble":
                stroke = "d"
                for s in (3, 2, 1):
                    if shape["frets"][6 - s] is not None:
                        notes.append(_chord_note(shape, s))
            elif action == "u_treble":
                stroke = "u"
                for s in (1, 2, 3):
                    if shape["frets"][6 - s] is not None:
                        notes.append(_chord_note(shape, s))
            elif action == "p":
                notes.append(_chord_note(shape, root, pluck="p"))
            elif action == "P2":
                notes.append(_chord_note(shape, alt_bass, pluck="p"))
            elif action == "ima":
                for s, pl in ((3, "i"), (2, "m"), (1, "a")):
                    notes.append(_chord_note(shape, s, pluck=pl))
            elif action == "p+ima":
                notes.append(_chord_note(shape, root, pluck="p"))
                for s, pl in ((3, "i"), (2, "m"), (1, "a")):
                    if s != root:
                        notes.append(_chord_note(shape, s, pluck=pl))
            else:
                raise ValueError(f"Unknown action: {action}")
            ev = {
                "startTick": bar_start + offset,
                "durationTick": dur,
                "notes": notes,
                "chord": chord_name,
            }
            if stroke is not None:
                ev["stroke"] = stroke
            events.append(ev)
    return events


def poly_events(dsl: str, meter: list[int], max_fret: int = 4) -> list[dict]:
    bar_ticks = ticks_per_bar(meter)
    bars = [b.strip() for b in dsl.split("|")]
    events = []
    tick = 0
    for bar_idx, bar in enumerate(bars):
        bar_start = bar_idx * bar_ticks
        bar_elapsed = 0
        for tok in bar.split():
            chord_name = None
            if tok.startswith("[") and "]" in tok:
                end_bracket = tok.index("]")
                chord_name = tok[1:end_bracket]
                tok = tok[end_bracket + 1:]
            dotted = tok.endswith(".")
            if dotted:
                tok = tok[:-1]
            notes_str, dur_str = tok.split("/", 1)
            dur = DURATIONS[dur_str]
            if dotted:
                dur = dur * 3 // 2
            if notes_str != "r":
                notes = []
                seen_strings = set()
                for part in notes_str.split("+"):
                    pluck = None
                    if ":" in part:
                        part, pluck = part.split(":", 1)
                    forced_string = None
                    if "@" in part:
                        part, s_str = part.split("@", 1)
                        forced_string = int(s_str)
                    midi = parse_note_midi(part)
                    string, fret = first_position(midi, STANDARD_TUNING, forced_string)
                    assert 0 <= fret <= max_fret, f"Fret {fret} > {max_fret} for {part} in bar {bar_idx + 1}"
                    assert string not in seen_strings, f"Duplicate string {string} in {tok}"
                    seen_strings.add(string)
                    note = {"string": string, "fret": fret}
                    if 1 <= fret <= 4:
                        note["finger"] = fret
                    if pluck is not None:
                        note["pluck"] = pluck
                    notes.append(note)
                ev = {
                    "startTick": tick,
                    "durationTick": dur,
                    "notes": notes,
                }
                if chord_name is not None:
                    ev["chord"] = chord_name
                events.append(ev)
            tick += dur
            bar_elapsed += dur
        assert bar_elapsed == bar_ticks, f"Bar {bar_idx + 1} ticks {bar_elapsed} != {bar_ticks}"
        assert tick == bar_start + bar_ticks
    return events


def strum_events(chords_per_bar: list[str], pattern_name: str, meter: list[int], repeats: int = 1) -> list[dict]:
    bar_ticks = ticks_per_bar(meter)
    pattern = STRUM_PATTERNS[pattern_name]
    events = []
    bars = chords_per_bar * repeats
    for bar_idx, chord_name in enumerate(bars):
        shape = CHORD_MAP[chord_name]
        bar_start = bar_idx * bar_ticks
        for idx, (slot, stroke) in enumerate(pattern):
            start = bar_start + slot * 240
            next_slot_tick = bar_start + (pattern[idx + 1][0] * 240 if idx + 1 < len(pattern) else bar_ticks)
            dur = next_slot_tick - start
            allowed_strings = range(1, 7) if stroke == "d" else range(1, 4)
            notes = []
            for s in sorted(allowed_strings, reverse=True):
                fret = shape["frets"][6 - s]
                if fret is None:
                    continue
                note = {"string": s, "fret": fret}
                finger = shape["fingers"][6 - s]
                if finger > 0:
                    note["finger"] = finger
                notes.append(note)
            events.append({
                "startTick": start,
                "durationTick": dur,
                "notes": notes,
                "chord": chord_name,
                "stroke": stroke,
            })
    return events


PICK_PATTERNS = {
    "pima8": ["p", "i", "m", "a", "m", "i", "m", "i"],
    "pima6": ["p", "i", "m", "a", "m", "i"],
    "travis": ["p", "m", "P2", "i", "p", "m", "P2", "i"],
}


def pick_events(chords_per_bar: list[str], pattern_name: str, meter: list[int], repeats: int = 1) -> list[dict]:
    bar_ticks = ticks_per_bar(meter)
    pattern = PICK_PATTERNS[pattern_name]
    assert len(pattern) * 240 == bar_ticks
    events = []
    bars = chords_per_bar * repeats
    for bar_idx, chord_name in enumerate(bars):
        shape = CHORD_MAP[chord_name]
        root = shape["root"]
        alt_bass = 4 if root in (6, 5) else 3
        bar_start = bar_idx * bar_ticks
        for step, finger_code in enumerate(pattern):
            if finger_code == "p":
                target_string, pluck = root, "p"
            elif finger_code == "P2":
                target_string, pluck = alt_bass, "p"
            else:
                target_string = {"i": 3, "m": 2, "a": 1}[finger_code]
                pluck = finger_code
            if shape["frets"][6 - target_string] is None:
                target_string = root
            fret = shape["frets"][6 - target_string]
            assert fret is not None
            note = {"string": target_string, "fret": fret, "pluck": pluck}
            lh = shape["fingers"][6 - target_string]
            if lh > 0:
                note["finger"] = lh
            events.append({
                "startTick": bar_start + step * 240,
                "durationTick": 240,
                "notes": [note],
                "chord": chord_name,
            })
    return events


def romance_events() -> list[dict]:
    bars_melody = [
        ["B4", "B4", "B4"],
        ["B4", "A4", "G4"],
        ["G4", "F#4", "E4"],
        ["E4", "G4", "B4"],
    ] * 2
    events = []
    for bar_idx, triplets in enumerate(bars_melody):
        bar_start = bar_idx * 1440
        for t_idx, pitch_name in enumerate(triplets):
            base_tick = bar_start + t_idx * 480
            midi = parse_note_midi(pitch_name)
            fret = midi - STANDARD_TUNING[5]  # string 1 = E4 (index 5)
            assert 0 <= fret <= 24
            mel_note = {"string": 1, "fret": fret, "pluck": "a"}
            if 1 <= fret <= 4:
                mel_note["finger"] = fret
            first_notes = [{"string": 6, "fret": 0, "pluck": "p"}, mel_note] if t_idx == 0 else [mel_note]
            events.append({"startTick": base_tick, "durationTick": 160, "notes": first_notes})
            events.append({"startTick": base_tick + 160, "durationTick": 160, "notes": [{"string": 2, "fret": 0, "pluck": "m"}]})
            events.append({"startTick": base_tick + 320, "durationTick": 160, "notes": [{"string": 3, "fret": 0, "pluck": "i"}]})
    return events


def make_lesson(
    lesson_id: str,
    title: str,
    track: str,
    unit: str,
    skills: list[str],
    stage: int,
    tempo: int,
    meter: list[int],
    coaching: str,
    events: list[dict],
    style: str | None = None,
    credit: dict | None = None,
) -> dict:
    lesson = {
        "schemaVersion": 2,
        "id": lesson_id,
        "title": title,
        "track": track,
        "detail": "",
        "coaching": coaching,
        "tempo": tempo,
        "ticksPerBeat": TICKS_PER_BEAT,
        "meter": meter,
        "tuningMidiByStringFromSixToOne": list(STANDARD_TUNING),
        "events": events,
        "unit": unit,
        "skills": skills,
        "stage": stage,
    }
    if style is not None:
        lesson["style"] = style
    if credit is not None:
        lesson["credit"] = credit
    return lesson


def validate_lesson(lesson: dict) -> None:
    version = lesson["schemaVersion"]
    assert version in (1, 2, 3)
    assert lesson["id"] and lesson["title"]
    assert 35 <= lesson["tempo"] <= 180
    tpb = lesson["ticksPerBeat"]
    meter = lesson["meter"]
    assert 1 <= tpb <= 960
    assert len(meter) == 2 and 1 <= meter[0] <= 12 and meter[1] in (2, 4, 8)
    assert (tpb * 4) % meter[1] == 0
    tpbar = tpb * meter[0] * 4 // meter[1]
    assert len(lesson["tuningMidiByStringFromSixToOne"]) == 6
    events = lesson["events"]
    assert 1 <= len(events) <= 16384
    prev_end = 0
    prev_start = -1
    last_notes = {}
    for ev in events:
        assert prev_start < ev["startTick"] < tpbar * 200
        if version < 3:
            assert ev["startTick"] >= prev_end
        assert 0 < ev["durationTick"] <= tpbar
        assert ev["startTick"] + ev["durationTick"] <= tpbar * 200
        if "stroke" in ev and ev["stroke"] is not None:
            assert ev["stroke"] in ("d", "u")
        notes = ev["notes"]
        assert notes and len({n["string"] for n in notes}) == len(notes)
        for n in notes:
            assert 1 <= n["string"] <= 6 and 0 <= n["fret"] <= 24
            if "finger" in n and n["finger"] is not None:
                assert 1 <= n["finger"] <= 4
            if "pluck" in n and n["pluck"] is not None:
                assert n["pluck"] in ("p", "i", "m", "a")
            technique = n.get("technique")
            assert technique is None or (version >= 3 and technique in
                                         ("slide", "hammerOn", "pullOff", "mute", "slap"))
            if version >= 3:
                previous = last_notes.get(n["string"])
                if previous is not None:
                    assert previous[1] <= ev["startTick"]
                if technique in ("slide", "hammerOn", "pullOff"):
                    assert previous is not None and previous[1] == ev["startTick"]
                    source = previous[0]
                    assert source.get("technique") != "mute"
                    assert n["fret"] != source["fret"]
                    if technique == "hammerOn":
                        assert n["fret"] > source["fret"]
                    if technique == "pullOff":
                        assert n["fret"] < source["fret"]
                last_notes[n["string"]] = (n, ev["startTick"] + ev["durationTick"])
        prev_start = ev["startTick"]
        prev_end = ev["startTick"] + ev["durationTick"]


def promote_tab_v3(lessons: list[dict]) -> None:
    """Keep musical pitches and right-hand fingering while adding blues articulations."""
    for lesson in lessons:
        lesson["schemaVersion"] = 3
        if lesson["id"] != "lead-blues-riff":
            continue
        for tick, technique in ((480, "hammerOn"), (720, "slide"),
                                (960, "pullOff"), (1200, "pullOff")):
            event = next(e for e in lesson["events"] if e["startTick"] == tick)
            next(n for n in event["notes"] if n["string"] == 3)["technique"] = technique
    for lesson in lessons:
        validate_lesson(lesson)


def build_lessons() -> list[dict]:
    legacy = json.loads(LEGACY_PATH.read_text(encoding="utf-8"))["lessons"]
    legacy_meta = {
        "open-strings-01": ("notes", ["openStrings"], 1),
        "fret-1234": ("notes", ["fretNotes"], 2),
        "chords-em-am": ("chords", ["openChords", "chordChanges"], 3),
        "fingerstyle-pima": ("fingerstyle", ["fingerpicking"], 7),
        "fingerstyle-bass-melody": ("fingerstyle", ["fingerpicking", "melody"], 11),
    }
    lessons = []
    for item in legacy:
        unit, skills, stage = legacy_meta[item["id"]]
        copied = dict(item)
        copied["schemaVersion"] = 2
        copied["unit"] = unit
        copied["skills"] = skills
        copied["stage"] = stage
        lessons.append(copied)

    lessons.extend([
        make_lesson(
            "open-strings-02", "Dây buông 2", "Cơ bản", "notes", ["openStrings"], 1, 70, [4, 4],
            "Gảy đều từ trầm đến cao rồi quay lại.",
            melody_events("E2/4 A2/4 D3/4 G3/4 | B3/4 E4/4 B3/4 G3/4 | D3/4 A2/4 E2/2", [4, 4]),
        ),
        make_lesson(
            "notes-s1", "Nốt dây 1", "Luyện ngón", "notes", ["fretNotes", "melody"], 2, 70, [4, 4],
            "Giữ ngón sát thanh phím để tiếng vang tròn.",
            melody_events("E4/4 F4/4 G4/2 | G4/4 F4/4 E4/2 | E4/4 G4/4 F4/4 E4/4 | F4/4 G4/4 E4/2", [4, 4]),
        ),
        make_lesson(
            "notes-s2", "Nốt dây 2", "Luyện ngón", "notes", ["fretNotes", "melody"], 2, 70, [4, 4],
            "Cong tròn ngón trỏ để không chạm dây 1.",
            melody_events("B3/4 C4/4 D4/2 | D4/4 C4/4 B3/2 | B3/4 D4/4 C4/4 B3/4 | C4/4 D4/4 B3/2", [4, 4]),
        ),
        make_lesson(
            "strum-em-am-quarters", "Em Am theo nhịp", "Hợp âm", "chords", ["openChords", "strumming"], 3, 66, [4, 4],
            "Quạt xuống đều bốn phách, chuyển trước nhịp 1.",
            strum_events(["Em", "Am", "Em", "Am"], "quarters", [4, 4], repeats=2),
        ),
        make_lesson(
            "song-ode-to-joy", "Ode to Joy", "Cơ bản", "songs", ["tabReading", "melody"], 4, 80, [4, 4],
            "Đọc số phím theo nhịp đều, ngân đủ phách cuối.",
            melody_events(
                "E4/4 E4/4 F4/4 G4/4 | G4/4 F4/4 E4/4 D4/4 | C4/4 C4/4 D4/4 E4/4 | E4/4. D4/8 D4/2 | "
                "E4/4 E4/4 F4/4 G4/4 | G4/4 F4/4 E4/4 D4/4 | C4/4 C4/4 D4/4 E4/4 | D4/4. C4/8 C4/2",
                [4, 4],
            ),
        ),
        make_lesson(
            "melody-first-light", "Nắng sớm", "Luyện ngón", "songs", ["melody", "tabReading"], 4, 68, [4, 4],
            "Gảy nhẹ, giữ nhịp đều; câu sau mở rộng mô-típ rồi khép lại trên Mi.",
            melody_events(
                "E3/4 G3/8 A3/8 B3/4 G3/4 | A3/4 C4/4 B3/8 A3/8 G3/4 | "
                "E3/8 G3/8 B3/4 D4/4 B3/4 | A3/4 B3/8 C4/8 B3/4 G3/4 | "
                "G3/4 A3/8 B3/8 D4/4 C4/4 | B3/4 A3/4 G3/8 E3/8 G3/4 | "
                "A3/8 B3/8 C4/4 B3/4 A3/4 | G3/4 E3/4 E3/2", [4, 4]),
            credit={"composer": "Sakura Guitar", "arranger": "Sakura Guitar", "artist": "Sakura Guitar", "license": "original", "source": "Tools/curriculum/build_curriculum.py", "eraNote": "Sáng tác gốc cho Sakura Guitar."},
        ),
        make_lesson(
            "melody-quiet-river", "Dòng sông êm", "Luyện ngón", "songs", ["melody", "tabReading"], 4, 66, [4, 4],
            "Giữ tiếng đàn mềm; mô-típ đi lên rồi trở lại theo các câu biến tấu nhẹ.",
            melody_events(
                "E3/4 G3/4 A3/8 B3/8 A3/4 | G3/4 E3/4 G3/8 A3/8 B3/4 | "
                "D4/4 B3/8 A3/8 G3/4 E3/4 | A3/4 G3/8 E3/8 G3/4 A3/4 | "
                "B3/4 D4/4 E4/8 D4/8 B3/4 | A3/4 B3/8 A3/8 G3/4 E3/4 | "
                "G3/8 A3/8 B3/4 A3/4 G3/4 | E3/4 G3/4 E3/2", [4, 4]),
            credit={"composer": "Sakura Guitar", "arranger": "Sakura Guitar", "artist": "Sakura Guitar", "license": "original", "source": "Tools/curriculum/build_curriculum.py", "eraNote": "Sáng tác gốc cho Sakura Guitar."},
        ),
        make_lesson(
            "melody-evening-star", "Sao chiều", "Luyện ngón", "songs", ["melody", "tabReading"], 4, 64, [4, 4],
            "Để giai điệu ngân thoáng; câu giữa lên cao rồi trở về nốt kết êm.",
            melody_events(
                "G3/4 B3/8 D4/8 E4/4 D4/4 | B3/4 A3/8 G3/8 A3/4 B3/4 | "
                "D4/4 E4/4 G4/8 E4/8 D4/4 | B3/4 D4/8 B3/8 A3/4 G3/4 | "
                "G3/8 A3/8 B3/4 D4/4 E4/4 | D4/4 B3/4 A3/8 G3/8 A3/4 | "
                "B3/4 D4/8 E4/8 D4/4 B3/4 | A3/4 G3/4 E3/2", [4, 4]),
            credit={"composer": "Sakura Guitar", "arranger": "Sakura Guitar", "artist": "Sakura Guitar", "license": "original", "source": "Tools/curriculum/build_curriculum.py", "eraNote": "Sáng tác gốc cho Sakura Guitar."},
        ),
        make_lesson(
            "strum-c-g", "C và G", "Hợp âm", "chords", ["openChords", "chordChanges"], 5, 66, [4, 4],
            "Giữ cổ tay lỏng khi chuyển giữa C và G.",
            strum_events(["C", "C", "G", "G", "C", "G", "C", "C"], "quarters", [4, 4]),
        ),
        make_lesson(
            "strum-g-d-em-c", "G D Em C", "Hợp âm", "chords", ["chordChanges", "strumming"], 5, 72, [4, 4],
            "Quạt xuống-xuống-lên-lên-xuống-lên theo vòng 4 hợp âm.",
            strum_events(["G", "D", "Em", "C"], "folk", [4, 4], repeats=2),
        ),
        make_lesson(
            "song-twinkle", "Twinkle Twinkle", "Cơ bản", "songs", ["melody", "rhythm"], 6, 84, [4, 4],
            "Nghe rõ nốt trắng ở cuối mỗi câu hai ô.",
            melody_events(
                "G3/4 G3/4 D4/4 D4/4 | E4/4 E4/4 D4/2 | C4/4 C4/4 B3/4 B3/4 | A3/4 A3/4 G3/2 | "
                "D4/4 D4/4 C4/4 C4/4 | B3/4 B3/4 A3/2 | D4/4 D4/4 C4/4 C4/4 | B3/4 B3/4 A3/2 | "
                "G3/4 G3/4 D4/4 D4/4 | E4/4 E4/4 D4/2 | C4/4 C4/4 B3/4 B3/4 | A3/4 A3/4 G3/2",
                [4, 4],
            ),
        ),
        make_lesson(
            "song-jingle-bells", "Jingle Bells", "Cơ bản", "songs", ["melody", "rhythm"], 6, 90, [4, 4],
            "Chú ý phách chấm dôi và nốt móc đơn nối câu.",
            melody_events(
                "E4/4 E4/4 E4/2 | E4/4 E4/4 E4/2 | E4/4 G4/4 C4/4. D4/8 | E4/1 | "
                "F4/4 F4/4 F4/4. F4/8 | F4/4 E4/4 E4/4 E4/8 E4/8 | E4/4 D4/4 D4/4 E4/4 | D4/2 G4/2",
                [4, 4],
            ),
        ),
        make_lesson(
            "fs-arpeggio-c-am-g-em", "Rải C Am G Em", "Fingerstyle", "fingerstyle", ["fingerpicking"], 7, 60, [4, 4],
            "Giữ bass bằng ngón cái p, rải đều i–m–a.",
            pick_events(["C", "Am", "G", "Em"], "pima8", [4, 4], repeats=2),
        ),
        make_lesson(
            "song-happy-birthday", "Happy Birthday", "Cơ bản", "songs", ["sheetReading", "melody"], 8, 90, [3, 4],
            "Đếm nhịp 3/4 và đọc cao độ trên khuông nhạc.",
            melody_events(
                "G3/8 G3/8 A3/4 G3/4 | C4/4 B3/2 | G3/8 G3/8 A3/4 G3/4 | D4/4 C4/2 | "
                "G3/8 G3/8 G4/4 E4/4 | C4/4 B3/4 A3/4 | F4/8 F4/8 E4/4 C4/4 | D4/4 C4/2",
                [3, 4],
            ),
        ),
        make_lesson(
            "song-rising-sun", "House of the Rising Sun", "Fingerstyle", "fingerstyle", ["fingerpicking", "chordChanges"], 9, 72, [6, 8],
            "Rải đều 6 nốt mỗi ô theo nhịp 6/8.",
            pick_events(["Am", "C", "D", "F", "Am", "C", "E", "E", "Am", "C", "D", "F", "Am", "E", "Am", "E"], "pima6", [6, 8]),
        ),
        make_lesson(
            "strum-am-dm-e", "Am Dm E", "Hợp âm", "chords", ["chordChanges", "strumming"], 10, 72, [4, 4],
            "Giữ nhịp quạt đều khi đổi từ Dm sang E.",
            strum_events(["Am", "Dm", "E", "Am"], "folk", [4, 4], repeats=2),
        ),
        make_lesson(
            "song-amazing-grace", "Amazing Grace", "Hợp âm", "songs", ["chordChanges", "strumming"], 10, 80, [3, 4],
            "Quạt ba phách nhẹ nhàng theo nhịp van 3/4.",
            strum_events(["G", "G", "C", "G", "G", "G", "D", "D", "G", "G", "C", "G", "G", "D", "G", "G"], "waltz", [3, 4]),
        ),
        make_lesson(
            "fs-travis-c-g", "Travis C G", "Fingerstyle", "fingerstyle", ["fingerpicking", "melody"], 11, 64, [4, 4],
            "Luân phiên hai dây bass bằng ngón cái p.",
            pick_events(["C", "C", "G", "G", "C", "G", "C", "C"], "travis", [4, 4]),
        ),
        make_lesson(
            "strum-f-barre", "Hợp âm chặn F", "Hợp âm", "chords", ["barreChords", "chordChanges"], 12, 60, [4, 4],
            "Ép cạnh ngón trỏ sát phím 1 để đủ 6 dây.",
            strum_events(["C", "F·chặn", "G", "C"], "quarters", [4, 4], repeats=2),
        ),
        make_lesson(
            "song-romance-intro", "Romance (thử thách)", "Fingerstyle", "fingerstyle", ["fingerpicking", "melody"], 12, 70, [3, 4],
            "Gảy p và a cùng lúc ở đầu ô, thả đều m–i.",
            romance_events(),
        ),
        # --- Strum styles (unit: strum-styles) ---
        make_lesson(
            "strum-style-pop", "Điệu Pop (D–DU–UDU)", "Hợp âm", "strum-styles", ["strumming", "chordChanges"], 5, 84, [4, 4],
            "Cổ tay lắc đều xuống–xuống–lên–lên–xuống–lên theo vòng C–G–Am–F.",
            style_strum_events(["C", "G", "Am", "F"], "pop", [4, 4], repeats=2),
            style="pop",
        ),
        make_lesson(
            "strum-style-ballad", "Điệu Ballad 4/4", "Hợp âm", "strum-styles", ["strumming", "rhythm"], 9, 68, [4, 4],
            "Phách 1 quạt trầm nhẹ, cuối ô thêm xuống–lên nối hợp âm.",
            style_strum_events(["C", "Am", "Dm", "G"], "ballad", [4, 4], repeats=2),
            style="ballad",
        ),
        make_lesson(
            "strum-style-slow-rock", "Điệu Slow Rock 6/8", "Hợp âm", "strum-styles", ["strumming", "rhythm"], 9, 62, [6, 8],
            "Nhấn phách 1 và 4 theo 6 phách đơn đều đặn.",
            style_strum_events(["G", "Em", "C", "D"], "slowrock", [6, 8], repeats=2),
            style="slowrock",
        ),
        make_lesson(
            "strum-style-valse", "Điệu Valse 3/4", "Hợp âm", "strum-styles", ["strumming", "chordChanges"], 10, 92, [3, 4],
            "Ngón cái p gảy bass phách 1, quạt nhẹ ba dây dưới ở phách 2–3.",
            style_strum_events(["Am", "Dm", "E7", "Am", "C", "G", "E7", "Am"], "valse", [3, 4]),
            style="valse",
        ),
        make_lesson(
            "strum-style-bolero", "Điệu Bolero", "Hợp âm", "strum-styles", ["strumming", "rhythm"], 10, 72, [4, 4],
            "Bass phách 1 rồi quạt xuống–lên nhanh, giữ bass xen kẽ đều ở phách 2–3–4.",
            style_strum_events(["Am", "Dm", "E7", "Am", "Dm", "Am", "E7", "Am"], "bolero", [4, 4]),
            style="bolero",
        ),
        make_lesson(
            "strum-style-reggae", "Điệu Reggae (Nghịch phách)", "Hợp âm", "strum-styles", ["strumming", "rhythm"], 11, 86, [4, 4],
            "Chặt gọn ở phách nghịch (&), thả lực tay trái ngay sau khi quạt.",
            style_strum_events(["Am", "Dm", "Am", "E7"], "reggae", [4, 4], repeats=2),
            style="reggae",
        ),
        make_lesson(
            "strum-style-bossa-nova", "Điệu Bossa Nova", "Fingerstyle", "strum-styles", ["fingerpicking", "rhythm"], 11, 104, [4, 4],
            "Ngón cái p giữ bass luân phiên, i–m–a nhấc đều ba dây dưới theo nhịp đảo.",
            style_strum_events(["Am", "Dm", "G7", "C", "Am", "Dm", "E7", "Am"], "bossa", [4, 4]),
            style="bossa",
        ),
        make_lesson(
            "strum-style-rumba", "Điệu Rumba Flamenca", "Hợp âm", "strum-styles", ["strumming", "rhythm"], 12, 96, [4, 4],
            "Xoay cổ tay linh hoạt ở tiết tấu 16, nhấn vào phách nghịch.",
            style_strum_events(["Am", "G", "F", "E"], "rumba", [4, 4], repeats=2),
            style="rumba",
        ),
        make_lesson(
            "strum-style-flamenco", "Rasgueado Flamenco", "Hợp âm", "strum-styles", ["strumming", "rhythm"], 12, 80, [4, 4],
            "Bung lần lượt ba ngón xuống thật nhanh như móc kép rồi hất lên.",
            style_strum_events(["E", "F", "G", "F", "E", "F", "G", "E"], "flamenco", [4, 4]),
            style="flamenco",
        ),
        # --- New Public-Domain Songs (12 songs, 9 fingerstyle, 8-16 bars, first position) ---
        make_lesson(
            "song-auld-lang-syne", "Auld Lang Syne (Khúc Giao Thừa Tết Tây)", "Cơ bản", "songs", ["sheetReading", "melody"], 6, 88, [4, 4],
            "Gảy rõ từng nốt giai điệu đêm Giao Thừa nhịp 4/4, chú ý các phách chấm dôi ngân ấm áp.",
            melody_events(
                "r/2 r/4 D3/4 | "
                "G3/4. G3/8 G3/4 B3/4 | A3/4. G3/8 A3/4 B3/4 | G3/4. G3/8 B3/4 D4/4 | E4/2. E4/4 | "
                "D4/4. B3/8 B3/4 G3/4 | A3/4. G3/8 A3/4 B3/4 | G3/4. E3/8 E3/4 D3/4 | G3/2. r/4",
                [4, 4],
            ),
            credit={
                "title": "Auld Lang Syne (Khúc Giao Thừa Tết Tây)",
                "composer": "Dân gian (Scotland) · Robert Burns (1759–1796)",
                "arranger": "Sakura Guitar",
                "license": "public-domain",
                "source": "https://en.wikipedia.org/wiki/Auld_Lang_Syne",
            },
        ),
        make_lesson(
            "song-first-noel", "The First Noel", "Cơ bản", "songs", ["sheetReading", "melody"], 6, 92, [3, 4],
            "Giữ nhịp 3/4 đều đặn, ngân trọn các nốt trắng đầu câu.",
            melody_events(
                "r/2 B3/8 A3/8 | "
                "G3/4. A3/8 B3/8 C4/8 | D4/2 E4/8 F#4/8 | G4/4 F#4/4 E4/4 | D4/2 E4/8 F#4/8 | "
                "G4/4 F#4/4 E4/4 | D4/4 E4/4 F#4/4 | G4/4 D4/4 C4/4 | B3/2 B3/8 A3/8",
                [3, 4],
            ),
            credit={
                "title": "The First Noel",
                "composer": "Dân gian (Anh, xuất bản 1833)",
                "arranger": "Sakura Guitar",
                "license": "public-domain",
                "source": "https://en.wikipedia.org/wiki/The_First_Noel",
            },
        ),
        make_lesson(
            "song-pachelbel-canon", "Canon in D (Chủ đề)", "Fingerstyle", "songs", ["fingerpicking", "chordChanges"], 7, 72, [4, 4],
            "Gảy đồng thời bass ngón p và giai điệu trên dây cao mỗi hai phách.",
            poly_events(
                "G2:p+G4:a/2 D3:p+F#4:a/2 | "
                "E2:p+E4:a/2 B2:p+D4:m/2 | "
                "C3:p+C4:m/2 G2:p+B3:m/2 | "
                "C3:p+C4:m/2 D3:p+E4:a/2 | "
                "G2:p+B3:m/2 D3:p/2 | "
                "G2:p+G3:i/2 G2:p+B3:m/2 | "
                "C3:p+E4:a/2 G2:p+G4:a/2 | "
                "E2:p+E4:a/2 D3:p+F#4:a/2",
                [4, 4],
            ),
            credit={
                "title": "Canon in D (P.37)",
                "composer": "Johann Pachelbel (1653–1706)",
                "arranger": "Sakura Guitar",
                "license": "public-domain",
                "source": "https://imslp.org/wiki/Canon_and_Gigue_in_D_major,_P.37_(Pachelbel,_Johann)",
            },
        ),
        make_lesson(
            "song-brahms-lullaby", "Brahms' Lullaby", "Cơ bản", "songs", ["sheetReading", "melody"], 8, 76, [3, 4],
            "Đọc khuông nhạc 3/4, ngân êm các nốt trắng đầu câu.",
            melody_events(
                "r/2 B3/8 B3/8 | D4/4. B3/8 B3/4 | D4/2 B3/8 D4/8 | G4/4 F#4/4. E4/8 | "
                "E4/4 D4/4 A3/8 B3/8 | C4/4 A3/4 A3/8 B3/8 | C4/2 A3/8 C4/8 | "
                "F#4/8 E4/8 D4/4 F#4/4 | G4/2 r/4",
                [3, 4],
            ),
            credit={
                "title": "Wiegenlied, Op. 49 No. 4",
                "composer": "Johannes Brahms (1833–1897)",
                "arranger": "Sakura Guitar",
                "license": "public-domain",
                "source": "https://imslp.org/wiki/5_Lieder,_Op.49_(Brahms,_Johannes)",
            },
        ),
        make_lesson(
            "song-greensleeves", "Greensleeves", "Fingerstyle", "songs", ["fingerpicking", "melody"], 9, 76, [6, 8],
            "Giai điệu 6/8 nhẹ nhàng, giữ bass ngón p tách bạch với dây 1–2.",
            poly_events(
                "A2:p+C4:m/4 D4:m/8 E3:p+E4:a/8. F4:a/16 E4:a/8 | "
                "G2:p+D4:m/4 B3:m/8 D3:p+G3:i/8. A3:i/16 B3:m/8 | "
                "A2:p+C4:m/4 A3:i/8 E3:p+A3:i/8. G#3:i/16 A3:i/8 | "
                "E2:p+B3:m/4. E3:p/4 A3:i/8 | "
                "A2:p+C4:m/4 D4:m/8 E3:p+E4:a/8. F4:a/16 E4:a/8 | "
                "G2:p+D4:m/4 B3:m/8 D3:p+G3:i/8. A3:i/16 B3:m/8 | "
                "E2:p+C4:m/8. B3:m/16 A3:i/8 E3:p+G#3:i/8. F#3:p/16 G#3:i/8 | "
                "A2:p+A3:i/4. A2:p+A3:i/4. | "
                "C3:p+G4:a/4. G4:a/8. F#4:a/16 E4:a/8 | "
                "G2:p+D4:m/4 B3:m/8 D3:p+G3:i/8. A3:i/16 B3:m/8 | "
                "A2:p+C4:m/4 A3:i/8 E3:p+A3:i/8. G#3:i/16 A3:i/8 | "
                "E2:p+B3:m/4 G#3:i/8 E2:p+E3:i/4. | "
                "C3:p+G4:a/4. G4:a/8. F4:a/16 E4:a/8 | "
                "G2:p+D4:m/4 B3:m/8 D3:p+G3:i/8. A3:i/16 B3:m/8 | "
                "E2:p+C4:m/8. B3:m/16 A3:i/8 E3:p+G#3:i/8. F#3:p/16 G#3:i/8 | "
                "A2:p+A3:i/4. A2:p+A3:i/4 r/8",
                [6, 8],
            ),
            credit={
                "title": "Greensleeves",
                "composer": "Dân gian (Anh, thế kỷ XVI)",
                "arranger": "Sakura Guitar",
                "license": "public-domain",
                "source": "https://en.wikipedia.org/wiki/Greensleeves",
            },
        ),
        make_lesson(
            "song-scarborough-fair", "Scarborough Fair", "Fingerstyle", "songs", ["fingerpicking", "melody"], 9, 80, [3, 4],
            "Giữ âm sắc tròn ấm ở thế bấm đầu cần đàn, nhịp 3/4 đều.",
            poly_events(
                "D3:p/2 D3:p/4 | A2:p+A3:i/8 A3:i/4. A3:i/4 | "
                "A2:p+E3:p/4. F3:p/8 E3:p/4 | D3:p/2. | "
                "r/4 A2:p+A3:i/4 C3:p+C4:m/4 | D3:p+D4:m/2 C3:p+C4:m/4 | "
                "A2:p+A3:i/4 G2:p+B3:m/4 G2:p+G3:i/4 | A2:p+A3:i/2 D3:p+D4:m/4 | "
                "D3:p+D4:m/2 D3:p+D4:m/4 | C3:p+C4:m/2 A2:p+A3:i/4 | "
                "A2:p+A3:i/4 G2:p+G3:i/4 F3:p/4 | A2:p+E3:p/2. | "
                "D3:p/2 A2:p+A3:i/4 | G2:p+G3:i/2 F3:p/4 | "
                "A2:p+E3:p/4 D3:p/4 C3:p/4 | D3:p/2.",
                [3, 4],
            ),
            credit={
                "title": "Scarborough Fair",
                "composer": "Dân gian (Anh)",
                "arranger": "Sakura Guitar",
                "license": "public-domain",
                "source": "https://en.wikipedia.org/wiki/Scarborough_Fair_(ballad)",
            },
        ),
        make_lesson(
            "song-silent-night", "Silent Night", "Fingerstyle", "songs", ["fingerpicking", "melody"], 10, 68, [6, 8],
            "Gảy êm 6/8 ở thế bấm đầu cần đàn với bass D3 và A2.",
            poly_events(
                "D3:p+A3:i/8. B3:m/16 A3:i/8 F#3:i/4. | "
                "D3:p+A3:i/8. B3:m/16 A3:i/8 F#3:i/4. | "
                "A2:p+E4:a/8. D#4:m/16 E4:a/8 A2:p+C#4:m/4. | "
                "D3:p+D4:m/8. C#4:m/16 D4:m/8 D3:p+A3:i/4. | "
                "G2:p+B3:m/8. C#4:m/16 B3:m/8 G2:p+D4:m/8. C#4:m/16 B3:m/8 | "
                "D3:p+A3:i/8. B3:m/16 A3:i/8 F#3:i/4. | "
                "G2:p+B3:m/8. C#4:m/16 B3:m/8 G2:p+D4:m/8. C#4:m/16 B3:m/8 | "
                "D3:p+A3:i/8. B3:m/16 A3:i/8 F#3:i/4. | "
                "A2:p+C#4:m/8. C#4:m/16 C#4:m/8 A2:p+E4:a/8 D4:m/8 C#4:m/8 | "
                "D3:p+D4:m/4. B2:p+F#4:a/4. | "
                "D3:p+D4:m/8. A3:i/16 F#3:i/8 A2:p+A3:i/8. G3:i/16 E3:p/8 | "
                "D3:p/2.",
                [6, 8],
            ),
            credit={
                "title": "Silent Night (Stille Nacht)",
                "composer": "Franz Xaver Gruber (1787–1863)",
                "arranger": "Sakura Guitar",
                "license": "public-domain",
                "source": "https://en.wikipedia.org/wiki/Silent_Night",
            },
        ),
        make_lesson(
            "song-londonderry-air", "Londonderry Air", "Fingerstyle", "songs", ["fingerpicking", "melody"], 11, 72, [4, 4],
            "Gảy êm ái phần giai điệu trên dây 1–3, giữ bass ngân trọn phách.",
            poly_events(
                "r/2 r/8 F#3:i/8 G3:i/8 A3:i/8 | "
                "G2:p+B3:m/4. A3:i/8 B3:m/8 E4:a/8 D4:m/8 B3:m/8 | "
                "C3:p+A3:i/8 G3:i/8 E3:p/4. G3:i/8 B3:m/8 C4:m/8 | "
                "G2:p+D4:m/4. E4:a/8 D4:m/8 B3:m/8 G3:i/8 B3:m/8 | "
                "D3:p+A3:i/2 r/8 F#3:i/8 G3:i/8 A3:i/8 | "
                "G2:p+B3:m/4. A3:i/8 B3:m/8 E4:a/8 D4:m/8 B3:m/8 | "
                "C3:p+A3:i/8 G3:i/8 E3:p/8 D3:p/8 E3:p/8 F#3:i/8 G3:i/8 A3:i/8 | "
                "D3:p+B3:m/4. C4:m/8 B3:m/8 A3:i/8 G3:i/8 A3:i/8 | "
                "G2:p+G3:i/2 r/2",
                [4, 4],
            ),
            credit={
                "title": "Londonderry Air",
                "composer": "Dân gian (Ireland, 1855)",
                "arranger": "Sakura Guitar",
                "license": "public-domain",
                "source": "https://en.wikipedia.org/wiki/Londonderry_Air",
            },
        ),
        make_lesson(
            "song-minuet-in-g", "Minuet in G (BWV Anh. 114)", "Fingerstyle", "songs", ["fingerpicking", "melody"], 11, 92, [3, 4],
            "Phân biệt rõ nốt đen ở phách 1 và chùm móc đơn nhẹ ở phách 2–3.",
            poly_events(
                "G2:p+D4:m/4 G3:i/8 A3:i/8 B3:m/8 C4:m/8 | "
                "G2:p+D4:m/4 G3:i/4 G3:i/4 | "
                "C3:p+E4:a/4 C4:m/8 D4:m/8 E4:a/8 F#4:a/8 | "
                "G2:p+G4:a/4 G3:i/4 G3:i/4 | "
                "C3:p+C4:m/4 D4:m/8 C4:m/8 B3:m/8 A3:i/8 | "
                "G2:p+B3:m/4 C4:m/8 B3:m/8 A3:i/8 G3:i/8 | "
                "A2:p+F#3:i/4 G3:i/8 A3:i/8 B3:m/8 G3:i/8 | "
                "D3:p+A3:i/2. | "
                "G2:p+D4:m/4 G3:i/8 A3:i/8 B3:m/8 C4:m/8 | "
                "G2:p+D4:m/4 G3:i/4 G3:i/4 | "
                "C3:p+E4:a/4 C4:m/8 D4:m/8 E4:a/8 F#4:a/8 | "
                "G2:p+G4:a/4 G3:i/4 G3:i/4 | "
                "C3:p+C4:m/4 D4:m/8 C4:m/8 B3:m/8 A3:i/8 | "
                "G2:p+B3:m/4 C4:m/8 B3:m/8 A3:i/8 G3:i/8 | "
                "D3:p+A3:i/4 B3:m/8 A3:i/8 G3:i/8 F#3:i/8 | "
                "G2:p+G3:i/2.",
                [3, 4],
            ),
            credit={
                "title": "Minuet in G major, BWV Anh. 114",
                "composer": "Christian Petzold (1677–1733)",
                "arranger": "Sakura Guitar",
                "license": "public-domain",
                "source": "https://imslp.org/wiki/Notebook_for_Anna_Magdalena_Bach_(Bach,_Johann_Sebastian)",
            },
        ),
        make_lesson(
            "song-fur-elise", "Für Elise (Chủ đề)", "Fingerstyle", "songs", ["fingerpicking", "melody"], 12, 92, [3, 4],
            "Chuyển soạn thế bấm đầu cần đàn, nối mượt câu chạy giữa E4 và D#4.",
            poly_events(
                "r/2 E4:a/8 D#4:m/8 | "
                "E4:a/8 D#4:m/8 E4:a/8 B3:m/8 D4:m/8 C4:m/8 | "
                "A2:p+A3:i/8 E3:p/8 A3:i/8 C3:p/8 E3:p/8 A3:i/8 | "
                "E2:p+B3:m/8 E3:p/8 G#3:i/8 E3:p/8 G#3:i/8 B3:m/8 | "
                "A2:p+C4:m/8 E3:p/8 A3:i/8 E3:p/8 E4:a/8 D#4:m/8 | "
                "E4:a/8 D#4:m/8 E4:a/8 B3:m/8 D4:m/8 C4:m/8 | "
                "A2:p+A3:i/8 E3:p/8 A3:i/8 C3:p/8 E3:p/8 A3:i/8 | "
                "E2:p+B3:m/8 E3:p/8 G#3:i/8 E3:p/8 C4:m/8 B3:m/8 | "
                "A2:p+A3:i/4 E3:p/4 A2:p+A3:i+C4:m/4",
                [3, 4],
            ),
            credit={
                "title": "Für Elise, WoO 59",
                "composer": "Ludwig van Beethoven (1770–1827)",
                "arranger": "Sakura Guitar",
                "license": "public-domain",
                "source": "https://imslp.org/wiki/Bagatelle_in_A_minor,_WoO_59_(Beethoven,_Ludwig_van)",
            },
        ),
        make_lesson(
            "song-lagrima", "Lágrima (Chuyển soạn)", "Fingerstyle", "songs", ["fingerpicking", "melody"], 12, 68, [3, 4],
            "Giữ dây 4 buông làm nền, gảy nổi giai điệu trên dây 2 và 1.",
            poly_events(
                "G2:p+B3:m/8 D3:p/8 C4:m/8 D3:p/8 D4:m/8 D3:p/8 | "
                "D3:p+A3:i/2. | "
                "G2:p+B3:m/8 D3:p/8 C4:m/8 D3:p/8 D4:m/8 D3:p/8 | "
                "D3:p+A3:i/2. | "
                "G2:p+G4:a/4 F#2:p+F#4:a/4 E2:p+E4:a/4 | "
                "B2:p+D4:m/8 B3:m/8 E3:p/8 G3:i/8 A3:i/8 C4:m/8 | "
                "D3:p+B3:m/8 G3:i/8 E3:p/8 A3:i/4 F#3:i/8 | "
                "G2:p+G3:i/2.",
                [3, 4],
            ),
            credit={
                "title": "Lágrima (Preludio)",
                "composer": "Francisco Tárrega (1852–1909)",
                "arranger": "Sakura Guitar",
                "license": "public-domain",
                "source": "https://imslp.org/wiki/L%C3%A1grima_(T%C3%A1rrega,_Francisco)",
            },
        ),
        make_lesson(
            "song-adelita", "Adelita (Chuyển soạn)", "Fingerstyle", "songs", ["fingerpicking", "melody"], 12, 68, [3, 4],
            "Nhấn nhẹ giọng hát ở ngón a, giữ phần đệm Em và B7 mềm mại.",
            poly_events(
                "E2:p+E4:a/8 D#4:m/8 B3:m/2 | "
                "A2:p+D4:m/8 C4:m/8 A2:p+F#3:i/2 | "
                "B2:p+C4:m/8 B3:m/8 B2:p+D#3:p/4 G3:i/8. F#3:i/16 | "
                "E2:p+G3:i/8 E3:p/8 E2:p+B2:i/8 E3:p/8 G3:i/8 B3:m/8 | "
                "E2:p+E4:a/8 D#4:m/8 B3:m/2 | "
                "A2:p+D4:m/8 C4:m/8 A2:p+F#3:i/2 | "
                "B2:p+C4:m/8 B3:m/8 B2:p+D#3:p/4 G3:i/8. E3:p/16 | "
                "E2:p+E3:p/2.",
                [3, 4],
            ),
            credit={
                "title": "Adelita (Mazurka)",
                "composer": "Francisco Tárrega (1852–1909)",
                "arranger": "Sakura Guitar",
                "license": "public-domain",
                "source": "https://imslp.org/wiki/Adelita_(T%C3%A1rrega,_Francisco)",
            },
        ),
        make_lesson(
            "barre-f-c-am-g", "Vòng Pop với F chặn", "Hợp âm", "lead-barre", ["openChords", "chordChanges", "strumming"], 9, 84, [4, 4],
            "Xoay nhẹ cạnh ngón trỏ chặn phím 1 cho hợp âm F·chặn, giữ nhịp quạt Pop đều đặn khi chuyển sang C, Am, G.",
            style_strum_events(["F·chặn", "C", "Am", "G"], "pop", [4, 4], repeats=2),
        ),
        make_lesson(
            "barre-bm-g-d-a", "Chinh phục Bm chặn phím 2", "Hợp âm", "lead-barre", ["openChords", "chordChanges", "strumming"], 10, 80, [4, 4],
            "Chặn ngón trỏ từ dây 5 xuống dây 1 ở phím 2 cho Bm, bấm gọn ngón 2–3–4 trước khi quạt chuyển sang G, D, A.",
            style_strum_events(["Bm", "G", "D", "A"], "pop", [4, 4], repeats=2),
        ),
        make_lesson(
            "scale-am-pentatonic", "Pentatonic Thứ (Hộp phím 5)", "Luyện ngón", "lead-barre", ["fretNotes", "melody"], 10, 76, [4, 4],
            "Giữ ngón trỏ ở phím 5, áp út phím 7 và út phím 8; đi lên xuống đều hộp Am Pentatonic.",
            melody_events(
                "A2/4@6 C3/4@6 D3/4@5 E3/4@5 | "
                "G3/4@4 A3/4@4 C4/4@3 D4/4@3 | "
                "E4/4@2 G4/4@2 A4/4@1 C5/4@1 | "
                "C5/4@1 A4/4@1 G4/4@2 E4/4@2 | "
                "D4/4@3 C4/4@3 A3/4@4 G3/4@4 | "
                "E3/8@5 D3/8@5 C3/8@6 A2/8@6 A2/2@6",
                [4, 4],
            ),
        ),
        make_lesson(
            "scale-c-major-open", "Âm giai Đô trưởng thế bấm đầu", "Luyện ngón", "lead-barre", ["fretNotes", "melody"], 11, 80, [4, 4],
            "Đi đều các nốt tự nhiên C–D–E–F–G–A–B–C ở 3 phím đầu, giữ tiếng vang liền mạch.",
            melody_events(
                "C3/4 D3/4 E3/4 F3/4 | "
                "G3/4 A3/4 B3/4 C4/4 | "
                "C4/4 B3/4 A3/4 G3/4 | "
                "F3/8 E3/8 D3/4 C3/2",
                [4, 4],
            ),
        ),
        make_lesson(
            "lead-blues-riff", "Riff Blues & Solo Pentatonic", "Fingerstyle", "lead-barre", ["fretNotes", "melody", "fingerpicking"], 12, 84, [4, 4],
            "Kết hợp nốt blue Eb (phím 8 dây 3) ở hộp Am Pentatonic với nốt bass A tạo câu solo Blues.",
            poly_events(
                "A2@6:p+C4@3:i/4 D4@3:i/8 Eb4@3:m/8 D4@3:m/8 C4@3:i/8 A3@4:i/4 | "
                "A2:p+A3@4:i/4 C4@3:i/8 D4@3:i/8 E4@2:m/8 G4@2:m/8 A4@1:a/4 | "
                "D3:p+A4@1:a/4 G4@2:m/8 E4@2:m/8 D4@3:i/4 C4@3:i/4 | "
                "A2:p+E4@2:m/8 D4@3:i/8 C4@3:i/8 A3@4:i/8 G3@4:i/4 A3@4:i/4 | "
                "E2:p+G4@2:m/8 E4@2:m/8 Eb4@3:i/8 D4@3:i/8 C4@3:i/8 A3@4:i/8 G3@4:i/4 | "
                "D3:p+C4@3:i/4 D4@3:i/8 Eb4@3:i/8 D4@3:i/8 C4@3:i/8 A3@4:i/4 | "
                "A2@6:p+A3@4:i/4 C4@3:i/8 E4@2:m/8 G4@2:m/8 A4@1:a/8 C5@1:a/4 | "
                "A2:p+A4@1:a/4 G4@2:m/8 E4@2:m/8 C4@3:i/4 A2:p+A3@4:i/4",
                [4, 4],
                max_fret=8,
            ),
        ),
        # --- Phase 19: New Technique Lessons (Anchor Fingers, Tet Strum, VN Pentatonic) ---
        make_lesson(
            "chords-anchor-c-am-dm-g7", "Chuyển nhanh Ngón trụ C – Am – Dm – G7", "Hợp âm", "chords", ["openChords", "chordChanges"], 5, 74, [4, 4],
            "Giữ nguyên ngón trỏ (ngón 1) ở dây 2 phím 1 làm ngón trụ khi đổi giữa C, Am và G7 để tay không bị lạc phím.",
            strum_events(["C", "Am", "Dm", "G7"], "folk", [4, 4], repeats=2),
        ),
        make_lesson(
            "strum-newyear-countdown", "Điệu Quạt Countdown Tết Tây", "Hợp âm", "strum-styles", ["strumming", "chordChanges", "rhythm"], 6, 104, [4, 4],
            "Quạt Pop D–DU–UDU đầy năng lượng theo vòng G–D–Em–C–G–D–C–D cho đêm tiệc đếm ngược Giao Thừa Tết Tây.",
            style_strum_events(["G", "D", "Em", "C", "G", "D", "C", "D"], "pop", [4, 4]),
            style="pop",
        ),
        make_lesson(
            "strum-tet-festival", "Điệu Quạt Hội Xuân & Nhạc Tết", "Hợp âm", "strum-styles", ["strumming", "chordChanges", "rhythm"], 6, 98, [4, 4],
            "Quạt rộn ràng xuống–xuống–lên–lên–xuống–lên với sắc thái tươi sáng cho các ca khúc du xuân và sum họp ngày Tết.",
            style_strum_events(["C", "G", "Am", "F", "C", "Am", "Dm", "G7"], "pop", [4, 4]),
            style="pop",
        ),
        make_lesson(
            "fs-vn-pentatonic", "Ngũ Cung Dân Ca Việt Nam", "Fingerstyle", "fingerstyle", ["fingerpicking", "melody"], 7, 76, [4, 4],
            "Gảy mềm mại thang 5 âm Hò–Xự–Xang–Xê–Cống (C–D–E–G–A) kết hợp bass trầm ngân vang mang hồn dân ca Việt.",
            poly_events(
                "C3:p+C4:m/4 D4:m/4 E4:a/4 G4:a/4 | "
                "A2:p+A4:a/4 G4:a/4 E4:a/2 | "
                "F3:p+C4:m/4 D4:m/8 E4:a/8 G2:p+G4:a/4 E4:a/8 D4:m/8 | "
                "C3:p+C4:m/2 G3:i/2 | "
                "A2:p+A3:i/4 C4:m/4 D4:m/8 E4:a/8 G4:a/4 | "
                "E2:p+A4:a/8 G4:a/8 E4:a/4 G2:p+D4:m/2 | "
                "F3:p+E4:a/8 D4:m/8 C4:m/4 G2:p+D4:m/8 C4:m/8 A3:i/8 G3:i/8 | "
                "C3:p+E3:i+G3:m+C4:a/1",
                [4, 4],
                max_fret=5,
            ),
        ),
        # --- Phase 19: Vietnamese Folk Songs & Tet / Spring Masterpieces (100% Public Domain) ---
        make_lesson(
            "song-beo-dat-may-troi", "Bèo Dạt Mây Trôi", "Fingerstyle", "songs", ["fingerpicking", "melody"], 8, 68, [4, 4],
            "Ngân dài nốt Sol cao ở chữ 'trôi', giữ tiếng bass Đô và La trầm ấm như tiếng sóng nước đồng bằng Bắc Bộ.",
            poly_events(
                "C3:p+C4:m/4 C4:m/4 G2:p+G4:a/4 F4:a/8 E4:a/8 | "
                "C3:p+G4:a/4. A4:a/8 G2:p+G4:a/2 | "
                "A2:p+E4:a/4 E4:a/4 E2:p+E4:a/8 D4:m/8 G4:a/8 C4:m/8 | "
                "F3:p+C4:m/8 E4:a/8 D4:m/8 C4:m/8 G2:p+G3:i/2 | "
                "C3:p+G4:a/8 A4:a/8 G4:a/8 F4:a/8 E2:p+G4:a/2 | "
                "A2:p+E4:a/4 E4:a/8 D4:m/8 G2:p+G4:a/4 C4:m/4 | "
                "F3:p+C4:m/8 E4:a/8 D4:m/8 C4:m/8 G2:p+G3:i/2 | "
                "C3:p+C4:m/4 C4:m/8 E4:a/8 A2:p+E4:a/4 D4:m/8 E4:a/8 | "
                "F3:p+C4:m/4 D4:m/8 E4:a/8 G2:p+G4:a/4 C4:m/8 G3:i/8 | "
                "C3:p+C4:m/4 G3:i/4 G2:p+E4:a/8 D4:m/8 C4:m/4 | "
                "F3:p+A3:i/2 G2:p+B3:m/2 | "
                "C3:p+E3:i+G3:m+C4:a/1",
                [4, 4],
                max_fret=5,
            ),
        ),
        make_lesson(
            "song-trong-com", "Trống Cơm (Hội Xuân)", "Fingerstyle", "songs", ["fingerpicking", "melody", "rhythm"], 7, 94, [4, 4],
            "Gảy nảy tiếng và dứt khoát ở câu 'Tình bằng có cái trống cơm', giữ nhịp bass vui tươi như tiếng trống hội đầu xuân.",
            poly_events(
                "r/2 r/4 G3:i/8 G3:i/8 | "
                "C3:p+C4:m/4 C4:m/4 G2:p+D4:m/8 C4:m/8 G3:i/4 | "
                "G2:p+G3:i/4 F3:p/8 G3:i/8 C3:p+C4:m/4 G3:i/8 C4:m/8 | "
                "F3:p+C4:m/8 C4:m/8 G3:i/8 F3:p/8 G2:p+G3:i/4 G3:i/4 | "
                "F3:p+C4:m/8 C4:m/8 G3:i/8 F3:p/8 C3:p+G3:i/2 | "
                "C3:p+C4:m/8 C4:m/8 D4:m/8 C4:m/8 G2:p+D4:m/4 E4:a/4 | "
                "A2:p+C4:m/8 C4:m/8 D4:m/8 C4:m/8 E2:p+D4:m/4 E4:a/4 | "
                "A2:p+E4:a/8 E4:a/8 G3:i/8 A3:i/8 G2:p+G3:i/8 A3:i/8 C4:m/4 | "
                "F3:p+A3:i/8 G3:i/8 E3:p/8 G3:i/8 G2:p+E3:p/8 D3:p/8 C3:p/4 | "
                "C3:p+G3:i+C4:m/2. r/4",
                [4, 4],
            ),
        ),
        make_lesson(
            "song-ly-cay-bong", "Lý Cây Bông", "Fingerstyle", "songs", ["fingerpicking", "melody"], 6, 86, [4, 4],
            "Giai điệu ngũ cung Nam Bộ duyên dáng trên thế bấm đầu; chú ý nhấn nhẹ các phách luyến 'ơi bạn ơi'.",
            poly_events(
                "D3:p+D4:m/4 C4:m/8 D4:m/8 D3:p+D4:m/8 C4:m/8 D4:m/8 F4:a/8 | "
                "F3:p+A3:i/4 C4:m/8 A3:i/8 C3:p+C4:m/4 D4:m/4 | "
                "A2:p+C4:m/8 A3:i/8 C4:m/8 D4:m/8 D3:p+D4:m/2 | "
                "D3:p+D4:m/8 D4:m/8 C4:m/8 F4:a/8 F3:p+C4:m/4 A3:i/8 C4:m/8 | "
                "A2:p+D4:m/8 C4:m/8 A3:i/8 C4:m/8 D3:p+D4:m/2 | "
                "G2:p+G3:i/8 A3:i/8 C4:m/4 F3:p+A3:i/8 G3:i/8 F3:p/8 D3:p/8 | "
                "C3:p+F3:p/8 C4:m/8 D4:m/8 F4:a/8 G2:p+G4:a/8 A4:a/8 G4:a/4 | "
                "G2:p+G3:i/8 A3:i/8 C4:m/4 F3:p+A3:i/8 G3:i/8 F3:p/8 D3:p/8 | "
                "A2:p+F4:a/8 D4:m/8 C4:m/8 A3:i/8 D3:p+A3:i+D4:m/2",
                [4, 4],
                max_fret=5,
            ),
        ),
        make_lesson(
            "song-cay-truc-xinh", "Cây Trúc Xinh", "Fingerstyle", "songs", ["fingerpicking", "melody"], 8, 82, [4, 4],
            "Thả lỏng bàn tay phải để câu hát Quan họ 'tang tình là cây trúc mọc' ngân mềm mại, tự nhiên.",
            poly_events(
                "D3:p+D4:m/4 F4:a/8 D4:m/8 D3:p+D4:m/8 C4:m/8 A3:i/4 | "
                "A2:p+A3:i/8 C4:m/8 D4:m/4 D3:p+D4:m/8 C4:m/8 A3:i/4 | "
                "F3:p+D4:m/8 F4:a/8 F4:a/8 D4:m/8 A2:p+A3:i/8 F4:a/8 D4:m/8 C4:m/8 | "
                "D3:p+D4:m/2 A3:i/4 F3:p/4 | "
                "A2:p+A3:i/4 D4:m/4 D3:p+D4:m/8 C4:m/8 A3:i/4 | "
                "A2:p+A3:i/8 A3:i/8 B3:m/8 A3:i/8 D3:p+D4:m/2 | "
                "G2:p+D4:m/4 B3:m/8 A3:i/8 D3:p+D4:m/8 E4:a/8 B3:m/8 A3:i/8 | "
                "A2:p+G3:i/4 A3:i/4 A2:p+E3:p+A3:i/2",
                [4, 4],
            ),
        ),
        make_lesson(
            "song-ly-ngua-o", "Lý Ngựa Ô (Du Xuân)", "Fingerstyle", "songs", ["fingerpicking", "melody", "rhythm"], 9, 98, [4, 4],
            "Giữ tiết tấu móc đơn khỏe khoắn mô phỏng nhịp vó ngựa du xuân rộn rã.",
            poly_events(
                "C3:p+E4:a/8 D4:m/8 C4:m/4 G2:p+G3:i/8 A3:i/8 C4:m/8 D4:m/8 | "
                "C3:p+E4:a/8 D4:m/8 C4:m/4 G2:p+G3:i/8 A3:i/8 C4:m/8 D4:m/8 | "
                "A2:p+C4:m/8 D4:m/8 E4:a/8 G4:a/8 E2:p+E4:a/8 G4:a/8 A4:a/8 D4:m/8 | "
                "G2:p+E4:a/8 D4:m/8 C4:m/8 E4:a/8 D3:p+D4:m/2 | "
                "D3:p+D4:m/8 D4:m/8 E4:a/8 G4:a/8 F3:p+A4:a/8 C4:m/8 A3:i/8 G3:i/8 | "
                "C3:p+G4:a/8 D4:m/8 C4:m/8 A3:i/8 G2:p+G3:i/2 | "
                "F3:p+D4:m/8 A3:i/8 D4:m/8 C4:m/8 G2:p+A3:i/8 G3:i/8 D3:p/4 | "
                "G2:p+A3:i/8 G3:i/8 F3:p/8 D3:p/8 G2:p+G3:i+B3:m+G4:a/2",
                [4, 4],
                max_fret=5,
            ),
        ),
        make_lesson(
            "song-tet-hoi-xuan", "Khúc Hội Xuân & Múa Lân", "Fingerstyle", "songs", ["fingerpicking", "melody", "rhythm"], 6, 102, [4, 4],
            "Đánh vang sáng tiếng bass đầu ô nhịp như tiếng trống lân khai hội Tết Nguyên Đán.",
            poly_events(
                "C3:p+E4:a/4 E4:a/8 G4:a/8 G2:p+E4:a/4 D4:m/8 C4:m/8 | "
                "A2:p+D4:m/4 E4:a/8 G4:a/8 E2:p+A4:a/4 G4:a/4 | "
                "F3:p+A4:a/8 G4:a/8 E4:a/4 C3:p+D4:m/8 C4:m/8 A3:i/4 | "
                "G2:p+D4:m/4 E4:a/8 D4:m/8 G2:p+G3:i/2 | "
                "C3:p+C4:m/8 C4:m/8 D4:m/4 C3:p+E4:a/8 E4:a/8 G4:a/4 | "
                "A2:p+A4:a/8 A4:a/8 G4:a/8 E4:a/8 G2:p+D4:m/2 | "
                "F3:p+E4:a/8 G4:a/8 A4:a/8 G4:a/8 G2:p+E4:a/8 D4:m/8 C4:m/8 D4:m/8 | "
                "C3:p+E3:i+G3:m+C4:a/2 C3:p+E4:a/2",
                [4, 4],
                max_fret=5,
            ),
        ),
        make_lesson(
            "song-vivaldi-spring", "Khúc Giao Mùa Xuân (La Primavera)", "Fingerstyle", "songs", ["fingerpicking", "melody"], 9, 98, [4, 4],
            "Chuyển soạn chủ đề Mùa Xuân nổi tiếng của Vivaldi sang Đô trưởng thế bấm đầu tươi sáng, rộn rã.",
            poly_events(
                "r/2 r/4 C4:m/4 | "
                "C3:p+E4:a/4 E4:a/4 E4:a/4 D4:m/8 C4:m/8 | "
                "G2:p+G4:a/2. G4:a/8 F4:a/8 | "
                "C3:p+E4:a/4 E4:a/4 E4:a/4 D4:m/8 C4:m/8 | "
                "G2:p+G4:a/2. G4:a/8 F4:a/8 | "
                "A2:p+E4:a/4 F4:a/8 G4:a/8 F3:p+F4:a/4 E4:a/4 | "
                "G2:p+D4:m/2 G3:i/4 C4:m/4 | "
                "C3:p+E4:a/4 E4:a/4 G2:p+D4:m/4. C4:m/8 | "
                "C3:p+E3:i+G3:m+C4:a/2. r/4",
                [4, 4],
            ),
        ),
        make_lesson(
            "song-strauss-spring-waltz", "Vũ Khúc Đón Xuân (Danube Waltz)", "Fingerstyle", "songs", ["fingerpicking", "melody"], 10, 108, [3, 4],
            "Giữ nhịp Valse 3/4 bồng bềnh đầu năm mới: bass trầm phách 1, giai điệu bay bổng ở phách 2–3.",
            poly_events(
                "C3:p+C4:m/4 C4:m/4 E4:a/4 | "
                "C3:p+G4:a/2 G4:a/4 | "
                "G2:p+G4:a/2 E4:a/4 | "
                "C3:p+E4:a/2 C4:m/4 | "
                "C3:p+C4:m/4 C4:m/4 E4:a/4 | "
                "C3:p+G4:a/2 G4:a/4 | "
                "G2:p+F4:a/2 D4:m/4 | "
                "G2:p+B3:m/2. | "
                "G2:p+B3:m/4 B3:m/4 D4:m/4 | "
                "G2:p+A4:a/2 A4:a/4 | "
                "D3:p+A4:a/2 F4:a/4 | "
                "G2:p+F4:a/2 B3:m/4 | "
                "G2:p+B3:m/4 B3:m/4 D4:m/4 | "
                "C3:p+G4:a/2 E4:a/4 | "
                "G2:p+D4:m/2 B3:m/4 | "
                "C3:p+E3:i+G3:m+C4:a/2.",
                [3, 4],
                max_fret=5,
            ),
        ),
        # --- Phase 20: Western New Year (Tết Tây — Jan 1 Countdown) Masterpieces (100% Public Domain) ---
        make_lesson(
            "song-radetzky-new-year", "Hành Khúc Năm Mới (Radetzky March)", "Fingerstyle", "songs", ["fingerpicking", "melody", "rhythm"], 6, 104, [4, 4],
            "Gảy nảy tiếng và giòn giã motif E–D#–E đặc trưng của Hoà nhạc Năm Mới Vienna trên nền bass Đô – Sol khoẻ khoắn.",
            poly_events(
                "C3:p+C4:m/8 C4:m/8 C3:p+C4:m/8 r/8 G2:p+C4:m/8 C4:m/8 C3:p+C4:m/8 r/8 | "
                "C3:p+E4:a/4 G2:p+D4:m/4 C3:p+C4:m/4. B3:m/8 | "
                "A2:p+A3:i/8 G#3:i/8 A3:i/8 B3:m/8 D3:p+C4:m/4 D3:p+D4:m/4 | "
                "G2:p+G3:i/2 G2:p+G3:i/4 r/4 | "
                "C3:p+E4:a/8 D#4:m/8 E4:a/8 r/8 G2:p+E4:a/8 D#4:m/8 E4:a/8 r/8 | "
                "C3:p+E4:a/8 D#4:m/8 E4:a/8 r/8 G2:p+D4:m/4 C3:p+C4:m/4 | "
                "C3:p+E4:a/8 D#4:m/8 E4:a/8 r/8 G2:p+E4:a/8 D#4:m/8 E4:a/8 r/8 | "
                "C3:p+E4:a/8 D#4:m/8 E4:a/8 r/8 F3:p+A4:a/4 G2:p+G4:a/4 | "
                "G2:p+G4:a/4 E4:a/8 F4:a/8 D3:p+A4:a/4 G2:p+G4:a/4 | "
                "G2:p+G4:a/4 D4:m/8 E4:a/8 D3:p+A4:a/4 G2:p+G4:a/4 | "
                "G2:p+G4:a/4 E4:a/8 D4:m/8 G2:p+B3:m/8 C4:m/8 A3:i/8 B3:m/8 | "
                "C3:p+E3:i+G3:m+C4:a/2 C3:p+C4:m/4 r/4",
                [4, 4],
                max_fret=5,
            ),
        ),
        make_lesson(
            "song-handel-fireworks", "Pháo Hoa Giao Thừa (Royal Fireworks)", "Fingerstyle", "songs", ["fingerpicking", "melody", "rhythm"], 7, 90, [4, 4],
            "Đánh sáng rõ bốn nốt fanfare mở đầu ở giọng Sol trưởng thế bấm đầu, giữ ngón cái p đệm bass lễ hội tưng bừng.",
            poly_events(
                "r/2 r/4 r/8 D3:p/8 | "
                "G2:p+G3:i/8 G3:i/8 G3:i/8 G3:i/8 D3:p+G3:i/16 A3:i/16 B3:m/16 A3:i/16 G3:i/8 G3:i/16 A3:i/16 | "
                "G2:p+B3:m/8 B3:m/8 B3:m/8 B3:m/8 G2:p+B3:m/16 C4:m/16 D4:m/16 C4:m/16 B3:m/8 B3:m/16 C4:m/16 | "
                "D3:p+D4:m/8 D4:m/8 D4:m/8 D4:m/8 D3:p+D4:m/4. G4:a/8 | "
                "D3:p+D4:m/8 B3:m/8 r/8 G4:a/8 G2:p+D4:m/8 B3:m/8 r/8 D4:m/8 | "
                "D3:p+D4:m/8 E4:a/16 D4:m/16 C4:m/8 B3:m/8 A2:p+A3:i/4. D4:m/8 | "
                "D3:p+D4:m/8 E4:a/16 D4:m/16 C4:m/8 B3:m/8 A2:p+A3:i/8. B3:m/16 A3:i/8. B3:m/16 | "
                "A2:p+A3:i/16 B3:m/16 A3:i/16 B3:m/16 A3:i/16 B3:m/16 A3:i/16 B3:m/16 A2:p+A3:i/4. A3:i/8 | "
                "B2:p+B3:m/16 C#4:m/16 D4:m/16 E4:a/16 A2:p+C#4:m/8. D4:m/16 D3:p+D4:m/4. r/8 | "
                "A2:p+A3:i/8 A3:i/8. B3:m/16 C4:m/16 A3:i/16 D3:p+B3:m/8 G3:i/8 G3:i/8 A3:i/16 B3:m/16 | "
                "C3:p+C4:m/8 A3:i/8 A3:i/8 B3:m/16 C4:m/16 D3:p+D4:m/8 B3:m/8 B3:m/8 C4:m/16 D4:m/16 | "
                "G2:p+E4:a/8. C4:m/16 D3:p+D4:m/8. B3:m/16 C3:p+C4:m/8 B3:m/16 A3:i/16 D3:p+D4:m/8 C4:m/8 | "
                "G2:p+B3:m/8. A3:i/16 D3:p+A3:i/8. G3:i/16 G2:p+D3:i+G3:m/2",
                [4, 4],
                max_fret=5,
            ),
        ),
    ])

    enriched_credits = {
        "song-ode-to-joy": {
            "title": "Ode to Joy (Giao hưởng số 9)",
            "composer": "Ludwig van Beethoven (1770–1827)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://imslp.org/wiki/Symphony_No.9,_Op.125_(Beethoven,_Ludwig_van)",
            "artist": "Ludwig van Beethoven",
            "year": 1824,
            "portraitAsset": "composer_beethoven_1820",
            "eraNote": "Giao hưởng số 9 · Năm 1824",
        },
        "song-twinkle": {
            "title": "Twinkle Twinkle (Biến tấu K. 265)",
            "composer": "Wolfgang Amadeus Mozart (1756–1791)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://imslp.org/wiki/12_Variations_on_%27Ah,_vous_dirai-je_maman%27,_K.265/300e_(Mozart,_Wolfgang_Amadeus)",
            "artist": "Wolfgang Amadeus Mozart",
            "year": 1781,
            "portraitAsset": "composer_mozart_1780",
            "eraNote": "12 Biến tấu K. 265 · Năm 1781",
        },
        "song-jingle-bells": {
            "title": "Jingle Bells (One Horse Open Sleigh)",
            "composer": "James Lord Pierpont (1822–1893)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://en.wikipedia.org/wiki/Jingle_Bells",
            "artist": "James Lord Pierpont",
            "year": 1857,
            "portraitAsset": "composer_pierpont_1857",
            "eraNote": "Sáng tác năm 1857",
        },
        "song-happy-birthday": {
            "title": "Happy Birthday (Good Morning to All)",
            "composer": "Mildred J. Hill (1859–1916) & Patty S. Hill (1868–1946)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://en.wikipedia.org/wiki/Happy_Birthday_to_You",
            "artist": "Mildred & Patty Hill",
            "year": 1893,
            "portraitAsset": "composer_hill_1893",
            "eraNote": "Giai điệu Good Morning to All · Năm 1893",
        },
        "song-rising-sun": {
            "title": "House of the Rising Sun",
            "composer": "Dân gian Mỹ (Traditional)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://en.wikipedia.org/wiki/The_House_of_the_Rising_Sun",
            "artist": "Dân ca Folk Mỹ",
            "year": 1933,
            "portraitAsset": "composer_folk_1933",
            "eraNote": "Ballad Folk Mỹ · Năm 1933",
        },
        "song-amazing-grace": {
            "title": "Amazing Grace (New Britain)",
            "composer": "John Newton (1725–1807)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://en.wikipedia.org/wiki/Amazing_Grace",
            "artist": "John Newton",
            "year": 1772,
            "portraitAsset": "composer_newton_1772",
            "eraNote": "Thánh ca New Britain · Năm 1772",
        },
        "song-romance-intro": {
            "title": "Romance Anónimo (Khúc Guitar Tây Ban Nha)",
            "composer": "Dân gian Tây Ban Nha / Truyền thống thế kỷ XIX",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://en.wikipedia.org/wiki/Romance_(guitar_piece)",
            "artist": "Fernando Sor · Tây Ban Nha",
            "year": 1890,
            "portraitAsset": "composer_sor_spain",
            "eraNote": "Khúc Romance Guitar Tây Ban Nha · Thế kỷ XIX",
        },
        "song-auld-lang-syne": {
            "title": "Auld Lang Syne (Khúc Giao Thừa Tết Tây)",
            "composer": "Dân gian (Scotland) · Robert Burns (1759–1796)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://en.wikipedia.org/wiki/Auld_Lang_Syne",
            "artist": "Robert Burns",
            "year": 1788,
            "portraitAsset": "composer_burns_1787",
            "eraNote": "Khúc hát Đêm Giao Thừa Quốc tế · Năm 1788",
        },
        "song-first-noel": {
            "title": "The First Noel",
            "composer": "Dân gian (Anh, xuất bản 1833)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://en.wikipedia.org/wiki/The_First_Noel",
            "artist": "William Sandys · Dân ca Anh",
            "year": 1823,
            "portraitAsset": "composer_carol_1823",
            "eraNote": "Dân ca Cornwall · Năm 1823",
        },
        "song-pachelbel-canon": {
            "title": "Canon in D (P.37)",
            "composer": "Johann Pachelbel (1653–1706)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://imslp.org/wiki/Canon_and_Gigue_in_D_major,_P.37_(Pachelbel,_Johann)",
            "artist": "Johann Pachelbel",
            "year": 1680,
            "portraitAsset": "composer_pachelbel_1680",
            "eraNote": "Thời kỳ Baroque · Khoảng năm 1680",
        },
        "song-brahms-lullaby": {
            "title": "Wiegenlied, Op. 49 No. 4",
            "composer": "Johannes Brahms (1833–1897)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://imslp.org/wiki/5_Lieder,_Op.49_(Brahms,_Johannes)",
            "artist": "Johannes Brahms",
            "year": 1868,
            "portraitAsset": "composer_brahms_1866",
            "eraNote": "Wiegenlied Op. 49 số 4 · Năm 1868",
        },
        "song-greensleeves": {
            "title": "Greensleeves",
            "composer": "Dân gian (Anh, thế kỷ XVI)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://en.wikipedia.org/wiki/Greensleeves",
            "artist": "Dân ca cổ điển Anh",
            "year": 1580,
            "portraitAsset": "composer_renaissance_1580",
            "eraNote": "Giai điệu Anh cổ điển · Năm 1580",
        },
        "song-scarborough-fair": {
            "title": "Scarborough Fair",
            "composer": "Dân gian (Anh)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://en.wikipedia.org/wiki/Scarborough_Fair_(ballad)",
            "artist": "Dân ca cổ điển Anh",
            "year": 1670,
            "portraitAsset": "composer_vermeer_1672",
            "eraNote": "Ballad Anh cổ điển · Năm 1670",
        },
        "song-silent-night": {
            "title": "Silent Night (Stille Nacht)",
            "composer": "Franz Xaver Gruber (1787–1863)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://en.wikipedia.org/wiki/Silent_Night",
            "artist": "Franz Xaver Gruber",
            "year": 1818,
            "portraitAsset": "composer_gruber_1846",
            "eraNote": "Viết gốc cho đàn Guitar · Năm 1818",
        },
        "song-londonderry-air": {
            "title": "Londonderry Air",
            "composer": "Dân gian (Ireland, 1855)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://en.wikipedia.org/wiki/Londonderry_Air",
            "artist": "George Petrie · Dân ca Ireland",
            "year": 1855,
            "portraitAsset": "composer_petrie_1855",
            "eraNote": "Dân ca Ireland (Danny Boy) · Năm 1855",
        },
        "song-minuet-in-g": {
            "title": "Minuet in G major, BWV Anh. 114",
            "composer": "Christian Petzold (1677–1733)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://imslp.org/wiki/Notebook_for_Anna_Magdalena_Bach_(Bach,_Johann_Sebastian)",
            "artist": "J.S. Bach & C. Petzold",
            "year": 1725,
            "portraitAsset": "composer_bach_1746",
            "eraNote": "Sổ tay Anna Magdalena Bach · Năm 1725",
        },
        "song-fur-elise": {
            "title": "Für Elise, WoO 59",
            "composer": "Ludwig van Beethoven (1770–1827)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://imslp.org/wiki/Bagatelle_in_A_minor,_WoO_59_(Beethoven,_Ludwig_van)",
            "artist": "Ludwig van Beethoven",
            "year": 1810,
            "portraitAsset": "composer_beethoven_1804",
            "eraNote": "Bagatelle La thứ · Năm 1810",
        },
        "song-lagrima": {
            "title": "Lágrima (Preludio)",
            "composer": "Francisco Tárrega (1852–1909)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://imslp.org/wiki/L%C3%A1grima_(T%C3%A1rrega,_Francisco)",
            "artist": "Francisco Tárrega",
            "year": 1891,
            "portraitAsset": "composer_tarrega_1891",
            "eraNote": "Preludio viết tại London · Năm 1891",
        },
        "song-adelita": {
            "title": "Adelita (Mazurka)",
            "composer": "Francisco Tárrega (1852–1909)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://imslp.org/wiki/Adelita_(T%C3%A1rrega,_Francisco)",
            "artist": "Francisco Tárrega",
            "year": 1899,
            "portraitAsset": "composer_tarrega_1900",
            "eraNote": "Mazurka cổ điển · Năm 1899",
        },
        "song-beo-dat-may-troi": {
            "title": "Bèo Dạt Mây Trôi",
            "composer": "Dân ca cổ truyền đồng bằng Bắc Bộ",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://vi.wikipedia.org/wiki/B%C3%A8o_d%E1%BA%A1t_m%C3%A2y_tr%C3%B4i",
            "artist": "Dân ca Việt Nam",
            "year": 1850,
            "portraitAsset": "composer_vn_beodat",
            "eraNote": "Làn điệu dân ca Bắc Bộ · Thế kỷ XIX",
        },
        "song-trong-com": {
            "title": "Trống Cơm (Hội Xuân)",
            "composer": "Dân ca cổ truyền đồng bằng Bắc Bộ",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://vi.wikipedia.org/wiki/D%C3%A2n_ca_Vi%E1%BB%87t_Nam",
            "artist": "Dân ca Việt Nam",
            "year": 1860,
            "portraitAsset": "composer_vn_trongcom",
            "eraNote": "Khúc hát hội xuân Bắc Bộ · Thế kỷ XIX",
        },
        "song-ly-cay-bong": {
            "title": "Lý Cây Bông",
            "composer": "Dân ca cổ truyền Nam Bộ",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://vi.wikipedia.org/wiki/%C4%90i%E1%BB%87u_l%C3%BD",
            "artist": "Dân ca Nam Bộ",
            "year": 1880,
            "portraitAsset": "composer_vn_lycaybong",
            "eraNote": "Điệu Lý miệt vườn phương Nam · Thế kỷ XIX",
        },
        "song-cay-truc-xinh": {
            "title": "Cây Trúc Xinh",
            "composer": "Dân ca Quan họ Bắc Ninh",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://vi.wikipedia.org/wiki/Quan_h%E1%BB%8D",
            "artist": "Quan họ Bắc Ninh",
            "year": 1840,
            "portraitAsset": "composer_vn_caytrucxinh",
            "eraNote": "Làn điệu Quan họ Kinh Bắc · Thế kỷ XIX",
        },
        "song-ly-ngua-o": {
            "title": "Lý Ngựa Ô (Du Xuân)",
            "composer": "Dân ca cổ truyền Nam Bộ & Trung Bộ",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://vi.wikipedia.org/wiki/%C4%90i%E1%BB%87u_l%C3%BD",
            "artist": "Dân ca Nam Bộ",
            "year": 1875,
            "portraitAsset": "composer_vn_lynguao",
            "eraNote": "Điệu Lý rộn ràng ngày xuân · Thế kỷ XIX",
        },
        "song-tet-hoi-xuan": {
            "title": "Khúc Hội Xuân & Múa Lân",
            "composer": "Nhạc lễ hội Tết cổ truyền Việt Nam",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://vi.wikipedia.org/wiki/T%E1%BA%BFt_Nguy%C3%AAn_%C4%90%C3%A1n",
            "artist": "Nhạc Tết Cổ Truyền",
            "year": 1890,
            "portraitAsset": "composer_vn_tet_hoixuan",
            "eraNote": "Giai điệu ngũ cung khai hội Tết Nguyên Đán",
        },
        "song-vivaldi-spring": {
            "title": "Khúc Giao Mùa Xuân (La Primavera, RV 269)",
            "composer": "Antonio Vivaldi (1678–1741)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://imslp.org/wiki/Violin_Concerto_in_E_major,_RV_269_(Vivaldi,_Antonio)",
            "artist": "Antonio Vivaldi",
            "year": 1725,
            "portraitAsset": "composer_vivaldi_1723",
            "eraNote": "Bốn Mùa · Mùa Xuân Op. 8 số 1 · Năm 1725",
        },
        "song-strauss-spring-waltz": {
            "title": "Vũ Khúc Đón Xuân (The Blue Danube, Op. 314)",
            "composer": "Johann Strauss II (1825–1899)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://imslp.org/wiki/An_der_sch%C3%B6nen_blauen_Donau,_Op.314_(Strauss_Jr.,_Johann)",
            "artist": "Johann Strauss II",
            "year": 1867,
            "portraitAsset": "composer_strauss_1875",
            "eraNote": "Valse Mùa Xuân Vienna Op. 314 · Năm 1867",
        },
        "song-radetzky-new-year": {
            "title": "Hành Khúc Năm Mới (Radetzky March, Op. 228)",
            "composer": "Johann Strauss I (1804–1849)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://imslp.org/wiki/Radetzky-Marsch,_Op.228_(Strauss_Sr.,_Johann)",
            "artist": "Johann Strauss I",
            "year": 1848,
            "portraitAsset": "composer_strauss_sr_1848",
            "eraNote": "Hành khúc Hoà nhạc Năm Mới Vienna · Năm 1848",
        },
        "song-handel-fireworks": {
            "title": "Pháo Hoa Giao Thừa (Royal Fireworks — La Réjouissance, HWV 351)",
            "composer": "George Frideric Handel (1685–1759)",
            "arranger": "Sakura Guitar",
            "license": "public-domain",
            "source": "https://imslp.org/wiki/Music_for_the_Royal_Fireworks,_HWV_351_(Handel,_George_Frideric)",
            "artist": "George Frideric Handel",
            "year": 1749,
            "portraitAsset": "composer_handel_1749",
            "eraNote": "Khúc nhạc Pháo hoa Lễ hội HWV 351 · Năm 1749",
        },
    }

    for item in lessons:
        if item["id"] in enriched_credits:
            item["credit"] = enriched_credits[item["id"]]
        validate_lesson(item)
    return lessons


def build_theory() -> list[dict]:
    return [
        {
            "id": "th-strings",
            "unit": "notes",
            "title": "6 dây guitar",
            "slides": [
                {"visual": "stringNames", "caption": "Dây 1 mảnh nhất ở dưới, dây 6 dày nhất."},
                {"visual": "handPosition", "caption": "Ngón cái đỡ sau cần, ngón bấm cong tròn."},
            ],
        },
        {
            "id": "th-frets",
            "unit": "notes",
            "title": "Phím đàn & ngón",
            "slides": [
                {"visual": "fretNumbers", "caption": "Mỗi ô phím tăng cao độ lên nửa cung."},
                {"visual": "handPosition", "caption": "Bấm sát thanh phím để tiếng không rè."},
            ],
        },
        {
            "id": "th-chord-diagram",
            "unit": "chords",
            "title": "Đọc sơ đồ hợp âm",
            "slides": [
                {"visual": "chordDiagramAnatomy", "caption": "Chấm tròn là điểm bấm, o buông, x tắt."},
                {"visual": "strumArrows", "caption": "Mũi tên chỉ hướng quạt xuống hoặc quạt lên."},
            ],
        },
        {
            "id": "th-tab",
            "unit": "reading",
            "title": "Đọc Tab Guitar",
            "slides": [
                {"visual": "tabAnatomy", "caption": "6 dòng là 6 dây, dây 1 ở trên cùng."},
                {"visual": "tabToFretboard", "caption": "Số trên dòng chỉ phím cần bấm, 0 là buông."},
            ],
        },
        {
            "id": "th-rhythm",
            "unit": "reading",
            "title": "Trường độ & nhịp",
            "slides": [
                {"visual": "rhythmValues", "caption": "Tròn 4, trắng 2, đen 1, đơn nửa phách."},
                {"visual": "beatCount", "caption": "Đếm đều 1–2–3–4 trong mỗi ô nhịp."},
            ],
        },
        {
            "id": "th-staff",
            "unit": "reading",
            "title": "Đọc khuông nhạc",
            "slides": [
                {"visual": "staffAnatomy", "caption": "5 dòng 4 khe, khoá Sol xác định nốt G4."},
                {"visual": "staffToTab", "caption": "Guitar ghi cao hơn âm thật một quãng tám."},
            ],
        },
        {
            "id": "th-pima",
            "unit": "fingerstyle",
            "title": "Ngón p–i–m–a",
            "slides": [
                {"visual": "pimaHand", "caption": "p gảy bass, i–m–a phụ trách dây 3–2–1."},
            ],
        },
        {
            "id": "th-barre",
            "unit": "chords",
            "title": "Hợp âm chặn",
            "slides": [
                {"visual": "barre", "caption": "Xoay nhẹ ngón trỏ dùng cạnh cứng chặn cả phím."},
            ],
        },
        {
            "id": "th-classical-stroke",
            "unit": "fingerstyle",
            "title": "Móc dây & Ép dây",
            "slides": [
                {"visual": "pimaHand", "caption": "Móc dây (tirando): gảy cong đầu ngón về lòng bàn tay, không chạm dây kế."},
                {"visual": "stringNames", "caption": "Ép dây (apoyando): đẩy xuyên qua dây và tựa nhẹ vào dây trên để tiếng dày."},
            ],
        },
        {
            "id": "th-travis",
            "unit": "fingerstyle",
            "title": "Travis Picking",
            "slides": [
                {"visual": "pimaHand", "caption": "Ngón cái p đánh luân phiên hai dây bass đều đặn ở mỗi phách."},
                {"visual": "tabAnatomy", "caption": "Ngón i và m móc xen kẽ dây trên tạo giai điệu song song nền bass."},
            ],
        },
        {
            "id": "th-strum-pop-ballad",
            "unit": "strum-styles",
            "title": "Quạt Pop & Ballad",
            "slides": [
                {"visual": "strumArrows", "caption": "Cổ tay thả lỏng xoay nhẹ, tay đưa lên xuống đều theo phách."},
                {"visual": "rhythmValues", "caption": "Lướt tay qua không chạm dây ở phách nghỉ để giữ nhịp ổn định."},
            ],
        },
        {
            "id": "th-strum-valse-bolero",
            "unit": "strum-styles",
            "title": "Bass dẫn Valse & Bolero",
            "slides": [
                {"visual": "pimaHand", "caption": "Ngón cái p chạm dây bass ở phách 1, cổ tay vẩy nhẹ ba dây dưới."},
                {"visual": "beatCount", "caption": "Valse quạt gọn 1–2–3; Bolero thêm nét xuống–lên nhanh sau phách 1."},
            ],
        },
        {
            "id": "th-strum-latin-flamenco",
            "unit": "strum-styles",
            "title": "Rumba & Rasgueado",
            "slides": [
                {"visual": "strumArrows", "caption": "Rumba xoay cổ tay gọn ở tiết tấu 16, dồn lực vào phách đảo."},
                {"visual": "pimaHand", "caption": "Rasgueado bung lần lượt từng ngón a–m–i xuống nhanh rồi hất lên."},
            ],
        },
        {
            "id": "th-strum-reggae-bossa",
            "unit": "strum-styles",
            "title": "Reggae & Bossa Nova",
            "slides": [
                {"visual": "beatCount", "caption": "Reggae quạt gọn ở phách nghịch (&), nhấc nhẹ ngón trái để ngắt tiếng."},
                {"visual": "pimaHand", "caption": "Bossa Nova gảy bass bằng ngón p kết hợp nhấc đều ba dây dưới bằng i–m–a."},
            ],
        },
        {
            "id": "th-barre-power",
            "unit": "lead-barre",
            "title": "Bí quyết bấm hợp âm chặn",
            "slides": [
                {"visual": "barre", "caption": "Xoay nhẹ cạnh ngón trỏ sát thanh phím để ép đều 6 dây."},
                {"visual": "handPosition", "caption": "Ngón cái tì giữa lưng cần đàn làm điểm tựa lực cho ngón trỏ."},
            ],
        },
        {
            "id": "th-pentatonic-box",
            "unit": "lead-barre",
            "title": "Hộp Am Pentatonic (Phím 5)",
            "slides": [
                {"visual": "pentatonicBox", "caption": "5 nốt A–C–D–E–G lặp lại gọn trong vùng phím 5–8."},
                {"visual": "fretNumbers", "caption": "Điểm vàng là nốt chủ âm A — điểm dừng an toàn khi solo."},
            ],
        },
        {
            "id": "th-anchor-fingers",
            "unit": "chords",
            "title": "Bí quyết Ngón trụ (Anchor)",
            "slides": [
                {"visual": "chordDiagramAnatomy", "caption": "Ngón trụ là ngón giữ nguyên trên dây khi chuyển sang hợp âm mới (như ngón 1 dây 2 phím 1 giữa C và Am)."},
                {"visual": "handPosition", "caption": "Không nhấc toàn bộ bàn tay lên không trung — xoay quanh ngón trụ giúp đổi hợp âm nhanh gấp đôi."},
            ],
        },
        {
            "id": "th-capo-transpose",
            "unit": "strum-styles",
            "title": "Kẹp Capo & Nâng tông",
            "slides": [
                {"visual": "fretNumbers", "caption": "Mỗi phím kẹp Capo nâng giọng bài hát lên +1 bán âm mà vẫn giữ nguyên thế bấm C–G–Am–F quen thuộc."},
                {"visual": "barre", "caption": "Đặt Capo ngay sát phía sau thanh phím kim loại để cả 6 dây vang trong, không bị rè hay tăng phô."},
            ],
        },
        {
            "id": "th-arch-no-mute",
            "unit": "notes",
            "title": "Vòm ngón chữ C — Không tịt dây",
            "slides": [
                {"visual": "fingerArchTunnel", "caption": "Dựng cong đốt cuối thành chữ C để dây bên dưới ngân thoáng, không bị bụng ngón đè tịt."},
            ],
        },
        {
            "id": "th-thumb-neck",
            "unit": "notes",
            "title": "Điểm tựa Ngón cái sau cần đàn",
            "slides": [
                {"visual": "thumbNeckPivot", "caption": "Đặt phần thịt ngón cái tựa thẳng giữa lưng cần đàn làm điểm tựa nhẹ nhàng cho 4 ngón bấm."},
            ],
        },
        {
            "id": "th-strum-wrist",
            "unit": "chords",
            "title": "Thả lỏng cổ tay khi quạt ↓ ↑",
            "slides": [
                {"visual": "wristStrumArc", "caption": "Lắc cổ tay mềm như con lắc đồng hồ và bắt đầu quạt từ đúng dây gốc để né dây ×."},
            ],
        },
    ]


def build_drills() -> list[dict]:
    return [
        {"id": "q-string-names", "unit": "notes", "title": "Nhớ tên 6 dây", "quiz": "stringName", "params": {}, "skill": "openStrings"},
        {"id": "q-notes-s12", "unit": "notes", "title": "Nốt trên dây 1–2", "quiz": "fretNote", "params": {"strings": [1, 2], "maxFret": 3, "naturalOnly": True}, "skill": "fretNotes"},
        {"id": "q-notes-s34", "unit": "notes", "title": "Nốt trên dây 3–4", "quiz": "fretNote", "params": {"strings": [3, 4], "maxFret": 3, "naturalOnly": True}, "skill": "fretNotes"},
        {"id": "q-find-notes", "unit": "notes", "title": "Tìm nốt trên cần đàn", "quiz": "noteToFret", "params": {"strings": [1, 2, 3], "maxFret": 3}, "skill": "fretNotes"},
        {"id": "q-chords-1", "unit": "chords", "title": "Nhận diện Em & Am", "quiz": "chordName", "params": {"chords": ["Em", "Am"]}, "skill": "openChords"},
        {"id": "q-chords-2", "unit": "chords", "title": "Nhận diện C G D Em Am", "quiz": "chordName", "params": {"chords": ["C", "G", "D", "Em", "Am"]}, "skill": "openChords"},
        {"id": "q-chords-3", "unit": "chords", "title": "Nhận diện Am C D F", "quiz": "chordName", "params": {"chords": ["Am", "C", "D", "F"]}, "skill": "openChords"},
        {"id": "q-chords-4", "unit": "chords", "title": "Nhận diện E A Dm D Am", "quiz": "chordName", "params": {"chords": ["E", "A", "Dm", "D", "Am"]}, "skill": "openChords"},
        {"id": "q-capo-anchor", "unit": "chords", "title": "Hợp âm Ngón trụ & Đệm hát", "quiz": "chordName", "params": {"chords": ["C", "Am", "Dm", "G7", "Cadd9", "G"]}, "skill": "chordChanges"},
        {"id": "q-tab-1", "unit": "reading", "title": "Đọc vị trí Tab", "quiz": "tabRead", "params": {"strings": [1, 2, 3], "maxFret": 3}, "skill": "tabReading"},
        {"id": "q-rhythm-1", "unit": "reading", "title": "Đếm phách nốt nhạc", "quiz": "rhythmCount", "params": {"values": ["whole", "half", "quarter", "eighthPair", "dottedHalf"]}, "skill": "rhythm"},
        {"id": "q-staff-1", "unit": "reading", "title": "Đọc nốt khuông nhạc", "quiz": "staffNote", "params": {"minMidi": 52, "maxMidi": 65, "naturalOnly": True}, "skill": "sheetReading"},
        {"id": "q-staff-tab", "unit": "reading", "title": "Khuông nhạc → Tab", "quiz": "staffToTab", "params": {"minMidi": 52, "maxMidi": 67}, "skill": "sheetReading"},
        {"id": "q-barre-lead", "unit": "lead-barre", "title": "Nhận diện hợp âm chặn & mở rộng", "quiz": "chordName", "params": {"chords": ["F·chặn", "Bm", "F#m", "B7", "Cadd9", "Am"]}, "skill": "openChords"},
        {"id": "q-final-mix", "unit": "reading", "title": "Tổng hợp đọc nhạc", "quiz": "mixed", "params": {}, "skill": "tabReading"},
    ]


def build_units() -> list[dict]:
    return [
        {
            "id": "chords",
            "title": "Hợp âm",
            "icon": "square.grid.3x3.fill",
            "color": "teal",
            "items": [
                "th-chord-diagram", "q-chords-1", "chords-em-am", "th-strum-wrist", "strum-em-am-quarters",
                "q-chords-2", "strum-c-g", "strum-g-d-em-c", "th-anchor-fingers",
                "chords-anchor-c-am-dm-g7", "q-capo-anchor", "q-chords-3",
                "q-chords-4", "strum-am-dm-e", "th-barre", "strum-f-barre",
            ],
        },
        {
            "id": "notes",
            "title": "Nốt nhạc",
            "icon": "music.note",
            "color": "mint",
            "items": [
                "th-strings", "q-string-names", "open-strings-01", "open-strings-02",
                "th-thumb-neck", "th-frets", "fret-1234", "th-arch-no-mute",
                "q-notes-s12", "notes-s1", "notes-s2",
                "q-notes-s34", "q-find-notes",
            ],
        },
        {
            "id": "strum-styles",
            "title": "Điệu quạt",
            "icon": "guitars.fill",
            "color": "teal",
            "items": [
                "th-strum-pop-ballad", "strum-style-pop", "strum-style-ballad",
                "th-capo-transpose", "strum-newyear-countdown", "strum-tet-festival",
                "strum-style-slow-rock",
                "th-strum-valse-bolero", "strum-style-valse", "strum-style-bolero",
                "th-strum-reggae-bossa", "strum-style-reggae", "strum-style-bossa-nova",
                "th-strum-latin-flamenco", "strum-style-rumba", "strum-style-flamenco",
            ],
        },
        {
            "id": "fingerstyle",
            "title": "Fingerstyle",
            "icon": "hand.raised.fingers.spread.fill",
            "color": "pink",
            "items": [
                "th-pima", "fingerstyle-pima", "th-classical-stroke",
                "fs-arpeggio-c-am-g-em", "fs-vn-pentatonic",
                "song-beo-dat-may-troi", "song-cay-truc-xinh",
                "song-pachelbel-canon", "song-rising-sun",
                "fingerstyle-bass-melody", "th-travis", "fs-travis-c-g",
                "song-greensleeves", "song-scarborough-fair", "song-londonderry-air",
                "song-minuet-in-g", "song-fur-elise", "song-lagrima", "song-adelita",
                "song-romance-intro",
            ],
        },
        {
            "id": "reading",
            "title": "Đọc Tab & Sheet",
            "icon": "doc.text.fill",
            "color": "lavender",
            "items": [
                "th-tab", "q-tab-1", "th-rhythm", "q-rhythm-1",
                "melody-first-light", "melody-quiet-river", "melody-evening-star",
                "th-staff", "q-staff-1", "q-staff-tab", "q-final-mix",
            ],
        },
        {
            "id": "songs",
            "title": "Bài hát",
            "icon": "music.mic",
            "color": "gold",
            "items": [
                "song-auld-lang-syne", "song-radetzky-new-year", "song-handel-fireworks",
                "song-beo-dat-may-troi", "song-trong-com", "song-ly-cay-bong",
                "song-cay-truc-xinh", "song-ly-ngua-o", "song-tet-hoi-xuan",
                "song-vivaldi-spring", "song-strauss-spring-waltz",
                "song-ode-to-joy", "song-twinkle", "song-jingle-bells",
                "song-first-noel", "song-pachelbel-canon",
                "song-happy-birthday", "song-brahms-lullaby",
                "song-greensleeves", "song-scarborough-fair", "song-rising-sun",
                "song-amazing-grace", "song-silent-night",
                "song-londonderry-air", "song-minuet-in-g",
                "song-fur-elise", "song-lagrima", "song-adelita", "song-romance-intro",
                "melody-first-light", "melody-quiet-river", "melody-evening-star",
            ],
        },
        {
            "id": "lead-barre",
            "title": "Lead & Chặn",
            "icon": "bolt.fill",
            "color": "gold",
            "items": [
                "th-barre-power", "barre-f-c-am-g", "barre-bm-g-d-a", "q-barre-lead",
                "th-pentatonic-box", "scale-am-pentatonic", "scale-c-major-open", "lead-blues-riff",
            ],
        },
    ]


def build_stages() -> list[dict]:
    return [
        {"index": 1, "title": "Làm quen", "skills": ["openStrings"], "items": ["th-strings", "q-string-names", "open-strings-01", "th-thumb-neck", "open-strings-02"]},
        {"index": 2, "title": "Tay trái", "skills": ["fretNotes", "melody"], "items": ["th-frets", "th-arch-no-mute", "fret-1234", "q-notes-s12", "notes-s1", "notes-s2"]},
        {"index": 3, "title": "Hợp âm đầu", "skills": ["openChords", "strumming"], "items": ["th-chord-diagram", "q-chords-1", "chords-em-am", "th-strum-wrist", "strum-em-am-quarters"]},
        {"index": 4, "title": "Đọc tab", "skills": ["tabReading", "melody"], "items": ["th-tab", "q-tab-1", "q-notes-s34", "song-ode-to-joy", "melody-first-light", "melody-quiet-river", "melody-evening-star"]},
        {"index": 5, "title": "C · G · D & Ngón trụ", "skills": ["openChords", "chordChanges", "strumming"], "items": ["q-chords-2", "strum-c-g", "strum-g-d-em-c", "th-anchor-fingers", "chords-anchor-c-am-dm-g7", "q-capo-anchor", "th-strum-pop-ballad", "strum-style-pop"]},
        {"index": 6, "title": "Nhịp & Hội Xuân", "skills": ["rhythm", "melody", "strumming"], "items": ["th-rhythm", "q-rhythm-1", "th-capo-transpose", "strum-newyear-countdown", "strum-tet-festival", "song-auld-lang-syne", "song-radetzky-new-year", "song-tet-hoi-xuan", "song-ly-cay-bong", "song-twinkle", "song-jingle-bells", "song-first-noel"]},
        {"index": 7, "title": "Fingerstyle & Dân ca", "skills": ["fingerpicking", "melody"], "items": ["th-pima", "fingerstyle-pima", "th-classical-stroke", "fs-arpeggio-c-am-g-em", "fs-vn-pentatonic", "song-handel-fireworks", "song-trong-com", "song-pachelbel-canon"]},
        {"index": 8, "title": "Đọc khuông & Quan họ", "skills": ["sheetReading", "melody"], "items": ["th-staff", "q-staff-1", "q-staff-tab", "song-beo-dat-may-troi", "song-cay-truc-xinh", "song-happy-birthday", "q-find-notes", "song-brahms-lullaby"]},
        {"index": 9, "title": "Bài hát & Giao mùa", "skills": ["fingerpicking", "chordChanges", "strumming"], "items": ["q-chords-3", "song-ly-ngua-o", "song-vivaldi-spring", "song-rising-sun", "strum-style-ballad", "strum-style-slow-rock", "song-greensleeves", "song-scarborough-fair", "th-barre-power", "barre-f-c-am-g", "q-barre-lead"]},
        {"index": 10, "title": "Valse Xuân & Bolero", "skills": ["openChords", "strumming"], "items": ["q-chords-4", "strum-am-dm-e", "song-strauss-spring-waltz", "song-amazing-grace", "th-strum-valse-bolero", "strum-style-valse", "strum-style-bolero", "song-silent-night", "barre-bm-g-d-a", "th-pentatonic-box", "scale-am-pentatonic"]},
        {"index": 11, "title": "Fingerstyle 2", "skills": ["fingerpicking", "melody"], "items": ["fingerstyle-bass-melody", "th-travis", "fs-travis-c-g", "song-londonderry-air", "song-minuet-in-g", "th-strum-reggae-bossa", "strum-style-reggae", "strum-style-bossa-nova", "scale-c-major-open"]},
        {"index": 12, "title": "Tổng kết", "skills": ["barreChords", "strumming", "fingerpicking"], "items": ["th-barre", "strum-f-barre", "th-strum-latin-flamenco", "strum-style-rumba", "strum-style-flamenco", "song-fur-elise", "song-lagrima", "song-adelita", "song-romance-intro", "lead-blues-riff", "q-final-mix"]},
    ]


def build_placement() -> dict:
    return {
        "selfReport": {
            "experience": ["Chưa từng chơi", "Dưới 3 tháng", "3–12 tháng", "Trên 1 năm"],
            "chordsKnown": ["0", "1–3", "4–8", "Nhiều hơn"],
            "readsTab": ["Chưa", "Có"],
        },
        "items": [
            {"id": "pl-fret-1", "category": "fret", "difficulty": -1.2, "string": 6, "fret": 0, "options": ["E", "A", "D", "G"], "answer": "E"},
            {"id": "pl-fret-2", "category": "fret", "difficulty": 0.0, "string": 5, "fret": 3, "options": ["B", "C", "D", "A"], "answer": "C"},
            {"id": "pl-fret-3", "category": "fret", "difficulty": 1.2, "string": 4, "fret": 7, "options": ["G", "A", "B", "E"], "answer": "A"},
            {"id": "pl-tab-1", "category": "tab", "difficulty": -1.0, "string": 1, "fret": 0, "options": ["Dây 1 · phím 0", "Dây 6 · phím 0", "Dây 1 · phím 1", "Dây 2 · phím 0"], "answer": "Dây 1 · phím 0"},
            {"id": "pl-tab-2", "category": "tab", "difficulty": 0.1, "string": 3, "fret": 2, "options": ["Dây 3 · phím 2", "Dây 4 · phím 2", "Dây 2 · phím 3", "Dây 3 · phím 1"], "answer": "Dây 3 · phím 2"},
            {"id": "pl-tab-3", "category": "tab", "difficulty": 1.1, "string": 5, "fret": 5, "options": ["Dây 5 · phím 5", "Dây 2 · phím 5", "Dây 5 · phím 3", "Dây 4 · phím 5"], "answer": "Dây 5 · phím 5"},
            {"id": "pl-staff-1", "category": "staff", "difficulty": -0.6, "writtenMidi": 67, "options": ["E", "F", "G", "B"], "answer": "G"},
            {"id": "pl-staff-2", "category": "staff", "difficulty": 0.3, "writtenMidi": 76, "options": ["C", "D", "E", "F"], "answer": "E"},
            {"id": "pl-staff-3", "category": "staff", "difficulty": 1.0, "writtenMidi": 60, "options": ["A", "B", "C", "D"], "answer": "C"},
            {"id": "pl-chord-1", "category": "chord", "difficulty": -1.0, "chord": "Em", "options": ["Em", "Am", "E", "G"], "answer": "Em"},
            {"id": "pl-chord-2", "category": "chord", "difficulty": 0.0, "chord": "C", "options": ["C", "G", "Am", "F"], "answer": "C"},
            {"id": "pl-chord-3", "category": "chord", "difficulty": 1.3, "chord": "Bm", "options": ["Bm", "Am", "F·chặn", "Dm"], "answer": "Bm"},
            {"id": "pl-rhythm-1", "category": "rhythm", "difficulty": -0.8, "values": ["quarter"], "options": ["1 phách", "2 phách", "3 phách", "4 phách"], "answer": "1 phách"},
            {"id": "pl-rhythm-2", "category": "rhythm", "difficulty": 0.4, "values": ["dottedHalf"], "options": ["1 phách", "2 phách", "3 phách", "4 phách"], "answer": "3 phách"},
            {"id": "pl-rhythm-3", "category": "rhythm", "difficulty": 1.4, "values": ["eighthPair", "quarter"], "options": ["1 phách", "2 phách", "3 phách", "4 phách"], "answer": "2 phách"},
        ],
        "micTasks": {
            "openStrings": {"difficulty": -1.5, "trials": 6, "targets": [40, 45, 50, 55, 59, 64]},
            "fretted": {
                "difficulty": -0.2,
                "trials": 4,
                "targets": [
                    {"midi": 48, "string": 5, "fret": 3},
                    {"midi": 43, "string": 6, "fret": 3},
                    {"midi": 53, "string": 4, "fret": 3},
                    {"midi": 60, "string": 2, "fret": 1},
                ],
            },
            "melody": {
                "difficulty": 0.6,
                "trials": 4,
                "tempo": 70,
                "notes": [
                    {"midi": 64, "string": 1, "fret": 0},
                    {"midi": 64, "string": 1, "fret": 0},
                    {"midi": 65, "string": 1, "fret": 1},
                    {"midi": 67, "string": 1, "fret": 3},
                ],
            },
            "strum": {"difficulty": 0.3, "trials": 1, "chords": ["Em", "Am"]},
        },
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--schema-version", type=int, choices=(2, 3), default=2)
    parser.add_argument("--output", type=Path, default=OUT_PATH)
    args = parser.parse_args()
    chords = build_chords()
    lessons = build_lessons()
    if args.schema_version == 3:
        promote_tab_v3(lessons)
    theory = build_theory()
    drills = build_drills()
    units = build_units()
    stages = build_stages()
    placement = build_placement()

    all_ids = [x["id"] for x in lessons] + [x["id"] for x in theory] + [x["id"] for x in drills]
    assert len(all_ids) == len(set(all_ids)), "Duplicate curriculum item IDs found"
    id_set = set(all_ids)

    for u in units:
        for item_id in u["items"]:
            assert item_id in id_set, f"Missing unit item {item_id}"
    for s in stages:
        for item_id in s["items"]:
            assert item_id in id_set, f"Missing stage item {item_id}"

    doc = {
        "schemaVersion": args.schema_version,
        "chords": chords,
        "lessons": lessons,
        "theory": theory,
        "drills": drills,
        "units": units,
        "stages": stages,
        "placement": placement,
    }
    args.output.write_text(json.dumps(doc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    english = json.loads(OUT_EN_PATH.read_text(encoding="utf-8"))
    english["lessons"].update({
        "melody-first-light": {
            "title": "First Light",
            "detail": "An original eight-bar melody that develops a rising motif and returns to E.",
            "coaching": "Pluck softly, keep the pulse steady, and let the final E ring.",
            "credit": {"eraNote": "Original composition for Sakura Guitar."},
        },
        "melody-quiet-river": {
            "title": "Quiet River",
            "detail": "An original eight-bar melody with gentle variations on a flowing motif.",
            "coaching": "Keep a slow pulse, connect the phrases, and let the last E ring.",
            "credit": {"eraNote": "Original composition for Sakura Guitar."},
        },
        "melody-evening-star": {
            "title": "Evening Star",
            "detail": "An original eight-bar melody that rises to a high point before settling on E.",
            "coaching": "Relax your fretting hand, shape the rise, and let the final E ring.",
            "credit": {"eraNote": "Original composition for Sakura Guitar."},
        },
    })
    OUT_EN_PATH.write_text(json.dumps(english, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {args.output}: {len(lessons)} lessons, {len(theory)} theory, {len(drills)} drills, {len(chords)} chords")


if __name__ == "__main__":
    main()
