"""Checks on the river catalogue (tool/rivers/out/catalog.json and links.json). Each returns a list of findings,
empty when the data is sound. Used by build_rivers.py (summary.json) and test_rivers.py.

Statuses: confirmed, partial, needs_check, unusable. Only confirmed and partial rivers, joined by confirmed or
partial links, go into the game (game_rivers).
"""
import math

BASINS = {"black_sea", "caspian"}
USABLE = {"confirmed", "partial"}
# Georgia with a margin: a coordinate outside it is wrong.
LON, LAT = (39.0, 48.0), (40.0, 44.5)


def broken_links(catalog, links):
    """Links that point at a river missing from the catalogue, rivers whose receiver has no link, links twice."""
    ids = {c["id"] for c in catalog}
    out = []
    seen = set()
    for l in links:
        if l["from"] in seen:
            out.append(f"{l['from']}: two links")
        seen.add(l["from"])
        if l["from"] not in ids:
            out.append(f"{l['from']}: link from a river not in the catalogue")
        if not l.get("terminal") and l["to"] not in ids:
            out.append(f"{l['from']} → {l['to']}: receiver not in the catalogue")
        if l["from"] == l["to"]:
            out.append(f"{l['from']}: joins itself")
    by_from = {l["from"]: l for l in links}
    for c in catalog:
        if c["receiver"] and (c["id"] not in by_from or by_from[c["id"]]["to"] != c["receiver"]):
            out.append(f"{c['id']}: receiver {c['receiver']} has no matching link")
    return out


def bad_coordinates(catalog):
    """Empty, non-numeric or out-of-range coordinates; source and mouth in the same place."""
    out = []
    for c in catalog:
        for end in ("source", "mouth"):
            p = c.get(end)
            if not p or not all(isinstance(p.get(k), (int, float)) and math.isfinite(p[k]) for k in ("lon", "lat")):
                out.append(f"{c['id']}: {end} has no coordinates")
                continue
            if not (LON[0] <= p["lon"] <= LON[1] and LAT[0] <= p["lat"] <= LAT[1]):
                out.append(f"{c['id']}: {end} {p['lon']},{p['lat']} outside the area")
        s, m = c.get("source"), c.get("mouth")
        if s and m and (s.get("lon"), s.get("lat")) == (m.get("lon"), m.get("lat")):
            out.append(f"{c['id']}: source and mouth are the same point")
    return out


def cycles_and_hierarchy(catalog, links):
    """Cycles in the links, and levels that do not follow them: a main river is level 0, a tributary one more than
    the river it joins."""
    out = []
    by_from = {l["from"]: l for l in links if l["status"] in USABLE}
    level = {c["id"]: c["level"] for c in catalog}
    for start in by_from:
        seen, k = [], start
        while k in by_from and not by_from[k].get("terminal"):
            if k in seen:
                out.append("cycle: " + " → ".join(seen[seen.index(k):] + [k]))
                break
            seen.append(k)
            k = by_from[k]["to"]
    for c in catalog:
        l = by_from.get(c["id"])
        if l is None:
            if c["level"] is not None:
                out.append(f"{c['id']}: has a level without a usable link")
            continue
        if l.get("terminal"):
            if c["level"] != 0:
                out.append(f"{c['id']}: reaches the sea itself but level is {c['level']}")
        elif level.get(l["to"]) is not None and c["level"] != level[l["to"]] + 1:
            out.append(f"{c['id']}: level {c['level']}, receiver {l['to']} level {level[l['to']]}")
    return out


def source_mouth_order(catalog, links):
    """The source must be higher than the mouth, and a tributary's mouth no lower than its receiver's mouth
    (heights from SRTM where both are known; a few metres of DEM noise allowed)."""
    out = []
    by_id = {c["id"]: c for c in catalog}
    for c in catalog:
        s, m = c["source"].get("elev_m"), c["mouth"].get("elev_m")
        if s is not None and m is not None and s <= m:
            out.append(f"{c['id']}: source {s} m not above mouth {m} m")
        r = by_id.get(c.get("receiver"))
        if c["mouth"].get("status") == "abroad":
            continue  # its last known point is at the border, not at the confluence
        if r and m is not None and r["mouth"].get("elev_m") is not None and m + 10 < r["mouth"]["elev_m"]:
            out.append(f"{c['id']}: mouth {m} m below its receiver's mouth {r['mouth']['elev_m']} m")
    return out


def basin_membership(catalog, links):
    """A tributary is in its receiver's basin; a main river ends in a known sea; the basin from the links agrees
    with HydroRIVERS where both are known."""
    out = []
    by_id = {c["id"]: c for c in catalog}
    for l in links:
        if l["status"] not in USABLE:
            continue
        c = by_id.get(l["from"])
        if c is None:
            continue
        if l.get("terminal"):
            if l["to"] not in BASINS:
                out.append(f"{c['id']}: ends in an unknown basin")
        else:
            r = by_id.get(l["to"])
            if r and c["basin"] != r["basin"]:
                out.append(f"{c['id']}: basin {c['basin']}, its receiver {r['id']} {r['basin']}")
        if c["basin"] and c.get("hydro_basin") and c["basin"] != c["hydro_basin"]:
            out.append(f"{c['id']}: basin {c['basin']} by links, {c['hydro_basin']} by HydroRIVERS")
    return out


def game_rivers(catalog, links):
    """The rivers fit for the game: confirmed or partly confirmed, with a usable link, and the whole way down to
    the sea made of such rivers."""
    by_id = {c["id"]: c for c in catalog}
    by_from = {l["from"]: l for l in links}
    ok = {}

    def fit(rid, depth=0):
        if rid in ok:
            return ok[rid]
        c, l = by_id.get(rid), by_from.get(rid)
        good = (depth < 50 and c is not None and c["status"] in USABLE and l is not None and l["status"] in USABLE
                and c["basin"] in BASINS)
        if good and not l.get("terminal"):
            good = fit(l["to"], depth + 1)
        ok[rid] = good
        return good

    return [c for c in catalog if fit(c["id"])]


def run_all(catalog, links):
    game = game_rivers(catalog, links)
    game_ids = {c["id"] for c in game}
    game_links = [l for l in links if l["from"] in game_ids]
    return dict(
        all=dict(broken_links=broken_links(catalog, links), bad_coordinates=bad_coordinates(catalog),
                 cycles_and_hierarchy=cycles_and_hierarchy(catalog, links),
                 source_mouth_order=source_mouth_order(catalog, links),
                 basin_membership=basin_membership(catalog, links)),
        game=dict(rivers=len(game), broken_links=broken_links(game, game_links),
                  bad_coordinates=bad_coordinates(game),
                  cycles_and_hierarchy=cycles_and_hierarchy(game, game_links),
                  source_mouth_order=source_mouth_order(game, game_links),
                  basin_membership=basin_membership(game, game_links)))
