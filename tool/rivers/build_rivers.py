#!/usr/bin/env python3
"""Stage 1 of the river-system game: a checked catalogue of Georgia's rivers, built locally.

    python3 tool/rivers/build_rivers.py

Sources, all local and only read:
  ERM    EuroRegionalMap 2026 (EuroGeographics; Georgia: NAPR), WatrcrsL: the main source. Names, lines, and a
         network whose segments share end points and run downstream.
  OSM    Geofabrik's Georgia extract, waterways: an independent check of every link.
  HYDRO  HydroRIVERS v1.0 (WWF), cut to the Caucasus: a second check, and the only network beyond the border.
         None of its geometry is written out (its licence forbids passing the data on by itself).
  SRTM   1" tiles, for heights.
  decisions.json  disputed links the owner has settled.
  abroad.json  what published sources say about the rivers that leave Georgia.

A link is what the ERM network shows at the river's end. OSM and HYDRO are then followed downstream from the same
river, without looking at names, and either reach the same river (agree), another one (disagree) or cannot say
(silent). Disagreement goes to problems.json and the river is not fit for the game until someone decides.
Writes tool/rivers/out/. Needs GDAL's Python bindings, NumPy and SciPy.
"""
import argparse
import csv
import json
import math
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
from osgeo import gdal, ogr, osr
from scipy.spatial import cKDTree

import checks

gdal.UseExceptions()
ogr.UseExceptions()
osr.UseExceptions()

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
OUT = HERE / "out"
QGIS = Path("/home/k/Desktop/QGIS")
ERM = QGIS / "EURO/FullEurope/data/FullEurope/FullEurope.gpkg"
OSM = QGIS / "OSMgeorgia-261013/georgia.gpkg"
HGT = QGIS / "Raster/hgt"
HYDRO = REPO.parent / "geoclass-sources/rivers/hydrorivers/caucasus.gpkg"

OSM_M = 250  # an OSM point this close to an ERM line is taken to be on that river
HYDRO_M = 1000  # the same for HydroRIVERS, whose cells are about 500 m
STAY_M = 400  # an OSM walk must follow another river this far to count as having joined it
COAST_M = 1500  # an end this close to the coast is a mouth in the sea
BORDER_M = 500  # an end this close to the land border leaves Georgia (or comes in)
SOURCE_M = 1000  # ERM and OSM starts this close confirm each other

WGS = osr.SpatialReference()
WGS.ImportFromEPSG(4326)
WGS.SetAxisMappingStrategy(osr.OAMS_TRADITIONAL_GIS_ORDER)
UTM = osr.SpatialReference()
UTM.ImportFromEPSG(32638)
UTM.SetAxisMappingStrategy(osr.OAMS_TRADITIONAL_GIS_ORDER)
TO_UTM = osr.CoordinateTransformation(WGS, UTM)


def utm(lonlat):
    pts = TO_UTM.TransformPoints([(float(p[0]), float(p[1])) for p in lonlat])
    return np.array([p[:2] for p in pts], dtype=float).reshape(-1, 2)


def key(p):
    return (round(p[0], 6), round(p[1], 6))


def densify(xy, step):
    out = [xy[0]]
    for a, b in zip(xy[:-1], xy[1:]):
        n = max(1, math.ceil(np.hypot(*(b - a)) / step))
        out += [a + (b - a) * i / n for i in range(1, n + 1)]
    return np.array(out)


def length(xy):
    return float(np.hypot(*np.diff(xy, axis=0).T).sum()) if len(xy) > 1 else 0.0


def dist(a, b):
    return float(np.hypot(a[0] - b[0], a[1] - b[1]))


def parts(geom):
    if geom.GetGeometryCount():
        for i in range(geom.GetGeometryCount()):
            yield [p[:2] for p in geom.GetGeometryRef(i).GetPoints()]
    else:
        yield [p[:2] for p in geom.GetPoints()]


