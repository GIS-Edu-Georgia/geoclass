#!/usr/bin/env python3
"""The places of the rotation game (assets/spin/places.json): the cities of cities.tsv with the coordinates that
GeoNames gives them in assets/places.txt (CC BY 4.0), and the two poles. Speeds are not stored: both the Worker and the
app work them out from the latitude. Run from the repository root: python3 tool/spin/build_places.py"""
import json
import re
import unicodedata
from pathlib import Path

root = Path(__file__).resolve().parents[2]
known = {}
for line in (root / 'assets/places.txt').read_text().splitlines():
    name, ka, country, lat, lon = line.split('\t')
    # Sorted by population: the largest place of a name is the one meant.
    known.setdefault((country, name), (ka, float(lat), float(lon)))

places = []
for line in (root / 'tool/spin/cities.tsv').read_text().splitlines():
    if line.startswith('#'):
        continue
    country, name, our_ka, our_en = line.split('\t')
    ka, lat, lon = known[country, name]
    en = our_en or name
    plain = unicodedata.normalize('NFKD', en.replace('ø', 'o')).encode('ascii', 'ignore').decode().lower()
    assert our_ka or ka, name
    places.append({'id': re.sub(r'[^a-z]+', '-', plain), 'ka': our_ka or ka, 'en': en, 'lat': lat, 'lon': lon,
                   **({'ge': True} if country == 'GE' else {})})
places += [
    {'id': 'north-pole', 'ka': 'ჩრდილოეთი პოლუსი', 'en': 'North Pole', 'lat': 90, 'lon': 0},
    {'id': 'south-pole', 'ka': 'სამხრეთი პოლუსი', 'en': 'South Pole', 'lat': -90, 'lon': 0},
]
assert len({p['id'] for p in places}) == len(places)
(root / 'assets/spin/places.json').write_text(
    '[\n' + ',\n'.join(json.dumps(p, ensure_ascii=False) for p in places) + '\n]\n')
print(len(places), 'places')
