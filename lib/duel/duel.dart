import 'dart:convert';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/services.dart';

import '../puzzle.dart' show GeoUnits, loadGeoUnits;

/// The maps of the duel: the world, its continents by the source's own division, and Georgia.
const duelWorldMaps = ['world', 'Europe', 'Asia', 'Africa', 'North America', 'South America', 'Oceania'];
const duelGeorgiaMaps = ['ge_regions', 'ge_municipalities'];
const duelSeconds = [30, 45, 60, 90, 120];
const duelMaxPlayers = 12;

/// Countries smaller than this, in square kilometres, are asked only if the teacher wants every country.
const duelSmallCountry = 25000;

/// What a pass costs the player's clock.
const duelPassPenalty = 3000;

/// Longitude and latitude on the flat map: Mercator, in degrees, y down.
Offset duelProject(double lon, double lat) {
  final l = lat.clamp(-85.0, 85.0) * pi / 180;
  return Offset(lon, -log(tan(pi / 4 + l / 2)) * 180 / pi);
}

/// One outline of the map. [name] is null for a shape that is drawn but never asked.
class DuelShape {
  final String id;
  final String? ka, en, continent;
  final int km2;
  final Path path;

  /// The same to the nearest thirtieth and tenth of a degree, for drawing when that is less than a pixel.
  final Path medium, coarse;

  /// Plain land under the map, without a border or a name.
  final bool under;
  final Rect bounds;

  /// The part the map goes to: the biggest piece and those not much smaller, without far-off islands.
  final Rect focus;
  const DuelShape._(
    this.id,
    this.ka,
    this.en,
    this.continent,
    this.km2,
    this.path,
    this.medium,
    this.coarse,
    this.under,
    this.bounds,
    this.focus,
  );

  /// The outline with as much detail as shows at [scale] pixels to a degree.
  Path pathFor(double scale) => scale < 10 ? coarse : (scale < 30 ? medium : path);

  String? name(String lang) => lang == 'ka' ? ka : en;

  /// [rings] as (longitude, latitude), outer and inner alike.
  factory DuelShape(
    String id,
    List<List<Offset>> rings, {
    String? ka,
    String? en,
    String? continent,
    int km2 = 0,
    bool under = false,
  }) {
    final path = Path()..fillType = PathFillType.evenOdd;
    final medium = Path()..fillType = PathFillType.evenOdd;
    final coarse = Path()..fillType = PathFillType.evenOdd;
    Rect? bounds;
    final parts = <(Rect, double)>[];
    for (final ring in rings) {
      final points = [for (final p in ring) duelProject(p.dx, p.dy)];
      path.addPolygon(points, true);
      _addRough(medium, points, 1 / 30);
      _addRough(coarse, points, 1 / 10);
      var box = Rect.fromPoints(points.first, points.first);
      var area = 0.0;
      for (var i = 0; i < points.length; i++) {
        box = box.expandToInclude(Rect.fromPoints(points[i], points[i]));
        final a = ring[i], b = ring[(i + 1) % ring.length];
        area += (b.dx - a.dx) * (sin(a.dy * pi / 180) + sin(b.dy * pi / 180));
      }
      parts.add((box, area.abs()));
      bounds = bounds?.expandToInclude(box) ?? box;
    }
    final biggest = parts.map((p) => p.$2).reduce(max);
    final focus = parts.where((p) => p.$2 >= biggest / 4).map((p) => p.$1).reduce((a, b) => a.expandToInclude(b));
    return DuelShape._(id, ka, en, continent, km2, path, medium, coarse, under, bounds!, focus);
  }
}

/// [points] on a grid of [step]. Not by skipping points, so neighbours keep the same edge.
void _addRough(Path path, List<Offset> points, double step) {
  final rough = <Offset>[];
  for (final p in points) {
    final q = Offset((p.dx / step).round() * step, (p.dy / step).round() * step);
    if (rough.isEmpty || rough.last != q) rough.add(q);
  }
  if (rough.length > 3) path.addPolygon(rough, true);
}

/// The shapes of assets/world.json (Natural Earth, see tool/build_world.mjs).
List<DuelShape> parseDuelWorld(String text) => [
  for (final w in (jsonDecode(text) as List).cast<Map<String, dynamic>>())
    DuelShape(
      w['id'] as String,
      [for (final r in w['rings'] as List) _unpack(r as List)],
      ka: w['ka'] as String?,
      en: w['en'] as String?,
      continent: w['continent'] as String,
      km2: w['km2'] as int? ?? 0,
      under: w['under'] == true,
    ),
];

List<Offset> _unpack(List<dynamic> steps) {
  var x = 0, y = 0;
  return [
    for (var i = 0; i < steps.length; i += 2) Offset((x += steps[i] as int) / 1000, (y += steps[i + 1] as int) / 1000),
  ];
}

