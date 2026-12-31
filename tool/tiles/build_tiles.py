#!/usr/bin/env python3
"""GeoClass's own base map of Georgia, with Georgian names, as XYZ tiles.

  tool/tiles/build_tiles.py work_dir hgt_dir out_dir --zooms 5-14 [--box west,south,east,north] [--units id,id] [--jobs 4]
                            [--plain]

work_dir comes from prepare.sh, hgt_dir holds SRTM .hgt files. Outside Georgia the tiles are transparent, and a tile
with nothing of Georgia is not written. A place without a Georgian name in OpenStreetMap gets no label: nothing is
transliterated or guessed. With --plain the map is for the game about mountains, glaciers and ranges: heights in colour,
relief, rivers and lakes, and no names, summits, glaciers, settlements or roads. Needs GDAL, numpy, pycairo and Pillow.
"""
import argparse, glob, io, json, math, os, re
from multiprocessing import Pool

import cairo
import numpy as np
from osgeo import gdal, ogr
from PIL import Image, ImageDraw, ImageFont

gdal.UseExceptions(); ogr.UseExceptions()
E = 20037508.342789244
META, PAD = 4, 64  # tiles drawn together on a side; the pixels around them that lines need to run on smoothly
FONTS = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../assets/fonts/NotoSansGeorgian-%s.ttf')

LAND, SEA, WATER = (243, 240, 231), (170, 211, 230), (170, 211, 230)
RIVER = (124, 180, 218)

GEORGIAN = re.compile(r'[\u10d0-\u10ff]')
FOREIGN = re.compile(r'[A-Za-z\u00c0-\u024f\u0370-\u052f\u0530-\u058f]')
ROMAN = re.compile(r'\b[IVXLC]+\b')


def georgian(ka, name):
    """The Georgian name, or None. Latin letters are allowed only as a Roman numeral."""
    for n in (ka, name):
        n = (n or '').split(';')[0].strip()
        if n and GEORGIAN.search(n) and not FOREIGN.search(ROMAN.sub('', n)):
            return n
    return None


def res(z):
    return 2 * E / (256 * 2 ** z)


def layer(work, name):
    ds = ogr.Open(f'{work}/{name}.gpkg')
    return ds, ds.GetLayer(0)


def shapes(work, name, box, where, fields=()):
    ds, lay = layer(work, name)
    lay.SetAttributeFilter(where)
    lay.SetSpatialFilterRect(*box)
    for f in lay:
        g = f.GetGeometryRef()
        if g is not None:
            yield (g.Clone(), *(f.GetField(x) for x in fields))


def boxed(b):
    return ogr.CreateGeometryFromWkt('POLYGON((%f %f,%f %f,%f %f,%f %f,%f %f))' % (
        b[0], b[1], b[2], b[1], b[2], b[3], b[0], b[3], b[0], b[1]))


def bounds(g):
    w, e, s, n = g.GetEnvelope()
    return w, s, e, n


def units(ids):
    """The land of these units of assets/ge_units.json, as they were before the change of units or are now."""
    data = json.load(open(os.path.join(os.path.dirname(FONTS), '../ge_units.json')))
    found = {u['id']: u for part in (data, data['before']) for u in part['regions']}
    whole = ogr.Geometry(ogr.wkbMultiPolygon)
    for ring in (ring for i in ids for ring in found[i]['rings']):
        line = ogr.Geometry(ogr.wkbLinearRing)
        for lon, lat in [*ring, ring[0]]:
            line.AddPoint_2D(lon / 180 * E, E / math.pi * math.asinh(math.tan(math.radians(lat))))
        poly = ogr.Geometry(ogr.wkbPolygon)
        poly.AddGeometry(line)
        whole.AddGeometry(poly)
    return whole.Buffer(0)


def dots(g):
    return [q[:2] for q in g.GetPoints() or ()]


