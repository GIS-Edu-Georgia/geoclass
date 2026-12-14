#!/usr/bin/env python3
"""The two maps and the globe of the Lisbon example deck, in Georgian and English.

  maps.py <inputs> <out>

<inputs> holds ne/ne_50m_admin_0_countries.shp (Natural Earth, public domain) and dem/d.tif (Copernicus DEM
GLO-30, tile N38 W010). Needs GDAL, numpy, pyproj and matplotlib.
"""
import sys
from pathlib import Path

import matplotlib
matplotlib.use('Agg')
import matplotlib.font_manager as fm
import matplotlib.patheffects as pe
import matplotlib.pyplot as plt
import numpy as np
from matplotlib.colors import LinearSegmentedColormap, LightSource
from matplotlib.patches import PathPatch
from matplotlib.path import Path as MPath
from osgeo import gdal, ogr, osr
from pyproj import Geod, Transformer

gdal.UseExceptions()
here = Path(__file__).resolve().parent
# The app's own font files: a system copy of the same font may have no Latin letters.
FONT = {w: here.parent.parent / f'assets/fonts/NotoSansGeorgian-{f}.ttf' for w, f in (('normal', 'Regular'), ('bold', 'Bold'))}

TEAL, DARK, CORAL, LAND, SEA = '#00796B', '#0B3B36', '#E4572E', '#F6F4EC', '#CFE6E8'
TBILISI, LISBON = (44.79, 41.72), (-9.15, 38.725)
T = {
    'ka': dict(portugal='პორტუგალია', georgia='საქართველო', lisbon='ლისაბონი', tbilisi='თბილისი', atlantic='ატლანტის\nოკეანე',
               med='ხმელთაშუა ზღვა', km='~{} კმ', tagus='მდინარე ტეჟუ', estuary='ესტუარი', sintra='სინტრას\nმთები',
               monsanto='მონსანტუ', roca='კაბუ-და-როკა', bridge='25 აპრილის\nხიდი', height='სიმაღლე, მ', kms='კმ'),
    'en': dict(portugal='PORTUGAL', georgia='GEORGIA', lisbon='Lisbon', tbilisi='Tbilisi', atlantic='Atlantic\nOcean',
               med='Mediterranean Sea', km='~{} km', tagus='River Tagus', estuary='estuary', sintra='Sintra\nhills',
               monsanto='Monsanto', roca='Cabo da Roca', bridge='25 de Abril\nBridge', height='Height, m', kms='km'),
}


def write(ax, x, y, text, size, weight='normal', **kw):
    ax.text(x, y, text, fontproperties=fm.FontProperties(fname=FONT[weight], size=size), **kw)


halo = [pe.withStroke(linewidth=3, foreground='white')]


def patch(geom, **kw):
    v, c = [], []
    for i in range(geom.GetGeometryCount()):
        poly = geom.GetGeometryRef(i)
        rings = [poly] if poly.GetGeometryName() == 'LINEARRING' else [poly.GetGeometryRef(j) for j in range(poly.GetGeometryCount())]
        for r in rings:
            pts = [p[:2] for p in r.GetPoints()]
            v += pts
            c += [MPath.MOVETO] + [MPath.LINETO] * (len(pts) - 2) + [MPath.CLOSEPOLY]
    return PathPatch(MPath(v, c), **kw) if v else None