Future<List<DuelShape>>? _world;
Future<List<DuelShape>> loadDuelWorld() => _world ??= rootBundle.loadString('assets/world.json').then(parseDuelWorld);

/// A map to play on: what is drawn, and which of it is asked.
class DuelMap {
  final bool georgia;

  /// Under the shapes, as plain land: the countries around Georgia, or land the source gives to no country.
  final List<DuelShape> land;
  final List<DuelShape> shapes;
  final List<DuelShape> asked;
  const DuelMap({required this.georgia, this.land = const [], required this.shapes, required this.asked});

  factory DuelMap.of(String map, List<DuelShape> world, GeoUnits units, {bool small = false}) {
    if (duelGeorgiaMaps.contains(map)) {
      final shapes = [
        for (final u in map == 'ge_regions' ? units.regions : units.allMunicipalities)
          DuelShape(u.id, u.rings, ka: u.ka, en: u.en),
      ];
      return DuelMap(georgia: true, land: world, shapes: shapes, asked: shapes);
    }
    return DuelMap(
      georgia: false,
      land: [
        for (final c in world)
          if (c.under) c,
      ],
      shapes: [
        for (final c in world)
          if (!c.under) c,
      ],
      asked: [
        for (final c in world)
          if (c.ka != null && (map == 'world' || c.continent == map) && (small || c.km2 >= duelSmallCountry)) c,
      ],
    );
  }

  static Future<DuelMap> load(String map, {bool small = false}) async =>
      DuelMap.of(map, await loadDuelWorld(), await loadGeoUnits(), small: small);

  /// The whole map, before the first country.
  Rect get whole => georgia
      ? shapes.map((s) => s.bounds).reduce((a, b) => a.expandToInclude(b))
      : asked.map((s) => s.focus).reduce((a, b) => a.expandToInclude(b));
}

/// What the screen shows: the middle of the map and how many degrees fit across.
class DuelView {
  final Offset center;
  final double width;
  const DuelView(this.center, this.width);

  /// The view with [focus] in the middle and its neighbours around it.
  factory DuelView.around(Rect focus, double aspect, {required bool georgia}) {
    double margin(double side) => georgia ? side.clamp(0.4, 1.5) : (side * 0.7).clamp(14.0, 35.0);
    final width = max(focus.width + 2 * margin(focus.width), (focus.height + 1.2 * margin(focus.height)) * aspect);
    return DuelView(focus.center, width)._inside(aspect);
  }

  /// [rect] with a little room.
  factory DuelView.fit(Rect rect, double aspect) =>
      DuelView(rect.center, max(rect.width, rect.height * aspect) * 1.08)._inside(aspect);

  /// Not wider than the world, and not past its top or bottom.
  DuelView _inside(double aspect) {
    final w = min(width, min(360.0, 340 * aspect));
    final free = max(0.0, 170 - w / aspect / 2);
    return DuelView(Offset(center.dx, center.dy.clamp(-free, free)), w);
  }

  /// On the way from one view to another: up until both places are near each other, across, and down again.
  static DuelView between(DuelView a, DuelView b, double t) {
    final e = t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2;
    // The short way around the world.
    var dx = b.center.dx - a.center.dx;
    if (dx > 180) dx -= 360;
    if (dx < -180) dx += 360;
    final center = Offset(b.center.dx - dx * (1 - e), a.center.dy + (b.center.dy - a.center.dy) * e);
    final far = Offset(dx, b.center.dy - a.center.dy).distance / max(a.width, b.width);
    final up = 1 + min(far, 1.5) * sin(pi * e);
    final width = exp(log(a.width) + (log(b.width) - log(a.width)) * e) * up;
    return DuelView(center, min(width, max(360.0, max(a.width, b.width))));
  }
}

class DuelPlayer {
  final String name;

  /// Milliseconds on the player's clock.
  int left;
  int score = 0;

  /// The how-manieth to go out, from 1; null while still playing.
  int? out;
  DuelPlayer(this.name, this.left);
}

/// The last answer the teacher judged, which can still be judged the other way.
class DuelJudged {
  final int player, item;
  final bool correct;

  /// What the pass took off the clock.
  final int taken;
  const DuelJudged(this.player, this.item, this.correct, this.taken);
}

/// A game as a six-digit code on the big screen. Typed on the teacher's phone, it gives the same places in the same
/// order, so the phone shows the right answers with no connection between the two.
class DuelCode {
  final String map;
  final bool small;
  final int seed;
  const DuelCode(this.map, this.small, this.seed);

  static const _maps = [...duelWorldMaps, ...duelGeorgiaMaps];
  static int get _kinds => _maps.length * 2;

  /// Five digits carry the game; seeds run so far that they always fill five.
  static int get _first => (10000 / _kinds).ceil();
  static int get _seeds => 99999 ~/ _kinds - _first;

  factory DuelCode.random(String map, bool small, [Random? random]) =>
      DuelCode(map, small, (random ?? Random()).nextInt(_seeds));

