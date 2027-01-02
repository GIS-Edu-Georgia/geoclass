"""Checks on build_drops.py: its rule, and what it wrote. python3 -m unittest tool/rivers/test_drops.py"""
import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import build_drops as d  # noqa: E402


def river(ka, to, km=50, mouth="confirmed"):
    return {"ka": ka, "to": to, "km": km, "mouth": mouth}


class Rule(unittest.TestCase):
    def test_only_a_way_sure_to_its_end(self):
        rivers = [river("დიდი", None, mouth="erm_only"), river("მოკლე", 0, km=5), river("ერთი წყარო", 0, mouth="erm_only"),
                  river("მის ზემოთ", 2), river("საზღვრის იქით", 0, mouth="abroad"), river("ხობი", None), river("სარწყავი არხი", None)]
        self.assertEqual(d.ways(rivers), [0, 0, None, None, 4, None, None])


class Output(unittest.TestCase):
    def test_the_file_is_up_to_date(self):
        made, share, _ = d.build()
        self.assertEqual(made, json.loads((d.MAP / "drops.json").read_text()))
        self.assertGreater(share, 0.6)


if __name__ == "__main__":
    unittest.main()