class Heights:
    def __init__(self):
        tiles = sorted(str(p) for p in HGT.glob("*.hgt"))
        self.vrt = gdal.BuildVRT("/vsimem/srtm.vrt", tiles, srcNodata=-32768, VRTNodata=-32768)
        self.band, self.gt = self.vrt.GetRasterBand(1), self.vrt.GetGeoTransform()

    def at(self, lon, lat):
        x, y = int((lon - self.gt[0]) / self.gt[1]), int((lat - self.gt[3]) / self.gt[5])
        if not (0 <= x < self.vrt.RasterXSize and 0 <= y < self.vrt.RasterYSize):
            return None
        v = int(self.band.ReadAsArray(x, y, 1, 1)[0, 0])
        return None if v <= -500 else v


# ------------------------------------------------------------------------------------------------------- ERM


def load_erm():
    ds = ogr.Open(str(ERM))
    layer = ds.GetLayerByName("WatrcrsL")
    layer.SetSpatialFilterRect(39.5, 40.5, 47.5, 44.0)
    segs = []
    for f in layer:
        if "GE" not in f["ICC"]:
            continue
        for pts in parts(f.GetGeometryRef()):
            name = None if f["NAMN1"] in ("UNK", "", None) else f["NAMN1"]
            segs.append(dict(name=name, en=None if f["NAMA1"] == "UNK" else f["NAMA1"], hid=f["HydroID"],
                             natural=f["HOC"] != 4, seasonal=f["HYP"] != 1, pts=pts, xy=utm(pts),
                             a=key(pts[0]), b=key(pts[-1])))
    coast = []
    layer = ds.GetLayerByName("CoastL")
    layer.SetSpatialFilterRect(39.0, 40.5, 42.5, 44.0)
    for f in layer:
        for pts in parts(f.GetGeometryRef()):
            pts = [p for p in pts if 39 < p[0] < 42.5 and 40.5 < p[1] < 44]
            if len(pts) > 1:
                coast.append(densify(utm(pts), 200))
    lakes = []
    layer = ds.GetLayerByName("LakeresA")
    layer.SetSpatialFilterRect(39.5, 40.5, 47.5, 44.0)
    for f in layer:
        lakes.append(dict(name=None if f["NAMN1"] == "UNK" else f["NAMN1"], poly=f.GetGeometryRef().Clone()))
    return segs, cKDTree(np.vstack(coast)), lakes


def make_rivers(segs):
    """A river is a named natural watercourse: the segments of one HydroID, joined with other ids of the same name
    that meet them end to end. Its main stem is the longest way down through them."""
    ids = defaultdict(list)
    for i, s in enumerate(segs):
        if s["name"] and s["natural"]:
            ids[(s["name"], s["hid"])].append(i)
    group = {k: k for k in ids}

    def find(k):
        while group[k] != k:
            k = group[k]
        return k

    at = defaultdict(set)
    for k, members in ids.items():
        for i in members:
            for n in (segs[i]["a"], segs[i]["b"]):
                at[(k[0], n)].add(k)
    for ks in at.values():
        ks = sorted(ks)
        for other in ks[1:]:
            group[find(other)] = find(ks[0])
    merged = defaultdict(list)
    for k, members in ids.items():
        merged[find(k)] += members
    rivers = {}
    for (name, hid), members in merged.items():
        out = defaultdict(list)
        for i in members:
            out[segs[i]["a"]].append(i)
        best = {}

        def down(n, busy=()):  # longest way down from a node: (metres, segments)
            if n in best:
                return best[n]
            top = (0.0, ())
            for i in out.get(n, ()):
                if segs[i]["b"] in busy:
                    continue
                m, rest = down(segs[i]["b"], busy + (n,))
                if length(segs[i]["xy"]) + m > top[0]:
                    top = (length(segs[i]["xy"]) + m, (i,) + rest)
            best[n] = top
            return top

        km, stem = max((down(n) for n in list(out)), key=lambda t: t[0])
        lonlat = [segs[stem[0]]["pts"][0]]
        for i in stem:
            lonlat += segs[i]["pts"][1:]
        rivers[hid] = dict(id=hid, name=name, en=segs[stem[0]]["en"], members=members, stem=stem, lonlat=lonlat,
                           xy=utm(lonlat), km=km / 1000, seasonal=all(segs[i]["seasonal"] for i in members),
                           start=segs[stem[0]]["a"], end=segs[stem[-1]]["b"],
                           ids=sorted({segs[i]["hid"] for i in members}))
    return rivers


