#!/usr/bin/env python3
"""The glaciers of Georgia for the game "mountains, glaciers and ranges".

  tool/features/build_glaciers.py CAU_GLAC_GEO_2020.shp georgia.osm.pbf [review.fods]

The outlines and their year are from Tielidze et al. 2021 (CC BY 4.0), the names from OpenStreetMap (ODbL), so they go
to two files: assets/features/ge_glaciers.json and ge_glacier_names.json. A glacier gets the name of the OpenStreetMap
glacier it shares most of its area with. Without a Georgian name there it is not in the game: nothing is transliterated
or guessed. The year of an outline is that of the satellite pictures it was drawn from: of the inventory's "2020" some
are from 2019. With a third argument also writes a table for the owner to check.
"""
import collections, json, os, re, subprocess, sys, tempfile

from osgeo import gdal, ogr, osr

from build_peaks import HERE, ROOT, georgian, km, outline, write_sheets
from decisions import ALSO_GLACIERS, KNOWN_GLACIERS

gdal.UseExceptions(); ogr.UseExceptions()
gdal.SetConfigOption('GDAL_PAM_ENABLED', 'NO')

KX, KY = km(42.3)
INSIDE = 0.5      # the share of a glacier that has to lie in Georgia
SHARED = 0.1      # the share in another region from which it belongs to both
SAME = 0.3        # the share of the smaller of two outlines they must have in common to be the same glacier
SIMPLE = 0.03     # kilometres the simplified outline may be off
SPECK = 0.02      # square kilometres under which a part of a glacier is left out
CASE = re.compile(r'\S+(?:ის|ას|ოს|უს)')  # "of ...", with the word "glacier" missing


def flat(g, x=1.0, y=1.0):
    """Without heights, scaled; valid."""
    g = g.Clone()
    g.FlattenTo2D()

    def move(part):
        for i in range(part.GetGeometryCount()):
            move(part.GetGeometryRef(i))
        if part.GetGeometryCount() == 0:
            for i in range(part.GetPointCount()):
                part.SetPoint_2D(i, part.GetX(i) * x, part.GetY(i) * y)
    move(g)
    return g.Buffer(0)


def parts(g):
    if g.GetGeometryType() == ogr.wkbPolygon:
        return [g.Clone()]
    return [g.GetGeometryRef(i).Clone() for i in range(g.GetGeometryCount())]


def common(a, b):
    """The area two shapes share; those that only touch share none."""
    if not a.Intersects(b):
        return 0
    g = a.Intersection(b)
    return g.Area() if g.GetDimension() == 2 else 0


def outlines(path):
    """Every glacier of the inventory in kilometres, with its own fields."""
    data = ogr.Open(path)
    layer = data.GetLayer(0)
    wgs = osr.SpatialReference(); wgs.ImportFromEPSG(4326); wgs.SetAxisMappingStrategy(osr.OAMS_TRADITIONAL_GIS_ORDER)
    own = layer.GetSpatialRef(); own.SetAxisMappingStrategy(osr.OAMS_TRADITIONAL_GIS_ORDER)
    turn = osr.CoordinateTransformation(own, wgs)
    for f in layer:
        g = f.GetGeometryRef().Clone()
        g.Transform(turn)
        yield flat(g, KX, KY), f.items()


