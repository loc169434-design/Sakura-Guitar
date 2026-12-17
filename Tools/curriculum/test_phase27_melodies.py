import json
import unittest

from build_curriculum import OUT_EN_PATH, OUT_PATH, build_lessons, melody_events, validate_lesson


EXPECTED = {
    "melody-first-light": {
        "en": ("First Light", "An original eight-bar melody that develops a rising motif and returns to E."),
        "dsl": "E3/4 G3/8 A3/8 B3/4 G3/4 | A3/4 C4/4 B3/8 A3/8 G3/4 | E3/8 G3/8 B3/4 D4/4 B3/4 | A3/4 B3/8 C4/8 B3/4 G3/4 | G3/4 A3/8 B3/8 D4/4 C4/4 | B3/4 A3/4 G3/8 E3/8 G3/4 | A3/8 B3/8 C4/4 B3/4 A3/4 | G3/4 E3/4 E3/2",
    },
    "melody-quiet-river": {
        "en": ("Quiet River", "An original eight-bar melody with gentle variations on a flowing motif."),
        "dsl": "E3/4 G3/4 A3/8 B3/8 A3/4 | G3/4 E3/4 G3/8 A3/8 B3/4 | D4/4 B3/8 A3/8 G3/4 E3/4 | A3/4 G3/8 E3/8 G3/4 A3/4 | B3/4 D4/4 E4/8 D4/8 B3/4 | A3/4 B3/8 A3/8 G3/4 E3/4 | G3/8 A3/8 B3/4 A3/4 G3/4 | E3/4 G3/4 E3/2",
    },
    "melody-evening-star": {
        "en": ("Evening Star", "An original eight-bar melody that rises to a high point before settling on E."),
        "dsl": "G3/4 B3/8 D4/8 E4/4 D4/4 | B3/4 A3/8 G3/8 A3/4 B3/4 | D4/4 E4/4 G4/8 E4/8 D4/4 | B3/4 D4/8 B3/8 A3/4 G3/4 | G3/8 A3/8 B3/4 D4/4 E4/4 | D4/4 B3/4 A3/8 G3/8 A3/4 | B3/4 D4/8 E4/8 D4/4 B3/4 | A3/4 G3/4 E3/2",
    },
}
PREVIOUS_SONG_ORDER = [
    "song-auld-lang-syne", "song-radetzky-new-year", "song-handel-fireworks",
    "song-beo-dat-may-troi", "song-trong-com", "song-ly-cay-bong",
    "song-cay-truc-xinh", "song-ly-ngua-o", "song-tet-hoi-xuan",
    "song-vivaldi-spring", "song-strauss-spring-waltz", "song-ode-to-joy",
    "song-twinkle", "song-jingle-bells", "song-first-noel", "song-pachelbel-canon",
    "song-happy-birthday", "song-brahms-lullaby", "song-greensleeves",
    "song-scarborough-fair", "song-rising-sun", "song-amazing-grace",
    "song-silent-night", "song-londonderry-air", "song-minuet-in-g",
    "song-fur-elise", "song-lagrima", "song-adelita", "song-romance-intro",
]


class Phase27MelodyTests(unittest.TestCase):
    def test_generated_lessons_and_english_overlay(self):
        source_lessons = {lesson["id"]: lesson for lesson in build_lessons()}
        vi = json.loads(OUT_PATH.read_text(encoding="utf-8"))
        en = json.loads(OUT_EN_PATH.read_text(encoding="utf-8"))
        vi_lessons = {lesson["id"]: lesson for lesson in vi["lessons"]}
        self.assertEqual(len(vi_lessons), 65)
        self.assertEqual(set(vi_lessons), set(en["lessons"]))

        for lesson_id, expected in EXPECTED.items():
            lesson = source_lessons[lesson_id]
            validate_lesson(lesson)
            self.assertEqual(vi_lessons[lesson_id], lesson)
            self.assertEqual(lesson["schemaVersion"], 2)
            self.assertEqual(lesson["meter"], [4, 4])
            self.assertEqual(lesson["tempo"], 68 if lesson_id == "melody-first-light" else
                             66 if lesson_id == "melody-quiet-river" else 64)
            self.assertEqual(lesson["events"], melody_events(expected["dsl"], [4, 4]))
            self.assertEqual(max(e["startTick"] + e["durationTick"] for e in lesson["events"]), 15360)
            self.assertGreaterEqual(len(lesson["events"]), 32)
            midi_and_beats = [
                (lesson["tuningMidiByStringFromSixToOne"][6 - note["string"]] + note["fret"],
                 event["durationTick"] // 480)
                for event in lesson["events"] for note in event["notes"]
            ]
            self.assertEqual(len(midi_and_beats), len(lesson["events"]))
            self.assertGreaterEqual(len({event["durationTick"] for event in lesson["events"]}), 2)
            self.assertTrue(all(len(event["notes"]) == 1 for event in lesson["events"]))
            translation = en["lessons"][lesson_id]
            self.assertEqual((translation["title"], translation["detail"]), expected["en"])
            self.assertTrue(translation["coaching"])
            self.assertEqual(translation["credit"]["eraNote"], "Original composition for Sakura Guitar.")
            credit = lesson["credit"]
            self.assertEqual((credit["composer"], credit["arranger"], credit["artist"]), ("Sakura Guitar", "Sakura Guitar", "Sakura Guitar"))
            self.assertEqual(credit["license"], "original")
            self.assertEqual(credit["source"], "Tools/curriculum/build_curriculum.py")

    def test_curriculum_membership_and_android_assets(self):
        vi = json.loads(OUT_PATH.read_text(encoding="utf-8"))
        items = {item_id for unit in vi["units"] for item_id in unit["items"]}
        stage_items = {item_id for stage in vi["stages"] for item_id in stage["items"]}
        songs_unit = next(unit for unit in vi["units"] if unit["id"] == "songs")
        original_ids = list(EXPECTED)
        self.assertEqual(songs_unit["items"][:-3], PREVIOUS_SONG_ORDER)
        self.assertEqual(songs_unit["items"][-3:], original_ids)
        self.assertEqual(len(songs_unit["items"]), 32)
        for lesson_id in EXPECTED:
            self.assertIn(lesson_id, items)
            self.assertIn(lesson_id, stage_items)
        for name in ("guitar-curriculum.json", "guitar-curriculum-en.json"):
            ios_bytes = (OUT_PATH.parent / name).read_bytes() if name == OUT_PATH.name else OUT_EN_PATH.read_bytes()
            android_bytes = (OUT_PATH.parents[2] / "android/app/src/main/assets" / name).read_bytes()
            self.assertEqual(ios_bytes, android_bytes, name)


if __name__ == "__main__":
    unittest.main()
