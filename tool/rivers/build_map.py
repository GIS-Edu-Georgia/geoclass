#!/usr/bin/env python3
"""Stage 2 of the river-system game: the files its map reads, from stage 1's checked catalogue.

    python3 tool/rivers/build_map.py        (after build_rivers.py; needs GRASS; about 2 minutes)

Writes assets/rivers/:
  area.json, dem.u16.gz   heights on a 500 m UTM 38N grid (SRTM), for the 3D model and the colours
  rivers.json.gz          the rivers fit for the game: names, line, receiver, sea, ends and how sure they are;
                          the divide between the Black Sea and the Caspian
  basins.u16.gz           for each 500 m cell, the river its water reaches first (codes below)
and tool/rivers/out/map_report.json: basin areas beside HydroRIVERS' own.

Which way water runs is worked out at 100 m, with every ERM river cut into the ground first, so that the water keeps
to the mapped rivers; the 500 m grid only stores the answer. A river still in dispute is passed over: its water is
followed on to the next river. Rivers keep their mapped lines; none is moved to fit the heights.
"""
import gzip
import hashlib
import json
import math
import subprocess
import tempfile
from pathlib import Path

import numpy as np
from osgeo import gdal, ogr, osr

import build_rivers as br

REPO = br.REPO
OUT = REPO / "assets" / "rivers"
BBOX = [40.0, 41.0, 46.8, 43.7]
CELL, FINE = 500, 100
SCALE, NODATA = 0.1, 65535
# basins.u16: 0 not known, 1 straight to the Black Sea, 2 to the Caspian by no river of the catalogue,
# 3 + i the river at index i of rivers.json, 65535 the sea itself
UNKNOWN, BLACK, CASPIAN, FIRST, SEA = 0, 1, 2, 3, 65535
WEST = 260000  # UTM 38N easting of the easternmost Black Sea shore (Poti, Batumi), rounded up
BURN_M = 60  # how deep the rivers are cut for the flow
SIMPLIFY_M = 120
SRTM = "NASA Shuttle Radar Topography Mission (SRTM) Global 1 arc second, NASA LP DAAC"
ERM = "EuroRegionalMap 2026 © EuroGeographics; Georgia: National Agency of Public Registry (NAPR)"
OFF = [(-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1), (1, 0), (1, 1), (0, 1)]  # GRASS drainage 1..8


def bounds():
    w, s, e, n = BBOX
    p = br.utm([(lon, lat) for lon in (w, e, (w + e) / 2) for lat in (s, n)])
    lo, hi = np.floor(p.min(0) / CELL) * CELL, np.ceil(p.max(0) / CELL) * CELL
    return [float(lo[0]), float(lo[1]), float(hi[0]), float(hi[1])]


def heights(b, cell):
    vrt = gdal.BuildVRT("", sorted(str(p) for p in br.HGT.glob("*.hgt")), srcNodata=-32768, VRTNodata=-32768)
    ds = gdal.Warp("", vrt, format="MEM", dstSRS="EPSG:32638", outputBounds=b, xRes=cell, yRes=cell,
                   resampleAlg="average", srcNodata=-32768, dstNodata=-32768, outputType=gdal.GDT_Float32)
    a = ds.GetRasterBand(1).ReadAsArray()
    x = b[0] + (np.arange(a.shape[1]) + 0.5) * cell
    a[(a <= -500) & (x < WEST)] = 0  # no tiles over the open Black Sea: that is the sea, not a hole
    return np.where(a <= -500, np.nan, np.clip(a, 0, None))


def raster(b, cell, items):
    """items: (utm points, value), later ones over earlier ones."""
    w, h = int((b[2] - b[0]) / cell), int((b[3] - b[1]) / cell)
    ds = gdal.GetDriverByName("MEM").Create("", w, h, 1, gdal.GDT_Int32)
    ds.SetGeoTransform((b[0], cell, 0, b[3], 0, -cell))
    ds.SetProjection(br.UTM.ExportToWkt())
    src = ogr.GetDriverByName("Memory").CreateDataSource("m")
    layer = src.CreateLayer("l", br.UTM)
    layer.CreateField(ogr.FieldDefn("v", ogr.OFTInteger))
    for xy, v in items:
        g = ogr.Geometry(ogr.wkbLineString)
        for x, y in xy:
            g.AddPoint_2D(float(x), float(y))
        f = ogr.Feature(layer.GetLayerDefn())
        f.SetGeometry(g)
        f["v"] = int(v)
        layer.CreateFeature(f)
    gdal.RasterizeLayer(ds, [1], layer, options=["ATTRIBUTE=v", "ALL_TOUCHED=TRUE"])
    return ds.ReadAsArray()


