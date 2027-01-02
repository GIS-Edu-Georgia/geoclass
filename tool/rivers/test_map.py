"""Checks on build_map.py: its small parts, and what it wrote. python3 -m unittest tool/rivers/test_map.py"""
import gzip
import json
import sys
import unittest
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
import build_map as m  # noqa: E402


class Parts(unittest.TestCase):
    def test_pieces_that_meet_become_one_line(self):
        got = m.join([[(0, 0), (1, 1)], [(2, 2), (1, 1)], [(5, 5), (6, 6)], [(2, 2), (3, 3)]])
        self.assertEqual(sorted(len(p) for p in got), [2, 4])

    def test_water_is_followed_to_the_first_river_or_out(self):
        # One row running east (GRASS direction 8) and one running west (4) into the sea.
        direction = np.array([[8, 8, 8, 8], [4, 4, 4, 4]])
        stop = np.array([[0, 0, 7, 0], [0, 0, 0, 0]])
        sea = np.array([[False] * 4, [True, False, False, False]])
        got = m.first_reached(direction, stop, sea, np.array([41, 42, 43, 44]))
        self.assertEqual(got.tolist(), [[7, 7, 7, m.CASPIAN], [m.BLACK] * 4])


class Output(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.meta = json.loads((m.OUT / "area.json").read_text())
        cls.data = json.loads(gzip.decompress((m.OUT / "rivers.json.gz").read_bytes()))
        cls.codes = np.frombuffer(gzip.decompress((m.OUT / "basins.u16.gz").read_bytes()), "<u2").reshape(
            cls.meta["height"], cls.meta["width"])

    def test_only_the_rivers_fit_for_the_game(self):
        game = [r["id"] for r in json.loads((m.br.OUT / "game.json").read_text())["rivers"]]
        self.assertEqual([r["id"] for r in self.data["rivers"]], game)

    def test_no_hydrorivers_line_is_written(self):
        self.assertNotIn("HYRIV", json.dumps(self.data))
        self.assertIn("EuroGeographics", self.data["attribution"])

    def test_basins_agree_with_hydrorivers(self):
        """Rivers whose whole basin lies in Georgia; the median must be close, and no large one far off."""
        rows = json.loads((m.br.OUT / "map_report.json").read_text())["basins"]
        named = {"რიონი", "ენგური", "ცხენისწყალი", "ყვირილა", "ბზიფი", "კოდორი", "დიდი ლიახვი", "სუფსა", "იორი"}
        checked = [r for r in rows if r["name"] in named and r["km2"] > 1000]
        self.assertGreaterEqual(len(checked), 9)
        for r in checked:
            self.assertLess(abs(r["km2"] / r["hydrorivers_km2"] - 1), 0.05, r["name"])

    def test_the_divide_is_one_line_with_a_sea_on_each_side(self):
        self.assertEqual(len(self.data["divide"]), 1)
        rivers = self.data["rivers"]
        side = np.array([0, 1, 2] + [1 if r["sea"] == "black_sea" else 2 for r in rivers])
        code = np.where(self.codes == m.SEA, 0, self.codes)
        both = total = 0
        for x, y in self.data["divide"][0][::10]:
            r, c = int(y), int(x)
            near = side[code[max(0, r - 3):r + 4, max(0, c - 3):c + 4]]
            total += 1
            both += {1, 2} <= set(near.ravel().tolist())
        self.assertGreater(both / total, 0.97)


if __name__ == "__main__":
    unittest.main()
