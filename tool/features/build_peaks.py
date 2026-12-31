#!/usr/bin/env python3
"""The peaks of Georgia for the game "mountains, glaciers and ranges", from OpenStreetMap.

  tool/features/build_peaks.py georgia.osm.pbf hgt_dir [review.fods]

Writes assets/features/ge_peaks.json and, if asked, a table for the owner to check. A peak without a Georgian name or a
height in OpenStreetMap is not in the game: nothing is transliterated or guessed. Heights are compared with SRTM (.hgt
files) and only compared: the height in the file is OpenStreetMap's. Needs GDAL with its OSM driver, and numpy.
"""
import collections, glob, json, math, os, re, subprocess, sys, tempfile
from xml.sax.saxutils import escape

import numpy as np
from osgeo import gdal, ogr

from decisions import ALSO, KNOWN, SHARP

gdal.UseExceptions(); ogr.UseExceptions()
gdal.SetConfigOption('GDAL_PAM_ENABLED', 'NO')
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, '../..')

BORDER = 300      # metres: a summit the state border runs over is Georgia's too; the outline is simplified to 100 m
SHARED = 300      # metres: a summit this near another region belongs to both
LOWER, HIGHER = 50, 100  # metres OpenStreetMap may be under and over the highest SRTM cell around

GEORGIAN = re.compile(r'[ა-ჰ]')
CLEAN = re.compile(r'[ა-ჰ][ა-ჰ \-]*')
HEIGHT = re.compile(r'(\d{2,4}(?:[.,]\d+)?)\s*(?:m|მ)?')


def georgian(ka, name):
    """The Georgian name as written in OpenStreetMap, or None."""
    for n in (ka, name):
        for part in re.split(r'\s*[;/]\s*|\s+-\s+', (n or '').strip()):
            if GEORGIAN.search(part) and not re.search(r'[A-Za-zЀ-ӿ\u0530-\u058f]', part):
                return part.strip()
    return None


def tidy(name):
    """Without 'mountain' shortened before the name and the height written after it."""
    name = re.sub(r'^მთ?\.\s*', '', name)
    name = re.sub(r'^მთა\s+(?=\S)', '', name)
    return re.sub(r'\s*,\s*\d{3,4}\s*მ?$', '', name).strip()


def km(lat):
    return 111.32 * math.cos(math.radians(lat)), 110.57


def outline(rings):
    """A region in kilometres, near enough to true within Georgia."""
    kx, ky = km(42.3)
    whole = ogr.Geometry(ogr.wkbMultiPolygon)
    for ring in rings:
        line = ogr.Geometry(ogr.wkbLinearRing)
        for lon, lat in [*ring, ring[0]]:
            line.AddPoint_2D(lon * kx, lat * ky)
        poly = ogr.Geometry(ogr.wkbPolygon)
        poly.AddGeometry(line)
        whole.AddGeometry(poly)
    return whole.Buffer(0)


def read(pbf):
    with tempfile.TemporaryDirectory() as d:
        out = f'{d}/points.jsonl'
        subprocess.run(['ogr2ogr', '-f', 'GeoJSONSeq', out, pbf, 'points', '-where', "natural IN ('peak', 'volcano')"],
                       check=True, env={**os.environ, 'OSM_CONFIG_FILE': f'{HERE}/osmconf.ini'}, stdout=subprocess.DEVNULL)
        for line in open(out):
            f = json.loads(line.strip('\x1e\n '))
            yield f['geometry']['coordinates'], f['properties']


