"""Tests for the river catalogue:

    python3 -m unittest tool/rivers/test_rivers.py

The first group feeds each check a small broken network and expects it to be caught; the second runs every check
on the built catalogue (tool/rivers/out, made by build_rivers.py) and on the list fit for the game.
"""
import copy
import json
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import checks  # noqa: E402


def river(rid, receiver, level, basin="black_sea", src=(42.0, 42.5, 2000), mouth=(41.8, 42.2, 100),
          status="confirmed"):
    return dict(id=rid, name_ka=rid, receiver=receiver, level=level, basin=basin, hydro_basin=basin,
                status=status, source=dict(lon=src[0], lat=src[1], elev_m=src[2]),
                mouth=dict(lon=mouth[0], lat=mouth[1], elev_m=mouth[2]))


def network():
    """A sound little system: main reaches the sea, trib joins main, small joins trib."""
    catalog = [river("main", None, 0, mouth=(41.6, 42.2, 0)),
               river("trib", "main", 1, mouth=(41.9, 42.3, 50)),
               river("small", "trib", 2, mouth=(42.1, 42.4, 300))]
    links = [{"from": "main", "to": "black_sea", "status": "confirmed", "terminal": True},
             {"from": "trib", "to": "main", "status": "confirmed"},
             {"from": "small", "to": "trib", "status": "partial"}]
    return catalog, links


class ChecksCatchErrors(unittest.TestCase):
    def test_sound_network_passes(self):
        catalog, links = network()
        for name, found in checks.run_all(catalog, links)["all"].items():
            self.assertEqual(found, [], name)
        self.assertEqual(len(checks.game_rivers(catalog, links)), 3)

    def test_broken_link(self):
        catalog, links = network()
        links[1]["to"] = "missing"
        self.assertTrue(checks.broken_links(catalog, links))
        catalog, links = network()
        catalog[2]["receiver"] = "main"  # says main, the link says trib
        self.assertTrue(checks.broken_links(catalog, links))

    def test_empty_and_wrong_coordinates(self):
        for change in (lambda c: c["source"].pop("lon"), lambda c: c["mouth"].update(lat=float("nan")),
                       lambda c: c["mouth"].update(lon=0.0), lambda c: c.update(source=None),
                       lambda c: c.update(source=dict(c["mouth"]))):
            catalog, _ = network()
            change(catalog[1])
            self.assertTrue(checks.bad_coordinates(catalog))

    def test_cycle(self):
        catalog, links = network()
        links[1]["to"] = "small"  # trib → small → trib
        found = checks.cycles_and_hierarchy(catalog, links)
        self.assertTrue(any(f.startswith("cycle") for f in found), found)
        self.assertEqual([c["id"] for c in checks.game_rivers(catalog, links)], ["main"])

    def test_wrong_level(self):
        catalog, links = network()
        catalog[2]["level"] = 1
        self.assertTrue(checks.cycles_and_hierarchy(catalog, links))
        catalog, links = network()
        catalog[0]["level"] = 1
        self.assertTrue(checks.cycles_and_hierarchy(catalog, links))

    def test_source_below_mouth(self):
        catalog, links = network()
        catalog[1]["source"]["elev_m"] = 10
        self.assertTrue(checks.source_mouth_order(catalog, links))

    def test_tributary_mouth_below_receiver_mouth(self):
        catalog, links = network()
        catalog[2]["mouth"]["elev_m"] = 5  # joins trib, whose own mouth is at 50 m
        self.assertTrue(checks.source_mouth_order(catalog, links))

    def test_a_river_that_leaves_the_country_ends_at_the_border_not_at_its_mouth(self):
        catalog, links = network()
        catalog[2]["mouth"].update(elev_m=5, status="abroad")  # joins trib further down, beyond the border
        self.assertEqual(checks.source_mouth_order(catalog, links), [])

    def test_basin(self):
        catalog, links = network()
        catalog[2]["basin"] = catalog[2]["hydro_basin"] = "caspian"
        self.assertTrue(checks.basin_membership(catalog, links))
        catalog, links = network()
        catalog[1]["hydro_basin"] = "caspian"
        self.assertTrue(checks.basin_membership(catalog, links))
        catalog, links = network()
        links[0]["to"] = "unknown"
        self.assertTrue(checks.basin_membership(catalog, links))

    def test_game_list_drops_a_river_whose_way_down_is_not_fit(self):
        catalog, links = network()
        catalog[1]["status"] = "needs_check"
        self.assertEqual([c["id"] for c in checks.game_rivers(catalog, links)], ["main"])
        catalog, links = network()
        links[1]["status"] = "conflict"
        self.assertEqual([c["id"] for c in checks.game_rivers(catalog, links)], ["main"])