def erm_links(segs, rivers, coast, lakes, border):
    """What the ERM network shows at the end of each river's main stem."""
    owner = {i: r["id"] for r in rivers.values() for i in r["members"]}
    out = defaultdict(list)
    for i, s in enumerate(segs):
        out[s["a"]].append(i)
    links = {}
    for r in rivers.values():
        node, metres, lake, seen = r["end"], 0.0, None, set()
        while True:
            nxt = [i for i in out[node] if owner.get(i) != r["id"] and i not in seen]
            named = [i for i in nxt if i in owner]
            if named:
                to = {owner[i] for i in named}
                # more than one river leaving a node: the one that is already flowing there, else the longest
                best = max(to, key=lambda t: (rivers[t]["start"] != node, rivers[t]["km"]))
                links[r["id"]] = dict(kind="river", to=best, unnamed_m=round(metres), lake=lake, node=node,
                                      headstream=rivers[best]["start"] == node)
                break
            nxt = [i for i in nxt if segs[i]["natural"]] or nxt
            if nxt:
                i = max(nxt, key=lambda k: length(segs[k]["xy"]))
                seen.add(i)
                metres += length(segs[i]["xy"])
                node = segs[i]["b"]
                continue
            xy = utm([node])[0]
            if coast.query(xy)[0] <= COAST_M:
                links[r["id"]] = dict(kind="sea", unnamed_m=round(metres), node=node)
            elif border.query(xy)[0] <= BORDER_M:
                links[r["id"]] = dict(kind="border", unnamed_m=round(metres), node=node)
            else:
                pt = ogr.Geometry(ogr.wkbPoint)
                pt.AddPoint_2D(*node)
                inside = [k for k in lakes if k["poly"].Distance(pt) < 0.001]
                if inside and lake is None:  # out of the lake by the river that starts in it
                    lake = inside[0]["name"] or "ტბა"
                    starts = [i for i, s in enumerate(segs) if i not in seen and owner.get(i) != r["id"]
                              and in_lake(inside[0]["poly"], s["a"]) and not in_lake(inside[0]["poly"], s["b"])]
                    if starts:
                        node = segs[max(starts, key=lambda k: length(segs[k]["xy"]))]["a"]
                        continue
                links[r["id"]] = dict(kind="nowhere", unnamed_m=round(metres), node=node, lake=lake)
            break
    return links


def in_lake(poly, p):
    pt = ogr.Geometry(ogr.wkbPoint)
    pt.AddPoint_2D(*p)
    return poly.Distance(pt) < 0.001


# --------------------------------------------------------------------------------------------- the other networks


class Owners:
    """Which ERM river lies nearest to a point: every river's segments and the unnamed ones, every 50 m."""

    def __init__(self, segs, rivers):
        owner = {i: r["id"] for r in rivers.values() for i in r["members"]}
        pts, who = [], []
        for i, s in enumerate(segs):
            d = densify(s["xy"], 50)
            pts.append(d)
            who += [owner.get(i)] * len(d)
        self.tree, self.who = cKDTree(np.vstack(pts)), who

    def near(self, xy, metres):
        d, i = self.tree.query(xy, distance_upper_bound=metres)
        return [self.who[k] if np.isfinite(m) else "none" for m, k in zip(d, i)]