def main():
    pbf, hgt = sys.argv[1:3]
    units = json.load(open(f'{ROOT}/assets/ge_units.json'))['regions']
    lands = [(u['id'], u['ka'], outline(u['rings'])) for u in units]
    dem = gdal.BuildVRT('', sorted(glob.glob(f'{hgt}/*.hgt')))
    gx, sx, _, gy, _, sy = dem.GetGeoTransform()
    kx, ky = km(42.3)

    rows, unnamed = [], []
    for (lon, lat), a in read(pbf):
        p = ogr.CreateGeometryFromWkt(f'POINT({lon * kx} {lat * ky})')
        away = sorted((g.Distance(p) * 1000, i, ka) for i, ka, g in lands)
        if away[0][0] > BORDER:
            continue
        m = HEIGHT.fullmatch((a.get('ele') or '').strip())
        ele = float(m[1].replace(',', '.')) if m else None
        osm = int(a['osm_id'])
        written = georgian(a.get('name_ka'), a.get('name'))
        row = dict(osm=osm, lon=lon, lat=lat, ele=ele, regions=[(i, ka) for d, i, ka in away if d <= SHARED], border=away[0][0] > 0,
                   en=a.get('name_en'), other=a.get('name'), known=bool(a.get('wikidata')), written=written)
        if not written:
            if a.get('name'):
                unnamed.append(row)
            continue
        row['name'] = tidy(written)
        c, r = int((lon - gx) / sx), int((lat - gy) / sy)
        around = dem.ReadAsArray(c - 4, r - 4, 9, 9).astype(float)
        around[around < -100] = np.nan
        row['srtm'] = round(float(np.nanmax(around)))
        rows.append(row)

    count = collections.Counter((r['name'], i) for r in rows for i, _ in r['regions'])
    for r in rows:
        why = []
        if r['ele'] is None:
            why.append('სიმაღლე არ წერია')
        elif not -LOWER <= r['ele'] - r['srtm'] <= HIGHER and r['osm'] not in SHARP:
            why.append('სიმაღლე რელიეფს არ ემთხვევა')
        if not CLEAN.fullmatch(r['name']):
            why.append('სახელში ციფრი ან ნიშანია')
        if r['name'].endswith('მტა'):
            why.append('სახელში ალბათ შეცდომაა: „მტა“')
        if r['name'] in ('მწვერვალი', 'მთა'):
            why.append('სახელი არ არის')
        if any(count[r['name'], i] > 1 for i, _ in r['regions']):
            why.append('იმავე მხარეში მეორეც არის ამ სახელით')
        r['why'] = why
        r['level'] = 1 if r['osm'] in KNOWN else 2 if r['known'] else 3
    for osm, name in KNOWN.items():
        r = next((r for r in rows if r['osm'] == osm), None)
        # A known summit with a namesake in its region stays, and the namesake goes.
        if not r or r['name'] != name:
            sys.exit(f'{name} ({osm}) is no longer in OpenStreetMap under this name: {r and r["name"]}')
        r['why'] = [w for w in r['why'] if 'მეორეც' not in w]

    rows.sort(key=lambda r: (r['level'], -(r['ele'] or 0), r['osm']))
    good = [r for r in rows if not r['why']]
    features = [{
        'id': f'osm-{r["osm"]}', 'kind': 'peak',
        'name': {'ka': r['name'], **({'en': r['en']} if r['en'] and re.fullmatch(r"[A-Za-z][A-Za-z '\-]*", r['en']) else {})},
        **({'also': ALSO[r['osm']]} if r['osm'] in ALSO else {}),
        'at': [round(r['lon'], 5), round(r['lat'], 5)], 'elevationM': round(r['ele']), 'regions': [i for i, _ in r['regions']],
        'level': r['level'], 'from': {'geometry': 'osm', 'name': 'osm', 'elevation': 'osm'},
    } for r in good]
    head = {'dataset': 'ge_peaks', 'version': 1, 'sources': [{
        'id': 'osm', 'licence': 'ODbL 1.0', 'attribution': '© OpenStreetMap contributors',
        'url': 'https://www.openstreetmap.org/copyright', 'extract': re.sub(r'\D', '', os.path.basename(pbf))}]}
    os.makedirs(f'{ROOT}/assets/features', exist_ok=True)
    with open(f'{ROOT}/assets/features/ge_peaks.json', 'w') as f:
        f.write(json.dumps(head, ensure_ascii=False)[:-1] + ', "features": [\n')
        f.write(',\n'.join(json.dumps(x, ensure_ascii=False, separators=(',', ':')) for x in features) + '\n]}\n')

    print(len(rows), 'with a Georgian name;', len(good), 'pass;', collections.Counter(r['level'] for r in good))
    print(collections.Counter(w for r in rows for w in r['why']))
    print('known but held back:', [(r['name'], r['why']) for r in rows if r['level'] == 1 and r['why']])
    print(collections.Counter(ka for r in good for _, ka in r['regions']))
    print(len(unnamed), 'named, but not in Georgian;', collections.Counter(r['regions'][0][1] for r in unnamed))
    if len(sys.argv) > 3:
        unnamed.sort(key=lambda r: (not r['known'], -(r['ele'] or 0)))
        review(sys.argv[3], good, [r for r in rows if r['why']], unnamed)


