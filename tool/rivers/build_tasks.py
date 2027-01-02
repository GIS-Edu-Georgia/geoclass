"""The questions of "Find it on the map" (worker/src/games/rivers.ts), from the game's own map.

Reads assets/rivers/ (made by build_map.py) and writes assets/rivers/tasks.json, which the server scores by. Nothing is
downloaded and nothing is guessed: a river is asked about only where two sources agree on that very thing.

  source     its source is confirmed
  mouth      its mouth is confirmed, and is in the country
  main       its mouth, and so the river it flows into, is confirmed
  tributary  at least two confirmed tributaries long enough to be seen on the map

A name that more than one river has is asked about only if one of them is far longer than the rest.
"""
import collections
import gzip
import json
import pathlib

from osgeo import ogr, osr

ROOT = pathlib.Path(__file__).resolve().parents[2]
MAP = ROOT / "assets/rivers"
LEAST_KM = 12       # shorter ones are neither asked about nor counted as an answer
COUNTRY_KM = 25     # as on the map of the whole country (river_map_view.dart)
SAME_NAME = 4       # times longer than the next river of that name
SIMPLIFY_M = 150
# The systems a teacher can choose, by the river that gathers them. The value: the shortest river its map shows.
SYSTEMS = {"მტკვარი": COUNTRY_KM, "რიონი": LEAST_KM, "ენგური": LEAST_KM, "ალაზანი": LEAST_KM}
# Whether these are one river or two is not settled (REPORT.md).
UNSETTLED = {"ხობი", "ხობისწყალი"}


def to_degrees(area):
    utm, wgs = osr.SpatialReference(), osr.SpatialReference()
    utm.ImportFromEPSG(int(area["crs"].split(":")[1]))
    wgs.ImportFromEPSG(4326)
    for r in (utm, wgs):
        r.SetAxisMappingStrategy(osr.OAMS_TRADITIONAL_GIS_ORDER)
    change = osr.CoordinateTransformation(utm, wgs)
    left, _, _, top = area["bounds"]

    def line(cells):
        g = ogr.Geometry(ogr.wkbLineString)
        for x, y in cells:
            g.AddPoint_2D(left + x * area["cell"], top - y * area["cell"])
        g = g.Simplify(SIMPLIFY_M)
        g.Transform(change)
        return [[round(p[0], 4), round(p[1], 4)] for p in g.GetPoints()]

    return line


def questions(rivers):
    """The kinds of question each river is fit for, by its number in the list."""
    lengths = collections.defaultdict(list)
    for r in rivers:
        lengths[r["ka"]].append(r["km"])
    joins = collections.Counter(r["to"] for r in rivers if r["km"] >= COUNTRY_KM and r["mouth"] == "confirmed")
    out = {}
    for i, r in enumerate(rivers):
        others = sorted(lengths[r["ka"]], reverse=True)
        plain = others[0] == r["km"] and (len(others) == 1 or others[0] >= SAME_NAME * others[1])
        if r["km"] < LEAST_KM or not plain or r["ka"] in UNSETTLED or not r["en"]:
            continue
        kinds = []
        if r["source"] == "confirmed":
            kinds.append("source")
        if r["mouth"] == "confirmed":
            kinds.append("mouth")
            if r["to"] is not None and rivers[r["to"]]["ka"] not in UNSETTLED:
                kinds.append("main")
        if joins[i] >= 2:
            kinds.append("tributary")
        if kinds:
            out[i] = kinds
    return out


def build():
    area = json.loads((MAP / "area.json").read_text())
    data = json.loads(gzip.decompress((MAP / "rivers.json.gz").read_bytes()))
    line, asked = to_degrees(area), questions(data["rivers"])
    kept = [i for i, r in enumerate(data["rivers"]) if r["km"] >= LEAST_KM]
    # A river that a kept one flows into is kept as well, however short, or the way down would break.
    todo = list(kept)
    while todo:
        to = data["rivers"][todo.pop()]["to"]
        if to is not None and to not in kept:
            kept.append(to)
            todo.append(to)
    kept.sort()
    place = {i: n for n, i in enumerate(kept)}
    rivers = []
    for i in kept:
        r = data["rivers"][i]
        rivers.append({"id": r["id"], "ka": r["ka"], "to": place.get(r["to"]), "km": r["km"],
                       **({"ask": asked[i]} if i in asked else {}), "line": line(r["line"])})
    systems = []
    for name, least in SYSTEMS.items():
        top = max((r for r in rivers if r["ka"] == name), key=lambda r: r["km"])
        systems.append({"id": top["id"], "least": least})
    # The sea each last river's water ends in, for "Follow the drop".
    seas = {r["id"]: data["rivers"][i]["sea"].removesuffix("_sea") for i, r in zip(kept, rivers) if r["to"] is None}
    return {"source": data["attribution"], "seas": seas, "least": COUNTRY_KM, "systems": systems, "rivers": rivers, "divide": [line(d) for d in data["divide"]]}


if __name__ == "__main__":
    made = build()
    text = json.dumps(made, ensure_ascii=False, separators=(",", ":"))
    (MAP / "tasks.json").write_text(text + "\n")
    print(len(made["rivers"]), "rivers,", len(text) // 1024, "KB")
    for kind in ("source", "mouth", "main", "tributary"):
        fit = [r for r in made["rivers"] if kind in r.get("ask", [])]
        print(kind, len(fit), "of them long:", sum(r["km"] >= COUNTRY_KM for r in fit))
