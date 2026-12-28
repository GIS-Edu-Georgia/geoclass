#!/usr/bin/env python3
"""Draws the maps of Georgia's natural zones for "Which zone is it?" (assets/zones_ge). Nothing is downloaded.

    python3 tool/zones/build_georgia_zones.py <dir with SRTM .hgt files> <Ecoregions2017.shp>

There is no open digital map of Georgia's zones, so they are drawn by rules, from heights, slopes and river basins. The
rules follow "Natural Forests of Georgia" (Ilia State University, 2023), chapters 1.4, 1.5 and 5.2, and "Nature of
Georgia" in the Georgian Encyclopedia:

  colchis    the level plain of the west, up to 150 m
  dry        Kvemo Kartli up to 600 m and the Iori plateau with Shiraki and Samgori up to 800 m. Not the plains of
             Shida Kartli and the Alazani: both sources put them in the zone of forest and forest-steppe. The dry part
             of the Alazani basin is taken from RESOLVE Ecoregions 2017 (CC BY 4.0)
  msteppe    the level ground of the southern uplands, 1500-2200 m, and from 1300 m in the basin of the Khrami
  forest     the rest up to 1900 m; subalpine to 2500 m; alpine to 3000 m; nival, with the subnival belt, above

The result is a scheme, not a survey. The outline is assets/ge_units.json (OpenStreetMap, ODbL), heights are SRTM
(public domain), and the land around Georgia is RESOLVE's. No borders of others and no names are drawn.

land_light.webp, land_dark.webp, relief.webp, relief_pale.webp, a see-through picture of every zone and touch.bin are
what build_zone_maps.py and build_relief.py make for the world, in the same shape. The order of COLOURS is that of
lib/zones/georgia.dart. Needs GDAL, numpy, scipy and Pillow.
"""
import glob
import heapq
import json
import os
import struct
import sys
import zlib

import numpy as np
from osgeo import gdal, ogr
from PIL import Image
from scipy import ndimage as nd

gdal.UseExceptions()
gdal.SetConfigOption('GDAL_PAM_ENABLED', 'NO')  # nothing is written beside the sources
HGT, ECO = sys.argv[1:3]
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..')
OUT = os.path.join(ROOT, 'assets', 'zones_ge')
R = 1 / 300  # the grid, in degrees
X0, X1, Y0, Y1 = 39.9, 47.0, 41.0, 43.7
W, H = round((X1 - X0) / R), round((Y1 - Y0) / R)
FLAT = 0.739  # a degree of longitude is this much shorter than one of latitude
WIDTH, HEIGHT = 1600, 828  # of the pictures, as of the world's

COLOURS = {
    'colchis': (20, 185, 165), 'dry': (240, 170, 40), 'forest': (46, 150, 84), 'msteppe': (170, 100, 200),
    'subalpine': (150, 205, 50), 'alpine': (90, 130, 230), 'nival': (70, 190, 235),
}  # fmt: skip


def grid(kind=gdal.GDT_Byte):
    g = gdal.GetDriverByName('MEM').Create('', W, H, 1, kind)
    g.SetGeoTransform((X0, R, 0, Y1, 0, -R))
    return g


def cell(lon, lat):
    return int((Y1 - lat) / R), int((lon - X0) / R)


def heights():
    vrt = gdal.BuildVRT('/vsimem/hgt.vrt', sorted(glob.glob(os.path.join(HGT, '*.hgt'))))
    return gdal.Warp(
        '', vrt, format='MEM', outputBounds=(X0, Y0, X1, Y1), width=W, height=H, resampleAlg='average',
        dstNodata=-9999,
    ).ReadAsArray().astype(float)  # fmt: skip


def country():
    source = ogr.GetDriverByName('Memory').CreateDataSource('')
    layer = source.CreateLayer('')
    with open(os.path.join(ROOT, 'assets', 'ge_units.json'), encoding='utf-8') as f:
        regions = json.load(f)['regions']
    for points in (ring for r in regions for ring in r['rings']):
        ring, area = ogr.Geometry(ogr.wkbLinearRing), ogr.Geometry(ogr.wkbPolygon)
        for p in points:
            ring.AddPoint_2D(*p)
        ring.CloseRings()
        area.AddGeometry(ring)
        f = ogr.Feature(layer.GetLayerDefn())
        f.SetGeometry(area)
        layer.CreateFeature(f)
    g = grid()
    gdal.RasterizeLayer(g, [1], layer, burn_values=[1])
    return g.ReadAsArray() > 0