OUT = HERE / "out"


@unittest.skipUnless((OUT / "catalog.json").exists(), "run build_rivers.py first")
class BuiltCatalogue(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.catalog = json.loads((OUT / "catalog.json").read_text())["rivers"]
        cls.links = json.loads((OUT / "links.json").read_text())["links"]
        cls.game = checks.game_rivers(cls.catalog, cls.links)
        ids = {c["id"] for c in cls.game}
        cls.game_links = [l for l in cls.links if l["from"] in ids]

    def by_name(self, name):
        found = [c for c in self.catalog if c["name_ka"] == name]
        self.assertTrue(found, name)
        return max(found, key=lambda c: c["length_km"])

    def test_every_check_passes_on_the_game_list(self):
        self.assertGreater(len(self.game), 0)
        for name in ("broken_links", "bad_coordinates", "cycles_and_hierarchy", "source_mouth_order",
                     "basin_membership"):
            fn = getattr(checks, name)
            found = fn(self.game) if name == "bad_coordinates" else fn(self.game, self.game_links)
            self.assertEqual(found, [], name)

    def test_no_broken_links_or_bad_coordinates_anywhere(self):
        self.assertEqual(checks.broken_links(self.catalog, self.links), [])
        self.assertEqual(checks.bad_coordinates(self.catalog), [])
        self.assertEqual([f for f in checks.cycles_and_hierarchy(self.catalog, self.links)
                          if f.startswith("cycle")], [])

    def test_every_game_river_has_a_georgian_name_and_a_status(self):
        for c in self.game:
            self.assertTrue(c["name_ka"], c["id"])
            self.assertIn(c["status"], checks.USABLE)

    def test_statuses_are_known(self):
        for c in self.catalog:
            self.assertIn(c["status"], {"confirmed", "partial", "needs_check", "unusable"})

    def test_mtkvari_does_not_end_at_tbilisi(self):
        m = self.by_name("მტკვარი")
        self.assertFalse(41.6 < m["mouth"]["lat"] < 41.8 and 44.7 < m["mouth"]["lon"] < 44.9, m["mouth"])
        self.assertEqual(m["basin"], "caspian")

    def link(self, name):
        rid = self.by_name(name)["id"]
        return next(l for l in self.links if l["from"] == rid)

    def test_rivers_that_leave_georgia_reach_the_caspian(self):
        for name, joins in (("იორი", "მტკვარი"), ("ალაზანი", "მტკვარი"), ("ხრამი", "მტკვარი"),
                            ("ასა", "თერგი"), ("არღუნი", "თერგი"), ("თერგი", None), ("მტკვარი", None),
                            ("ანდის ყოისუ", None)):
            r = self.by_name(name)
            self.assertEqual(r["receiver"], self.by_name(joins)["id"] if joins else None, name)
            self.assertEqual((r["basin"], r["hydro_basin"]), ("caspian", "caspian"), name)
            self.assertEqual(self.link(name)["status"], "confirmed", name)

    def test_a_river_that_leaves_with_no_published_receiver_is_not_in_the_game(self):
        out = {c["id"] for c in self.catalog if c["mouth"]["status"] == "abroad"}
        for l in self.game_links:
            if l["from"] in out:
                self.assertIn("published", l["sources"], l["from"])

    def test_mtkvari_begins_beyond_the_border(self):
        m = self.by_name("მტკვარი")
        self.assertEqual(m["source"]["status"], "border")
        self.assertIn("source_abroad", m)

    def test_the_owners_decisions_are_applied_and_recorded(self):
        for d in json.loads((HERE / "decisions.json").read_text())["decisions"]:
            l = self.link(d["river"])
            self.assertEqual((l["to"], l["status"]), (self.by_name(d["to"])["id"], "confirmed"))
            self.assertEqual(l["decision"]["date"], d["date"])
            self.assertTrue(l["evidence"]["disagree"])  # the source that disagreed stays on record
            self.assertIn(self.by_name(d["river"])["id"], {c["id"] for c in self.game})

    def test_kvirila_joins_the_rioni_without_a_gap(self):
        self.assertEqual(self.by_name("ყვირილა")["receiver"], self.by_name("რიონი")["id"])
        self.assertEqual(self.link("ყვირილა")["evidence"]["erm"]["unnamed_m"], 0)

    def test_rioni_and_enguri_are_black_sea(self):
        for name in ("რიონი", "ენგური"):
            self.assertEqual(self.by_name(name)["basin"], "black_sea", name)


if __name__ == "__main__":
    unittest.main()
