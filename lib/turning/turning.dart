import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';

import '../puzzle.dart' show GeoUnit, GeoUnits, PuzzlePiece, mercator;

/// Two games turned like a Rubik's cube, each on one screen and without a session: the names of the regions go round
/// where three of them meet, and the rings of a round map turn until the map is whole.
enum TurningLevel {
  easy(turns: 2, rings: 3, steps: 8, linked: false),
  medium(turns: 5, rings: 4, steps: 12, linked: false),
  hard(turns: 8, rings: 4, steps: 12, linked: true);

  /// How many turns mix the names.
  final int turns;

  /// How many rings turn, and in how many positions each stands.
  final int rings, steps;

  /// Whether a ring takes the next outer one with it.
  final bool linked;
  const TurningLevel({required this.turns, required this.rings, required this.steps, required this.linked});
}

/// What the names say: the regions, their centres or the municipalities of one region.
enum NamesKind { regions, centres, municipalities }

/// The names the two games add to the map data: the administrative centre of each region and the round maps.
class TurningData {
  final Map<String, ({String ka, String en})> centres;

  /// Their pictures are assets/rings/, named by id, drawn by tool/rings/build_ring_maps.py.
  final List<RingPlace> places;
  const TurningData(this.centres, this.places);

  factory TurningData.parse(String text) {
    final j = jsonDecode(text) as Map<String, dynamic>;
    return TurningData(
      {
        for (final e in (j['centres'] as Map<String, dynamic>).entries)
          e.key: (ka: e.value['ka'] as String, en: e.value['en'] as String),
      },
      [
        for (final p in (j['places'] as List).cast<Map<String, dynamic>>())
          (
            id: p['id'] as String,
            ka: p['ka'] as String,
            en: p['en'] as String,
            factKa: p['factKa'] as String,
            factEn: p['factEn'] as String,
          ),
      ],
    );
  }

  static Future<TurningData> load() async => TurningData.parse(await rootBundle.loadString('assets/turning.json'));
}

/// Regions with enough municipalities to mix.
List<GeoUnit> turningAreas(GeoUnits units) => [
  for (final r in units.regions)
    if (units.municipalitiesOf(r.id).length >= 4) r,
];

/// A point of the map where three places change names; [places] clockwise on the screen.
typedef TurningPoint = ({Offset at, List<int> places});

/// The map of the names game, in its own pixels: 1000 wide.
class NamesMap {
  final List<PuzzlePiece> places;

  /// What is written on each place when all is right.
  final List<({String ka, String en})> names;
  final List<TurningPoint> points;
  final Size size;
  const NamesMap(this.places, this.names, this.points, this.size);

  factory NamesMap.of(GeoUnits units, NamesKind kind, {String? region, TurningData? data}) {
    final list = kind == NamesKind.municipalities ? units.municipalitiesOf(region!) : units.regions;
    final raw = [
      for (final u in list)
        [
          for (final r in u.rings) [for (final p in r) mercator(p, 0)],
        ],
    ];
    final all = raw.expand((u) => u).expand((r) => r);
    final x0 = all.map((p) => p.dx).reduce(min), x1 = all.map((p) => p.dx).reduce(max);
    final y0 = all.map((p) => p.dy).reduce(min), y1 = all.map((p) => p.dy).reduce(max);
    final k = 1000 / (x1 - x0);
    final places = [
      for (final (i, u) in list.indexed)
        PuzzlePiece(i, u.id, u.ka, u.en, [
          for (final r in raw[i]) [for (final p in r) Offset((p.dx - x0) * k, (p.dy - y0) * k)],
        ], color: turningColors[i % turningColors.length]),
    ];
    return NamesMap(
      places,
      [for (final u in list) kind == NamesKind.centres ? data!.centres[u.id]! : (ka: u.ka, en: u.en)],
      _points(places),
      Size(1000, (y1 - y0) * k),
    );
  }
}

/// Light enough for black names on every one of them.
const turningColors = [
  Color(0xFF8ECAE6),
  Color(0xFFFFD166),
  Color(0xFFA7D98B),
  Color(0xFFF4A582),
  Color(0xFFCDB4DB),
  Color(0xFFF2E394),
  Color(0xFF9AD9C9),
  Color(0xFFF7B7C8),
  Color(0xFFB9C6F2),
  Color(0xFFE0C097),
  Color(0xFFFFB870),
  Color(0xFFD9D9D9),
  Color(0xFFC5E86C),
];