def country(work):
    """Georgia with its territorial waters, and the part of it that is sea."""
    whole = next(shapes(work, 'country', (-E, -E, E, E), None))[0]
    edges = whole.Boundary()
    for g, in shapes(work, 'lines', bounds(whole), "\"natural\" = 'coastline'"):
        edges = edges.Union(g)
    parts = edges.Polygonize()
    parts = [parts.GetGeometryRef(i).Clone() for i in range(parts.GetGeometryCount())]
    west = bounds(whole)[0]
    # The sea is the largest part that reaches the western edge.
    return whole, max((g for g in parts if bounds(g)[0] < west + 1000), key=lambda g: g.Area())


# --- labels: placed once for a whole zoom, so that neighbouring tiles agree ---

def font(size, bold):
    return ImageFont.truetype(FONTS % ('Bold' if bold else 'Regular'), size)


def point_labels(work, z, box):
    """(priority, x, y, text, size, bold, colour, angle, dot) for settlements and peaks, in metres."""
    first = {'capital': 5, 'city': 6, 'town': 8, 'village': 11, 'hamlet': 13, 'suburb': 13, 'isolated_dwelling': 14,
             'quarter': 14, 'neighbourhood': 14}
    for g, ka, name, place, people, nat, ele in shapes(
            work, 'points', box, None, ('name_ka', 'name', 'place', 'population', 'natural', 'ele')):
        text = georgian(ka, name)
        if not text:
            continue
        if place in first:
            if text == 'თბილისი':
                place = 'capital'
            if z < first[place]:
                continue
            digits = re.sub(r'\D', '', str(people or ''))
            n = int(digits) if digits else 0
            size = {'capital': 17 + min(6, z - 5), 'city': 13 + min(7, z - 6), 'town': 12 + min(5, max(0, z - 8)),
                    'village': 11 + min(4, max(0, z - 11)), 'suburb': 12}.get(place, 11)
            rank = {'capital': 0, 'city': 1, 'town': 2, 'village': 3, 'suburb': 4, 'hamlet': 5}.get(place, 6)
            yield (rank, -n, text), g.GetX(), g.GetY(), text, size, rank < 3, (45, 45, 50), 0, None
        elif nat == 'peak' and z >= 12:
            h = re.match(r'\d+', str(ele or ''))
            if h and (int(h[0]) >= 2500 or z >= 13):
                yield (7, -int(h[0]), text), g.GetX(), g.GetY(), f'{text}\n{h[0]}', 11, False, (110, 75, 45), 0, 'peak'


def line_labels(work, z, box):
    """Names along rivers and streets, on the straightest stretch that holds them."""
    want = []
    if z >= 11:
        kinds = "waterway = 'river'" + (" OR waterway IN ('stream', 'canal')" if z >= 14 else '')
        want.append((8, kinds, 11, (45, 110, 160), 60000 if z < 13 else 12000))
    if z >= 14:
        kinds = "highway IN ('trunk','primary','secondary','tertiary'" + (
            ",'residential','unclassified','living_street','pedestrian')" if z >= 15 else ')')
        want.append((9, kinds, 11, (70, 65, 60), 900))
    for rank, where, size, colour, apart in want:
        placed = {}
        f = font(size, False)
        for g, ka, name in shapes(work, 'lines', box, where, ('name_ka', 'name')):
            text = georgian(ka, name)
            if not text:
                continue
            need = (f.getlength(text) + 8) * res(z)
            if g.Length() < need:
                continue
            best = None
            for k in range(max(1, min(12, int(g.Length() / need)))):
                a = g.Value(k * need)
                b = g.Value(min(g.Length(), (k + 1) * need))
                straight = a.Distance(b) / need
                if straight > (best[0] if best else .93):
                    best = straight, a, b
            if not best:
                continue
            _, a, b = best
            ax, ay, bx, by = a.GetX(), a.GetY(), b.GetX(), b.GetY()
            x, y = (ax + bx) / 2, (ay + by) / 2
            if any(math.hypot(x - u, y - v) < apart for u, v in placed.get(text, [])):
                continue
            placed.setdefault(text, []).append((x, y))
            angle = math.degrees(math.atan2(by - ay, bx - ax))
            angle = (angle + 90) % 180 - 90
            yield (rank, -g.Length(), text), x, y, text, size, False, colour, angle, None