def europe(src, out, lang):
    t = T[lang]
    proj = '+proj=laea +lat_0=44 +lon_0=17 +datum=WGS84 +units=m'
    to = Transformer.from_crs('EPSG:4326', proj, always_xy=True)
    wgs, srs = osr.SpatialReference(), osr.SpatialReference()
    wgs.ImportFromEPSG(4326)
    srs.ImportFromProj4(proj)
    for s in (wgs, srs):
        s.SetAxisMappingStrategy(osr.OAMS_TRADITIONAL_GIS_ORDER)
    ct = osr.CoordinateTransformation(wgs, srs)
    clip = ogr.CreateGeometryFromWkt('POLYGON((-40 15,75 15,75 73,-40 73,-40 15))')
    ds = ogr.Open(str(src / 'ne/ne_50m_admin_0_countries.shp'))
    shapes = {f.GetField('ADM0_A3'): f.GetGeometryRef().Clone() for f in ds.GetLayer()}
    # Natural Earth draws Crimea by control on the ground; here it is with Ukraine, as in international law.
    box = ogr.CreateGeometryFromWkt('POLYGON((32.3 44.2,36.68 44.2,36.68 45.6,35.5 46.25,33.4 46.25,32.3 45.9,32.3 44.2))')
    crimea = shapes['RUS'].Intersection(box)
    shapes['RUS'] = shapes['RUS'].Difference(box)
    shapes['UKR'] = shapes['UKR'].Union(crimea.Buffer(0.02)).Buffer(0)
    fig, ax = plt.subplots(figsize=(8, 5.2), dpi=220)
    ax.set_facecolor(SEA)
    for lon in range(-40, 80, 10):
        ax.plot(*to.transform(np.full(80, lon), np.linspace(20, 72, 80)), color='white', lw=.6, zorder=1)
    for lat in range(20, 75, 10):
        ax.plot(*to.transform(np.linspace(-40, 75, 120), np.full(120, lat)), color='white', lw=.6, zorder=1)
    for code, g in shapes.items():
        g = g.Intersection(clip)
        if g is None or g.IsEmpty():
            continue
        g.Segmentize(1.0)
        g.Transform(ct)
        p = patch(g, facecolor=TEAL if code == 'PRT' else '#8CCBBF' if code == 'GEO' else LAND, edgecolor='#B9B5A6', lw=.45, zorder=2)
        if p:
            ax.add_patch(p)
    geod = Geod(ellps='WGS84')
    km = geod.inv(*TBILISI, *LISBON)[2] / 1000
    line = [TBILISI] + geod.npts(*TBILISI, *LISBON, 80) + [LISBON]
    ax.plot(*to.transform(*zip(*line)), color=CORAL, lw=2.2, ls=(0, (5, 3)), zorder=4)
    for name, at in ((t['tbilisi'], TBILISI), (t['lisbon'], LISBON)):
        x, y = to.transform(*at)
        ax.plot(x, y, 'o', ms=10, color=CORAL, mec='white', mew=2, zorder=6)
        write(ax, x, y - 215e3, name, 14, 'bold', ha='center', va='center', color=DARK, path_effects=halo, zorder=7)
    mx, my = to.transform(*line[40])
    write(ax, mx, my + 120e3, t['km'].format(f'{round(km / 10) * 10:,}'.replace(',', ' ' if lang == 'ka' else ',')), 14, 'bold', ha='center', color=CORAL, path_effects=halo, zorder=7)
    write(ax, *to.transform(-15, 46), t['atlantic'], 11, ha='center', color='#4B8790', zorder=3)
    write(ax, *to.transform(18.5, 34.8), t['med'], 9, ha='center', color='#4B8790', zorder=3)
    x, y = to.transform(-7.9, 41.9)
    write(ax, x, y + 160e3, t['portugal'], 9.5, 'bold', ha='center', color=TEAL, path_effects=halo, zorder=7)
    x, y = to.transform(43.5, 43.1)
    write(ax, x, y + 80e3, t['georgia'], 9.5, 'bold', ha='center', color=TEAL, path_effects=halo, zorder=7)
    ax.set_xlim(-2850e3, 2850e3)
    ax.set_ylim(-1650e3, 1860e3)
    ax.set_aspect('equal')
    ax.axis('off')
    fig.patch.set_facecolor(SEA)
    fig.savefig(out / f'europe_{lang}.png', bbox_inches='tight', pad_inches=0)
    plt.close(fig)
    return km


