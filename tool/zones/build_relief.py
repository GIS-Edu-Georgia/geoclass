#!/usr/bin/env python3
"""Draws the relief under the zones of "Which zone is it?" (assets/zones/relief*.webp). Nothing is downloaded.

    python3 tool/zones/build_relief.py <dir with the tiles>

The dir holds the 64 tiles of OpenTopoMap's zoom 3 as 3_<x>_<y>.png. At this zoom they have no names and no borders.
They are bent from Mercator to the map of build_zone_maps.py, so that the zones and touch.bin fit on them.

  relief.webp       the colours of OpenTopoMap, for the map without a zone
  relief_pale.webp  the same, pale, so that a zone in colour stands out

Both are changed OpenTopoMap pictures: map data (c) OpenStreetMap contributors, SRTM; map style (c) OpenTopoMap
(CC-BY-SA), and stay under that licence. Needs GDAL, numpy and Pillow, and land_light.webp for the size.
"""
import os
import sys

import numpy as np
from osgeo import gdal, osr
from PIL import Image

gdal.UseExceptions()
D = sys.argv[1]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'zones')
Z = 3
SIDE = 2**Z * 256


def tiles():
    whole = Image.new('RGB', (SIDE, SIDE))
    for x in range(2**Z):
        for y in range(2**Z):
            whole.paste(Image.open(f'{D}/{Z}_{x}_{y}.png').convert('RGB'), (x * 256, y * 256))
    return np.asarray(whole).astype(float)


def places(w, h):
    """The longitude of every column and the latitude of every row of the zones' pictures."""
    wgs = osr.SpatialReference()
    wgs.ImportFromEPSG(4326)
    wgs.SetAxisMappingStrategy(osr.OAMS_TRADITIONAL_GIS_ORDER)
    # The same frame as on_map() of build_zone_maps.py: 2400 by 1368, without 30 rows above and 96 below.
    world = gdal.GetDriverByName('MEM').Create('', 7200, 3600, 1)
    world.SetGeoTransform((-180, 0.05, 0, 90, 0, -0.05))
    world.SetProjection(wgs.ExportToWkt())
    frame = gdal.Warp('', world, format='MEM', dstSRS='+proj=patterson +lon_0=11 +datum=WGS84', width=2400, height=1368)
    left, dx, _, top, _, dy = frame.GetGeoTransform()
    to_map = osr.CoordinateTransformation(wgs, frame.GetSpatialRef())
    degrees = np.linspace(-90, 90, 3601)
    northing = np.array([p[1] for p in to_map.TransformPoints([(11.0, float(a)) for a in degrees])])
    degree = to_map.TransformPoint(101.0, 0.0)[0] / 90
    x = left + (np.arange(w) + 0.5) * 2400 / w * dx
    y = top + (30 + (np.arange(h) + 0.5) * (1368 - 126) / h) * dy
    return x / degree + 11, np.interp(y, northing, degrees)


def bent(source, lon, lat):
    x = ((lon + 180) % 360) / 360 * SIDE - 0.5
    r = np.radians(lat.clip(-85.05, 85.05))
    y = ((1 - np.arcsinh(np.tan(r)) / np.pi) / 2 * SIDE - 0.5).clip(0, SIDE - 1.001)
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = (x - x0)[None, :, None], (y - y0)[:, None, None]

    def at(rows, columns):
        return source[rows][:, columns % SIDE]

    upper = at(y0, x0) * (1 - fx) + at(y0, x0 + 1) * fx
    lower = at(y0 + 1, x0) * (1 - fx) + at(y0 + 1, x0 + 1) * fx
    return upper * (1 - fy) + lower * fy


def save(name, pixels):
    path = os.path.join(OUT, f'{name}.webp')
    Image.fromarray(pixels.clip(0, 255).astype('uint8')).save(path, 'WEBP', quality=82, method=6)
    print(name, os.path.getsize(path) // 1024, 'KB')


relief = bent(tiles(), *places(*Image.open(os.path.join(OUT, 'land_light.webp')).size))
save('relief', relief)
grey = relief.mean(2, keepdims=True)
save('relief_pale', (grey * 0.65 + relief * 0.35) * 0.6 + 225 * 0.4)