/// Where three places meet. A place that meets no two others at one point (at a corner of the map) gets a point on its
/// border: it turns with its neighbour and that one's neighbour, so every place takes part.
List<TurningPoint> _points(List<PuzzlePiece> places) {
  final at = <Offset, Set<int>>{};
  for (final p in places) {
    for (final v in p.rings.expand((r) => r)) {
      (at[v] ??= {}).add(p.index);
    }
  }
  final meets = <String, (List<int>, List<Offset>)>{};
  final borders = List.generate(places.length, (_) => <int, List<Offset>>{});
  for (final MapEntry(key: v, value: who) in at.entries) {
    if (who.length < 2) continue;
    final sorted = who.toList()..sort();
    for (final a in sorted) {
      for (final b in sorted) {
        if (a != b) (borders[a][b] ??= []).add(v);
      }
    }
    if (sorted.length > 2) {
      final three = sorted.take(3).toList();
      (meets[three.join(' ')] ??= (three, [])).$2.add(v);
    }
  }
  List<int> clockwise(List<int> t) {
    final [a, b, c] = [for (final i in t) places[i].labelAt];
    final cross = (b.dx - a.dx) * (c.dy - a.dy) - (b.dy - a.dy) * (c.dx - a.dx);
    return cross < 0 ? [t[0], t[2], t[1]] : t;
  }

  double room(Offset p, List<int> t) => t.map((i) => (places[i].labelAt - p).distance).reduce(min);
  final points = <TurningPoint>[
    for (final (three, where) in meets.values)
      // Three places can meet twice, as around Tbilisi: there, where the button covers no name.
      (at: where.reduce((a, b) => room(a, three) >= room(b, three) ? a : b), places: clockwise(three)),
  ];
  final covered = {for (final p in points) ...p.places};
  int? longest(int of, Set<int> not) {
    final others = borders[of].keys.where((i) => !not.contains(i)).toList();
    if (others.isEmpty) return null;
    return others.reduce((a, b) => borders[of][a]!.length >= borders[of][b]!.length ? a : b);
  }

  for (var i = 0; i < places.length; i++) {
    if (covered.contains(i)) continue;
    final next = longest(i, {i});
    if (next == null) continue;
    final third = longest(next, {i, next}) ?? longest(i, {i, next});
    if (third == null) continue;
    final border = borders[i][next]!;
    // The middle of the border, unless another point is so near that a finger can't tell them apart.
    double apart(Offset v) => points.fold(double.infinity, (d, p) => min(d, (p.at - v).distance));
    final middle = border[border.length ~/ 2];
    final at = apart(middle) >= 20 ? middle : border.reduce((a, b) => apart(a) >= apart(b) ? a : b);
    points.add((at: at, places: clockwise([i, next, third])));
    covered.addAll([i, next, third]);
  }
  return points;
}

/// The names on their places. [at] says which name stands on each place; all is right when each is on its own.
class NamesGame {
  final int count;
  final List<List<int>> triples;
  final List<int> at;
  final List<int> _start;
  final _moves = <(int, bool)>[];

  NamesGame._(this.count, this.triples, this.at) : _start = [...at];

  /// A map mixed before, as everyone in a contest gets it.
  NamesGame.from(List<int> start, this.triples) : count = start.length, at = [...start], _start = [...start];

  /// Mixed by [turns] turns, so it can always be put right again.
  factory NamesGame.mixed(int count, List<List<int>> triples, int turns, Random random) {
    while (true) {
      final g = NamesGame._(count, triples, List.generate(count, (i) => i));
      int? last;
      for (var i = 0; i < turns; i++) {
        var k = random.nextInt(triples.length);
        while (triples.length > 1 && k == last) {
          k = random.nextInt(triples.length);
        }
        last = k;
        g._turn(k, random.nextBool());
      }
      // Turns can undo each other: not a game that starts nearly finished.
      if (count - g.right >= min(count, turns + 1).clamp(3, 6)) return NamesGame._(count, triples, g.at);
    }
  }

  int get moves => _moves.length;

  /// The turns since the start, without those taken back.
  List<(int, bool)> get played => List.unmodifiable(_moves);
  int get right => Iterable<int>.generate(count).where((i) => at[i] == i).length;
  bool get solved => right == count;

  void _turn(int point, bool clockwise) {
    final [a, b, c] = triples[point];
    final (x, y, z) = (at[a], at[b], at[c]);
    final (p, q, r) = clockwise ? (z, x, y) : (y, z, x);
    at[a] = p;
    at[b] = q;
    at[c] = r;
  }

  void turn(int point, {required bool clockwise}) {
    _turn(point, clockwise);
    _moves.add((point, clockwise));
  }

  /// Takes the last turn back; says at which point it was.
  int? undo() {
    if (_moves.isEmpty) return null;
    final (point, clockwise) = _moves.removeLast();
    _turn(point, !clockwise);
    return point;
  }

  void restart() {
    at.setAll(0, _start);
    _moves.clear();
  }
}

/// A round map of the rings game.
typedef RingPlace = ({String id, String ka, String en, String factKa, String factEn});

/// The turning rings, from the inner one out. [at] counts steps clockwise from the right position, without going
/// back to 0 after a full turn, so the picture turns the way it was turned.
class RingsGame {
  final int steps;
  final bool linked;
  final List<int> at;
  final List<int> _start;
  final _moves = <(int, int)>[];

  RingsGame(this.at, {required this.steps, required this.linked}) : _start = [...at];

  factory RingsGame.mixed(TurningLevel level, Random random) => RingsGame(
    [for (var i = 0; i < level.rings; i++) 1 + random.nextInt(level.steps - 1)],
    steps: level.steps,
    linked: level.linked,
  );

  int get moves => _moves.length;

  /// The turns since the start, without those taken back.
  List<(int, int)> get played => List.unmodifiable(_moves);
  int get right => at.where((x) => x % steps == 0).length;
  bool get solved => right == at.length;

  /// The rings that move when [ring] is turned.
  List<int> movedBy(int ring) => [ring, if (linked && ring + 1 < at.length) ring + 1];

  void _turn(int ring, int by) {
    for (final i in movedBy(ring)) {
      at[i] += by;
    }
  }

  void turn(int ring, int by) {
    if (by % steps == 0) return;
    _turn(ring, by);
    _moves.add((ring, by));
  }

  int? undo() {
    if (_moves.isEmpty) return null;
    final (ring, by) = _moves.removeLast();
    _turn(ring, -by);
    return ring;
  }

  void restart() {
    at.setAll(0, _start);
    _moves.clear();
  }
}