def named(pbf):
    """OpenStreetMap's glaciers with any name."""
    with tempfile.TemporaryDirectory() as d:
        subprocess.run(['ogr2ogr', '-f', 'GPKG', f'{d}/g.gpkg', pbf, 'multipolygons', '-where', "natural = 'glacier'"], check=True,
                       env={**os.environ, 'OSM_CONFIG_FILE': f'{HERE}/osmconf.ini'}, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        data = ogr.Open(f'{d}/g.gpkg')
        for f in data.GetLayer(0):
            if f['name'] or f['name_ka']:
                way = f['osm_way_id'] if 'osm_way_id' in f.keys() else None
                yield dict(osm=f'relation/{f["osm_id"]}' if f['osm_id'] else f'way/{way}', ka=georgian(f['name_ka'], f['name']),
                           other=f['name'], en=f['name_en'], geo=flat(f.GetGeometryRef(), KX, KY))


def years(fields):
    """"2020", or "2019–2020" when pictures of both years were used."""
    seen = sorted(set(re.findall(r'\b(20\d\d)-\d\d-\d\d', fields['data'])))
    return '–'.join(dict.fromkeys((seen[0], seen[-1])))


def shares(g, lands):
    """The regions a glacier lies in and what share of it is in Georgia at all."""
    each = sorted(((common(land, g) / g.Area(), i, ka) for i, ka, land in lands), reverse=True)
    return [(i, ka) for s, i, ka in each if s >= SHARED], sum(s for s, _, _ in each)


def polygon(points):
    ring = ogr.Geometry(ogr.wkbLinearRing)
    for x, y in [*points, points[0]]:
        ring.AddPoint_2D(x, y)
    area = ogr.Geometry(ogr.wkbPolygon)
    area.AddGeometry(ring)
    return area


def drawable(g):
    """Rings of [lon, lat] for the game: simplified, without specks and the rocks inside."""
    rings = []
    todo = [(p, 0) for p in parts(g.SimplifyPreserveTopology(SIMPLE))]
    while todo:
        part, turns = todo.pop()
        points = [[round(x / KX, 5), round(y / KY, 5)] for x, y, *_ in part.GetGeometryRef(0).GetPoints()[:-1]]
        points = [p for k, p in enumerate(points) if p != points[k - 1]]
        if len(points) < 3 or polygon([(x * KX, y * KY) for x, y in points]).Area() < SPECK:
            continue
        # Rounding and dropping the rocks may make a ring touch or cross itself: then it is taken apart and tried again.
        gdal.PushErrorHandler('CPLQuietErrorHandler')
        whole = polygon(points).IsValid()
        gdal.PopErrorHandler()
        if whole:
            rings.append((polygon(points).Area(), points))
        elif turns < 5:
            again = polygon([(x * KX, y * KY) for x, y in points]).Buffer(0.001).Buffer(-0.001)
            todo += [(p, turns + 1) for p in parts(again)]
        else:
            sys.exit(f'an outline that crosses itself: {points[0]}')
    return [r for _, r in sorted(rings, key=lambda r: -r[0])]


def main():
    shp, pbf = sys.argv[1:3]
    units = json.load(open(f'{ROOT}/assets/ge_units.json'))['regions']
    lands = [(u['id'], u['ka'], outline(u['rings'])) for u in units]
    west, east = min(l.GetEnvelope()[0] for *_, l in lands), max(l.GetEnvelope()[1] for *_, l in lands)
    south, north = min(l.GetEnvelope()[2] for *_, l in lands), max(l.GetEnvelope()[3] for *_, l in lands)

    ours = []
    for g, fields in outlines(shp):
        a, b, c, d = g.GetEnvelope()
        if b < west or a > east or d < south or c > north or g.Area() == 0:
            continue
        regions, inside = shares(g, lands)
        if inside >= INSIDE:
            ours.append(dict(geo=g, fields=fields, km2=fields['SHAPE_Area'] / 1e6, year=years(fields), regions=regions, inside=inside, names=[]))

    lost = []
    for n in named(pbf):
        both = [(common(n['geo'], o['geo']), k) for k, o in enumerate(ours)] or [(0, 0)]
        most, k = max(both)
        if most >= SAME * min(n['geo'].Area(), ours[k]['km2']):
            ours[k]['names'].append((most, n))
        elif shares(n['geo'], lands)[1] >= INSIDE:
            lost.append(n)

    good, held, bare = [], [], []
    for o in ours:
        o['names'].sort(key=lambda n: -n[0])
        o['all'] = [n for _, n in o['names']]
        first = next((n for n in o['all'] if n['ka']), None)
        o['ka'] = first and first['ka']
        o['en'], o['osm'] = (first or (o['all'] or [{}])[0]).get('en'), (first or (o['all'] or [{}])[0]).get('osm')
        o['why'] = []
        if not o['ka']:
            bare.append(o)
            continue
        if CASE.fullmatch(o['ka']) and o['ka'] not in ALSO_GLACIERS:
            o['why'].append('სახელი დაუსრულებელია: „ვისი? რისი?“')
        if o['ka'] not in ALSO_GLACIERS and not o['why']:
            o['why'].append('ახალი სახელია, decisions.py-ში არ წერია')
        if sum(1 for n in o['all'] if n['ka']) > 1:
            o['more'] = ', '.join(n['ka'] for n in o['all'][1:] if n['ka'])
        o['rings'] = drawable(o['geo'])
        if not o['rings']:
            o['why'].append('ძალიან პატარაა')
        (held if o['why'] else good).append(o)
    twice = collections.Counter((o['ka'], i) for o in good for i, _ in o['regions'])
    missing = set(KNOWN_GLACIERS) - {o['ka'] for o in good}
    if missing:
        sys.exit(f'no longer found: {missing}')

    good.sort(key=lambda o: (o['ka'] not in KNOWN_GLACIERS, -o['km2']))
    features, names = [], {}
    for o in good:
        key = 'gl-' + o['osm'].split('/')[1]
        assert key not in names, key
        inside = o['geo'].PointOnSurface()
        big = max(parts(o['geo']), key=lambda p: p.Area()).PointOnSurface() if len(parts(o['geo'])) > 1 else inside
        features.append({
            'id': key, 'kind': 'glacier', 'at': [round(big.GetX() / KX, 4), round(big.GetY() / KY, 4)], 'areaKm2': round(o['km2'], 2),
            'observed': o['year'], 'regions': [i for i, _ in o['regions']], 'level': 1 if o['ka'] in KNOWN_GLACIERS else 2, 'rings': o['rings'],
        })
        en = o['en'] if o['en'] and re.fullmatch(r"[A-Za-z][A-Za-z '\-]*", o['en']) else None
        names[key] = {'ka': o['ka'], **({'en': en} if en else {}), 'also': ALSO_GLACIERS[o['ka']]}

    write('ge_glaciers', {'dataset': 'ge_glaciers', 'version': 1, 'sources': [{
        'id': 'tielidze2021', 'licence': 'CC BY 4.0', 'url': 'https://doi.org/10.5281/zenodo.5116329',
        'attribution': 'Tielidze, L., Nosenko, G., Khromova, T., Paul, F. (2021). Glacier inventory for the Greater Caucasus (2000-2020)',
        'changes': 'Glaciers of Georgia with a Georgian name; outlines simplified, small parts and rocks inside left out'}]},
        '"features": [\n' + ',\n'.join(pack(f) for f in features) + '\n]')
    write('ge_glacier_names', {'dataset': 'ge_glacier_names', 'version': 1, 'sources': [{
        'id': 'osm', 'licence': 'ODbL 1.0', 'attribution': '© OpenStreetMap contributors',
        'url': 'https://www.openstreetmap.org/copyright', 'extract': re.sub(r'\D', '', os.path.basename(pbf))}]},
        '"names": {\n' + ',\n'.join(f'"{k}": {pack(n)}' for k, n in names.items()) + '\n}')

    print(len(ours), 'glaciers in Georgia,', round(sum(o['km2'] for o in ours), 1), 'km²;', len(good), 'in the game,',
          round(sum(o['km2'] for o in good), 1), 'km²;', sum(len(r) for f in features for r in f['rings']), 'points')
    print('held back:', [(o['ka'], o['why']) for o in held])
    print('one name twice in a region:', [k for k, n in twice.items() if n > 1])
    print('several names on one:', [(o['ka'], o['more']) for o in good if o.get('more')])
    print('names without an outline:', [n['ka'] or n['other'] for n in lost])
    print('no Georgian name, over 1 km²:', sum(o['km2'] >= 1 for o in bare))
    print(collections.Counter(ka for o in good for _, ka in o['regions']))
    if len(sys.argv) > 3:
        review(sys.argv[3], good, held, sorted(bare, key=lambda o: -o['km2']), lost)


def pack(x):
    return json.dumps(x, ensure_ascii=False, separators=(',', ':'))


def write(name, head, body):
    with open(f'{ROOT}/assets/features/{name}.json', 'w') as f:
        f.write(json.dumps(head, ensure_ascii=False)[:-1] + ', ' + body + '}\n')


def review(path, good, held, bare, lost):
    place = lambda o: ', '.join(ka for _, ka in o['regions']) + (' (საზღვარი)' if o['inside'] < 0.99 else '')
    size = lambda o: round(o['km2'], 1)

    def link(o):
        x, y = o['geo'].Centroid().GetPoint_2D()
        return f'https://www.openstreetmap.org/#map=13/{y / KY:.4f}/{x / KX:.4f}'
    source = lambda o: (o['fields']['name_eng'] or '').replace('_', ' ') if re.search('[A-Za-z]', o['fields']['name_eng'] or '') else ''
    head = ['სახელი', 'წყაროს სახელი', 'მიიღება აგრეთვე', 'სიაში', 'ფართობი, კმ²', 'კონტურის წელი', 'მხარე', 'დასტური (კი / არა)', 'სწორი სახელი', 'რუკაზე']
    line = lambda o: [o['ka'], source(o), ', '.join(ALSO_GLACIERS.get(o['ka'], [])), ('ცნობილი' if o['ka'] in KNOWN_GLACIERS else 'დანარჩენი') + ('; ამ სახელით ორია' if sum(p['ka'] == o['ka'] for p in good) > 1 else ''),
                      size(o), o['year'], place(o), '', '', link(o)]
    write_sheets(path, [
        ('როგორ შევავსო', ['ფურცელი', 'რა არის', 'რა უნდა გააკეთო'], [
            ['1 თამაშშია', 'მყინვარები, რომლებიც თამაშში შევიდა', 'ყვითელ უჯრებში ჩაწერე „კი“ ან „არა“; შეცდომა თუ არის, სწორი სახელი'],
            ['2 გასარკვევი', 'თამაშში არ შედის, სანამ არ გაირკვევა', 'თუ გინდა რომ შევიდეს, ჩაწერე სწორი სახელი'],
            ['3 ქართული სახელი აკლია', '1 კმ²-ზე დიდი მყინვარები, რომლებსაც OSM-ში ქართული სახელი არ აქვს', 'თუ სახელი იცი, ჩაწერე; ვარაუდით არაფერი შევსებულა'],
            ['მაგალითი', 'ადიშის მყინვარი', 'კი'],
            ['სვეტი „წყაროს სახელი“', 'ინგლისური სახელი Tielidze და სხვ., 2021 ინვენტარში', 'თუ ქართულ სახელს არ ემთხვევა, ის სტრიქონი განსაკუთრებით შეამოწმე'],
            ['სვეტი „ფართობი“', 'იმავე ინვენტარიდან, კონტურის წლისთვის', 'სახელმძღვანელოში უფრო ძველი და დიდი რიცხვი შეიძლება ეწეროს'],
        ], ()),
        ('1 თამაშშია', head, [line(o) for o in good], (7, 8)),
        ('2 გასარკვევი', ['სახელი', 'რა არის გასარკვევი', 'წყაროს სახელი', 'ფართობი, კმ²', 'მხარე', 'სწორი სახელი', 'რუკაზე'],
         [[o['ka'], '; '.join(o['why']), source(o), size(o), place(o), '', link(o)] for o in held]
         + [[n['ka'] or n['other'], '2020 წლის კონტური ვერ მოიძებნა', '', '', '', '', f'https://www.openstreetmap.org/{n["osm"]}'] for n in lost], (5,)),
        ('3 ქართული სახელი აკლია', ['წყაროს სახელი', 'სახელი OSM-ში', 'ფართობი, კმ²', 'მხარე', 'ქართული სახელი', 'რუკაზე'],
         [[source(o), ', '.join(n['other'] or '' for n in o['all']), size(o), place(o), '', link(o)] for o in bare if o['km2'] >= 1], (4,)),
    ])


if __name__ == '__main__':
    main()