class OsmNet:
    def __init__(self, owners):
        ds = ogr.Open(str(OSM))
        layer = ds.GetLayerByName("gis_osm_waterways_free")
        self.succ, self.kind = defaultdict(list), {}
        pos, indeg = {}, Counter()
        for f in layer:
            if f["fclass"] not in ("river", "stream"):
                continue
            for pts in parts(f.GetGeometryRef()):
                for a, b in zip(pts[:-1], pts[1:]):
                    ka, kb = (round(a[0], 7), round(a[1], 7)), (round(b[0], 7), round(b[1], 7))
                    pos[ka], pos[kb] = a, b
                    if ka != kb:
                        self.succ[ka].append((kb, f["fclass"] == "river", f["name"]))
                        indeg[kb] += 1
        self.nodes = list(pos)
        self.xy = utm([pos[k] for k in self.nodes])
        self.index = {k: i for i, k in enumerate(self.nodes)}
        self.owner = owners.near(self.xy, OSM_M)
        self.tree = cKDTree(self.xy)
        self.sources = [i for i, k in enumerate(self.nodes) if not indeg[k] and self.succ.get(k)]
        self.names = defaultdict(Counter)
        for k, nxt in self.succ.items():
            o = self.owner[self.index[k]]
            for _, _, name in nxt:
                if o not in (None, "none") and name:
                    self.names[o][name] += 1

    def follow(self, start, me, skip, limit=60000):
        """Down the OSM lines from a node on river `me`: the first other ERM river followed for STAY_M, or where the
        line stops. `skip`: the river's own tributaries, whose lines run beside it near their mouths."""
        k, name, seen = start, None, set()
        run, run_m, total, where = None, 0.0, 0.0, None
        while total < limit:
            seen.add(k)
            nxt = [n for n in self.succ.get(k, ()) if n[0] not in seen]
            if not nxt:
                return dict(end=self.xy[self.index[k]])
            nxt.sort(key=lambda n: (n[2] == name and name is not None, n[1]), reverse=True)
            b, _, name = nxt[0]
            m = dist(self.xy[self.index[k]], self.xy[self.index[b]])
            total += m
            o = self.owner[self.index[b]]
            if o not in (me, None, "none") and o not in skip:
                if o != run:
                    run, run_m, where = o, 0.0, self.xy[self.index[k]]
                run_m += m
                if run_m >= STAY_M:
                    return dict(river=o, at=where)
            elif o == me:
                run, run_m = None, 0.0
            k = b
        return {}


class HydroNet:
    def __init__(self, owners):
        ds = ogr.Open(str(HYDRO))
        self.r = {}
        votes, pts, who = {}, [], []
        for f in ds.GetLayer(0):
            p = [q[:2] for q in f.GetGeometryRef().GetPoints()]
            k = f["HYRIV_ID"]
            self.r[k] = dict(down=f["NEXT_DOWN"], up_km2=f["UPLAND_SKM"], dis=f["DIS_AV_CMS"], a=p[0], b=p[-1])
            if not any(39.5 < q[0] < 47.5 and 40.5 < q[1] < 44 for q in p):
                continue
            d = densify(utm(p), 200)
            pts.append(d)
            who += [k] * len(d)
        flat = np.vstack(pts)
        near = owners.near(flat, HYDRO_M)
        for k, o in zip(who, near):
            votes.setdefault(k, Counter())[o] += 1
        # a reach belongs to the river most of its length runs along
        self.owner = {}
        for k, c in votes.items():
            o, n = c.most_common(1)[0]
            if n >= 0.5 * sum(c.values()):
                self.owner[k] = o
        self.tree, self.who = cKDTree(flat), who
        self.of = defaultdict(list)
        for k, o in self.owner.items():
            self.of[o].append(k)

    def down(self, k):
        path = [k]
        while self.r[path[-1]]["down"] in self.r:
            path.append(self.r[path[-1]]["down"])
        return path

    def meeting(self, k, other):
        """Where the way down from reach k runs into the way down from reach `other`, or None."""
        path = set(self.down(other))
        return next((self.r[q]["a"] for q in self.down(k) if q in path), None)

    def outlet(self, k):
        """The sea at the end of the way down: the Black Sea coast of the extract is west of 42°E, the Caspian
        coast east of 46.5°E."""
        e = self.r[self.down(k)[-1]]
        if e["down"] != 0:
            return None
        return "black_sea" if e["b"][0] < 42 else "caspian" if e["b"][0] > 46.5 else None