def relief(src, out, lang):
    t = T[lang]
    w, e, s, n = -9.56, -9.0, 38.575, 38.868  # the DEM tile ends at 9° W
    ds = gdal.Warp('', str(src / 'dem/d.tif'), format='MEM', outputBounds=(w, s, e, n), xRes=.0004, yRes=.0004 * .78, resampleAlg='bilinear')
    z = ds.ReadAsArray().astype(float)
    water = z <= 0.6
    from scipy import ndimage
    lab, k = ndimage.label(water)
    size = ndimage.sum(water, lab, range(1, k + 1))
    water = np.isin(lab, 1 + np.flatnonzero(size > 3000))
    cmap = LinearSegmentedColormap.from_list('h', ['#E4EBD6', '#C8DBB1', '#EAD9A6', '#CDA36C', '#9C6B45'])
    rgb = LightSource(315, 45).shade(np.clip(z, 0, 450), cmap=cmap, vert_exag=3.2, dx=35, dy=35, blend_mode='soft', vmin=0, vmax=450)
    rgb[water] = matplotlib.colors.to_rgba('#A9D3D9')
    fig, ax = plt.subplots(figsize=(8, 5.35), dpi=220)
    ax.imshow(rgb, extent=(w, e, s, n), aspect=1 / np.cos(np.radians(38.72)), interpolation='bilinear')

    def label(x, y, text, size=12, color=DARK, dot=False, **kw):
        if dot:
            ax.plot(x, y, 'o', ms=8, color=CORAL, mec='white', mew=1.6, zorder=5)
        write(ax, x, y + (.009 if dot else 0), text, size, kw.get('weight', 'bold'), ha=kw.get('ha', 'center'),
              va='bottom' if dot else 'center', color=color, path_effects=halo, zorder=6, linespacing=1.1)
    label(-9.139, 38.712, t['lisbon'], 14, dot=True, ha='right')
    label(-9.2, 38.745, t['monsanto'], 10, weight='normal', ha='right')
    label(-9.395, 38.826, t['sintra'], 11)
    ax.plot(-9.5006, 38.7808, 'o', ms=8, color=CORAL, mec='white', mew=1.6, zorder=5)
    label(-9.552, 38.765, t['roca'], 10, ha='left')
    label(-9.172, 38.665, t['bridge'], 10, weight='normal')
    ax.plot([-9.1795, -9.1745], [38.6975, 38.6815], color=CORAL, lw=2.5, zorder=5)
    label(-9.052, 38.745, t['tagus'].replace(' ', '\n') + '\n(' + t['estuary'] + ')', 10, color='#1F6470')
    label(-9.42, 38.64, t['atlantic'], 13, color='#1F6470')
    km = 10 / (111.32 * np.cos(np.radians(38.6)))
    ax.plot([-9.53, -9.53 + km], [38.594] * 2, color=DARK, lw=3, solid_capstyle='butt')
    write(ax, -9.53 + km / 2, 38.598, '10 ' + t['kms'], 10, ha='center', va='bottom', color=DARK, path_effects=halo)
    ax.set_xlim(w, e)
    ax.set_ylim(s, n)
    ax.axis('off')
    fig.savefig(out / f'relief_{lang}.png', bbox_inches='tight', pad_inches=0)
    plt.close(fig)
    # The city's highest ground, for checking the text: roughly the municipality, Monsanto.
    r, c = lambda y: int((n - y) / (.0004 * .78)), lambda x: int((x - w) / .0004)
    return z[r(38.745):r(38.715), c(-9.215):c(-9.17)].max(), z.max()


def globe(src, out):
    """The globe with its grid behind the dark slides."""
    proj = '+proj=ortho +lat_0=38 +lon_0=15 +a=1 +b=1 +units=m'
    to = Transformer.from_crs('+proj=longlat +a=1 +b=1', proj, always_xy=True)
    fig, ax = plt.subplots(figsize=(6, 6), dpi=200)
    ax.add_patch(plt.Circle((0, 0), 1, facecolor='#0F4A44', edgecolor='#3C8C81', lw=1.2))

    def line(lon, lat, **kw):
        x, y = to.transform(lon, lat)
        x, y = np.where(np.isfinite(x), x, np.nan), np.where(np.isfinite(y), y, np.nan)
        ax.plot(x, y, solid_capstyle='round', **kw)
    ds = ogr.Open(str(src / 'ne/ne_50m_admin_0_countries.shp'))
    for f in ds.GetLayer():
        g = f.GetGeometryRef()
        for i in range(g.GetGeometryCount()):
            p = g.GetGeometryRef(i)
            r = p if p.GetGeometryName() == 'LINEARRING' else p.GetGeometryRef(0)
            q = np.array([a[:2] for a in r.GetPoints()])
            x, y = to.transform(q[:, 0], q[:, 1])
            ok = np.isfinite(x) & np.isfinite(y)
            if ok.sum() > 8:
                ax.fill(x[ok], y[ok], color='#1D6B61', lw=0)
    for lon in range(-180, 180, 15):
        line(np.full(181, lon), np.linspace(-90, 90, 181), color='#8CCBBF', lw=.7, alpha=.55)
    for lat in range(-75, 90, 15):
        line(np.linspace(-180, 180, 361), np.full(361, lat), color='#8CCBBF', lw=.7, alpha=.55)
    ax.set_xlim(-1.01, 1.01)
    ax.set_ylim(-1.01, 1.01)
    ax.set_aspect('equal')
    ax.axis('off')
    fig.savefig(out / 'globe.png', transparent=True, bbox_inches='tight', pad_inches=0)


src, out = Path(sys.argv[1]), Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
globe(src, out)
for lang in T:
    print(lang, 'distance km', europe(src, out, lang), 'Monsanto, area max m', relief(src, out, lang))