def water_labels(work, z, box):
    if z < 10:
        return
    least = (70 * res(z)) ** 2 / 4
    for g, ka, name in shapes(work, 'land', box, f"\"natural\" = 'water' AND ST_Area(geom) > {least}", ('name_ka', 'name')):
        text = georgian(ka, name)
        if text:
            p = g.PointOnSurface()
            yield (5, -g.Area(), text), p.GetX(), p.GetY(), text, 11, False, (45, 110, 160), 0, None


def place_labels(work, z, box, whole):
    """Greedy by importance: a label that would touch a more important one is left out."""
    r, cell, grid, kept = res(z), 128, {}, []
    land = whole.CreatePreparedGeometry()
    # A summit the border runs over is Georgia's too: 160 m, which are 220 on this projection at this latitude.
    ridge = whole.Buffer(220)
    summits = ridge.CreatePreparedGeometry()
    todo = [*point_labels(work, z, box), *line_labels(work, z, box), *water_labels(work, z, box)]
    for key, x, y, text, size, bold, colour, angle, mark in sorted(todo, key=lambda t: t[0]):
        if not (summits if mark else land).Contains(ogr.CreateGeometryFromWkt(f'POINT({x} {y})')):
            continue
        f = font(size, bold)
        lines = text.split('\n')
        w, h = max(f.getlength(t) for t in lines) + 6, len(lines) * size * 1.25 + 4
        px, py = (x + E) / r, (E - y) / r
        if mark:
            py += h / 2 + 5
        c, s = abs(math.cos(math.radians(angle))), abs(math.sin(math.radians(angle)))
        bw, bh = (w * c + h * s) / 2, (w * s + h * c) / 2
        gap = 3 if key[0] < 7 else 6
        a = (px - bw - gap, py - bh - gap, px + bw + gap, py + bh + gap)
        cells = [(i, j) for i in range(int(a[0] // cell), int(a[2] // cell) + 1)
                 for j in range(int(a[1] // cell), int(a[3] // cell) + 1)]
        if any(a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3] for q in cells for b in grid.get(q, ())):
            continue
        for q in cells:
            grid.setdefault(q, []).append(a)
        kept.append((px, py, text, size, bold, colour, angle, mark, a))
    return kept


# --- drawing ---

def path(ctx, g, at):
    """Adds every line and ring of a geometry to the path."""
    n = g.GetGeometryCount()
    if n:
        for i in range(n):
            path(ctx, g.GetGeometryRef(i), at)
        return
    pts = at(dots(g)) if g.GetPointCount() > 1 else ()
    for k, q in enumerate(pts):
        (ctx.line_to if k else ctx.move_to)(*q)


def relief(hgt, box, w, h, z):
    dem = gdal.Warp('', hgt, format='MEM', dstSRS='EPSG:3857', outputBounds=box, width=w, height=h,
                    resampleAlg='cubicspline' if z >= 11 else 'average', srcNodata=-32768, dstNodata=0)
    e = dem.ReadAsArray().astype('float32')
    lat = math.atan(math.sinh((box[1] + box[3]) / 2 / E * math.pi))
    gy, gx = np.gradient(e, res(z) * math.cos(lat))
    boost = 2.2 if z < 8 else 1.6 if z < 10 else 1
    slope, way = np.arctan(boost * np.hypot(gx, gy)), np.arctan2(gy, -gx)
    az, up = math.radians(135), math.radians(50)
    light = np.sin(up) * np.cos(slope) + np.cos(up) * np.sin(slope) * np.cos(az - way)
    return np.clip(light, 0, 1) / math.sin(up)


# Height in metres and the colour of the land there. None is near white, which would look like a glacier.
HEIGHTS = [(0, (178, 206, 160)), (300, (199, 217, 167)), (800, (226, 226, 176)), (1500, (225, 203, 150)),
           (2200, (207, 174, 126)), (3000, (184, 147, 112)), (4000, (163, 128, 107)), (5200, (150, 118, 104))]


def tint(hgt, box, w, h, z):
    dem = gdal.Warp('', hgt, format='MEM', dstSRS='EPSG:3857', outputBounds=box, width=w, height=h,
                    resampleAlg='bilinear' if z >= 11 else 'average', srcNodata=-32768, dstNodata=0)
    e = dem.ReadAsArray()
    steps = [s for s, _ in HEIGHTS]
    return np.stack([np.interp(e, steps, [c[k] for _, c in HEIGHTS]) for k in (2, 1, 0)], axis=-1)


ROADS = [  # (kinds, first zoom, width at that zoom, width gained per zoom, fill)
    ("'service','track','pedestrian'", 15, 1.6, 0.8, (255, 255, 255)),
    ("'residential','unclassified','living_street'", 12, .7, 1.0, (255, 255, 255)),
    ("'tertiary','tertiary_link'", 10, .7, .8, (255, 255, 255)),
    ("'secondary','secondary_link'", 9, .8, .9, (251, 238, 170)),
    ("'primary','primary_link'", 7, .8, .75, (250, 208, 140)),
    ("'trunk','trunk_link','motorway','motorway_link'", 6, .9, .75, (238, 146, 120)),
]

STATE = {}


def start(work, hgt, out, z, whole, sea, labels, only, plain):
    gdal.SetConfigOption('GDAL_NUM_THREADS', '1')
    STATE.update(plain=plain, work=work, hgt=hgt, out=out, z=z, labels=labels, whole=ogr.CreateGeometryFromWkb(whole),
                 line=ogr.CreateGeometryFromWkb(whole).Boundary(), sea=ogr.CreateGeometryFromWkb(sea), only=only and ogr.CreateGeometryFromWkb(only))


def draw(at_tile):
    z, work = STATE['z'], STATE['work']
    tx, ty = at_tile
    r, side = res(z), META * 256 + 2 * PAD
    x0, y0 = tx * 256 - PAD, ty * 256 - PAD
    box = (x0 * r - E, E - (y0 + side) * r, (x0 + side) * r - E, E - y0 * r)
    if STATE['only'] and not STATE['only'].Intersects(boxed(box)):
        return []
    clip = STATE['whole'].Intersection(boxed(box))
    if clip.IsEmpty():
        return []

    def at(c):
        return [((x - box[0]) / r, (box[3] - y) / r) for x, y in c]

    def slim(g):
        return g.Simplify(r / 3)

    surf = cairo.ImageSurface(cairo.FORMAT_RGB24, side, side)
    ctx = cairo.Context(surf)
    ctx.set_fill_rule(cairo.FILL_RULE_EVEN_ODD)
    ctx.set_line_join(cairo.LINE_JOIN_ROUND)
    ctx.set_line_cap(cairo.LINE_CAP_ROUND)

    def colour(c, a=1.0):
        ctx.set_source_rgba(*(v / 255 for v in c), a)

    def fill(name, where, c, a=1.0, least=1.5):
        colour(c, a)
        for g, in shapes(work, name, box, f'({where}) AND ST_Area(geom) > {least * r * r}'):
            path(ctx, slim(g), at)
            ctx.fill()

    def stroke(where, c, width, a=1.0):
        colour(c, a)
        ctx.set_line_width(width)
        for g, in shapes(work, 'lines', box, where):
            path(ctx, slim(g), at)
            ctx.stroke()

    colour(LAND)
    ctx.paint()
    plain = STATE['plain']
    if not plain:
        fill('land', "\"natural\" IN ('wood') OR landuse = 'forest'", (190, 217, 174))
        fill('land', "landuse IN ('grass','meadow','orchard','vineyard','recreation_ground') OR leisure IN ('park','garden')",
             (217, 231, 197), .85)
        fill('land', "\"natural\" = 'glacier'", (235, 245, 250))
    surf.flush()
    a = np.ndarray((side, side, 4), 'uint8', surf.get_data())
    if plain:
        a[..., :3] = tint(STATE['hgt'], box, side, side, z)
    shade = relief(STATE['hgt'], box, side, side, z)
    a[..., :3] = np.clip(a[..., :3] * (np.minimum(.52 + .48 * shade, 1.06) if plain else np.minimum(.70 + .30 * shade, 1.03))[..., None], 0, 255)
    surf.mark_dirty()

    if z >= 10 and not plain:
        fill('land', "landuse IN ('residential','commercial','industrial','retail')", (226, 219, 212), .9)
    colour(SEA)
    wide = boxed((box[0] - 9 * r, box[1] - 9 * r, box[2] + 9 * r, box[3] + 9 * r))
    path(ctx, STATE['sea'].Intersection(wide), at)
    ctx.fill()
    if z >= 7:
        stroke("waterway = 'river'", RIVER, .5 + .35 * (z - 7), .9)
    if z >= 13:
        stroke("waterway IN ('stream','canal') AND (tunnel IS NULL OR tunnel = 'no')", RIVER, .7 + .3 * (z - 13), .8)
    fill('land', "\"natural\" = 'water' OR landuse IN ('reservoir','basin') OR waterway = 'riverbank'", WATER, 1, 2)
    if z >= 13 and not plain:
        fill('land', "aeroway IN ('aerodrome','apron')", (224, 222, 230), .8)
        stroke("aeroway = 'runway'", (190, 188, 200), 1.5 * 2 ** (z - 12))
    if z >= 14 and not plain:
        fill('buildings', '1 = 1', (206, 195, 185))
    drawn = [(k, w + g * (z - f), c) for k, f, w, g, c in ROADS if z >= f and not plain]
    if z >= 10:
        for kinds, w, _ in drawn:
            stroke(f'highway IN ({kinds})', (165, 150, 135), w + 1.3, .75)
    for kinds, w, c in drawn:
        stroke(f'highway IN ({kinds})', c if z >= 10 or c != (255, 255, 255) else (200, 190, 180), w)
    if z >= 9 and not plain:
        stroke("railway = 'rail' AND service IS NULL", (120, 118, 118), .8 + .15 * (z - 9))

    if z >= 12:
        # Closer than this the app leaves the state border to the map (lib/state_border.dart). Half the line is cut off.
        colour((150, 95, 150), .8)
        ctx.set_line_width(4)
        path(ctx, STATE['line'].Intersection(boxed(box)), at)
        ctx.stroke()

    surf.flush()
    a = np.ndarray((side, side, 4), 'uint8', surf.get_data())
    im = Image.fromarray(a[..., 2::-1].copy())
    mask = cairo.ImageSurface(cairo.FORMAT_A8, side, side)
    m = cairo.Context(mask)
    m.set_fill_rule(cairo.FILL_RULE_EVEN_ODD)
    path(m, clip, at)
    m.fill()
    mask.flush()
    im.putalpha(Image.fromarray(np.ndarray((side, mask.get_stride()), 'uint8', mask.get_data())[:, :side].copy()))
    # The names come after the cut, so that one at the border stays whole.
    names = Image.new('RGBA', im.size, (255, 255, 255, 0))
    pen = ImageDraw.Draw(names)
    for px, py, text, size, bold, c, angle, mark, b in STATE['labels']:
        if b[2] < x0 or b[0] > x0 + side or b[3] < y0 or b[1] > y0 + side:
            continue
        px, py = px - x0, py - y0
        f = font(size, bold)
        if mark:
            t = b[1] - y0 + 1
            pen.polygon([(px, t - 3), (px - 4, t + 4), (px + 4, t + 4)], fill=c)
        if angle:
            w, h = int(f.getlength(text)) + 8, int(size * 1.6) + 4
            tag = Image.new('RGBA', (w * 3, h * 3), (255, 255, 255, 0))
            ImageDraw.Draw(tag).text((w * 1.5, h * 1.5), text, font=font(size * 3, bold), fill=(*c, 255), anchor='mm',
                                     stroke_width=5, stroke_fill=(255, 255, 255, 235))
            tag = tag.rotate(angle, Image.BICUBIC, expand=True)
            tag = tag.resize((tag.width // 3, tag.height // 3), Image.LANCZOS)
            names.paste(tag, (round(px - tag.width / 2), round(py - tag.height / 2)), tag)
        else:
            pen.text((px, py), text, font=f, fill=c, anchor='mm', align='center', stroke_width=2,
                     stroke_fill=(255, 255, 255))

    im = Image.alpha_composite(im, names)

    done = []
    for i in range(META):
        for j in range(META):
            if STATE['only']:
                w, n = (tx + i) * 256 * r - E, E - (ty + j) * 256 * r
                if not STATE['only'].Intersects(boxed((w, n - 256 * r, w + 256 * r, n))):
                    continue
            t = im.crop((PAD + i * 256, PAD + j * 256, PAD + i * 256 + 256, PAD + j * 256 + 256))
            low, high = t.getchannel('A').getextrema()
            if high == 0:
                continue
            if low == 255:
                t = t.convert('RGB')
            d = f"{STATE['out']}/{z}/{tx + i}"
            os.makedirs(d, exist_ok=True)
            t.save(f'{d}/{ty + j}.webp', 'WEBP', quality=80, method=4)
            done.append(os.path.getsize(f'{d}/{ty + j}.webp'))
    return done


def main():
    p = argparse.ArgumentParser()
    p.add_argument('work'); p.add_argument('hgt'); p.add_argument('out')
    p.add_argument('--zooms', default='5-14')
    p.add_argument('--box', help='west,south,east,north in degrees; the whole country without it')
    p.add_argument('--units', help='only the tiles that touch these units; whole tiles, so their outline does not show')
    p.add_argument('--jobs', type=int, default=4)
    p.add_argument('--plain', action='store_true', help='without names and other hints, for the game about mountains')
    o = p.parse_args()
    whole, sea = country(o.work)
    hgt = sorted(glob.glob(o.hgt + '/*.hgt'))
    area = bounds(whole)
    if o.box:
        w, s, e, n = map(float, o.box.split(','))
        up = lambda v: E / math.pi * math.asinh(math.tan(math.radians(v)))
        area = (w / 180 * E, up(s), e / 180 * E, up(n))
    only = units(o.units.split(',')) if o.units else None
    if only:
        area = bounds(only)
    first, _, last = o.zooms.partition('-')
    for z in range(int(first), int(last or first) + 1):
        size = res(z) * 256
        # Labels of the whole country at the lower zooms, of the box and a margin above: the same ones either way.
        margin = 0 if z >= 11 else 1e6
        near = (area[0] - margin - 3 * size, area[1] - margin - 3 * size, area[2] + margin + 3 * size, area[3] + margin + 3 * size)
        labels = [] if o.plain else place_labels(o.work, z, near, whole)
        xs = range(int((area[0] + E) // size) // META * META, int((area[2] + E) // size) + 1, META)
        ys = range(int((E - area[3]) // size) // META * META, int((E - area[1]) // size) + 1, META)
        with Pool(o.jobs, start, (o.work, hgt, o.out, z, bytes(whole.ExportToWkb()), bytes(sea.ExportToWkb()), labels,
                                   only and bytes(only.ExportToWkb()), o.plain)) as pool:
            sizes = [b for done in pool.imap_unordered(draw, [(x, y) for x in xs for y in ys]) for b in done]
        print(json.dumps({'zoom': z, 'tiles': len(sizes), 'kb': round(sum(sizes) / 1024), 'labels': len(labels)}), flush=True)


if __name__ == '__main__':
    main()
