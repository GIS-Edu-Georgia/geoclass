#!/usr/bin/env python3
"""The mountain ranges of Georgia for the game "mountains, glaciers and ranges", from OpenStreetMap (ODbL).

  tool/features/build_ranges.py georgia.osm.pbf hgt_dir [review.fods]

Writes assets/features/ge_ranges.json: lines, in one part or more. A range without a Georgian name in OpenStreetMap is
not in the game, and a gap in its line stays a gap: nothing is translated, joined or guessed. SRTM (.hgt files) is only
used to check that a line runs along a crest. With a third argument also writes a table for the owner to check.
"""
import collections, glob, json, math, os, re, subprocess, sys, tempfile

import numpy as np
from osgeo import gdal, ogr

from build_glaciers import pack
from build_peaks import CLEAN, HERE, ROOT, georgian, km, outline, write_sheets
from decisions import ALSO_RANGES, HELD_RANGES, KNOWN_RANGES, MAIN_RANGE, MISSING_RANGES

gdal.UseExceptions(); ogr.UseExceptions()
gdal.SetConfigOption('GDAL_PAM_ENABLED', 'NO')

KX, KY = km(42.3)
SHORT = 5         # kilometres under which a ridge is not offered: on a map of the country it is a dot
LESS_KNOWN = 10   # kilometres from which a range is level 2 and not 3
BORDER = 1        # kilometres: a range along the state border is Georgia's too; the outline is simplified
INSIDE = 0.5      # the share of a range that has to lie in Georgia
IN_REGION = 5     # kilometres in a region, or a fifth of a short range, from which it belongs there
SIMPLE = 0.1      # kilometres the simplified line may be off
ASIDE = 1         # kilometres to each side where the ground should be lower
EDGE = re.compile(r'\s[-–]\s|\bborder\b|\bboundary\b', re.I)  # "one region - another": a border tagged as a ridge
CREST = 0.6       # the share of a line that has to be higher than both sides


