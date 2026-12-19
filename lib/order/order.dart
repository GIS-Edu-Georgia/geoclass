import 'dart:convert';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/services.dart' show rootBundle;

import '../duel/duel.dart';
import '../puzzle.dart' show GeoUnits, insideRings, loadGeoUnits;

/// Put in order: a few places, sorted by where they lie. The maps are the duel's.
const orderMaps = [...duelWorldMaps, ...duelGeorgiaMaps];

/// North to south, south to north, west to east, east to west.
const orderDirections = ['ns', 'sn', 'we', 'ew'];
const orderCounts = [4, 5, 6];
const orderQuestionCounts = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10];

/// How far apart, in degrees along the direction, two places of one question must be, so that the order can't be
/// argued: a country's middle is a matter of definition, a few degrees is not.
double orderGap(String map) => switch (map) {
  'ge_regions' => 0.15,
  'ge_municipalities' => 0.08,
  _ => 3.0,
};

/// West–east questions leave out places further than this from Greenwich: across the Pacific a smaller longitude is
/// not further west (Tonga lies east of Fiji at −175°), so the order there would mark a student wrong for knowing the
/// map.
const orderPacificLimit = 150.0;

bool _eastWest(String direction) => direction == 'we' || direction == 'ew';

/// One place to put in order, at its reference point.
class OrderPlace {
  final String id, ka, en;

  /// (longitude, latitude).
  final Offset point;

  /// The main part lies across the 180° line: its longitude would mislead, so it is left out of west–east questions.
  final bool crosses180;
  const OrderPlace(this.id, this.ka, this.en, this.point, this.crosses180);

  String name(String lang) => lang == 'ka' ? ka : en;
}

/// Ascending is the right order.
double orderKey(OrderPlace p, String direction) => switch (direction) {
  'ns' => -p.point.dy,
  'sn' => p.point.dy,
  'we' => p.point.dx,
  _ => -p.point.dx,
};

class OrderQuestion {
  final List<OrderPlace> items;
  const OrderQuestion(this.items);

  List<String> rightOrder(String direction) {
    final sorted = [...items]
      ..sort((a, b) {
        final c = orderKey(a, direction).compareTo(orderKey(b, direction));
        return c != 0 ? c : a.id.compareTo(b.id);
      });
    return [for (final p in sorted) p.id];
  }
}

/// [ring] with its longitudes made continuous across the 180° line.
List<Offset> _unwrapped(List<Offset> ring) {
  final out = <Offset>[];
  var shift = 0.0;
  for (var i = 0; i < ring.length; i++) {
    if (i > 0) {
      final step = ring[i].dx - ring[i - 1].dx;
      if (step > 180) shift -= 360;
      if (step < -180) shift += 360;
    }
    out.add(Offset(ring[i].dx + shift, ring[i].dy));
  }
  return out;
}

/// Signed area and centroid of a ring on an equal-area plane: longitude and the sine of latitude, so that a degree
/// near the pole weighs as little as it covers. The centroid's y stays a sine until [_latitude].
(double, Offset) _areaCentroid(List<Offset> ring) {
  final r = [for (final p in ring) Offset(p.dx, sin(p.dy * pi / 180))];
  var a = 0.0, cx = 0.0, cy = 0.0;
  for (var i = 0; i < r.length; i++) {
    final p = r[i], q = r[(i + 1) % r.length];
    final cross = p.dx * q.dy - q.dx * p.dy;
    a += cross;
    cx += (p.dx + q.dx) * cross;
    cy += (p.dy + q.dy) * cross;
  }
  if (a.abs() < 1e-15) {
    final n = r.length;
    return (0, Offset(r.map((p) => p.dx).reduce((x, y) => x + y) / n, r.map((p) => p.dy).reduce((x, y) => x + y) / n));
  }
  return (a / 2, Offset(cx / (3 * a), cy / (3 * a)));
}