def georgia(b, cell, wider):
    ds = ogr.Open(str(br.QGIS / "EURO/Georgia_ERM/georgia.gpkg"))
    src = ogr.GetDriverByName("Memory").CreateDataSource("g")
    out = src.CreateLayer("l", br.UTM)
    for f in ds.GetLayerByName("PolbndA"):
        g = f.GetGeometryRef().Clone()
        g.AssignSpatialReference(br.WGS)
        g.Transform(br.TO_UTM)
        q = ogr.Feature(out.GetLayerDefn())
        q.SetGeometry(g.Buffer(wider) if wider else g)
        out.CreateFeature(q)
    w, h = int((b[2] - b[0]) / cell), int((b[3] - b[1]) / cell)
    m = gdal.GetDriverByName("MEM").Create("", w, h, 1, gdal.GDT_Byte)
    m.SetGeoTransform((b[0], cell, 0, b[3], 0, -cell))
    m.SetProjection(br.UTM.ExportToWkt())
    gdal.RasterizeLayer(m, [1], out, burn_values=[1])
    return m.ReadAsArray() > 0


def drainage(z, b):
    with tempfile.TemporaryDirectory() as t:
        src = f"{t}/dem.tif"
        ds = gdal.GetDriverByName("GTiff").Create(src, z.shape[1], z.shape[0], 1, gdal.GDT_Float32)
        ds.SetGeoTransform((b[0], FINE, 0, b[3], 0, -FINE))
        ds.SetProjection(br.UTM.ExportToWkt())
        ds.GetRasterBand(1).SetNoDataValue(-9999)
        ds.GetRasterBand(1).WriteArray(np.where(np.isnan(z), -9999, z).astype(np.float32))
        ds = None
        run = f"{t}/run.sh"
        Path(run).write_text(f"r.in.gdal input={src} output=dem\ng.region raster=dem\n"
                             "r.watershed -s elevation=dem drainage=dir memory=4000\n"
                             f"r.out.gdal input=dir output={t}/dir.tif type=Int16 nodata=-32768 --quiet\n")
        subprocess.run(["grass", "-c", src, "-e", f"{t}/loc"], check=True, capture_output=True)
        subprocess.run(["grass", f"{t}/loc/PERMANENT", "--exec", "bash", run], check=True, capture_output=True)
        d = gdal.Open(f"{t}/dir.tif").ReadAsArray().astype(np.int32)
    return np.where((d == 0) | (np.abs(d) > 8), 0, np.abs(d))  # negative: leaves the region that way


def first_reached(direction, stop, sea, lon_south):
    """For every cell, the code of the first stopping cell its water meets (stop > 0), or how it leaves."""
    h, w = direction.shape
    n = h * w
    codes = np.where(stop > 0, stop, 0).ravel().astype(np.int32)
    codes[sea.ravel() & (codes == 0)] = BLACK
    nxt = np.arange(n, dtype=np.int32)
    r, c = np.divmod(np.arange(n, dtype=np.int32), w)
    d = direction.ravel()
    for k, (dr, dc) in enumerate(OFF, 1):
        i = np.nonzero((d == k) & (codes == 0))[0]
        r2, c2 = r[i] + dr, c[i] + dc
        inside = (r2 >= 0) & (r2 < h) & (c2 >= 0) & (c2 < w)
        nxt[i[inside]] = r2[inside] * w + c2[inside]
        # Off the east edge, and off the south edge east of 43.5°E (Mtkvari and Aras), is the Caspian's side.
        gone = (c2 >= w) | ((r2 >= h) & (lon_south[c[i]] >= 43.5))
        codes[i[~inside & gone]] = CASPIAN
    while True:
        far = nxt[nxt]
        if np.array_equal(far, nxt):
            break
        nxt = far
    return codes[nxt].reshape(h, w)