def follow_osm(net, r, skip):
    """OSM's verdict on a link: from several nodes on the river, more than half of the walks must say the same."""
    stem = densify(r["xy"], 50)
    n = len(stem)
    said, ends, at = Counter(), [], {}
    for share in (0.35, 0.5, 0.65, 0.8, 0.9):
        d, i = net.tree.query(stem[int(share * (n - 1))], k=8, distance_upper_bound=OSM_M)
        mine = [k for m, k in zip(d, i) if np.isfinite(m) and net.owner[k] == r["id"] and net.succ.get(net.nodes[k])]
        if not mine:
            continue
        w = net.follow(net.nodes[mine[0]], r["id"], skip)
        if "river" in w:
            said[w["river"]] += 1
            at[w["river"]] = w["at"]
        elif "end" in w:
            ends.append(w["end"])
    total = sum(said.values()) + len(ends)
    if not total:
        return dict(says="silent", why="ხაზი ვერ მოიძებნა")
    if said and said.most_common(1)[0][1] * 2 > total:
        c = said.most_common(1)[0][0]
        return dict(says="river", to=c, at=at[c])
    if ends and len(ends) * 2 > total:
        return dict(says="end", at=ends[-1])
    return dict(says="silent", why="სხვადასხვა წერტილიდან სხვადასხვა პასუხი")


def follow_hydro(net, r, skip):
    mine = net.of.get(r["id"])
    if not mine:
        return dict(says="silent", why="HydroRIVERS-ის ბადისთვის პატარაა")
    k = max(mine, key=lambda q: net.r[q]["up_km2"])
    for q in net.down(k)[1:]:
        o = net.owner.get(q)
        if o not in (None, "none", r["id"]) and o not in skip:
            return dict(says="river", to=o, reach=k)
    return dict(says="sea", to=net.outlet(k), reach=k)


# --------------------------------------------------------------------------------------------------------- build


def border_tree():
    lines = json.loads((REPO / "assets/ge_border.json").read_text())["lines"]
    return cKDTree(np.vstack([densify(utm(l), 100) for l in lines]))