def ecoregions():
    source = ogr.Open(ECO)
    layer = source.GetLayer()
    layer.SetSpatialFilterRect(X0, Y0, X1, Y1)
    g = grid(gdal.GDT_Int32)
    gdal.RasterizeLayer(g, [1], layer, options=['ATTRIBUTE=ECO_ID'])
    return g.ReadAsArray()


class Rivers:
    """Where the water of every cell goes: the ground is flooded from the edges, lowest first."""

    def __init__(self, z, sea):
        level = np.where(sea, -50, z)
        edge = sea.copy()
        edge[0] = edge[-1] = edge[:, 0] = edge[:, -1] = True
        level, edge = level.ravel().tolist(), edge.ravel()
        self.to, self.order = [-1] * (W * H), []
        seen = bytearray(edge.tobytes())
        heap = [(level[c], int(c)) for c in np.flatnonzero(edge)]
        heapq.heapify(heap)
        while heap:
            at, c = heapq.heappop(heap)
            self.order.append(c)
            for d in (-W - 1, -W, -W + 1, -1, 1, W - 1, W, W + 1):
                n = c + d
                if 0 <= n < W * H and abs(n % W - c % W) < 2 and not seen[n]:
                    seen[n] = 1
                    self.to[n] = c
                    heapq.heappush(heap, (max(at, level[n]), n))
        flow = [1] * (W * H)
        for c in reversed(self.order):
            if self.to[c] >= 0:
                flow[self.to[c]] += flow[c]
        self.flow = np.array(flow).reshape(H, W)

    def basin(self, lon, lat, near):
        """All that flows through the largest river within [near] cells of the point."""
        i, j = cell(lon, lat)
        window = self.flow[i - near : i + near + 1, j - near : j + near + 1]
        a, b = np.unravel_index(window.argmax(), window.shape)
        inside = bytearray(W * H)
        inside[(i - near + a) * W + j - near + b] = 1
        for c in self.order:
            if self.to[c] >= 0 and inside[self.to[c]]:
                inside[c] = 1
        return np.frombuffer(bytes(inside), np.uint8).reshape(H, W) > 0


def whole(mask, land, least):
    """Without specks and small holes, of fewer than [least] cells."""
    for fill in (False, True):
        parts, _ = nd.label(~mask & land if fill else mask)
        small = (np.bincount(parts.ravel()) < least)[parts] & (parts > 0)
        mask = mask | small if fill else mask & ~small
    return mask


z, land, eco = heights(), country(), ecoregions()
void = z < -500
z = np.where(void & land, z[tuple(nd.distance_transform_edt(void, return_distances=False, return_indices=True))], z)
rivers = Rivers(z, z < -500)
kartli = rivers.basin(44.73, 41.835, 8)  # the Mtkvari above Mtskheta
south = rivers.basin(43.38, 41.83, 8)  # the Mtkvari above Borjomi
khrami = rivers.basin(45.088, 41.332, 1)
alazani = rivers.basin(46.65, 41.1, 3)
z = np.where(z < -500, 0, z)
LON, LAT = np.meshgrid(X0 + (np.arange(W) + 0.5) * R, Y1 - (np.arange(H) + 0.5) * R)

gy, gx = np.gradient(z, 111320 * R, 111320 * R * FLAT)
slope = nd.uniform_filter(np.degrees(np.arctan(np.hypot(gx, gy))), 9)  # the mean over some 3 km

plain = land & (LON < 43.3) & (LAT > 41.5) & ~kartli & ~south & (z < 150)
parts, _ = nd.label(nd.binary_opening(plain & (slope < 4), iterations=3))
sizes = np.bincount(parts.ravel())
sizes[0] = 0
colchis = whole(nd.binary_dilation(parts == sizes.argmax(), iterations=4) & plain, land, 60)

east = land & (LON > 44.2) & ~kartli & (~alazani | (eco == 812))
plateau = (slope < 8) & ~khrami & (LON > 44.95) & (z < np.where(alazani, 850, 800))
dry = whole(east & ((z < 600) | plateau), land, 150)
parts, _ = nd.label(dry)
dry &= np.isin(parts, np.unique(parts[dry & (z < 600)]))  # high plains only where they join the low ones

border = (LAT < 41.32) & (LON > 43.6) & (LON < 44.4)  # drains to the south, out of the country
high = (south | khrami | border) & (z >= 1500) & (z < 2200) & (slope < 9)
msteppe = whole(land & (high | (khrami & (z >= 1300) & (z < 1500) & (slope < 4))), land, 300)

belt = np.select([z < 1900, z < 2500, z < 3000], [2, 4, 5], 6)
for number, mask in [(3, msteppe), (0, colchis), (1, dry)]:
    belt[mask] = number
belt[~land] = 255
area = (R * 111.32) ** 2 * np.cos(np.radians(LAT))
for number, name in enumerate(COLOURS):
    print(f'{name}: {(area * (belt == number)).sum():.0f} km2')