def divide(sea_of, b):
    """The line between Black Sea (1) and Caspian (2) cells, in UTM."""
    h, w = sea_of.shape
    ds = gdal.GetDriverByName("MEM").Create("", w, h, 1, gdal.GDT_Byte)
    ds.SetGeoTransform((b[0], FINE, 0, b[3], 0, -FINE))
    ds.SetProjection(br.UTM.ExportToWkt())
    ds.GetRasterBand(1).WriteArray(sea_of.astype(np.uint8))
    gdal.SieveFilter(ds.GetRasterBand(1), None, ds.GetRasterBand(1), 500, 4)  # specks under 5 km²
    src = ogr.GetDriverByName("Memory").CreateDataSource("p")
    layer = src.CreateLayer("l", br.UTM, ogr.wkbPolygon)
    layer.CreateField(ogr.FieldDefn("v", ogr.OFTInteger))
    gdal.Polygonize(ds.GetRasterBand(1), None, layer, 0)
    side = {1: ogr.Geometry(ogr.wkbMultiPolygon), 2: ogr.Geometry(ogr.wkbMultiPolygon)}
    for f in layer:
        if f["v"] in side:
            side[f["v"]].AddGeometry(f.GetGeometryRef())
    line = side[1].Buffer(0).Boundary().Intersection(side[2].Buffer(0).Boundary())
    pieces = [line.GetGeometryRef(i).GetPoints() for i in range(line.GetGeometryCount())
              if line.GetGeometryRef(i).GetGeometryType() == ogr.wkbLineString]
    return [simplify(p, 150) for p in join([[q[:2] for q in p] for p in pieces]) if br.length(np.array(p)) >= 5000]


def join(pieces):
    """Lines that meet end to end, made one."""
    at = {}
    for p in pieces:
        p = list(p)
        while True:
            for end in (0, -1):
                other = at.get(p[end])
                if other is not None and other is not p:
                    del at[other[0]], at[other[-1]]
                    head = p if end == -1 else p[::-1]
                    tail = other if other[0] == head[-1] else other[::-1]
                    p = head + tail[1:]
                    break
            else:
                break
        if p[0] != p[-1]:
            at[p[0]] = at[p[-1]] = p
    seen, out = set(), []
    for p in at.values():
        if id(p) not in seen:
            seen.add(id(p))
            out.append(p)
    return out


def smooth(xy):
    """One round of corner cutting: takes the stair steps off the 100 m cells."""
    q, r = 0.75 * xy[:-1] + 0.25 * xy[1:], 0.25 * xy[:-1] + 0.75 * xy[1:]
    return np.vstack([xy[:1], np.stack([q, r], 1).reshape(-1, 2), xy[-1:]])


