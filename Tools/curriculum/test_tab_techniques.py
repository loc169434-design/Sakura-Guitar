import json
import unittest
from copy import deepcopy

from build_curriculum import ROOT, build_lessons, promote_tab_v3, validate_lesson


class TabTechniqueTests(unittest.TestCase):
    def setUp(self):
        fixture = ROOT / "shared/fixtures/phase26/tab-techniques-v3.json"
        self.lesson = json.loads(fixture.read_text(encoding="utf-8"))["lessons"][0]

    def test_catalog_versions(self):
        lessons = build_lessons()
        self.assertEqual(len(lessons), 62)
        for lesson in lessons:
            validate_lesson(lesson)
        promote_tab_v3(lessons)
        self.assertTrue(all(lesson["schemaVersion"] == 3 for lesson in lessons))

    def test_polyphony_and_techniques(self):
        validate_lesson(self.lesson)
        techniques = {
            n["technique"] for e in self.lesson["events"]
            for n in e["notes"] if "technique" in n
        }
        self.assertEqual(techniques, {"slide", "hammerOn", "pullOff", "mute", "slap"})
        invalid = deepcopy(self.lesson)
        invalid["events"][2]["notes"][0]["fret"] = 3
        with self.assertRaises(AssertionError):
            validate_lesson(invalid)
        invalid = deepcopy(self.lesson)
        invalid["schemaVersion"] = 2
        with self.assertRaises(AssertionError):
            validate_lesson(invalid)

    def test_two_hundred_bars(self):
        lesson = deepcopy(self.lesson)
        lesson["events"] = [
            {"startTick": i * 240, "durationTick": 240,
             "notes": [{"string": 1, "fret": 0}]}
            for i in range(1600)
        ]
        validate_lesson(lesson)
        lesson["events"].append({
            "startTick": 1600 * 240, "durationTick": 240,
            "notes": [{"string": 1, "fret": 0}]
        })
        with self.assertRaises(AssertionError):
            validate_lesson(lesson)


if __name__ == "__main__":
    unittest.main()