/// A centroid from [_areaCentroid] back to longitude and latitude.
Offset _latitude(Offset c) => Offset(c.dx, asin(c.dy.clamp(-1.0, 1.0)) * 180 / pi);

double _norm(double lon) => ((lon + 180) % 360 + 360) % 360 - 180;

/// The main parts of [rings]: the biggest outer ring and outer rings at least a quarter of it, each with its holes,
/// all unwrapped and shifted next to the biggest. Outer and inner rings come mixed (filled even-odd): a ring inside
/// another is a hole.
List<List<Offset>> _mainParts(List<List<Offset>> rings) {
  final un = [for (final r in rings) _unwrapped(r)];
  final measured = [for (final r in un) _areaCentroid(r)];
  final box = [for (final r in un) _bounds(r)];
  bool inside(int i, int j) => box[j].contains(un[i].first) && insideRings(un[i].first, [un[j]]);
  final holes = <int>{};
  for (var i = 0; i < un.length; i++) {
    for (var j = 0; j < un.length; j++) {
      if (i != j && measured[j].$1.abs() > measured[i].$1.abs() && inside(i, j)) {
        holes.add(i);
        break;
      }
    }
  }
  final outer = [
    for (var i = 0; i < un.length; i++)
      if (!holes.contains(i)) i,
  ];
  final biggest = outer.reduce((a, b) => measured[a].$1.abs() >= measured[b].$1.abs() ? a : b);
  final keep = {
    for (final i in outer)
      if (measured[i].$1.abs() >= measured[biggest].$1.abs() / 4) i,
  };
  for (final h in holes) {
    if (keep.any((o) => inside(h, o))) keep.add(h);
  }
  final centre = measured[biggest].$2.dx;
  return [
    for (final i in keep)
      () {
        final d = measured[i].$2.dx - centre;
        final shift = d > 180 ? -360.0 : (d < -180 ? 360.0 : 0.0);
        return [for (final p in un[i]) Offset(p.dx + shift, p.dy)];
      }(),
  ];
}

Rect _bounds(List<Offset> ring) {
  var l = double.infinity, t = double.infinity, r = -double.infinity, b = -double.infinity;
  for (final p in ring) {
    l = min(l, p.dx);
    r = max(r, p.dx);
    t = min(t, p.dy);
    b = max(b, p.dy);
  }
  return Rect.fromLTRB(l, t, r, b).inflate(1e-9);
}

/// Where a place is, for ordering: the area centroid of its main parts, so far-off islands and overseas parts don't
/// drag it away. If that falls outside the outline (a crescent), the nearest point inside instead.
Offset referencePoint(List<List<Offset>> rings) => _pointOf(_mainParts(rings));

Offset _pointOf(List<List<Offset>> parts) {
  var area = 0.0, x = 0.0, y = 0.0;
  for (final r in parts) {
    final (a, c) = _areaCentroid(r);
    // Even-odd: a hole counts against whichever way it winds.
    final signed = insideRings(r.first, parts.where((o) => !identical(o, r)).toList()) ? -a.abs() : a.abs();
    area += signed;
    x += c.dx * signed;
    y += c.dy * signed;
  }
  var point = _latitude(area.abs() < 1e-15 ? _areaCentroid(parts.first).$2 : Offset(x / area, y / area));
  if (!insideRings(point, parts)) {
    final all = parts.expand((r) => r);
    final left = all.map((p) => p.dx).reduce(min), right = all.map((p) => p.dx).reduce(max);
    final bottom = all.map((p) => p.dy).reduce(min), top = all.map((p) => p.dy).reduce(max);
    const n = 60;
    final grid = [
      for (var i = 0; i <= n; i++)
        for (var j = 0; j <= n; j++) Offset(left + (right - left) * i / n, bottom + (top - bottom) * j / n),
    ];
    // Nearest first, ties in grid order: the first one inside is the nearest inside.
    final order = List.generate(grid.length, (k) => k)
      ..sort((a, b) {
        final c = (grid[a] - point).distance.compareTo((grid[b] - point).distance);
        return c != 0 ? c : a.compareTo(b);
      });
    for (final k in order) {
      if (insideRings(grid[k], parts)) {
        point = grid[k];
        break;
      }
    }
  }
  return Offset(_norm(point.dx), point.dy);
}