def lines(pbf):
    """(osm id, georgian name, name, english, line in kilometres) of every named ridge; the main range is one relation."""
    with tempfile.TemporaryDirectory() as d:
        for layer in ('lines', 'multilinestrings'):
            subprocess.run(['ogr2ogr', '-f', 'GPKG', f'{d}/{layer}.gpkg', pbf, layer, '-where', "natural IN ('ridge', 'arete')"], check=True,
                           env={**os.environ, 'OSM_CONFIG_FILE': f'{HERE}/osmconf.ini'}, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            data = ogr.Open(f'{d}/{layer}.gpkg')
            for f in data.GetLayer(0):
                if (layer == 'lines' or int(f['osm_id']) == MAIN_RANGE[0]) and (f['name'] or f['name_ka']):
                    if layer == 'lines' and EDGE.search(f['name_ka'] or f['name']):
                        continue
                    g = f.GetGeometryRef()
                    parts = [g] if layer == 'lines' else [g.GetGeometryRef(i) for i in range(g.GetGeometryCount())]
                    yield (f['osm_id'], layer != 'lines', georgian(f['name_ka'], f['name']), f['name'], f['name_en'],
                           [[(x * KX, y * KY) for x, y, *_ in p.GetPoints()] for p in parts])


def line(points):
    one = ogr.Geometry(ogr.wkbLineString)
    for x, y in points:
        one.AddPoint_2D(x, y)
    return one


def multi(parts):
    whole = ogr.Geometry(ogr.wkbMultiLineString)
    for points in parts:
        whole.AddGeometry(line(points))
    return whole


def merged(parts):
    """The parts joined where exactly two of them meet, each stretch once, the longest first."""
    g = multi(parts)
    g = g.Union(g)
    each = [g] if g.GetGeometryType() == ogr.wkbLineString else [g.GetGeometryRef(i) for i in range(g.GetGeometryCount())]
    chains = [[p[:2] for p in e.GetPoints()] for e in each]
    key = lambda p: (round(p[0], 4), round(p[1], 4))
    ends = collections.defaultdict(list)
    for k, c in enumerate(chains):
        for p in (key(c[0]), key(c[-1])):
            ends[p].append(k)
    used, whole = set(), []

    def follow(k, p):
        """From the node p along the part k, and on for as long as there is only one way to go."""
        points = []
        while k is not None:
            used.add(k)
            c = chains[k] if key(chains[k][0]) == p else chains[k][::-1]
            points += c[1:] if points else c
            p = key(c[-1])
            k = next((j for j in ends[p] if j not in used), None) if len(ends[p]) == 2 else None
        return points
    # First from the ends and the forks; what is left then are closed circles.
    for forks in (True, False):
        for p, meet in ends.items():
            for k in meet:
                if k not in used and (len(meet) != 2 or not forks):
                    whole.append(follow(k, p))
    return sorted((line(c) for c in whole), key=lambda e: -e.Length())


def crest(g, dem, a):
    """The share of the line that is higher than the ground on both sides."""
    good = every = 0
    for part in g:
        for k in range(1, int(part.Length() / 0.5)):
            p, q = part.Value(k * 0.5 - 0.25), part.Value(k * 0.5 + 0.25)
            dx, dy = q.GetX() - p.GetX(), q.GetY() - p.GetY()
            long = math.hypot(dx, dy)
            if not long:
                continue
            x, y = (p.GetX() + q.GetX()) / 2, (p.GetY() + q.GetY()) / 2

            def height(side):
                lon, lat = (x - side * dy / long) / KX, (y + side * dx / long) / KY
                c, r = int((lon - dem[0]) / dem[1]), int((lat - dem[3]) / dem[5])
                # The highest ground within 100 m: a line drawn on a picture is not exactly on the crest.
                return float(a.ReadAsArray(c - 3, r - 3, 7, 7).max()) if side == 0 else float(a.ReadAsArray(c, r, 1, 1)[0, 0])
            top = height(0)
            every += 1
            good += top > height(ASIDE) and top > height(-ASIDE)
    return good / every if every else 0


def main():
    pbf, hgt = sys.argv[1:3]
    units = json.load(open(f'{ROOT}/assets/ge_units.json'))['regions']
    lands = [(u['id'], u['ka'], outline(u['rings']).Buffer(BORDER)) for u in units]
    country = lands[0][2].Clone()
    for *_, land in lands[1:]:
        country = country.Union(land)
    dem = gdal.BuildVRT('', sorted(glob.glob(f'{hgt}/*.hgt')))

    groups, foreign = collections.defaultdict(list), collections.defaultdict(list)
    for osm, relation, ka, name, en, parts in lines(pbf):
        near = multi(parts).Intersects(country)
        if near:
            (groups[ka] if ka else foreign[name]).append(dict(osm=osm, relation=relation, en=en, parts=parts))
    # The main range is taken from its relation; the ways with its name are its members.
    main_name = MAIN_RANGE[1]
    whole = [w for w in groups[main_name] if w['relation']]
    if len(whole) != 1:
        sys.exit('the relation of the main range is no longer there')
    groups[main_name] = whole
    groups.pop('კავკასიონის მთავარი წყალგამყოფი ქედი', None)

    good, held, short = [], [], []
    for ka, ways in groups.items():
        g = merged([p for w in ways for p in w['parts']])
        long = sum(p.Length() for p in g)
        inside = sum(p.Intersection(country).Length() for p in g) / long
        each = sorted(((sum(p.Intersection(land).Length() for p in g), i, name) for i, name, land in lands), reverse=True)
        r = dict(ka=ka, en=next((w['en'] for w in ways if w['en']), None), km=long, geo=g, inside=inside,
                 osm=('relation/' if ways[0]['relation'] else 'way/') + min((w['osm'] for w in ways), key=int),
                 regions=[(i, name) for l, i, name in each if l >= min(IN_REGION, long / 5)])
        why = [HELD_RANGES[ka]] if ka in HELD_RANGES else []
        if not why and long < SHORT:
            short.append(r)
            continue
        r['crest'] = crest(g, dem.GetGeoTransform(), dem)
        if not CLEAN.fullmatch(ka):
            why.append('სახელში ციფრი ან ნიშანია')
        if inside < INSIDE:
            why.append('ნახევარზე მეტი საქართველოს გარეთაა')
        if r['crest'] < CREST:
            why.append('ხაზი თხემს არ მიჰყვება')
        r['why'] = why
        (held if why else good).append(r)
    if KNOWN_RANGES - {r['ka'] for r in good}:
        sys.exit(f'no longer found: {KNOWN_RANGES - {r["ka"] for r in good}}')

    good.sort(key=lambda r: (r['ka'] not in KNOWN_RANGES, -r['km']))
    features = []
    for r in good:
        middle = r['geo'][0].Value(r['geo'][0].Length() / 2)
        shape = [[[round(x / KX, 5), round(y / KY, 5)] for x, y, *_ in p.Simplify(SIMPLE).GetPoints()] for p in r['geo']]
        r['level'] = 1 if r['ka'] in KNOWN_RANGES else 2 if r['km'] >= LESS_KNOWN else 3
        en = r['en'] if r['en'] and re.fullmatch(r"[A-Za-z][A-Za-z '\-]*", r['en']) else None
        features.append({
            'id': 'rg-' + r['osm'].split('/')[1], 'kind': 'range', 'name': {'ka': r['ka'], **({'en': en} if en else {})},
            **({'also': ALSO_RANGES[r['ka']]} if r['ka'] in ALSO_RANGES else {}),
            'at': [round(middle.GetX() / KX, 5), round(middle.GetY() / KY, 5)], 'lengthKm': round(r['km'], 1),
            'regions': [i for i, _ in r['regions']], 'level': r['level'], 'lines': shape,
        })
    assert len({f['id'] for f in features}) == len(features)
    head = {'dataset': 'ge_ranges', 'version': 1, 'sources': [{
        'id': 'osm', 'licence': 'ODbL 1.0', 'attribution': '© OpenStreetMap contributors', 'url': 'https://www.openstreetmap.org/copyright',
        'extract': re.sub(r'\D', '', os.path.basename(pbf)), 'changes': 'Ranges with a Georgian name; parts joined, lines simplified'}]}
    with open(f'{ROOT}/assets/features/ge_ranges.json', 'w') as f:
        f.write(json.dumps(head, ensure_ascii=False)[:-1] + ', "features": [\n' + ',\n'.join(pack(x) for x in features) + '\n]}\n')

    for r, f in zip(good, features):
        print(r['level'], r['ka'], '|', f['name'].get('en'), round(r['km'], 1), 'km,', len(f['lines']), 'parts', sum(map(len, f['lines'])), 'points, crest',
              round(r['crest'], 2), 'inside', round(r['inside'], 2), [n for _, n in r['regions']])
    print('held back:', [(r['ka'], round(r['km'], 1), round(r['crest'], 2), r['why']) for r in held])
    print('under', SHORT, 'km:', len(short), [r['ka'] for r in short])
    others = []
    beside = good[0]['geo'][0].Buffer(BORDER)  # the main range, whose parts have names in other languages too
    for name, ways in foreign.items():
        g = multi([p for w in ways for p in w['parts']])
        if g.Length() < SHORT or g.Intersection(beside).Length() > g.Length() / 2:
            continue
        if g.Intersection(country).Length() >= g.Length() * INSIDE:
            others.append((g.Length(), name, f'https://www.openstreetmap.org/way/{ways[0]["osm"]}'))
    others.sort(reverse=True)
    print('no Georgian name:', [(n, round(l)) for l, n, _ in others])
    if len(sys.argv) > 3:
        review(sys.argv[3], good, held, short, others)


def review(path, good, held, short, others):
    place = lambda r: ', '.join(n for _, n in r['regions']) + (' (საზღვარი)' if r['inside'] < 0.99 else '')
    link = lambda r: f'https://www.openstreetmap.org/{r["osm"]}'
    write_sheets(path, [
        ('როგორ შევავსო', ['ფურცელი', 'რა არის', 'რა უნდა გააკეთო'], [
            ['1 თამაშშია', 'ქედები, რომლებიც თამაშში შევიდა', 'ყვითელ უჯრებში ჩაწერე „კი“ ან „არა“; შეცდომა თუ არის, სწორი სახელი'],
            ['2 გასარკვევი', 'თამაშში არ შედის, სანამ არ გაირკვევა', 'თუ გინდა რომ შევიდეს, ჩაწერე სწორი სახელი'],
            ['3 ქართული სახელი აკლია', 'OSM-ში ხაზი არის, სახელი მხოლოდ სხვა ენაზეა', 'თუ ქართული სახელი იცი, ჩაწერე; ვარაუდით არაფერი შევსებულა'],
            ['4 ხაზი აკლია', 'დიდი ქედები, რომელთა ქართულსახელიანი ხაზი OSM-ში არ არის. სია ზოგადი ცოდნით არის შედგენილი და შესამოწმებელია', 'ჩაწერე „კი“, თუ თამაშში გინდა; ხაზი დასახაზი იქნება'],
            ['მაგალითი', 'რაჭის ქედი', 'კი'],
            ['სვეტი „თხემზე“', 'ხაზის რა ნაწილია ორივე მხარის რელიეფზე მაღლა (SRTM, 1 კმ-ის დაშორებით)', 'მხოლოდ შედარებისთვის; დაბალი რიცხვი ნიშნავს, რომ ხაზი რუკაზე განსაკუთრებით უნდა შემოწმდეს'],
        ], ()),
        ('1 თამაშშია', ['სახელი', 'ინგლისურად', 'მიიღება აგრეთვე', 'სიაში', 'სიგრძე, კმ', 'თხემზე, %', 'მხარე', 'დასტური (კი / არა)', 'სწორი სახელი', 'რუკაზე'],
         [[r['ka'], r['en'] or '', ', '.join(ALSO_RANGES.get(r['ka'], [])), {1: 'ცნობილი', 2: 'ნაკლებად ცნობილი', 3: 'დანარჩენი'}[r['level']],
           round(r['km'], 1), round(100 * r['crest']), place(r), '', '', link(r)] for r in good], (7, 8)),
        ('2 გასარკვევი', ['სახელი', 'რა არის გასარკვევი', 'ინგლისურად', 'სიგრძე, კმ', 'მხარე', 'სწორი სახელი', 'რუკაზე'],
         [[r['ka'], '; '.join(r['why']), r['en'] or '', round(r['km'], 1), place(r), '', link(r)] for r in held]
         + [[r['ka'], f'{SHORT} კმ-ზე მოკლეა', r['en'] or '', round(r['km'], 1), place(r), '', link(r)] for r in sorted(short, key=lambda r: -r['km'])], (5,)),
        ('3 ქართული სახელი აკლია', ['სახელი OSM-ში', 'სიგრძე, კმ', 'ქართული სახელი', 'რუკაზე'], [[n, round(l, 1), '', u] for l, n, u in others], (2,)),
        ('4 ხაზი აკლია', ['სახელი', 'თამაშში მინდა (კი / არა)', 'სწორი სახელი'], [[n, '', ''] for n in MISSING_RANGES], (1, 2)),
    ])


if __name__ == '__main__':
    main()
