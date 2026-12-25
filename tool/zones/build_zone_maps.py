#!/usr/bin/env python3
"""Draws the maps of the "Which zone is it?" game (assets/zones/*.webp) from local data. Nothing is downloaded.

    python3 tool/zones/build_zone_maps.py <data dir>

land_light.webp and land_dark.webp are the world without any zone, for the two themes; every zone is a see-through
picture of the same size laid over them. No borders and no names are drawn. touch.bin says which zones lie where, for
"Find it": width and height (uint16, little-endian), then a deflated uint16 for each cell, one bit for each zone in the
order of COLOURS, which is the order of lib/zones/zones.dart. In the data dir:

  ecoregions/Ecoregions2017.shp            RESOLVE Ecoregions 2017, CC BY 4.0 (ecoregions.appspot.com)
  wetlands/GLWD_v2_0_main_class_50pct.tif  GLWD v2, CC BY 4.0 (hydrosheds.org), with its .ovr
  reefs/reef_500_poly.shp                  WRI, Reefs at Risk Revisited, 2011, CC BY 4.0 (wri.org)
  ice/ne_10m_glaciated_areas.shp           Natural Earth, public domain

Needs GDAL, numpy, scipy and Pillow. Reefs and wetlands are drawn thicker than they are, else a phone would not show
them. Equatorial forest is ours, not the data's: the moist tropical forest ecoregions whose middle lies within 10
degrees of the equator.
"""
import os
import struct
import sys
import zlib

import numpy as np
from osgeo import gdal, ogr, osr
from PIL import Image
from scipy import ndimage as nd

gdal.UseExceptions()
D = sys.argv[1]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'zones')
R, W, H = 0.05, 7200, 3600  # the grid the zones are made on, in degrees
WIDTH = 1600  # of the pictures
WGS = osr.SpatialReference()
WGS.ImportFromEPSG(4326)

COLOURS = {
    'taiga': (46, 150, 84), 'tundra': (150, 110, 215), 'mediterranean': (240, 110, 30), 'rainforest': (60, 165, 50),
    'equatorial': (20, 140, 60), 'desert': (240, 170, 40), 'ice': (70, 190, 235), 'reefs': (235, 70, 140),
    'savanna': (205, 195, 40), 'steppe': (215, 150, 60), 'wetlands': (20, 185, 165), 'broadleaf': (110, 185, 50),
}  # fmt: skip
BIOMES = {'taiga': 6, 'tundra': 11, 'mediterranean': 12, 'rainforest': 1, 'desert': 13, 'savanna': 7, 'steppe': 8, 'broadleaf': 4}


def grid(a=None):
    g = gdal.GetDriverByName('MEM').Create('', W, H, 1)
    g.SetGeoTransform((-180, R, 0, 90, 0, -R))
    g.SetProjection(WGS.ExportToWkt())
    if a is not None:
        g.GetRasterBand(1).WriteArray(a.astype('uint8'))
    return g


def middle(geometry):
    parts = [geometry.GetGeometryRef(i) for i in range(geometry.GetGeometryCount())]
    whole = geometry if geometry.GetGeometryName() == 'POLYGON' else max(parts, key=lambda p: p.GetArea())
    return whole.Centroid().GetY()


def zones():
    """Every zone on the grid, with the land and what is always white."""
    source = ogr.Open(f'{D}/ecoregions/Ecoregions2017.shp')
    layer = source.GetLayer()
    g = grid()
    layer.SetAttributeFilter("BIOME_NAME <> 'N/A'")
    gdal.RasterizeLayer(g, [1], layer, options=['ATTRIBUTE=BIOME_NUM'])
    layer.SetAttributeFilter("BIOME_NAME = 'N/A'")  # rock and ice
    gdal.RasterizeLayer(g, [1], layer, burn_values=[15])
    biome = g.ReadAsArray()
    out = {k: biome == n for k, n in BIOMES.items()}

    layer.SetAttributeFilter('BIOME_NUM = 1')
    near = [str(f.GetField('ECO_ID')) for f in layer if abs(middle(f.GetGeometryRef())) <= 10]
    layer.SetAttributeFilter(f'ECO_ID IN ({",".join(near)})')
    g = grid()
    gdal.RasterizeLayer(g, [1], layer, burn_values=[1])
    out['equatorial'] = (g.ReadAsArray() > 0) & out['rainforest']

    source = ogr.Open(f'{D}/ice/ne_10m_glaciated_areas.shp')
    g = grid()
    gdal.RasterizeLayer(g, [1], source.GetLayer(), burn_values=[1], options=['ALL_TOUCHED=TRUE'])
    out['ice'] = g.ReadAsArray() > 0

    # Without lakes, rivers, salt pans, rice fields and what is wet only now and then.
    source = gdal.Open(f'{D}/wetlands/GLWD_v2_0_main_class_50pct.tif')
    small = source.GetRasterBand(1).GetOverview(1).ReadAsArray()
    wet = np.isin(small, [*range(8, 20), *range(22, 32)]).reshape(2800, 3, W, 3).mean((1, 3))
    out['wetlands'] = np.zeros((H, W), bool)
    out['wetlands'][120:2920] = wet >= 0.34  # from 84 degrees north to 56 south

    source = ogr.Open(f'{D}/reefs/reef_500_poly.shp')
    layer = source.GetLayer()
    x0, x1, y0, y1 = layer.GetExtent()
    n = 5000
    g = gdal.GetDriverByName('MEM').Create('', int((x1 - x0) / n) + 3, int((y1 - y0) / n) + 3, 1)
    g.SetGeoTransform((x0 - n, n, 0, y1 + n, 0, -n))
    g.SetProjection(layer.GetSpatialRef().ExportToWkt())
    gdal.RasterizeLayer(g, [1], layer, burn_values=[1], options=['ALL_TOUCHED=TRUE'])
    out['reefs'] = gdal.Warp(
        '', g, format='MEM', dstSRS='EPSG:4326', outputBounds=(-180, -90, 180, 90), width=W, height=H, resampleAlg='max'
    ).ReadAsArray() > 0  # fmt: skip

    out['land'] = (biome > 0) | out['ice']
    out['white'] = (biome == 15) | out['ice']
    return out