  /// One wrong digit always gives another check digit: the weights have no factor in common with ten.
  static int _check(String five) {
    const weights = [3, 7, 9, 1, 3];
    var sum = 0;
    for (var i = 0; i < 5; i++) {
      sum += weights[i] * int.parse(five[i]);
    }
    return sum % 10;
  }

  @override
  String toString() {
    final five = '${(seed + _first) * _kinds + _maps.indexOf(map) * 2 + (small ? 1 : 0)}';
    return '$five${_check(five)}';
  }

  /// For the screen, in two groups.
  String get spaced => toString().replaceRange(3, 3, ' ');

  /// Null if it is no code, or has a wrong digit.
  static DuelCode? parse(String text) {
    final digits = text.replaceAll(RegExp(r'\s'), '');
    if (!RegExp(r'^[1-9]\d{5}$').hasMatch(digits)) return null;
    final five = digits.substring(0, 5);
    if (_check(five) != int.parse(digits[5])) return null;
    final n = int.parse(five), seed = n ~/ _kinds - _first;
    if (seed < 0 || seed >= _seeds) return null;
    return DuelCode(_maps[n % _kinds ~/ 2], n.isOdd, seed);
  }
}

/// The order of the places: every place once before any comes back, and never the same twice running. The same for
/// the same seed on every device, so its random numbers are its own (Dart promises no such thing of [Random]).
class DuelDeck {
  final int places;
  final _order = <int>[];
  int _state;

  /// The place asked now, an index into the asked places, and the how-manieth it is, from 1.
  late int item;
  int number = 0;

  DuelDeck(int seed, this.places) : assert(places >= 2), _state = seed + 1 {
    // Seeds next to each other start alike.
    for (var i = 0; i < 10; i++) {
      _below(2);
    }
    next();
  }

  int _below(int n) => (_state = _state * 48271 % 2147483647) % n;

  void next() {
    if (_order.isEmpty) {
      _order.addAll([for (var i = 0; i < places; i++) i]);
      for (var i = places - 1; i > 0; i--) {
        final j = _below(i + 1), a = _order[i];
        _order[i] = _order[j];
        _order[j] = a;
      }
      if (number > 0 && _order.last == item) _order.insert(0, _order.removeLast());
    }
    item = _order.removeLast();
    number++;
  }
}

/// The rules. Each player has a clock, and only that of the player whose turn it is runs. Any number of wrong
/// guesses is allowed; a right answer is a point, a pass costs [duelPassPenalty], and after either the next
/// player gets a new place. Whose clock runs out is out; the last one playing wins.
class Duel {
  final List<DuelPlayer> players;
  final DuelDeck deck;
  int turn;
  DuelJudged? last;

  Duel(List<String> names, int seconds, this.deck, {this.turn = 0})
    : assert(names.length >= 2),
      players = [for (final n in names) DuelPlayer(n, seconds * 1000)];

  int get item => deck.item;

  Iterable<DuelPlayer> get _playing => players.where((p) => p.out == null);
  bool get finished => _playing.length < 2;
  DuelPlayer? get winner => finished ? _playing.first : null;

  /// The winner first, then whoever held out longest.
  List<DuelPlayer> get ranking => [...players]..sort((a, b) => (b.out ?? 1 << 20).compareTo(a.out ?? 1 << 20));

  /// The next place for the next player. At the end nobody is asked: the place waits for a new game.
  void _next() {
    if (finished) return;
    deck.next();
    do {
      turn = (turn + 1) % players.length;
    } while (players[turn].out != null);
  }

  void _out(DuelPlayer p) => p.out = players.length - _playing.length + 1;

  /// The clock of the player whose turn it is. True when it has just run out.
  bool tick(int ms) {
    if (finished) return false;
    final p = players[turn];
    p.left = max(0, p.left - ms);
    if (p.left > 0) return false;
    _out(p);
    last = null;
    _next();
    return true;
  }

  void judge(bool correct) {
    if (finished) return;
    final p = players[turn];
    var taken = 0;
    if (correct) {
      p.score++;
    } else {
      taken = _pass(p);
    }
    last = DuelJudged(turn, item, correct, taken);
    _next();
  }

  int _pass(DuelPlayer p) {
    final taken = min(duelPassPenalty, p.left);
    p.left -= taken;
    if (p.left == 0) _out(p);
    return taken;
  }

  /// The teacher pressed the wrong button: a right answer becomes a pass, or a pass a right answer. Whose turn it
  /// is stays, since both hand it on.
  void rejudge() {
    final j = last;
    if (j == null) return;
    final p = players[j.player], ended = finished;
    var taken = 0;
    if (j.correct) {
      p.score--;
      taken = _pass(p);
    } else {
      p.score++;
      p.left += j.taken;
      p.out = null;
    }
    last = DuelJudged(j.player, j.item, !j.correct, taken);
    if (ended) _next();
  }
}
