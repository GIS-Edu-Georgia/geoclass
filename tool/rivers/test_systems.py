"""Checks on build_systems.py: its rule, and what it wrote. python3 -m unittest tool/rivers/test_systems.py"""
import json
import math
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import build_systems as b  # noqa: E402


def river(ka, to, km=50, mouth="confirmed"):
    return {"ka": ka, "en": ka, "to": to, "km": km, "mouth": mouth}


class Rule(unittest.TestCase):
    def test_only_sure_links_and_each_name_once(self):
        rivers = [river("მთავარი", None), river("ა", 0, 40), river("ბ", 1, 45), river("ერთი წყაროთი", 0, mouth="erm_only"),
                  river("მისი", 3), river("მოკლე", 0, 5), river("ბ", 0, 30), river("სარწყავი არხი", 0), river("ხობი", 0)]
        # Longest first; the shorter "ბ", a direct tributary, is met before the other and stands for the name.
        self.assertEqual(b.pieces(rivers, 0), [1, 6])


class Written(unittest.TestCase):
    def setUp(self):
        self.made = json.loads((b.MAP / "systems.json").read_text())
        self.tasks = json.loads((b.MAP / "tasks.json").read_text())["rivers"]
        self.by = {r["id"]: r for r in self.tasks}

    def test_as_built(self):
        self.assertEqual(self.made, b.build()[0])

    def test_every_piece_flows_into_another(self):
        for s in self.made["systems"]:
            here = {s["id"], *s["rivers"]}
            self.assertEqual(len(here), len(s["rivers"]) + 1)
            self.assertGreaterEqual(len(s["rivers"]), b.FEWEST)
            for i in s["rivers"]:
                self.assertIn(self.tasks[self.by[i]["to"]]["id"], here)

    def test_basins_have_their_known_size(self):
        km2 = {}
        for s in self.made["systems"]:
            if "basin" in s:
                g = s["basin"]
                km2[self.by[s["id"]]["ka"]] = sum(
                    sum(r[1::2]) * 111.2 ** 2 * b.STEP ** 2 * math.cos(math.radians(g["north"] - (n + 0.5) * b.STEP)) for n, r in enumerate(g["rows"]))
        for name, size in {"რიონი": 13400, "ენგური": 4060, "კოდორი": 2030, "დიდი ლიახვი": 2440, "არაგვი": 2740}.items():
            self.assertLess(abs(km2[name] / size - 1), 0.08, name)
        for name in ("მტკვარი", "ალაზანი", "ხრამი"):
            self.assertNotIn(name, km2)


if __name__ == "__main__":
    unittest.main()
