"""Where a drop of water may fall in "Follow the drop" (worker/src/games/drop.ts), from the game's own map.

Reads assets/rivers/ (made by build_map.py) and writes assets/rivers/drops.json, read by the server and by the app.
Nothing is downloaded and nothing is guessed: a place is left out unless every river on its water's way down is joined
to the next by two sources, or joins it beyond the border as REPORT.md says. Left out as well:

  - places within a cell (500 m) of other rivers' water, where the grid is too coarse to tell the side of a divide
  - places whose water meets no river of at least LEAST_KM, and the unsettled rivers of build_tasks.py

The file is a grid in degrees, row by row from the north west: [code, how many cells, code, ...]. Code 0 is no place for
a drop, code n the n-th of "rivers": the first river of at least LEAST_KM that the water comes to.
"""
import gzip
import json

import numpy as np
from osgeo import osr

from build_tasks import LEAST_KM, MAP, UNSETTLED

WEST, NORTH, STEP, WIDTH, HEIGHT = 40.0, 43.7, 0.005, 1360, 540
FIRST, SEA = 3, 65535  # codes of basins.u16 (build_map.py)


def ways(rivers):
    """For each river the first long one on its water's way, or None where the way is not sure to the end."""
    out = []
    for i in range(len(rivers)):
        way = [i]
        while rivers[way[-1]]["to"] is not None:
            way.append(rivers[way[-1]]["to"])
        sure = all(rivers[k]["mouth"] in ("confirmed", "abroad") for k in way[:-1])
        # The last one reaches the sea or leaves the country: its sea is in the catalogue. A canal is no river.
        named = not any(rivers[k]["ka"] in UNSETTLED or "არხი" in rivers[k]["ka"] for k in way)
        out.append(next((k for k in way if rivers[k]["km"] >= LEAST_KM), None) if sure and named else None)
    return out


def build():
    area = json.loads((MAP / "area.json").read_text())
    rivers = json.loads(gzip.decompress((MAP / "rivers.json.gz").read_bytes()))["rivers"]
    shape = area["height"], area["width"]
    basins = np.frombuffer(gzip.decompress((MAP / "basins.u16.gz").read_bytes()), "<u2").reshape(shape).astype(int)
    first = ways(rivers)
    kept = sorted({k for k in first if k is not None})
    place = {k: n + 1 for n, k in enumerate(kept)}
    code = np.zeros(65536, int)
    for i, k in enumerate(first):
        code[FIRST + i] = place.get(k, 0)
    code[SEA] = 0
    at = code[basins]
    alone = at.copy()
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            alone[np.roll(at, (dy, dx), (0, 1)) != at] = 0
    alone[[0, -1], :] = 0
    alone[:, [0, -1]] = 0

    utm, wgs = osr.SpatialReference(), osr.SpatialReference()
    utm.ImportFromEPSG(int(area["crs"].split(":")[1]))
    wgs.ImportFromEPSG(4326)
    for r in (utm, wgs):
        r.SetAxisMappingStrategy(osr.OAMS_TRADITIONAL_GIS_ORDER)
    change = osr.CoordinateTransformation(wgs, utm)
    left, _, _, top = area["bounds"]
    places = [(WEST + (c + 0.5) * STEP, NORTH - (r + 0.5) * STEP) for r in range(HEIGHT) for c in range(WIDTH)]
    xy = np.array(change.TransformPoints(places))
    col = ((xy[:, 0] - left) / area["cell"]).astype(int)
    row = ((top - xy[:, 1]) / area["cell"]).astype(int)
    inside = (col >= 0) & (row >= 0) & (col < area["width"]) & (row < area["height"])
    cells = np.zeros(len(places), int)
    cells[inside] = alone[row[inside], col[inside]]

    starts = np.flatnonzero(np.r_[True, np.diff(cells) != 0])
    lengths = np.diff(np.r_[starts, len(cells)])
    runs = np.c_[cells[starts], lengths].ravel().tolist()
    share = (cells > 0).sum() / ((code[basins] >= 0) & (basins >= FIRST) & (basins < SEA)).sum()
    return {"west": WEST, "north": NORTH, "step": STEP, "width": WIDTH, "height": HEIGHT,
            "rivers": [rivers[k]["id"] for k in kept], "runs": runs}, share, [rivers[k]["ka"] for k in kept]


if __name__ == "__main__":
    made, share, names = build()
    text = json.dumps(made, separators=(",", ":"))
    (MAP / "drops.json").write_text(text + "\n")
    print(len(made["rivers"]), "rivers,", len(made["runs"]) // 2, "runs,", len(text) // 1024, "KB, about", round(100 * share), "% of the river land")
    print(", ".join(names))
