#!/usr/bin/env python3
"""Works out the answers of the "mystery country" cards: python3 -I tool/mystery/build_countries.py <sources> [report.json]

<sources> holds, unpacked:
  geonames/countryInfo.txt, geonames/cities15000.txt         GeoNames, CC BY 4.0
  ne_10m_*/ne_10m_*.shp (marine_polys, coastline, rivers_lake_centerlines, elevation_points)   Natural Earth, public domain
  whc001.json   UNESCO World Heritage list, data.unesco.org, CC BY-SA 4.0
The outlines are the app's own assets/world.json, the climate zones its assets/zones (RESOLVE Ecoregions 2017, CC BY 4.0).

Writes assets/mystery/countries.json and, on its own because of its share-alike licence, assets/mystery/heritage.json.
A country is in only if every answer is known; decisions.py says what was settled by hand. Needs GDAL, numpy, Pillow.
"""
import collections
import json
import math
import os
import sys
from multiprocessing import Pool

import numpy as np
from osgeo import gdal, ogr, osr
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from decisions import CAPITAL_NAMES, CAPITALS, CONTINENTS, DECISIONS, DESERTS, ISLANDS, MORE_BORDERS, NO_BORDER, OPEN, OUT  # noqa: E402
from landmarks import LANDMARKS  # noqa: E402

gdal.UseExceptions()
ogr.UseExceptions()
gdal.PushErrorHandler('CPLQuietErrorHandler')
D = sys.argv[1]
A = os.path.join(HERE, '..', '..', 'assets')
SMALLEST = 2000  # square kilometres: below that the outlines and zones are too rough
FAR = 1500  # km from the biggest piece: overseas parts do not count


def km(a, b, c, d):
    a, b, c, d = map(math.radians, (a, b, c, d))
    h = math.sin((d - b) / 2) ** 2 + math.cos(b) * math.cos(d) * math.sin((c - a) / 2) ** 2
    return 12742 * math.asin(math.sqrt(min(1, h)))


def ring(r):
    x = y = 0
    out = []
    for i in range(0, len(r), 2):
        x, y = x + r[i], y + r[i + 1]
        out.append((x / 1000, y / 1000))
    return out


def size(r):
    a = sum(p[0] * q[1] - q[0] * p[1] for p, q in zip(r, r[1:] + r[:1]))
    return abs(a) / 2 * math.cos(math.radians(r[0][1]))


