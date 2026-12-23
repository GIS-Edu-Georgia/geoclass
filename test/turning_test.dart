import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/puzzle.dart';
import 'package:geoclass/turning/turning.dart';
import 'package:geoclass/turning/turning_parts.dart';

/// The rules of the two turned games, with the app's own map data.
void main() {
  final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());
  final data = TurningData.parse(File('assets/turning.json').readAsStringSync());
  final maps = {
    'regions': NamesMap.of(units, NamesKind.regions),
    'centres': NamesMap.of(units, NamesKind.centres, data: data),
    for (final r in turningAreas(units)) r.id: NamesMap.of(units, NamesKind.municipalities, region: r.id),
  };

  test('every place takes part, and the points are apart from each other', () {
    expect(maps['regions']!.places, hasLength(13));
    expect(maps['regions']!.points, hasLength(13));
    expect(maps.length, greaterThan(8));
    for (final MapEntry(key: id, value: m) in maps.entries) {
      final used = {for (final p in m.points) ...p.places};
      expect(used, {for (var i = 0; i < m.places.length; i++) i}, reason: id);
      for (final p in m.points) {
        expect(p.places.toSet(), hasLength(3), reason: id);
        expect((Offset.zero & m.size).inflate(1).contains(p.at), isTrue, reason: id);
        final near = m.points.where((q) => q != p).map((q) => (q.at - p.at).distance);
        expect(near.fold(double.infinity, min), greaterThan(15), reason: '$id ${p.places}');
      }
    }
  });

  test('a point turns places that are neighbours, clockwise on the screen', () {
    final m = maps['regions']!;
    final by = {for (final p in m.places) p.id: p.index};
    final west = m.points.singleWhere((p) => p.places.contains(by['ge_abkhazia']));
    expect(west.places, contains(by['ge_samegrelo_upper_svaneti']));
    for (final p in m.points) {
      final [a, b, c] = [for (final i in p.places) m.places[i].labelAt];
      expect((b.dx - a.dx) * (c.dy - a.dy) - (b.dy - a.dy) * (c.dx - a.dx), greaterThanOrEqualTo(0));
    }
  });

  test('each region has a centre, named in both languages', () {
    expect(data.centres.keys.toSet(), {for (final r in units.regions) r.id});
    expect(maps['centres']!.names.map((n) => n.ka).toSet(), hasLength(13));
    expect(maps['regions']!.names.map((n) => n.en), contains('Tskhinvali Region'));
  });

  test('a turn moves three names round and back', () {
    final g = NamesGame.mixed(13, [for (final p in maps['regions']!.points) p.places], 5, Random(1));
    final before = [...g.at];
    final [a, b, c] = g.triples[4];
    g.turn(4, clockwise: true);
    expect([g.at[b], g.at[c], g.at[a]], [before[a], before[b], before[c]]);
    expect(g.moves, 1);
    expect(g.undo(), 4);
    expect(g.at, before);
    expect(g.undo(), isNull);
    g.turn(0, clockwise: false);
    g.turn(0, clockwise: false);
    g.turn(0, clockwise: false);
    expect(g.at, before, reason: 'three turns make a full one');
    g.turn(0, clockwise: true);
    g.restart();
    expect(g.at, before);
    expect(g.moves, 0);
  });

  test('mixed names never start solved, in any area and level', () {
    for (final MapEntry(key: id, value: m) in maps.entries) {
      for (final level in TurningLevel.values) {
        for (var seed = 0; seed < 40; seed++) {
          final g = NamesGame.mixed(m.places.length, [for (final p in m.points) p.places], level.turns, Random(seed));
          expect(g.solved, isFalse, reason: id);
          expect(g.at.toSet(), hasLength(m.places.length));
        }
      }
    }
  });

  test('rings turn alone or with the next one, and can always be put right from the inside out', () {
    final g = RingsGame([1, 2, 3, 4], steps: 12, linked: true);
    g.turn(1, 2);
    expect(g.at, [1, 4, 5, 4]);
    g.turn(3, 1);
    expect(g.at, [1, 4, 5, 5]);
    expect(g.undo(), 3);
    expect(g.undo(), 1);
    expect(g.at, [1, 2, 3, 4]);
    g.turn(0, 12);
    expect(g.moves, 0, reason: 'a full turn is no move');
    for (final level in TurningLevel.values) {
      for (var seed = 0; seed < 100; seed++) {
        final g = RingsGame.mixed(level, Random(seed));
        expect((g.at.length, g.right), (level.rings, 0));
        for (var i = 0; i < g.at.length; i++) {
          g.turn(i, -g.at[i]);
        }
        expect(g.solved, isTrue);
      }
    }
  });

  test('every ring map has its picture', () {
    for (final p in data.places) {
      expect(File('assets/rings/${p.id}.webp').existsSync(), isTrue, reason: p.id);
    }
    expect(Directory('assets/rings').listSync(), hasLength(data.places.length));
  });

  test('time', () => expect(turningClock(const Duration(seconds: 65)), '1:05'));
}