/// Whether the main part of [rings] lies across the 180° line, whole or split there as the source splits it.
bool crossesAntimeridian(List<List<Offset>> rings) => _crosses(rings, _mainParts(rings));

bool _crosses(List<List<Offset>> rings, List<List<Offset>> parts) {
  if (rings.any((r) => _unwrapped(r).any((p) => p.dx.abs() > 180))) return true;
  final all = parts.expand((r) => r);
  return all.any((p) => p.dx > 179.5) && all.any((p) => p.dx < -179.5) || all.any((p) => p.dx.abs() > 180);
}

/// Every country of assets/world.json at its reference point, worked out once: the outlines are big and the maps only
/// pick from this list.
List<OrderPlace> worldOrderPlaces(String worldJson) => [
  for (final w in (jsonDecode(worldJson) as List).cast<Map<String, dynamic>>())
    if (w['ka'] != null && w['en'] != null)
      () {
        final rings = [for (final r in w['rings'] as List) _unpack(r as List)];
        final parts = _mainParts(rings);
        return OrderPlace(
          w['id'] as String,
          w['ka'] as String,
          w['en'] as String,
          _pointOf(parts),
          _crosses(rings, parts),
        );
      }(),
];

List<Offset> _unpack(List<dynamic> steps) {
  var x = 0, y = 0;
  return [
    for (var i = 0; i < steps.length; i += 2) Offset((x += steps[i] as int) / 1000, (y += steps[i + 1] as int) / 1000),
  ];
}

final _unitPlaces = Expando<Map<String, List<OrderPlace>>>();

/// The places of [map]: countries of the world or a continent (the small ones only if [small]), taken from
/// [worldPlaces], or Georgia's regions or municipalities, worked out once per [units].
List<OrderPlace> orderPlacesOf(
  String map,
  List<DuelShape> world,
  GeoUnits units,
  List<OrderPlace> worldPlaces, {
  bool small = false,
}) {
  if (map == 'ge_regions' || map == 'ge_municipalities') {
    return (_unitPlaces[units] ??= {}).putIfAbsent(
      map,
      () => [
        for (final u in map == 'ge_regions' ? units.regions : units.allMunicipalities)
          OrderPlace(u.id, u.ka, u.en, referencePoint(u.rings), false),
      ],
    );
  }
  final byId = {for (final p in worldPlaces) p.id: p};
  return [
    for (final c in DuelMap.of(map, world, units, small: small).asked)
      ?byId[c.id],
  ];
}

Future<List<OrderPlace>>? _worldPlaces;

Future<List<OrderPlace>> orderPlaces(String map, {bool small = false}) async => orderPlacesOf(
  map,
  await loadDuelWorld(),
  await loadGeoUnits(),
  await (_worldPlaces ??= rootBundle.loadString('assets/world.json').then(worldOrderPlaces)),
  small: small,
);

List<OrderPlace> _eligible(List<OrderPlace> places, String direction) => [
  for (final p in places)
    if (!(_eastWest(direction) && (p.crosses180 || p.point.dx.abs() > orderPacificLimit))) p,
];

bool _fits(OrderPlace p, Iterable<OrderPlace> chosen, String map, String direction) =>
    chosen.every((c) => (orderKey(p, direction) - orderKey(c, direction)).abs() >= orderGap(map));

/// The most places one question of [map] can have in [direction], at most the largest of [orderCounts].
int maxCount(List<OrderPlace> places, String map, String direction) {
  final keys = [for (final p in _eligible(places, direction)) orderKey(p, direction)]..sort();
  var n = 0;
  double? last;
  for (final k in keys) {
    if (last == null || k - last >= orderGap(map)) {
      n++;
      last = k;
    }
  }
  return min(n, orderCounts.last);
}