def build():
    segs, coast, lakes = load_erm()
    border = border_tree()
    rivers = make_rivers(segs)
    erm = erm_links(segs, rivers, coast, lakes, border)
    owners = Owners(segs, rivers)
    osm, hydro, heights = OsmNet(owners), HydroNet(owners), Heights()
    abroad = json.loads((HERE / "abroad.json").read_text())["rivers"]
    decided = json.loads((HERE / "decisions.json").read_text())["decisions"]
    problems, links, catalog = [], [], []

    def problem(rid, kind, text, **more):
        problems.append(dict(river=rid, name=rivers[rid]["name"], kind=kind, text=text, **more))

    def chain(rid):
        """The rivers below this one in the ERM network."""
        out = []
        while erm[rid]["kind"] == "river" and erm[rid]["to"] not in out:
            rid = erm[rid]["to"]
            out.append(rid)
        return out

    chains = {rid: chain(rid) for rid in rivers}
    above = defaultdict(set)
    for rid, below in chains.items():
        for b in below:
            above[b].add(rid)
    for rid, r in rivers.items():
        e, below = erm[rid], chains[rid]
        o, h = follow_osm(osm, r, above[rid]), follow_hydro(hydro, r, above[rid])
        agree, against, silent = ["erm"], [], {}
        ev = dict(erm=dict(kind=e["kind"], unnamed_m=e["unnamed_m"]))
        if e.get("lake"):
            ev["erm"]["through_lake"] = e["lake"]
        terminal, target, exit_ = False, None, None
        if e["kind"] == "river":
            target = e["to"]
            for src, s in (("osm", o), ("hydrorivers", h)):
                if s["says"] == "river":
                    if s["to"] == target:
                        agree.append(src)
                    elif s["to"] in below:
                        silent[src] = f"მხოლოდ უფრო ქვემოთ, „{rivers[s['to']]['name']}“-თან ერთდება"
                    else:
                        against.append((src, s["to"]))
                elif s["says"] == "sea" and erm[([rid] + below)[-1]]["kind"] == "border":
                    silent[src] = "შესართავი ბადეზე არ ჩანს, საბოლოო ზღვა კი იგივეა"  # basin_membership checks it
                elif s["says"] == "sea":
                    against.append((src, s["to"] or "sea"))
                elif s["says"] == "end":
                    gap = dist(s["at"], utm([e["node"]])[0])
                    silent[src] = f"ხაზი შესართავამდე {round(gap)} მ-ში წყდება"
                else:
                    silent[src] = s["why"]
        elif e["kind"] == "sea":
            terminal, target = True, "black_sea"
            for src, s in (("osm", o), ("hydrorivers", h)):
                if s["says"] == "end" and coast.query(s["at"])[0] <= COAST_M:
                    agree.append(src)
                elif s["says"] == "sea" and s["to"] == "black_sea":
                    agree.append(src)
                elif s["says"] == "river":
                    against.append((src, s["to"]))
                elif s["says"] == "sea":
                    against.append((src, s["to"] or "?"))
                elif s["says"] == "end":
                    silent[src] = f"ხაზი ზღვამდე {round(coast.query(s['at'])[0])} მ-ში წყდება"
                else:
                    silent[src] = s["why"]
        elif e["kind"] == "border":
            known = abroad.get(r["name"])
            sea = hydro.outlet(h["reach"]) if "reach" in h else None
            if sea:
                agree.append("hydrorivers")
            if h["says"] == "river":  # HydroRIVERS joins it, abroad, to another river of the catalogue
                exit_ = h["to"]
            if known:
                agree.append("published")
                if sea and sea != known["basin"]:
                    against.append(("hydrorivers", sea))
                sea = sea or known["basin"]
            if known and known.get("joins"):
                to = [q["id"] for q in rivers.values() if q["name"] == known["joins"]]
                target = max(to, key=lambda q: rivers[q]["km"])
                other = max(hydro.of.get(target, []), key=lambda q: hydro.r[q]["up_km2"], default=None)
                meet = hydro.meeting(h["reach"], other) if "reach" in h and other else None
                if exit_ and exit_ != target:
                    against.append(("hydrorivers", exit_))
                elif meet is None:
                    agree = [s for s in agree if s != "hydrorivers"]
                    silent["hydrorivers"] = f"„{known['joins']}“-თან შეერთება არ ჩანს"
                else:
                    ev["hydro_meets_at"] = [round(v, 2) for v in meet]
            else:
                terminal, target = True, sea or "unknown"
            if exit_:
                ev["hydro_joins_abroad"] = exit_
            ev["abroad"] = dict(text=known["text"], sources=known["sources"]) if known else None
        if e["kind"] == "nowhere":
            problem(rid, "erm_dead_end", "ERM-ში ხაზი არც მდინარეს ებმის, არც ზღვას და არც საზღვარს",
                    lon=e["node"][0], lat=e["node"][1])
        else:
            others = [s for s in agree if s != "erm"]
            decision = next((d for d in decided if d["river"] == r["name"] and r["km"] >= d["min_km"]
                             and target in rivers and rivers[target]["name"] == d["to"]), None)
            if against and decision:
                status = "confirmed"
            elif against:
                status = "conflict"
                for src, to in against:
                    problem(rid, "receiver_conflict", f"ERM: „{label(rivers, target)}“; {src}: „{label(rivers, to)}“",
                            erm=target, source=src, other=to)
            elif target == "unknown":
                status = "unverified"
                problem(rid, "basin_unknown", "საზღვარს კვეთს და საბოლოო ზღვა დაუდგენელია")
            elif e["kind"] == "border" and not known:
                status = "unverified"
                problem(rid, "receiver_abroad", "საზღვარს კვეთს: ზღვა ცნობილია (HydroRIVERS), მაგრამ რომელ მდინარეს "
                                                "უერთდება, ვერ დადასტურდა", basin=target)
            elif e["kind"] == "border":
                # beyond the border ERM says nothing: two other sources are needed
                status = "confirmed" if {"hydrorivers", "published"} <= set(agree) else "partial"
            else:
                status = "confirmed" if others else "partial"
            ev.update(agree=agree, silent=silent, disagree=[dict(source=s, to=t) for s, t in against])
            link = {"from": rid, "to": target, "status": status, "sources": agree, "evidence": ev}
            if against and decision:
                link["decision"] = decision
            if terminal:
                link["terminal"] = True
            if e.get("headstream"):
                link["headstream"] = True
            links.append(link)

        # The two ends.
        s, m = r["lonlat"][0], r["lonlat"][-1]
        s_xy, m_xy = r["xy"][0], r["xy"][-1]
        s_h, m_h = heights.at(*s), heights.at(*m)
        near = [k for k in osm.sources if osm.owner[k] == rid and dist(osm.xy[k], s_xy) <= SOURCE_M]
        s_border = border.query(s_xy)[0] <= BORDER_M
        source = dict(lon=round(s[0], 5), lat=round(s[1], 5), elev_m=s_h,
                      status="border" if s_border else "confirmed" if near else "erm_only")
        gap = dist(o["at"], m_xy) if "at" in o else None
        if e["kind"] == "border":
            mouth_status = "abroad"
        elif "osm" in agree and gap is not None and gap <= 1000:
            mouth_status = "confirmed"
        else:
            mouth_status = "erm_only"
        catalog.append(dict(
            id=rid, name_ka=r["name"], name_en=r["en"], erm_ids=r["ids"], seasonal=r["seasonal"],
            length_km=round(r["km"], 1), source=source,
            mouth=dict(lon=round(m[0], 5), lat=round(m[1], 5), elev_m=m_h, status=mouth_status),
            osm_names=[n for n, _ in osm.names[rid].most_common(3)],
            receiver=None, basin=None, level=None, status=None, hydro_basin=None,
            upland_km2=round(max((hydro.r[k]["up_km2"] for k in hydro.of.get(rid, [])), default=0)) or None,
            notes=[]))
        if s_border and (abroad.get(r["name"]) or {}).get("source"):
            catalog[-1]["source_abroad"] = abroad[r["name"]]["source"]
        if "reach" in h:
            catalog[-1]["hydro_basin"] = hydro.outlet(h["reach"])

    finish(catalog, links, problems, rivers)
    return rivers, catalog, links, problems, segs


