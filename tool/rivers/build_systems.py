"""The river systems of "Put the system together" (worker/src/games/build.ts), from the game's own map.

Reads assets/rivers/ and tool/rivers/out/map_report.json (both made by build_map.py) and writes
assets/rivers/systems.json, which the server draws and scores by; the app does not carry it. Nothing is downloaded and
nothing is guessed:

  - a tributary is a piece only if two sources agree on the river it flows into, and that river is a piece as well
  - a name comes once in a system; canals and the unsettled rivers of build_tasks.py are left out
  - the boundary of a basin is asked only where its area is within 8% of HydroRIVERS' own. So the Mtkvari, the Alazani
    or the Khrami, whose water comes from beyond the border as well, are put together without it

The basin is a grid in degrees: from "west" and "north" on, for each row [first cell, how many, first cell, ...].
"""
import collections
import gzip
import json

import numpy as np
from osgeo import osr

from build_tasks import LEAST_KM, MAP, ROOT, UNSETTLED

REPORT = ROOT / "tool/rivers/out/map_report.json"
STEP = 0.01
ROOT_KM = 20     # a shorter main river is a stub of the system that is named after another
FEWEST = 3       # tributaries
AGREE = 0.08
FIRST = 3        # code of the first river in basins.u16 (build_map.py)


def fit(r):
    return r["ka"] not in UNSETTLED and "არხი" not in r["ka"] and bool(r["en"])


def pieces(rivers, root):
    """The sure tributaries of a river and theirs, longest first; of rivers of one name only the first met."""
    into = collections.defaultdict(list)
    for i, r in enumerate(rivers):
        if r["to"] is not None and r["km"] >= LEAST_KM and r["mouth"] == "confirmed" and fit(r):
            into[r["to"]].append(i)
    out, names, todo = [], {rivers[root]["ka"]}, [root]
    while todo:
        for k in sorted(into[todo.pop(0)], key=lambda k: -rivers[k]["km"]):
            if rivers[k]["ka"] not in names:
                names.add(rivers[k]["ka"])
                out.append(k)
                todo.append(k)
    return sorted(out, key=lambda k: -rivers[k]["km"])


def system(rivers, root):
    """Every river of the catalogue that the water of a basin runs by."""
    out = {root}
    while True:
        more = {i for i, r in enumerate(rivers) if r["to"] in out} - out
        if not more:
            return out
        out |= more


def in_degrees(area, mask):
    """The mask, a grid of the map, as rows of runs of a grid in degrees."""
    utm, wgs = osr.SpatialReference(), osr.SpatialReference()
    utm.ImportFromEPSG(int(area["crs"].split(":")[1]))
    wgs.ImportFromEPSG(4326)
    for r in (utm, wgs):
        r.SetAxisMappingStrategy(osr.OAMS_TRADITIONAL_GIS_ORDER)
    left, _, _, top = area["bounds"]
    rows, cols = np.nonzero(mask)
    cell = area["cell"]
    corners = [(left + c * cell, top - r * cell) for c in (cols.min(), cols.max() + 1) for r in (rows.min(), rows.max() + 1)]
    ll = np.array(osr.CoordinateTransformation(utm, wgs).TransformPoints(corners))
    west, north = round(float(np.floor(ll[:, 0].min() / STEP) - 2) * STEP, 2), round(float(np.ceil(ll[:, 1].max() / STEP) + 2) * STEP, 2)
    width, height = (int((ll[:, 0].max() - west) / STEP) + 3, int((north - ll[:, 1].min()) / STEP) + 3)
    places = [(west + (c + 0.5) * STEP, north - (r + 0.5) * STEP) for r in range(height) for c in range(width)]
    xy = np.array(osr.CoordinateTransformation(wgs, utm).TransformPoints(places))
    c, r = np.floor((xy[:, 0] - left) / cell).astype(int), np.floor((top - xy[:, 1]) / cell).astype(int)
    on = (c >= 0) & (r >= 0) & (c < mask.shape[1]) & (r < mask.shape[0])
    inside = np.zeros(len(places), bool)
    inside[on] = mask[r[on], c[on]]
    runs = []
    for line in inside.reshape(height, width):
        edges = np.flatnonzero(np.diff(np.r_[False, line, False].astype(int)))
        runs.append([int(v) for a, b in zip(edges[::2], edges[1::2]) for v in (a, b - a)])
    return {"west": west, "north": north, "rows": runs}


def build():
    area = json.loads((MAP / "area.json").read_text())
    rivers = json.loads(gzip.decompress((MAP / "rivers.json.gz").read_bytes()))["rivers"]
    shape = area["height"], area["width"]
    basins = np.frombuffer(gzip.decompress((MAP / "basins.u16.gz").read_bytes()), "<u2").reshape(shape)
    other = {(b["name"], b["length_km"]): b["hydrorivers_km2"] for b in json.loads(REPORT.read_text())["basins"]}
    out, told = [], []
    for i, r in enumerate(rivers):
        if r["km"] < ROOT_KM or not fit(r):
            continue
        found = pieces(rivers, i)
        if len(found) < FEWEST:
            continue
        mask = np.isin(basins, [FIRST + k for k in system(rivers, i)])
        km2, theirs = mask.sum() * area["cell"] ** 2 / 1e6, other.get((r["ka"], r["km"]))
        agree = theirs is not None and abs(km2 / theirs - 1) <= AGREE
        out.append({"id": r["id"], "rivers": [rivers[k]["id"] for k in found], **({"basin": in_degrees(area, mask)} if agree else {})})
        told.append(f"{r['ka']} {len(found)}{'' if agree else ' (no boundary)'}")
    return {"step": STEP, "systems": out}, told


if __name__ == "__main__":
    made, told = build()
    text = json.dumps(made, separators=(",", ":"))
    (MAP / "systems.json").write_text(text + "\n")
    print(len(told), "systems,", len(text) // 1024, "KB")
    print(", ".join(told))