# The part of the grid that has the shape of the world's pictures, Georgia in the middle.
wide = round(H * WIDTH / HEIGHT / FLAT)
left = (W - wide) // 2


def picture(a):
    im = Image.fromarray(a[:, left : left + wide])
    return im.resize((WIDTH, HEIGHT), Image.LANCZOS if a.ndim == 3 or a.dtype != np.uint8 else Image.BOX)


def share(mask):
    """How much of every pixel of the picture is [mask]."""
    return np.asarray(picture((mask * 255).astype('uint8'))).astype(float) / 255


def save(name, pixels, **how):
    path = os.path.join(OUT, f'{name}.webp')
    Image.fromarray(np.clip(pixels, 0, 255).astype('uint8')).save(path, 'WEBP', method=6, **how)
    print(name, os.path.getsize(path) // 1024, 'KB')


def light(mask, depth):
    """A raised edge, lit from the north-west."""
    h = np.minimum(nd.distance_transform_edt(mask), depth)
    gy, gx = np.gradient(nd.gaussian_filter(np.sqrt(h / depth) * depth, 0.9))
    return np.clip((-gx - gy) * 0.45, -0.45, 0.45)


os.makedirs(OUT, exist_ok=True)
inside, around = share(land), share((eco > 0) | land | (LON > 42))
georgia = inside >= 0.5
edge = light(georgia, 8) * georgia
shadow = nd.gaussian_filter(np.pad(georgia, ((7, 0), (7, 0)))[:HEIGHT, :WIDTH].astype(float), 5) * ~georgia


def ground(sea, others, own):
    im = np.array(sea) + (np.array(others, float) - sea) * around[..., None]
    im *= (1 - 0.35 * shadow)[..., None]
    return im + (np.asarray(own, float) - im) * inside[..., None]


def lit(im):
    return im * (1 + edge)[..., None]


save('land_light', lit(ground((205, 224, 238), (232, 232, 228), (176, 176, 172))), quality=82)
save('land_dark', lit(ground((13, 27, 46), (38, 42, 48), (112, 116, 122))), quality=82)

# Height in colour: green lowland, yellow, brown mountains; the highest pale, as snow.
steps = [0, 200, 600, 1200, 2000, 2800, 3400, 5200]
tints = [(98, 168, 96), (140, 190, 108), (212, 208, 134), (222, 178, 104), (184, 122, 72), (146, 92, 60), (206, 196, 190), (250, 250, 252)]  # fmt: skip
smooth = nd.gaussian_filter(z, 0.8)
gy, gx = np.gradient(smooth, 111320 * R)
shade = np.clip(1 + (-gx * 0.7 - gy * 0.7) * 1.3, 0.6, 1.25)
tint = np.stack([np.interp(z, steps, [t[k] for t in tints]) for k in range(3)], -1) * shade[..., None]
tint = np.asarray(picture(np.clip(tint, 0, 255).astype('uint8'))).astype(float)
save('relief', lit(ground((120, 170, 214), (232, 232, 228), tint)), quality=82)
grey = tint.mean(-1, keepdims=True)
pale = 140 + (grey + (tint - grey) * 0.45) * 0.42
save('relief_pale', lit(ground((205, 224, 238), (240, 240, 237), pale)), quality=80)

shares = np.stack([share(belt == n) for n in range(len(COLOURS))])
most = shares.argmax(0)
for number, (name, colour) in enumerate(COLOURS.items()):
    zone = georgia & (most == number)
    im = np.ones((HEIGHT, WIDTH, 4)) * (*colour, 255)
    im[..., :3] *= (1 + (edge + light(zone, 5) * 0.8) * zone)[..., None]
    im[..., 3] = zone * 255
    save(name, im, quality=80, alpha_quality=90)

# Half of each side: finer than a finger, even on an enlarged map.
gh, gw = HEIGHT // 2, WIDTH // 2
parts = np.stack([(georgia & (most == bit)).reshape(gh, 2, gw, 2).mean((1, 3)) for bit in range(len(COLOURS))])
cells = np.where(parts.sum(0) >= 0.5, 1 << parts.argmax(0), 0).astype('<u2')  # never two zones in one place
with open(os.path.join(OUT, 'touch.bin'), 'wb') as f:
    f.write(struct.pack('<HH', gw, gh) + zlib.compress(cells.tobytes(), 9))
print('touch', (gw, gh), os.path.getsize(os.path.join(OUT, 'touch.bin')) // 1024, 'KB')
print('from', round(X0 + left * R, 4), 'east,', round(wide * R, 4), 'degrees wide')