def home(rings):
    """The outlines without what lies overseas."""
    main = max(rings, key=size)
    some = main[:: max(1, len(main) // 60)]
    return [r for r in rings if r is main or min(km(*p, *q) for p in some for q in r[:: max(1, len(r) // 6)]) < FAR]


def shape(rings):
    parts = []
    for r in rings:
        line = ogr.Geometry(ogr.wkbLinearRing)
        for p in r:
            line.AddPoint_2D(*p)
        line.CloseRings()
        g = ogr.Geometry(ogr.wkbPolygon)
        g.AddGeometry(line)
        parts.append((g.GetArea(), g.GetEnvelope(), g, line))
    parts.sort(key=lambda p: -p[0])
    out = []
    for _, e, g, line in parts:
        for b, whole in out:  # a ring inside another is a hole
            if b[0] <= e[0] and b[1] >= e[1] and b[2] <= e[2] and b[3] >= e[3] and whole.Contains(g.Centroid()):
                whole.AddGeometry(line)
                break
        else:
            out.append((e, g))
    m = ogr.Geometry(ogr.wkbMultiPolygon)
    for _, g in out:
        m.AddGeometry(g)
    return m


def layer(name):
    source = ogr.Open(f'{D}/{name}/{name}.shp')
    return [(f.items(), f.GetGeometryRef().Clone()) for f in source.GetLayer()]


def length(g):
    if g is None:
        return 0
    if g.GetGeometryCount():
        return sum(length(g.GetGeometryRef(i)) for i in range(g.GetGeometryCount()))
    p = g.GetPoints() or []
    return sum(km(a[0], a[1], b[0], b[1]) for a, b in zip(p, p[1:]))


world = [c for c in json.load(open(f'{A}/world.json', encoding='utf8')) if c.get('en')]
named = {c['id'] for c in world}
rings = {c['id']: home([ring(r) for r in c['rings']]) for c in world}

rows = [line.rstrip('\n').split('\t') for line in open(f'{D}/geonames/countryInfo.txt', encoding='utf8') if line[0] != '#']
info = {('SDS' if f[1] == 'SSD' else f[1]): f for f in rows}
by_iso = {f[0]: k for k, f in info.items()}
cities = collections.defaultdict(list)
for line in open(f'{D}/geonames/cities15000.txt', encoding='utf8'):
    f = line.split('\t')
    cities[f[8]].append({'n': int(f[14]), 'en': f[1], 'capital': f[7] == 'PPLC', 'at': (float(f[5]), float(f[4])), 'alt': f[3]})

ka = {}
for line in open(f'{A}/places.txt', encoding='utf8'):
    f = line.rstrip('\n').split('\t')
    if len(f) > 4 and f[1]:
        ka.setdefault((f[2], f[0]), f[1])

sea = [(i['featurecla'], i['name'] or '?', g.GetEnvelope(), g) for i, g in layer('ne_10m_geography_marine_polys')]
peaks = [(i['elevation'], i['name'], g) for i, g in layer('ne_10m_geography_regions_elevation_points') if i['elevation']]
coast = [(g.GetEnvelope(), g.GetPoints()) for _, g in layer('ne_10m_coastline')]
rivers = collections.defaultdict(list)
for i, g in layer('ne_10m_rivers_lake_centerlines'):
    if i['name'] and i['featurecla'] != 'Canal':
        rivers[i.get('name_en') or i['name']].append(g)
rivers = {n: (sum(map(length, gs)), [(g.GetEnvelope(), g) for g in gs]) for n, gs in rivers.items()}

# The zone pictures are in the Patterson projection seen from 11 degrees east (tool/zones/build_zone_maps.py).
H, W = 900, 1800
wgs = osr.SpatialReference()
wgs.ImportFromEPSG(4326)
wgs.SetAxisMappingStrategy(osr.OAMS_TRADITIONAL_GIS_ORDER)
grid = gdal.GetDriverByName('MEM').Create('', 7200, 3600, 1)
grid.SetGeoTransform((-180, 0.05, 0, 90, 0, -0.05))
grid.SetProjection(wgs.ExportToWkt())
flat = gdal.Warp('', grid, format='MEM', dstSRS='+proj=patterson +lon_0=11 +datum=WGS84', width=2400, height=1368)
gt = flat.GetGeoTransform()
there = osr.CoordinateTransformation(wgs, osr.SpatialReference(flat.GetProjection()))
px = np.array([there.TransformPoint(-180 + (i + 0.5) * 0.2, 0.0)[0] for i in range(W)])
py = np.array([there.TransformPoint(11.0, 90 - (i + 0.5) * 0.2)[1] for i in range(H)])


def zone(name):
    a = np.array(Image.open(f'{A}/zones/{name}.webp').convert('RGBA'))[:, :, 3] > 90
    h, w = a.shape
    x = ((px - gt[0]) / gt[1] * w / 2400).astype(int).clip(0, w - 1)
    y = ((py - gt[3]) / gt[5] - 30) * h / 1242
    return a[y.clip(0, h - 1).astype(int)][:, x] & ((y >= 0) & (y < h))[:, None]


latitude = np.abs(90 - (np.arange(H) + 0.5) * 180 / H)[:, None]
desert, tropics = zone('desert'), zone('rainforest') | zone('savanna') | zone('equatorial')
# Dry tropical forest is not on the zone maps: land without any zone within 30 degrees of the equator may be that.
other = desert | tropics
for n in ('steppe', 'broadleaf', 'mediterranean', 'taiga', 'tundra', 'ice'):
    other |= zone(n)
unknown = ~other & (latitude <= 30)
tropics &= latitude <= 25  # the grassland of Uruguay and Lesotho is of the same kind on the map, but not tropical
weight = np.cos(np.radians(90 - (np.arange(H) + 0.5) * 180 / H))[:, None] * np.ones((1, W))


def cover(rs):
    a = np.zeros((H, W), bool)
    for r in rs:
        im = Image.new('1', (W, H))
        ImageDraw.Draw(im).polygon([((x + 180) * W / 360, (90 - y) * H / 180) for x, y in r], fill=1)
        a ^= np.array(im)
    return a


def to_sea(at):
    X, Y = at
    best, c = 999.0, math.cos(math.radians(Y))
    for e, p in coast:
        if e[0] - 2 > X or e[1] + 2 < X or e[2] - 1 > Y or e[3] + 1 < Y:
            continue
        for a, b in zip(p, p[1:]):
            ax, ay, vx, vy = (a[0] - X) * c, a[1] - Y, (b[0] - a[0]) * c, b[1] - a[1]
            n = vx * vx + vy * vy
            t = max(0, min(1, -(ax * vx + ay * vy) / n)) if n else 0
            best = min(best, math.hypot(ax + t * vx, ay + t * vy) * 111.2)
    return best


def borders(i):
    out = {by_iso[x] for x in info[i][17].split(',') if by_iso.get(x) in named}
    out |= {x for pair in MORE_BORDERS if i in pair for x in pair - {i}}
    return sorted(x for x in out if frozenset((i, x)) not in NO_BORDER)


def measure(c):
    i, rs = c['id'], rings[c['id']]
    near = shape(rs).Buffer(0.04, 2).Simplify(0.01)
    e = near.GetEnvelope()
    hit = lambda m: not (m[0] > e[1] or m[1] < e[0] or m[2] > e[3] or m[3] < e[2])  # noqa: E731
    box = ogr.CreateGeometryFromWkt(f'POLYGON(({e[0]} {e[2]},{e[1]} {e[2]},{e[1]} {e[3]},{e[0]} {e[3]},{e[0]} {e[2]}))')
    waters = [(k, n) for k, n, m, g in sea if hit(m) and g.Intersection(box).Intersects(near)]
    top = max((v for v, _, p in peaks if hit(p.GetEnvelope()) and near.Intersects(p)), default=0)
    long = []
    for n, (total, parts) in rivers.items():
        if total >= 600 and (k := sum(length(near.Intersection(g)) for b, g in parts if hit(b))) > 20:
            long.append((round(total), n, round(k)))
    a = cover(rs)
    land = (weight * a).sum() or 1
    share = lambda z: float((weight * (a & z)).sum() / land)  # noqa: E731
    lats = [p[1] for r in rs for p in r]
    iso = info[i][0]
    names = CAPITALS.get(i)
    own = [q for q in cities[iso] if (any(n in (q['en'], *q['alt'].split(',')) for n in names) if names else q['capital'])]
    capitals = []
    for n in names or [q['en'] for q in own[:1]]:
        q = max((q for q in own if n in (q['en'], *q['alt'].split(','))), key=lambda q: q['n'], default=None)
        capitals.append({'en': n, 'ka': (ka.get((iso, q['en'])) if q else None) or CAPITAL_NAMES.get(n), 'km': round(to_sea(q['at']), 1) if q else None})
    lon0, lat0 = np.arange(W) >= W // 2, np.arange(H) < H // 2
    return {
        'id': i, 'iso': iso, 'en': c['en'], 'ka': c['ka'], 'km2': c['km2'], 'continent': c['continent'],
        'equator_deg': 0 if min(lats) <= 0 <= max(lats) else round(min(map(abs, lats)), 2),
        'half': {'E': share(lon0[None, :]), 'W': share(~lon0[None, :]), 'N': share(lat0[:, None]), 'S': share(~lat0[:, None])},
        'waters': waters, 'top': top, 'rivers': sorted(long, reverse=True),
        'desert': share(desert), 'tropics': share(tropics), 'unknown': share(unknown), 'capitals': capitals,
        'borders': borders(i),
        'people': int(info[i][7]), 'city': max((q['n'] for q in cities[iso]), default=0),
    }  # fmt: skip


def answers(m):
    """Every card, or None where the measure is too near the limit and nobody has settled it."""
    i = m['id']
    between = lambda v, lo, mid, hi: None if lo <= v <= hi else v > mid  # noqa: E731
    waters = [(k, n) for k, n in m['waters'] if n not in ('Caspian Sea', 'Garabogaz Bay')]
    long = [r for r in m['rivers'] if r[0] >= 600]
    out = {
        'sea': bool(waters),
        'ocean': any(k == 'ocean' or n in OPEN for k, n in waters),
        'equator': m['equator_deg'] <= 10 if abs(m['equator_deg'] - 10) > 0.1 else None,
        'mountains': m['top'] >= 3000,
        'desert': i in DESERTS if (m['desert'] * m['km2'] >= 10000) == (i in DESERTS) else None,
        'river': long[0][0] > 1200 if long and not 900 <= long[0][0] <= 1200 else (None if long else False),
        'tropics': True if m['tropics'] > 0.6 or (m['tropics'] > 0.5 and m['tropics'] + m['unknown'] > 0.6) else False if m['tropics'] + m['unknown'] < 0.45 else None,
        'georgia': 'GEO' in m['borders'],
        'neighbours': len(m['borders']) > 3,
        'island': i in ISLANDS,
        'people': between(m['people'], 9.3e6, 1e7, 10.05e6),
        'seaside': any(k['km'] <= 15 for k in m['capitals']) if all(k['km'] is not None for k in m['capitals']) else None,
        'million': between(m['city'], 0.6e6, 1e6, 1.0e6),
    }
    for card, by_hand in DECISIONS.items():
        if i in by_hand:
            out[card] = by_hand[i][0]
    return out


if __name__ == '__main__':
    with Pool(6) as pool:
        found = sorted(pool.imap_unordered(measure, sorted((c for c in world if c['km2'] >= SMALLEST and c['id'] != 'VAT'),
                       key=lambda c: -len(str(c['rings'])))), key=lambda m: m['id'])  # fmt: skip
    listed = collections.defaultdict(set)
    title = {}
    for s in json.load(open(f'{D}/whc001.json', encoding='utf8')):
        title[s['id_no']] = s
        for iso in s['iso_codes'] or []:
            listed[iso] |= {'Cultural', 'Natural'} if s['category'] == 'Mixed' else {s['category']}
    countries, sites, left = [], {}, {}
    for m in found:
        a = answers(m)
        why = [k for k, v in a.items() if v is None]
        if m['id'] in OUT:
            why.append(OUT[m['id']])
        why += [f"no Georgian name: {k['en']}" for k in m['capitals'] if not k['ka']]
        cultural, natural = 'Cultural' in listed[m['iso']], 'Natural' in listed[m['iso']]
        landmark = LANDMARKS.get(m['id'])
        if (cultural or natural) and not landmark and not why:
            why.append('no landmark chosen')
        if landmark and m['iso'] not in title[landmark[0]]['iso_codes']:
            raise SystemExit(f"{m['id']}: landmark {landmark[0]} is not in this country")
        if why:
            left[m['id']] = why
            continue
        countries.append({
            'id': m['id'], 'iso': m['iso'], 'continents': CONTINENTS.get(m['id'], [m['continent']]),
            'hemispheres': [h for h in 'NSEW' if m['half'][h] >= 0.005],
            'capitals': [{'en': k['en'], 'ka': k['ka']} for k in m['capitals']], 'borders': m['borders'], **a,
        })  # fmt: skip
        sites[m['id']] = {'cultural': cultural, 'natural': natural}
        if landmark:
            sites[m['id']]['landmark'] = {'id': landmark[0], 'en': title[landmark[0]]['name_en'], 'ka': landmark[1]}
    os.makedirs(f'{A}/mystery', exist_ok=True)

    def save(name, head, key, rows):
        """One country a line, so that a change is easy to read."""
        lines = [json.dumps(r, ensure_ascii=False) if key == 'countries' else f'"{r}": ' + json.dumps(rows[r], ensure_ascii=False) for r in rows]
        a, b = '[]' if key == 'countries' else '{}'
        with open(f'{A}/mystery/{name}.json', 'w', encoding='utf8') as f:
            f.write(json.dumps(head, ensure_ascii=False, indent=1)[:-2] + f',\n "{key}": {a}\n' + ',\n'.join(lines) + f'\n{b}}}\n')

    save('countries', {
        'checked': '2026-12-31',
        'sources': [
            {'name': 'GeoNames', 'licence': 'CC BY 4.0', 'url': 'https://www.geonames.org/'},
            {'name': 'Natural Earth', 'licence': 'public domain', 'url': 'https://www.naturalearthdata.com/'},
            {'name': 'RESOLVE Ecoregions 2017', 'licence': 'CC BY 4.0', 'url': 'https://ecoregions.appspot.com/'},
        ],
    }, 'countries', countries)  # fmt: skip
    save('heritage', {
        'source': 'UNESCO World Heritage Centre, https://data.unesco.org/explore/dataset/whc001/',
        'licence': 'CC BY-SA 4.0',
        'licence_url': 'https://creativecommons.org/licenses/by-sa/4.0/',
        'changes': 'Reduced to whether a country has cultural and natural sites and one site each; Georgian names by GeoClass.',
        'checked': '2026-12-31',
    }, 'sites', sites)  # fmt: skip
    if len(sys.argv) > 2:
        json.dump({'found': found, 'left': left}, open(sys.argv[2], 'w', encoding='utf8'), ensure_ascii=False, indent=1)
    print(len(countries), 'countries;', len(left), 'left out')
    for i, why in left.items():
        print(' ', i, '; '.join(why))
