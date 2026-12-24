#!/usr/bin/env python3
"""Tiles from build_tiles.py -> a few hundred packs for R2, and the list of tiles the app carries.

  tool/tiles/pack_tiles.py tiles_dir packs_dir lib/georgian_tiles_index.dart

A pack holds a block of 16 x 16 tiles, <zoom>/<x >> 4>-<y >> 4>.pack: 256 pairs of little-endian uint32, the offset
and the length of the tile (x & 15) * 16 + (y & 15), length 0 where there is none, and then the tiles themselves.
worker/src/tiles.ts reads them.
"""
import os, struct, sys
from concurrent.futures import ThreadPoolExecutor

from PIL import Image

src, out, index = sys.argv[1:4]
SIDE = 16


def look(f):
    with Image.open(f) as im:
        whole = im.mode == 'RGB'
    with open(f, 'rb') as h:
        return whole, h.read()


rows, packs, total = [], 0, 0
for z in sorted(int(d) for d in os.listdir(src)):
    names = [(int(x), int(y[:-5])) for x in os.listdir(f'{src}/{z}') for y in os.listdir(f'{src}/{z}/{x}')]
    with ThreadPoolExecutor(8) as pool:
        data = dict(zip(names, pool.map(lambda t: look(f'{src}/{z}/{t[0]}/{t[1]}.webp'), names)))
    blocks = {}
    for x, y in names:
        blocks.setdefault((x // SIDE, y // SIDE), []).append((x, y))
    os.makedirs(f'{out}/{z}', exist_ok=True)
    for (bx, by), tiles in blocks.items():
        head, body, at = [(0, 0)] * SIDE ** 2, [], SIDE ** 2 * 8
        for x, y in sorted(tiles):
            b = data[x, y][1]
            head[x % SIDE * SIDE + y % SIDE] = (at, len(b))
            body.append(b)
            at += len(b)
        with open(f'{out}/{z}/{bx}-{by}.pack', 'wb') as f:
            f.write(b''.join(struct.pack('<II', *h) for h in head) + b''.join(body))
        packs += 1
        total += at
    lines = {}
    for x, y in sorted(names, key=lambda t: (t[1], t[0])):
        runs, kind = lines.setdefault(y, []), 2 if data[x, y][0] else 1
        if runs and runs[-1][1] == x - 1 and runs[-1][2] == kind:
            runs[-1][1] = x
        else:
            runs.append([x, x, kind])
    rows.append(f'  {z}: {{')
    rows += [f"    {y}: [{', '.join(str(v) for r in runs for v in r)}]," for y, runs in sorted(lines.items())]
    rows.append('  },')
with open(index, 'w') as f:
    f.write('// Made by tool/tiles/pack_tiles.py; not edited by hand.\n\n'
            '/// The tiles of GeoClass\'s own base map: zoom -> y -> first x, last x, and 2 when the whole tile is drawn or\n'
            '/// 1 when a part of it is outside Georgia, for each run of tiles.\n'
            'const georgianTileRuns = <int, Map<int, List<int>>>{\n' + '\n'.join(rows) + '\n};\n')
print(packs, 'packs', round(total / 1e6), 'MB')
