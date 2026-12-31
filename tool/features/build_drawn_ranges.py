#!/usr/bin/env python3
"""The ranges of Georgia that OpenStreetMap has no Georgian-named line for, drawn for GeoClass from the relief.

  tool/features/build_drawn_ranges.py ranges.gpkg hgt_dir

Writes assets/features/ge_ranges_drawn.json, a file of its own: these lines are not from OpenStreetMap and not under its
licence. The lines are in the layer "ranges" of the QGIS file, where the owner corrects them; the first ones were computed
along the crest of SRTM and smoothed. Only the names in DRAWN_RANGES (decisions.py) go into the game.
"""
import glob, json, math, sys

from osgeo import gdal, ogr

from build_glaciers import pack
from build_peaks import ROOT, km, outline
from build_ranges import BORDER, CREST, IN_REGION, INSIDE, SIMPLE, crest, multi
from decisions import DRAWN_RANGES, MISSING_RANGES

gdal.UseExceptions(); ogr.UseExceptions()
gdal.SetConfigOption('GDAL_PAM_ENABLED', 'NO')
KX, KY = km(42.3)


def main():
    gpkg, hgt = sys.argv[1:3]
    lands = [(u['id'], u['ka'], outline(u['rings']).Buffer(BORDER)) for u in json.load(open(f'{ROOT}/assets/ge_units.json'))['regions']]
    country = lands[0][2].Clone()
    for *_, land in lands[1:]:
        country = country.Union(land)
    dem = gdal.BuildVRT('', sorted(glob.glob(f'{hgt}/*.hgt')))
    parts = {}
    data = ogr.Open(gpkg)
    for f in data.GetLayerByName('ranges'):
        name = (f['other_name'] or '').strip() or f['name']
        g = f.GetGeometryRef()
        parts.setdefault(name, []).extend([(x * KX, y * KY) for x, y, *_ in g.GetGeometryRef(i).GetPoints()] for i in range(g.GetGeometryCount()))
    if set(DRAWN_RANGES) - set(parts):
        sys.exit(f'not in the layer: {set(DRAWN_RANGES) - set(parts)}')
    print('left out:', sorted(set(parts) - set(DRAWN_RANGES)), '| new names:', sorted(set(parts) - set(DRAWN_RANGES) - set(MISSING_RANGES)))
    features = []
    for ka, (en, level, also) in DRAWN_RANGES.items():
        g = multi(sorted(parts[ka], key=lambda p: -sum(math.dist(a, b) for a, b in zip(p, p[1:]))))
        long = g.Length()
        inside, high = g.Intersection(country).Length() / long, crest(g, dem.GetGeoTransform(), dem)
        if inside < INSIDE or high < CREST:
            sys.exit(f'{ka}: in Georgia {inside:.2f}, on the crest {high:.2f}')
        each = sorted(((g.Intersection(land).Length(), i) for i, _, land in lands), reverse=True)
        first = g.GetGeometryRef(0)
        middle = first.Value(first.Length() / 2)
        features.append({
            'id': 'rd-' + en.split(' Range')[0].lower(), 'kind': 'range', 'name': {'ka': ka, 'en': en}, 'also': also,
            'at': [round(middle.GetX() / KX, 5), round(middle.GetY() / KY, 5)], 'lengthKm': round(long, 1),
            'regions': [i for l, i in each if l >= min(IN_REGION, long / 5)], 'level': level,
            'lines': [[[round(x / KX, 5), round(y / KY, 5)] for x, y, *_ in g.GetGeometryRef(i).Simplify(SIMPLE).GetPoints()] for i in range(g.GetGeometryCount())],
        })
        print(level, ka, round(long, 1), 'km, crest', round(high, 2), 'inside', round(inside, 2), features[-1]['regions'])
    head = {'dataset': 'ge_ranges_drawn', 'version': 1, 'sources': [{
        'id': 'geoclass', 'licence': 'GeoClass Non-Commercial License 1.0', 'attribution': '© GIS GEORGIA',
        'changes': 'Approximate lines along the crest of SRTM relief (NASA, public domain), smoothed; not from another map'}]}
    with open(f'{ROOT}/assets/features/ge_ranges_drawn.json', 'w') as f:
        f.write(json.dumps(head, ensure_ascii=False)[:-1] + ', "features": [\n' + ',\n'.join(pack(x) for x in features) + '\n]}\n')


if __name__ == '__main__':
    main()