def simplify(xy, metres):
    g = ogr.Geometry(ogr.wkbLineString)
    for x, y in xy:
        g.AddPoint_2D(float(x), float(y))
    return np.array([p[:2] for p in g.Simplify(metres).GetPoints()])


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    read = lambda n: json.loads((br.OUT / n).read_text())  # noqa: E731
    catalog = {c["id"]: c for c in read("catalog.json")["rivers"]}
    game = [catalog[g["id"]] for g in read("game.json")["rivers"]]  # longest first
    lines = {f["properties"]["id"]: br.utm(f["geometry"]["coordinates"]) for f in read("rivers.geojson")["features"]}
    index = {c["id"]: i for i, c in enumerate(game)}
    b = bounds()

    z = heights(b, CELL)
    steps = np.where(np.isnan(z), NODATA, np.round(np.nan_to_num(z) / SCALE)).astype("<u2")
    raw = steps.tobytes()
    (OUT / "dem.u16.gz").write_bytes(gzip.compress(raw, 9, mtime=0))
    (OUT / "area.json").write_text(json.dumps({
        "id": "georgia-rivers", "version": 1, "ka": "საქართველო", "en": "Georgia", "bbox": BBOX,
        "crs": "EPSG:32638", "bounds": b, "cell": CELL, "width": z.shape[1], "height": z.shape[0],
        "grid": {"file": "dem.u16.gz", "type": "uint16le", "order": "rows north to south", "scale": SCALE,
                 "nodata": NODATA, "sha256": hashlib.sha256(raw).hexdigest()},
        "min": round(float(np.nanmin(z)), 1), "max": round(float(np.nanmax(z)), 1),
        "credit": "NASA SRTM", "source": SRTM, "surface": "DSM", "attribution": SRTM}, ensure_ascii=False, indent=1))

    # Water at 100 m.
    fine = heights(b, FINE)
    # Low ground by the coast can lie at or below 0 m: only what is outside the country is sea.
    sea = (fine <= 0) & (b[0] + (np.arange(fine.shape[1]) + 0.5) * FINE < WEST)[None, :] & ~georgia(b, FINE, 0)
    segs, _, _ = br.load_erm()
    cut = raster(b, FINE, [(s["xy"], 1) for s in segs if s["natural"]]) > 0
    ground = np.where(sea, np.nan, fine - BURN_M * cut)
    direction = drainage(ground, b)
    stop = raster(b, FINE, [(lines[c["id"]], FIRST + index[c["id"]]) for c in reversed(game)])
    # Beyond the border, where ERM has no rivers: which sea, by HydroRIVERS.
    ds = ogr.Open(str(br.HYDRO))
    reach = {f["HYRIV_ID"]: (f["NEXT_DOWN"], [p[:2] for p in f.GetGeometryRef().GetPoints()]) for f in ds.GetLayer(0)}
    outlet = {}

    def sea_of_reach(k):
        path = []
        while k in reach and k not in outlet:
            path.append(k)
            if reach[k][0] == 0:
                x = reach[k][1][-1][0]
                outlet[k] = BLACK if x < 42 else CASPIAN if x > 46.5 else UNKNOWN
                path.pop()
                break
            k = reach[k][0]
        for p in path:
            outlet[p] = outlet.get(k, UNKNOWN)
        return outlet.get(path[0] if path else k, UNKNOWN)

    abroad = [(br.utm(p), sea_of_reach(k)) for k, (_, p) in reach.items()
              if any(BBOX[0] < q[0] < BBOX[2] and BBOX[1] < q[1] < BBOX[3] for q in p)]
    beyond = raster(b, FINE, [t for t in abroad if t[1]])
    stop = np.where((stop == 0) & ~georgia(b, FINE, 2000), beyond, stop)
    lon_south = np.interp(np.arange(fine.shape[1]), [0, fine.shape[1] - 1], [BBOX[0], BBOX[2]])
    code = first_reached(direction, stop, sea, lon_south)
    code[np.isnan(fine)] = UNKNOWN

    side = np.array([UNKNOWN, BLACK, CASPIAN] + [BLACK if c["basin"] == "black_sea" else CASPIAN for c in game])
    sea_of = np.where(sea, UNKNOWN, side[code])
    ridge = [smooth(xy) for xy in divide(sea_of, b)]
    step = CELL // FINE
    code[sea] = SEA
    small = code[step // 2::step, step // 2::step].astype("<u2")
    code[sea] = UNKNOWN
    (OUT / "basins.u16.gz").write_bytes(gzip.compress(small.tobytes(), 9, mtime=0))

    def grid(xy):
        return [[round((x - b[0]) / CELL, 2), round((b[3] - y) / CELL, 2)] for x, y in xy]

    rivers = []
    for c in game:
        rivers.append(dict(
            id=c["id"], ka=c["name_ka"].strip(), en=(c["name_en"] or "").strip() or None,
            to=index[c["receiver"]] if c["receiver"] else None, sea=c["basin"], level=c["level"],
            km=c["length_km"], sure=c["status"] == "confirmed", source=c["source"]["status"],
            mouth=c["mouth"]["status"], line=grid(simplify(lines[c["id"]], SIMPLIFY_M))))
    data = dict(version=1, attribution=ERM, checked="OpenStreetMap; HydroRIVERS v1.0", rivers=rivers,
                divide=[grid(xy) for xy in ridge])
    (OUT / "rivers.json.gz").write_bytes(
        gzip.compress(json.dumps(data, ensure_ascii=False, separators=(",", ":")).encode(), 9, mtime=0))

    # Areas beside HydroRIVERS' own, for the rivers whose whole basin is on the grid and in Georgia.
    count = np.bincount(code.ravel(), minlength=FIRST + len(game))[FIRST:].astype(float) * (FINE / 1000) ** 2
    total = count.copy()
    for i in sorted(range(len(game)), key=lambda i: -(game[i]["level"] or 0)):
        if game[i]["receiver"]:
            total[index[game[i]["receiver"]]] += total[i]
    rows = [dict(name=c["name_ka"], km2=round(total[i]), hydrorivers_km2=c["upland_km2"], length_km=c["length_km"])
            for i, c in enumerate(game) if c["upland_km2"]]
    (br.OUT / "map_report.json").write_text(json.dumps(dict(
        rivers=len(rivers), points=sum(len(r["line"]) for r in rivers), divide_km=round(sum(map(br.length, ridge)) / 1000),
        unknown_share=round(float((code[~np.isnan(fine) & ~sea] == 0).mean()), 4), basins=rows), ensure_ascii=False,
        indent=1))
    for r in rows[:28]:
        print(r["name"], r["km2"], r["hydrorivers_km2"])
    print("divide parts", [round(br.length(x) / 1000) for x in ridge])


if __name__ == "__main__":
    main()
