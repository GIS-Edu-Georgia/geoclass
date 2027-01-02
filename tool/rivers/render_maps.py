#!/usr/bin/env python3
"""Pictures of the river catalogue for the stage 1 report (tool/rivers/out/maps/*.png):

    python3 tool/rivers/render_maps.py

Background: shaded relief from the local SRTM tiles, about 1 km a pixel. Lines: the ERM geometry of the catalogue
(rivers.geojson), coloured by basin, drawn by status. Georgia's border from assets/ge_border.json.
"""
import json
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402
from matplotlib import font_manager  # noqa: E402
from osgeo import gdal  # noqa: E402

gdal.UseExceptions()
HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
OUT = HERE / "out"
HGT = Path("/home/k/Desktop/QGIS/Raster/hgt")
for f in ("NotoSansGeorgian-Regular.ttf", "NotoSansGeorgian-Bold.ttf"):
    font_manager.fontManager.addfont(str(REPO / "assets" / "fonts" / f))
plt.rcParams["font.family"] = ["Noto Sans Georgian", "DejaVu Sans"]  # the Georgian font has no digits

BASIN = {"black_sea": "#1565c0", "caspian": "#b8560f", None: "#7a7a7a"}
STYLE = {"confirmed": "-", "partial": "--", "needs_check": ":", "unusable": ":"}


def relief(bounds, res):
    w, s, e, n = bounds
    vrt = gdal.BuildVRT("/vsimem/r.vrt", sorted(str(p) for p in HGT.glob("*.hgt")), srcNodata=-32768,
                        VRTNodata=-32768)
    ds = gdal.Warp("/vsimem/r.tif", vrt, outputBounds=(w, s, e, n), xRes=res, yRes=res, resampleAlg="average",
                   dstNodata=-32768)
    z = ds.GetRasterBand(1).ReadAsArray().astype(float)
    lon = w + (np.arange(z.shape[1]) + 0.5) * res
    missing = z <= -500
    sea = (missing | (z == 0)) & (lon < 41.9)  # west of there no height, or height 0, is the Black Sea
    z[missing] = 0
    dx = res * 111320 * np.cos(np.radians((s + n) / 2))
    gy, gx = np.gradient(z, res * 110570, dx)
    slope = np.arctan(np.hypot(gx, gy) * 2)
    aspect = np.arctan2(-gx, gy)
    az, alt = np.radians(315), np.radians(45)
    shade = np.sin(alt) * np.cos(slope) + np.cos(alt) * np.sin(slope) * np.cos(az - aspect)
    rgb = np.dstack([0.55 + 0.45 * shade] * 3)
    rgb[missing] = 1  # no height tile
    rgb[sea] = (0.85, 0.92, 0.98)
    return np.clip(rgb, 0, 1)


