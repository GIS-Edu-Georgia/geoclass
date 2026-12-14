"""Crops the photos of the Lisbon example to the frames they fill on the slides.

python3 photos.py <inputs>      reads <inputs>/photos/*.jpg, writes <inputs>/crop/*.jpg

The photos are by Jakub Hałun, Wikimedia Commons, CC BY 4.0; their pages are listed in text.js.
"""
import sys
from pathlib import Path

from PIL import Image

inputs = Path(sys.argv[1])
(inputs / 'crop').mkdir(exist_ok=True)

# frame: (photo, width / height of the frame, pixels wide, which part is kept 0..1, box cut out first)
FRAMES = {
    'title': ('luzia', 7.53 / 7.5, 1282, .75, None),
    'roca': ('roca', 4.13 / 2.35, 1100, .6, None),
    'alfama': ('alfama', 4.9 / 4.48, 1200, .35, None),
    'castle': ('castle', 3.75 / 2.5, 1000, .5, None),
    'jeronimos': ('jeronimos', 3.75 / 2.5, 1000, .35, None),
    'belem': ('belem', 3.75 / 2.5, 1000, .5, (380, 20, 1130, 520)),  # above the scaffolding of 2025
    'bridge': ('bridge', 11.93 / 1.75, 1900, .42, None),
    'hero': ('hero', 4.4 / 4.48, 1100, .3, None),
}
for frame, (name, ratio, wide, keep, box) in FRAMES.items():
    im = Image.open(inputs / f'photos/{name}.jpg').convert('RGB')
    if box:
        im = im.crop(box)
    w, h = im.size
    if w / h > ratio:
        part = round(h * ratio)
        x = round((w - part) * keep)
        im = im.crop((x, 0, x + part, h))
    else:
        part = round(w / ratio)
        y = round((h - part) * keep)
        im = im.crop((0, y, w, y + part))
    wide = min(wide, im.width)
    im.resize((wide, round(wide / ratio)), Image.LANCZOS).save(inputs / f'crop/{frame}.jpg', quality=84)
