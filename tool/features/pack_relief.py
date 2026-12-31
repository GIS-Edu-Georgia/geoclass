#!/usr/bin/env python3
"""Tiles from build_tiles.py --plain -> one file for the app, assets/features/ge_relief.pack.

  tool/features/pack_relief.py tiles_dir assets/features/ge_relief.pack

Little-endian uint32: how many tiles; for each its zoom, x, y, offset and length; then the WebP tiles themselves.
lib/mountains/relief_tiles.dart reads it.
"""
import glob, struct, sys

src, out = sys.argv[1:3]
names = sorted(tuple(int(v) for v in f[:-5].split('/')[-3:]) for f in glob.glob(f'{src}/*/*/*.webp'))
body = [open(f'{src}/{z}/{x}/{y}.webp', 'rb').read() for z, x, y in names]
at, head = 4 + 20 * len(names), [struct.pack('<I', len(names))]
for name, b in zip(names, body):
    head.append(struct.pack('<5I', *name, at, len(b)))
    at += len(b)
with open(out, 'wb') as f:
    f.write(b''.join(head + body))
print(len(names), 'tiles', round(at / 1024), 'KB')