def on_map(name, a):
    """The Patterson projection, seen from 11 degrees east so that Chukotka stays whole; the empty south is cut."""
    p = gdal.Warp(
        '', grid(a * 255), format='MEM', dstSRS='+proj=patterson +lon_0=11 +datum=WGS84', width=2400, height=1368,
        resampleAlg='average',
    ).ReadAsArray()[30:-96]  # fmt: skip
    return p >= (40 if name in ('reefs', 'wetlands') else 110)


def light(mask, depth):
    """A raised edge, lit from the north-west."""
    h = np.minimum(nd.distance_transform_edt(mask), depth)
    gy, gx = np.gradient(nd.gaussian_filter(np.sqrt(h / depth) * depth, 0.9))
    return np.clip((-gx - gy) * 0.45, -0.45, 0.45)


def save(name, pixels, **how):
    im = Image.fromarray(np.clip(pixels, 0, 255).astype('uint8'))
    im = im.resize((WIDTH, round(WIDTH * im.height / im.width)), Image.LANCZOS)
    path = os.path.join(OUT, f'{name}.webp')
    im.save(path, 'WEBP', method=6, **how)
    print(name, im.size, os.path.getsize(path) // 1024, 'KB')


m = {k: on_map(k, v) for k, v in zones().items()}
m['reefs'] = nd.binary_dilation(m['reefs'], iterations=4)
m['wetlands'] = nd.binary_dilation(nd.binary_opening(m['wetlands'], np.ones((2, 2)))) & m['land']
land, h, w = m['land'], *m['land'].shape
edge = light(land, 8) * land
shadow = nd.gaussian_filter(np.pad(land, ((7, 0), (7, 0)))[:h, :w].astype(float), 5) * ~land
os.makedirs(OUT, exist_ok=True)
for name, sea, ground, white in [
    ('land_light', (205, 224, 238), (176, 176, 172), (244, 247, 250)),
    ('land_dark', (13, 27, 46), (112, 116, 122), (176, 188, 200)),
]:
    im = np.ones((h, w, 3)) * sea * (1 - 0.45 * shadow)[..., None]
    im[land] = ground
    im[m['white']] = white
    save(name, im * (1 + edge)[..., None], quality=82)
for name, colour in COLOURS.items():
    zone = m[name]
    # The colour goes on under the see-through part, so that the edge does not turn grey.
    im = np.ones((h, w, 4)) * (*colour, 255)
    im[..., :3] *= (1 + (edge + light(zone, 5) * 0.8) * zone)[..., None]
    im[..., 3] = zone * 255
    save(name, im, quality=80, alpha_quality=90)

# A third of each side: finer than a finger, even on an enlarged map.
gh, gw = h // 3, w // 3
cells = np.zeros((gh, gw), '<u2')
for bit, name in enumerate(COLOURS):
    share = m[name][: gh * 3, : gw * 3].reshape(gh, 3, gw, 3).mean((1, 3))
    cells |= ((share >= 1 / 3).astype('<u2') << bit).astype('<u2')
with open(os.path.join(OUT, 'touch.bin'), 'wb') as f:
    f.write(struct.pack('<HH', gw, gh) + zlib.compress(cells.tobytes(), 9))
print('touch', (gw, gh), os.path.getsize(os.path.join(OUT, 'touch.bin')) // 1024, 'KB')