def label(rivers, k):
    return rivers[k]["name"] if k in rivers else {"black_sea": "შავი ზღვა", "caspian": "კასპიის ზღვა"}.get(k, str(k))


def finish(catalog, links, problems, rivers):
    by_from = {l["from"]: l for l in links}
    by_id = {c["id"]: c for c in catalog}

    def resolve(rid, seen=()):
        c, l = by_id[rid], by_from.get(rid)
        if c["level"] is not None or l is None or l["status"] not in checks.USABLE or rid in seen:
            return
        if l.get("terminal"):
            c["level"], c["basin"] = 0, l["to"]
            return
        resolve(l["to"], seen + (rid,))
        up = by_id[l["to"]]
        c["basin"], c["level"] = up["basin"], None if up["level"] is None else up["level"] + 1

    for c in catalog:
        l = by_from.get(c["id"])
        if l and not l.get("terminal"):
            c["receiver"] = l["to"]
        resolve(c["id"])
        c["status"] = {None: "unusable", "conflict": "needs_check", "unverified": "needs_check",
                       "partial": "partial"}.get(l and l["status"], "confirmed")
    for c in catalog:
        # fully confirmed only if both ends are too; "abroad" and "border" ends are known not to be in Georgia
        if c["status"] == "confirmed" and "erm_only" in (c["source"]["status"], c["mouth"]["status"]):
            c["status"] = "partial"
            c["notes"].append("კავშირი დადასტურებულია; სათავე ან შესართავი მხოლოდ ERM-ით")
    found = checks.run_all(catalog, links)["all"]
    for name, items in found.items():
        for text in items:
            c = by_id.get(text.split(":")[0].split(" ")[0])
            if c:
                if c["status"] in checks.USABLE:
                    c["status"] = "needs_check"
                c["notes"].append(f"{name}: {text}")
                problems.append(dict(river=c["id"], name=c["name_ka"], kind=f"check_{name}", text=text))
    catalog.sort(key=lambda c: -c["length_km"])


