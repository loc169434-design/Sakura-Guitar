#!/usr/bin/env python3
"""Generate Sakura Guitar's v2 curriculum JSON from compact lesson/theory/quiz definitions."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LEGACY_PATH = ROOT / "Tools" / "curriculum" / "legacy-lessons.json"
OUT_PATH = ROOT / "Sakura Guitar" / "Resources" / "guitar-curriculum.json"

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
) -> dict:
    return {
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


def validate_lesson(lesson: dict) -> None:
    assert lesson["schemaVersion"] in (1, 2)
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
    assert 1 <= len(events) <= 1024
    prev_end = 0
    for ev in events:
        assert ev["startTick"] >= prev_end
        assert ev["startTick"] < tpbar * 64
        assert 0 < ev["durationTick"] <= tpbar
        assert ev["startTick"] + ev["durationTick"] <= tpbar * 64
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
        prev_end = ev["startTick"] + ev["durationTick"]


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
    ])
    for item in lessons:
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
        {"id": "q-tab-1", "unit": "reading", "title": "Đọc vị trí Tab", "quiz": "tabRead", "params": {"strings": [1, 2, 3], "maxFret": 3}, "skill": "tabReading"},
        {"id": "q-rhythm-1", "unit": "reading", "title": "Đếm phách nốt nhạc", "quiz": "rhythmCount", "params": {"values": ["whole", "half", "quarter", "eighthPair", "dottedHalf"]}, "skill": "rhythm"},
        {"id": "q-staff-1", "unit": "reading", "title": "Đọc nốt khuông nhạc", "quiz": "staffNote", "params": {"minMidi": 52, "maxMidi": 65, "naturalOnly": True}, "skill": "sheetReading"},
        {"id": "q-staff-tab", "unit": "reading", "title": "Khuông nhạc → Tab", "quiz": "staffToTab", "params": {"minMidi": 52, "maxMidi": 67}, "skill": "sheetReading"},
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
                "th-chord-diagram", "q-chords-1", "chords-em-am", "strum-em-am-quarters",
                "q-chords-2", "strum-c-g", "strum-g-d-em-c", "q-chords-3",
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
                "th-frets", "fret-1234", "q-notes-s12", "notes-s1", "notes-s2",
                "q-notes-s34", "q-find-notes",
            ],
        },
        {
            "id": "fingerstyle",
            "title": "Fingerstyle",
            "icon": "hand.raised.fingers.spread.fill",
            "color": "pink",
            "items": [
                "th-pima", "fingerstyle-pima", "fs-arpeggio-c-am-g-em", "song-rising-sun",
                "fingerstyle-bass-melody", "fs-travis-c-g", "song-romance-intro",
            ],
        },
        {
            "id": "reading",
            "title": "Đọc Tab & Sheet",
            "icon": "doc.text.fill",
            "color": "lavender",
            "items": [
                "th-tab", "q-tab-1", "th-rhythm", "q-rhythm-1",
                "th-staff", "q-staff-1", "q-staff-tab", "q-final-mix",
            ],
        },
        {
            "id": "songs",
            "title": "Bài hát",
            "icon": "music.mic",
            "color": "gold",
            "items": [
                "song-ode-to-joy", "song-twinkle", "song-jingle-bells",
                "song-happy-birthday", "song-amazing-grace", "song-rising-sun", "song-romance-intro",
            ],
        },
    ]


def build_stages() -> list[dict]:
    return [
        {"index": 1, "title": "Làm quen", "skills": ["openStrings"], "items": ["th-strings", "q-string-names", "open-strings-01", "open-strings-02"]},
        {"index": 2, "title": "Tay trái", "skills": ["fretNotes", "melody"], "items": ["th-frets", "fret-1234", "q-notes-s12", "notes-s1", "notes-s2"]},
        {"index": 3, "title": "Hợp âm đầu", "skills": ["openChords", "strumming"], "items": ["th-chord-diagram", "q-chords-1", "chords-em-am", "strum-em-am-quarters"]},
        {"index": 4, "title": "Đọc tab", "skills": ["tabReading", "melody"], "items": ["th-tab", "q-tab-1", "q-notes-s34", "song-ode-to-joy"]},
        {"index": 5, "title": "C · G · D", "skills": ["openChords", "chordChanges"], "items": ["q-chords-2", "strum-c-g", "strum-g-d-em-c"]},
        {"index": 6, "title": "Nhịp", "skills": ["rhythm", "melody"], "items": ["th-rhythm", "q-rhythm-1", "song-twinkle", "song-jingle-bells"]},
        {"index": 7, "title": "Fingerstyle 1", "skills": ["fingerpicking"], "items": ["th-pima", "fingerstyle-pima", "fs-arpeggio-c-am-g-em"]},
        {"index": 8, "title": "Đọc khuông", "skills": ["sheetReading"], "items": ["th-staff", "q-staff-1", "q-staff-tab", "song-happy-birthday", "q-find-notes"]},
        {"index": 9, "title": "Bài hát 1", "skills": ["fingerpicking", "chordChanges"], "items": ["q-chords-3", "song-rising-sun"]},
        {"index": 10, "title": "E · A · Dm", "skills": ["openChords", "strumming"], "items": ["q-chords-4", "strum-am-dm-e", "song-amazing-grace"]},
        {"index": 11, "title": "Fingerstyle 2", "skills": ["fingerpicking", "melody"], "items": ["fingerstyle-bass-melody", "fs-travis-c-g"]},
        {"index": 12, "title": "Tổng kết", "skills": ["barreChords"], "items": ["th-barre", "strum-f-barre", "song-romance-intro", "q-final-mix"]},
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
    chords = build_chords()
    lessons = build_lessons()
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
        "schemaVersion": 2,
        "chords": chords,
        "lessons": lessons,
        "theory": theory,
        "drills": drills,
        "units": units,
        "stages": stages,
        "placement": placement,
    }
    OUT_PATH.write_text(json.dumps(doc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {OUT_PATH}: {len(lessons)} lessons, {len(theory)} theory, {len(drills)} drills, {len(chords)} chords")


if __name__ == "__main__":
    main()