def draw(name, bounds, title, rivers, label=lambda c: False, res=0.01, size=(12, 7)):
    fig, ax = plt.subplots(figsize=size, dpi=110)
    w, s, e, n = bounds
    ax.imshow(relief(bounds, res), extent=(w, e, s, n), origin="upper", zorder=0)
    for line in json.loads((REPO / "assets" / "ge_border.json").read_text())["lines"]:
        a = np.array(line)
        ax.plot(a[:, 0], a[:, 1], color="#222", lw=1, zorder=1)
    for f in rivers["features"]:
        p = f["properties"]
        lw = {0: 2.4, 1: 1.5, 2: 1.0}.get(p["level"], 0.8)
        colour = BASIN[p["basin"]] if p["status"] in ("confirmed", "partial") else "#d32f2f"
        if p["status"] == "unusable":
            colour = "#9e9e9e"
        a = np.array(f["geometry"]["coordinates"])
        ax.plot(a[:, 0], a[:, 1], STYLE[p["status"]], color=colour, lw=lw, zorder=2)
        if label(p) and p["name_ka"]:
            seen = a[(a[:, 0] > w) & (a[:, 0] < e) & (a[:, 1] > s) & (a[:, 1] < n)]
            if len(seen):
                x, y = seen[len(seen) // 2]
                ax.text(x, y, p["name_ka"], fontsize=7, color="#0d2a4a", zorder=3, clip_on=True,
                        bbox=dict(boxstyle="round,pad=0.1", fc="white", ec="none", alpha=0.6))
    ax.set_xlim(w, e)
    ax.set_ylim(s, n)
    ax.set_aspect(1 / np.cos(np.radians((s + n) / 2)))
    ax.set_title(title, fontsize=11)
    handles = [plt.Line2D([], [], color=BASIN["black_sea"], lw=2, label="შავი ზღვის აუზი"),
               plt.Line2D([], [], color=BASIN["caspian"], lw=2, label="კასპიის ზღვის აუზი"),
               plt.Line2D([], [], color="#555", ls="-", label="დადასტურებული"),
               plt.Line2D([], [], color="#555", ls="--", label="ნაწილობრივ დადასტურებული"),
               plt.Line2D([], [], color="#d32f2f", ls=":", label="გადასამოწმებელი"),
               plt.Line2D([], [], color="#9e9e9e", ls=":", label="უვარგისი")]
    ax.legend(handles=handles, loc="lower left", fontsize=7, framealpha=0.85)
    ax.text(0.995, 0.005, "მდინარეები © EuroGeographics (ERM 2026; NAPR); რელიეფი SRTM; შემოწმება OSM და HydroRIVERS",
            transform=ax.transAxes, ha="right", va="bottom", fontsize=6, color="#333")
    fig.tight_layout()
    (OUT / "maps").mkdir(parents=True, exist_ok=True)
    fig.savefig(OUT / "maps" / f"{name}.png")
    plt.close(fig)


def main():
    rivers = json.loads((OUT / "rivers.geojson").read_text())
    catalog = json.loads((OUT / "catalog.json").read_text())["rivers"]
    big = {c["id"] for c in catalog if c["length_km"] > 75}
    everything = lambda p: True  # noqa: E731
    long = lambda p: p["length_km"] >= 25  # noqa: E731
    draw("overview", (39.9, 40.95, 46.9, 43.65), "საქართველოს მდინარეები: კატალოგი და სტატუსი", rivers,
         label=lambda p: p["id"] in big)
    draw("mtkvari", (42.6, 40.95, 46.8, 42.9), "მტკვრის სისტემა (კასპიის აუზი)",
         dict(features=[f for f in rivers["features"] if f["properties"]["basin"] in ("caspian", None)]),
         label=lambda p: p["length_km"] >= 45, res=0.006)
    draw("rioni_enguri", (40.3, 41.75, 44.0, 43.4), "რიონის, ენგურისა და შავი ზღვის სხვა სისტემები",
         dict(features=[f for f in rivers["features"] if f["properties"]["basin"] in ("black_sea", None)]),
         label=lambda p: p["length_km"] >= 45, res=0.006)
    draw("case_tbilisi", (44.6, 41.55, 45.2, 41.85), "მტკვარი თბილისთან", rivers, label=everything, res=0.002,
         size=(9, 6))
    draw("case_iori_alazani", (45.4, 40.9, 46.8, 41.7), "იორი და ალაზანი საზღვართან", rivers, label=long,
         res=0.004, size=(10, 6.5))
    draw("case_kvirila", (42.45, 42.05, 42.9, 42.3), "ყვირილა და რიონი", rivers, label=everything, res=0.002,
         size=(9, 6))
    draw("case_north", (44.1, 42.25, 46.0, 42.85), "თერგი და ჩრდილოეთით მიმავალი მდინარეები", rivers, label=long,
         res=0.003, size=(12, 5.5))
    draw("case_tskhenistskali", (42.05, 42.05, 42.6, 42.35), "ცხენისწყალი რიონს უერთდება", rivers,
         label=long, res=0.002, size=(10, 6))


if __name__ == "__main__":
    import sys

    sys.path.insert(0, str(HERE))
    main()
