#!/usr/bin/env python3
"""Checks what build_tiles.py drew: every tile that touches Georgia exists, opens, and is whole inside the border.

  tool/tiles/check_tiles.py work_dir tiles_dir --zooms 5-14 [--units id,id] [--part 0/4]
"""
import argparse, os

import numpy as np
from osgeo import ogr
from PIL import Image

from build_tiles import E, bounds, boxed, country, res, units

p = argparse.ArgumentParser()
p.add_argument('work'); p.add_argument('tiles'); p.add_argument('--zooms', default='5-14'); p.add_argument('--units')
p.add_argument('--part', default='0/1')
o = p.parse_args()
whole, _ = country(o.work)
land = whole.CreatePreparedGeometry()
only = units(o.units.split(',')) if o.units else None
picked = only.CreatePreparedGeometry() if only else None
k, of = map(int, o.part.split('/'))
first, _, last = o.zooms.partition('-')
for z in range(int(first), int(last or first) + 1):
    size = 256 * res(z)
    b = bounds(only or whole)
    want, missing, broken, holes, seams, plain = set(), [], [], [], [], []
    for x in range(int((b[0] + E) // size), int((b[2] + E) // size) + 1):
        if x % of != k:
            continue
        before = None
        for y in range(int((E - b[3]) // size), int((E - b[1]) // size) + 1):
            w, n = x * size - E, E - y * size
            square = boxed((w, n - size, w + size, n))
            if not land.Intersects(square) or (picked and not picked.Intersects(square)):
                before = None
                continue
            want.add((x, y))
            inside = land.Contains(square)
            f = f'{o.tiles}/{z}/{x}/{y}.webp'
            if not os.path.exists(f):
                # A corner thinner than a pixel leaves nothing to draw.
                if inside or whole.Intersection(square).Area() > 4 * res(z) ** 2:
                    missing.append((x, y))
                before = None
                continue
            try:
                im = Image.open(f); im.load()
                assert im.size == (256, 256)
            except Exception:
                broken.append((x, y)); before = None
                continue
            if inside and im.mode == 'RGBA' and im.getchannel('A').getextrema()[0] < 255:
                holes.append((x, y))
            a = np.asarray(im.convert('RGB')).astype(int)
            if inside:
                # The step across the joint against the steps on both sides of it.
                if before is not None:
                    step = np.abs(a[0] - before[-1]).mean()
                    near = max(np.abs(a[1] - a[0]).mean(), np.abs(before[-1] - before[-2]).mean())
                    if step > 12 and step > 3 * near:
                        seams.append((x, y))
                before = a
            else:
                before = None
    have = {(int(x), int(y[:-5])) for x in os.listdir(f'{o.tiles}/{z}') if int(x) % of == k
            for y in os.listdir(f'{o.tiles}/{z}/{x}')}
    print(z, 'wanted', len(want), 'have', len(have), 'missing', len(missing), 'broken', len(broken), 'holes', len(holes),
          'seams', len(seams), 'extra', len(have - want), (missing + broken + holes + seams + list(have - want))[:6], flush=True)