def review(path, good, held, unnamed):
    """The table for the owner, as a flat OpenDocument sheet; LibreOffice turns it into .xlsx."""
    def link(r):
        return f'https://www.openstreetmap.org/node/{r["osm"]}'

    place = lambda r: ', '.join(ka for _, ka in r['regions']) + (' (საზღვარი)' if r['border'] else '')
    first = ['სახელი', 'მიიღება აგრეთვე', 'სიმაღლე, მ', 'რელიეფით, მ', 'მხარე', 'დასტური (კი / არა)', 'სწორი სახელი', 'სწორი სიმაღლე', 'რუკაზე']
    line = lambda r: [r['name'], ', '.join(ALSO.get(r['osm'], [])), r['ele'], r['srtm'], place(r), '', '', '', link(r)]
    sheets = [
        ('როგორ შევავსო', ['ფურცელი', 'რა არის', 'რა უნდა გააკეთო'], [
            ['1 ცნობილი', 'შემოთავაზებული მთავარი სია', 'ყვითელ უჯრებში ჩაწერე „კი“ ან „არა“; შეცდომა თუ არის, სწორი სახელი ან სიმაღლე'],
            ['2 დანარჩენი', 'შემოწმება გაიარა და თამაშში შევა', 'მხოლოდ შეცდომა ჩაწერე; ცარიელი უჯრა ნიშნავს, რომ რჩება'],
            ['3 გასარკვევი', 'თამაშში არ შედის, სანამ არ გაირკვევა', 'თუ გინდა რომ შევიდეს, ჩაწერე სწორი სახელი ან სიმაღლე'],
            ['4 ქართული სახელი აკლია', 'OSM-ში სახელი მხოლოდ სხვა ენაზეა', 'თუ ქართული სახელი იცი, ჩაწერე; ვარაუდით არაფერი შევსებულა'],
            ['მაგალითი', 'დიდი აბული, 3300 მ', 'კი'],
            ['სვეტი „სიმაღლე“', 'OpenStreetMap-ის რიცხვი, 2026-12-23', 'სახელმძღვანელოში შეიძლება სხვა რიცხვი იყოს'],
            ['სვეტი „რელიეფით“', 'უმაღლესი წერტილი ახლოს, SRTM 30 მ', 'მხოლოდ შედარებისთვის; წვეტიან მთაზე ჩვეულებრივ ნაკლებია'],
        ], ()),
        ('1 ცნობილი', first, [line(r) for r in good if r['level'] == 1], (5, 6, 7)),
        ('2 დანარჩენი', first, [line(r) for r in good if r['level'] > 1], (5, 6, 7)),
        ('3 გასარკვევი', ['სახელი', 'რა არის გასარკვევი', *first[2:]],
         [[r['written'], '; '.join(r['why']), *line(r)[2:]] for r in held], (5, 6, 7)),
        ('4 ქართული სახელი აკლია', ['სახელი OSM-ში', 'ინგლისურად', 'სიმაღლე, მ', 'მხარე', 'ქართული სახელი', 'რუკაზე'],
         [[r['other'], r['en'] or '', r['ele'], place(r), '', link(r)] for r in unnamed], (4,)),
    ]
    write_sheets(path, sheets)


def write_sheets(path, sheets):
    """Sheets of (title, header, lines, numbers of the columns to fill in) as one flat OpenDocument file."""
    widths = {'მხარე': 6.5, 'რუკაზე': 9, 'რა არის გასარკვევი': 8, 'სახელი': 6, 'სახელი OSM-ში': 6, 'რა არის': 9, 'რა უნდა გააკეთო': 15, 'ფურცელი': 6}

    def cell(v, style):
        if isinstance(v, float) or isinstance(v, int):
            return f'<table:table-cell table:style-name="{style}" office:value-type="float" office:value="{v:g}"><text:p>{v:g}</text:p></table:table-cell>'.replace(f'{v:g}', repr(round(v, 1)))
        text = escape(str(v or ''))
        if text.startswith('https://'):
            text = f'<text:a xlink:href="{text}">{text}</text:a>'
        return f'<table:table-cell table:style-name="{style}" office:value-type="string"><text:p>{text}</text:p></table:table-cell>'

    body, cols = [], []
    for title, header, lines, fill in sheets:
        body.append(f'<table:table table:name="{title}">')
        for h in header:
            w = widths.get(h, 4)
            if w not in cols:
                cols.append(w)
            body.append(f'<table:table-column table:style-name="w{cols.index(w)}"/>')
        body.append('<table:table-header-rows><table:table-row>' + ''.join(cell(h, 'head') for h in header) + '</table:table-row></table:table-header-rows>')
        for values in lines:
            body.append('<table:table-row>' + ''.join(cell(v, 'fill' if k in fill else 'text') for k, v in enumerate(values)) + '</table:table-row>')
        body.append('</table:table>')
    font = '<style:text-properties style:font-name="Arial" fo:font-family="Arial" fo:font-size="10pt"%s/>'
    styles = ''.join(f'<style:style style:name="w{k}" style:family="table-column"><style:table-column-properties style:column-width="{w}cm"/></style:style>'
                     for k, w in enumerate(cols))
    for name, colour, bold in (('text', '', ''), ('fill', '#fff7c2', ''), ('head', '#dbe9e1', ' fo:font-weight="bold"')):
        back = f' fo:background-color="{colour}"' if colour else ''
        styles += (f'<style:style style:name="{name}" style:family="table-cell"><style:table-cell-properties fo:wrap-option="wrap" '
                   f'fo:border="0.5pt solid #cccccc"{back}/>{font % bold}</style:style>')
    with open(path, 'w') as f:
        f.write('<?xml version="1.0" encoding="UTF-8"?><office:document xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
                'xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0" xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" '
                'xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0" xmlns:fo="urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0" '
                'xmlns:xlink="http://www.w3.org/1999/xlink" office:version="1.2" office:mimetype="application/vnd.oasis.opendocument.spreadsheet">'
                f'<office:automatic-styles>{styles}</office:automatic-styles><office:body><office:spreadsheet>{"".join(body)}'
                '</office:spreadsheet></office:body></office:document>')


if __name__ == '__main__':
    main()