def write(rivers, catalog, links, problems, segs):
    OUT.mkdir(exist_ok=True)
    meta = dict(erm="EuroRegionalMap 2026 © EuroGeographics; Georgia: NAPR", osm="Geofabrik 2026-10-13, ODbL",
                hydrorivers="HydroRIVERS v1.0, © WWF", srtm="SRTM 1 arc-second")

    def put(name, obj):
        (OUT / name).write_text(json.dumps(obj, ensure_ascii=False, indent=1))

    game = checks.game_rivers(catalog, links)
    put("catalog.json", dict(meta=meta, rivers=catalog))
    put("links.json", dict(meta=meta, links=links))
    put("problems.json", dict(meta=meta, problems=problems))
    put("game.json", dict(meta=meta, rivers=[dict(id=c["id"], name_ka=c["name_ka"], name_en=c["name_en"],
                                                  status=c["status"], level=c["level"], basin=c["basin"],
                                                  receiver=c["receiver"], length_km=c["length_km"]) for c in game]))
    by_id = {c["id"]: c for c in catalog}
    words = dict(confirmed="დადასტურებული", partial="ნაწილობრივ დადასტურებული", needs_check="გადასამოწმებელი",
                 unusable="უვარგისი")
    in_game = {c["id"] for c in game}
    by_from = {l["from"]: l for l in links}
    with open(OUT / "rivers.csv", "w", newline="", encoding="utf-8-sig") as f:  # for reading in a spreadsheet
        w = csv.writer(f)
        w.writerow(["მდინარე", "სტატუსი", "თამაშში", "უერთდება", "ზღვა", "დონე", "სიგრძე, კმ", "წყაროები",
                    "სათავე lat", "სათავე lon", "შესართავი lat", "შესართავი lon", "პრობლემა", "ID"])
        for c in catalog:
            l = by_from.get(c["id"], {})
            w.writerow([c["name_ka"], words[c["status"]], "კი" if c["id"] in in_game else "არა",
                        label(rivers, c["receiver"]) if c["receiver"] else "", label(rivers, c["basin"])
                        if c["basin"] else "", c["level"], c["length_km"], "+".join(l.get("sources", [])),
                        c["source"]["lat"], c["source"]["lon"], c["mouth"]["lat"], c["mouth"]["lon"],
                        "; ".join(p["text"] for p in problems if p["river"] == c["id"]), c["id"]])
    feats = [dict(type="Feature", properties=dict(id=r["id"], name_ka=r["name"], status=by_id[r["id"]]["status"],
                                                  basin=by_id[r["id"]]["basin"], level=by_id[r["id"]]["level"],
                                                  length_km=round(r["km"], 1)),
                  geometry=dict(type="LineString", coordinates=[[round(x, 5), round(y, 5)] for x, y in r["lonlat"]]))
             for r in rivers.values()]
    (OUT / "rivers.geojson").write_text(json.dumps(dict(type="FeatureCollection", attribution=meta["erm"],
                                                        features=feats), ensure_ascii=False))
    report = checks.run_all(catalog, links)
    summary = dict(erm_segments=len(segs), rivers=len(catalog), status=Counter(c["status"] for c in catalog),
                   links=len(links), link_status=Counter(l["status"] for l in links),
                   link_sources=Counter("+".join(l["sources"]) for l in links if l["status"] in checks.USABLE),
                   basins=Counter(str(c["basin"]) for c in catalog), levels=Counter(str(c["level"]) for c in catalog),
                   sources=Counter(c["source"]["status"] for c in catalog),
                   mouths=Counter(c["mouth"]["status"] for c in catalog),
                   problems=Counter(p["kind"] for p in problems), game=len(game),
                   game_over_25km=sum(c["length_km"] >= 25 for c in game),
                   game_check_findings=sum(len(v) for k, v in report["game"].items() if k != "rivers"))
    put("summary.json", summary)
    print(json.dumps(summary, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    argparse.ArgumentParser(description=__doc__.split("\n")[0]).parse_args()
    write(*build())