/// [questions] questions of [count] places each, every pair in a question at least the map's gap apart. Places not
/// asked yet come first; a place repeats across questions only when it must. Fewer questions if the map can't give
/// them.
List<OrderQuestion> pickQuestions(
  List<OrderPlace> places,
  String map,
  String direction,
  int count,
  int questions,
  Random random,
) {
  final pool = _eligible(places, direction);
  if (maxCount(pool, map, direction) < count) return [];
  final used = <String>{};
  final out = <OrderQuestion>[];
  for (var q = 0; q < questions; q++) {
    List<OrderPlace>? found;
    for (var attempt = 0; attempt < 200 && found == null; attempt++) {
      final fresh = [
        for (final p in pool)
          if (!used.contains(p.id)) p,
      ]..shuffle(random);
      final old = [
        for (final p in pool)
          if (used.contains(p.id)) p,
      ]..shuffle(random);
      final chosen = <OrderPlace>[];
      for (final p in [...fresh, ...old]) {
        if (_fits(p, chosen, map, direction)) chosen.add(p);
        if (chosen.length == count) break;
      }
      if (chosen.length == count) found = chosen;
    }
    if (found == null) break;
    used.addAll(found.map((p) => p.id));
    out.add(OrderQuestion(found));
  }
  return out;
}

/// What can take the place of item [index] of [q] and keep the gap.
List<OrderPlace> swapCandidates(OrderQuestion q, int index, List<OrderPlace> places, String map, String direction) {
  final others = [
    for (var i = 0; i < q.items.length; i++)
      if (i != index) q.items[i],
  ];
  final inQuestion = q.items.map((p) => p.id).toSet();
  return [
    for (final p in _eligible(places, direction))
      if (!inQuestion.contains(p.id) && _fits(p, others, map, direction)) p,
  ];
}

/// [q] with its places shuffled for play, never already in the right order for [direction]: the class could
/// otherwise score by leaving the list as it came.
OrderQuestion shuffledForPlay(OrderQuestion q, String direction, Random random) {
  final right = q.rightOrder(direction);
  while (true) {
    final items = [...q.items]..shuffle(random);
    for (var i = 0; i < items.length; i++) {
      if (items[i].id != right[i]) return OrderQuestion(items);
    }
  }
}

/// The share of pairs [answer] puts in the same order as [right], 0 to 100. The server scores the same way.
int pairScore(List<String> answer, List<String> right) {
  final at = {for (var i = 0; i < answer.length; i++) answer[i]: i};
  var good = 0, all = 0;
  for (var i = 0; i < right.length; i++) {
    for (var j = i + 1; j < right.length; j++) {
      all++;
      if ((at[right[i]] ?? 0) < (at[right[j]] ?? 0)) good++;
    }
  }
  return all == 0 ? 0 : (100 * good / all).round();
}

/// Where the class put each place: the mean of its 1-based positions in [answers], rounded.
Map<String, int> classPositions(List<List<String>> answers) {
  final sum = <String, int>{}, n = <String, int>{};
  for (final a in answers) {
    for (var i = 0; i < a.length; i++) {
      sum[a[i]] = (sum[a[i]] ?? 0) + i + 1;
      n[a[i]] = (n[a[i]] ?? 0) + 1;
    }
  }
  return {for (final id in sum.keys) id: (sum[id]! / n[id]!).round()};
}

/// The settings sent to the server (worker/src/games/order.ts) for a session on phones.
Map<String, dynamic> orderSettings(String map, String direction, List<OrderQuestion> questions) => {
  'map': map,
  'direction': direction,
  'questions': [
    for (final q in questions)
      {
        'items': [
          for (final p in q.items) {'id': p.id, 'ka': p.ka, 'en': p.en},
        ],
        'order': q.rightOrder(direction),
      },
  ],
};
