import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/duel/duel.dart';
import 'package:geoclass/games/registry.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/order/order.dart';
import 'package:geoclass/puzzle.dart';

List<Offset> square(double lon, double lat, double side) => [
  Offset(lon, lat),
  Offset(lon + side, lat),
  Offset(lon + side, lat + side),
  Offset(lon, lat + side),
];

void main() {
  final world = parseDuelWorld(File('assets/world.json').readAsStringSync());
  final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());
  final worldPlaces = worldOrderPlaces(File('assets/world.json').readAsStringSync());
  List<OrderPlace> places(String map, {bool small = false}) =>
      orderPlacesOf(map, world, units, worldPlaces, small: small);

  group('reference point', () {
    test('the middle of a square', () {
      final p = referencePoint([square(10, 40, 2)]);
      expect(p.dx, closeTo(11, 1e-6));
      expect(p.dy, closeTo(41, 0.01));
    });

    test('a tiny far-off part does not pull it away', () {
      final p = referencePoint([square(10, 40, 2), square(60, -20, 0.1)]);
      expect(p.dx, closeTo(11, 1e-6));
      expect(p.dy, closeTo(41, 0.01));
    });

    test('a ring across the 180° line stays there', () {
      final ring = [const Offset(179, -17), const Offset(-179, -17), const Offset(-179, -16), const Offset(179, -16)];
      expect(referencePoint([ring]).dx.abs(), greaterThanOrEqualTo(179));
      expect(crossesAntimeridian([ring]), isTrue);
      expect(crossesAntimeridian([square(10, 40, 2)]), isFalse);
    });

    test('area is weighed by what it covers: the United States without Alaska pulling it north', () {
      final us = places('world').firstWhere((p) => p.id == 'USA');
      expect(us.point.dy, inInclusiveRange(36, 42));
      expect(us.point.dx, inInclusiveRange(-103, -95));
    });

    test('every municipality and region has its point inside its own outline', () {
      for (final u in [...units.regions, ...units.allMunicipalities]) {
        final p = places(
          units.regions.contains(u) ? 'ge_regions' : 'ge_municipalities',
        ).firstWhere((x) => x.id == u.id);
        // The main part of a unit in several parts: the point is inside one of them.
        expect(insideRings(p.point, u.rings), isTrue, reason: u.en);
      }
    });
  });

  group('order', () {
    const a = OrderPlace('a', 'ა', 'A', Offset(10, 50), false);
    const b = OrderPlace('b', 'ბ', 'B', Offset(20, 40), false);
    const c = OrderPlace('c', 'გ', 'C', Offset(0, 30), false);
    const q = OrderQuestion([b, c, a]);

    test('each direction', () {
      expect(q.rightOrder('ns'), ['a', 'b', 'c']);
      expect(q.rightOrder('sn'), ['c', 'b', 'a']);
      expect(q.rightOrder('we'), ['c', 'a', 'b']);
      expect(q.rightOrder('ew'), ['b', 'a', 'c']);
    });

    test('pair score', () {
      expect(pairScore(['a', 'b', 'c', 'd'], ['a', 'b', 'c', 'd']), 100);
      expect(pairScore(['d', 'c', 'b', 'a'], ['a', 'b', 'c', 'd']), 0);
      expect(pairScore(['b', 'a', 'c', 'd'], ['a', 'b', 'c', 'd']), 83);
    });

    test('class positions: rounded mean, only those who answered', () {
      expect(
        classPositions([
          ['a', 'b', 'c'],
          ['b', 'a', 'c'],
        ]),
        {'a': 2, 'b': 2, 'c': 3},
      );
      expect(classPositions([]), isEmpty);
    });

    test('settings for the server', () {
      final s = orderSettings('world', 'ns', [q]);
      expect(s['map'], 'world');
      expect(s['direction'], 'ns');
      final first = (s['questions'] as List).first as Map<String, dynamic>;
      expect(first['order'], ['a', 'b', 'c']);
      expect(first['items'], [
        {'id': 'b', 'ka': 'ბ', 'en': 'B'},
        {'id': 'c', 'ka': 'გ', 'en': 'C'},
        {'id': 'a', 'ka': 'ა', 'en': 'A'},
      ]);
    });
  });

  group('picking', () {
    void gapHolds(List<OrderQuestion> qs, String map, String direction) {
      for (final q in qs) {
        expect(q.items.map((p) => p.id).toSet(), hasLength(q.items.length));
        for (var i = 0; i < q.items.length; i++) {
          for (var j = i + 1; j < q.items.length; j++) {
            final d = (orderKey(q.items[i], direction) - orderKey(q.items[j], direction)).abs();
            expect(d, greaterThanOrEqualTo(orderGap(map)), reason: '${q.items[i].en} / ${q.items[j].en}');
          }
        }
      }
    }

    test('Georgia\'s regions: five questions of five, the gap kept', () {
      final qs = pickQuestions(places('ge_regions'), 'ge_regions', 'ns', 5, 5, Random(1));
      expect(qs, hasLength(5));
      for (final q in qs) {
        expect(q.items, hasLength(5));
      }
      gapHolds(qs, 'ge_regions', 'ns');
    });

    test('municipalities and every continent, each direction', () {
      for (final map in [...duelWorldMaps, 'ge_municipalities']) {
        for (final d in orderDirections) {
          final ps = places(map);
          final qs = pickQuestions(ps, map, d, 4, 5, Random(2));
          gapHolds(qs, map, d);
          if (d == 'we' || d == 'ew') {
            expect(qs.expand((q) => q.items).where((p) => p.crosses180), isEmpty);
          }
        }
      }
    });

    test('Oceania cannot give six with the size rule, and never breaks the gap trying', () {
      final ps = places('Oceania');
      expect(maxCount(ps, 'Oceania', 'ns'), lessThan(6));
      final qs = pickQuestions(ps, 'Oceania', 'ns', 6, 5, Random(3));
      expect(qs, isEmpty);
      expect(maxCount(places('world'), 'world', 'ns'), 6);
    });

    test('places not yet asked come first', () {
      final qs = pickQuestions(places('ge_regions'), 'ge_regions', 'we', 4, 3, Random(4));
      final ids = qs.expand((q) => q.items.map((p) => p.id)).toList();
      expect(ids.toSet().length, greaterThanOrEqualTo(10));
    });

    test('swap candidates keep the gap and leave out what is in the question', () {
      final ps = places('Europe');
      final q = pickQuestions(ps, 'Europe', 'ns', 5, 1, Random(5)).single;
      final options = swapCandidates(q, 0, ps, 'Europe', 'ns');
      expect(options, isNotEmpty);
      for (final o in options) {
        expect(q.items.map((p) => p.id), isNot(contains(o.id)));
        final swapped = OrderQuestion([o, ...q.items.skip(1)]);
        gapHolds([swapped], 'Europe', 'ns');
      }
    });

    test('west to east leaves out places near the 180° line, where the order across the Pacific would mislead', () {
      final ps = places('world', small: true);
      final pacific = ps.where((p) => p.point.dx.abs() > orderPacificLimit).map((p) => p.id).toSet();
      expect(pacific, containsAll(['TON', 'WSM', 'FJI', 'NZL']));
      for (final d in ['we', 'ew']) {
        for (final q in pickQuestions(ps, 'world', d, 6, 10, Random(9))) {
          expect(q.items.where((p) => pacific.contains(p.id)), isEmpty);
        }
        expect(
          swapCandidates(
            pickQuestions(ps, 'world', d, 4, 1, Random(1)).single,
            0,
            ps,
            'world',
            d,
          ).where((p) => pacific.contains(p.id)),
          isEmpty,
        );
      }
      // North to south they take part.
      final ns = pickQuestions(places('Oceania', small: true), 'Oceania', 'ns', 4, 10, Random(2));
      expect(ns.expand((q) => q.items).where((p) => pacific.contains(p.id)), isNotEmpty);
    });

    test('the world is worked out once: the same places come back for every map', () {
      final a = places('Europe').first;
      final b = places('world').firstWhere((p) => p.id == a.id);
      expect(identical(a, b), isTrue);
    });

    test('a shuffled list for the screen is never already in the right order', () {
      final q = pickQuestions(places('ge_regions'), 'ge_regions', 'ns', 4, 1, Random(1)).single;
      for (var seed = 0; seed < 300; seed++) {
        final s = shuffledForPlay(q, 'ns', Random(seed));
        expect(s.items.map((p) => p.id).toList(), isNot(q.rightOrder('ns')));
        expect(s.items.map((p) => p.id).toSet(), q.items.map((p) => p.id).toSet());
      }
    });

    test('small countries only when asked for', () {
      expect(places('world', small: true).length, greaterThan(places('world').length));
    });
  });

  test('the game is registered, with its strings in both languages', () {
    expect(gameModule('order')!.hasSetup, isTrue);
    expect(pickableGames(), contains('order'));
    for (final lang in ['ka', 'en']) {
      final t = S(lang);
      for (final k in [
        'game_order',
        'order_mode_phones',
        'order_mode_screen',
        for (final d in orderDirections) ...['order_dir_$d', 'order_task_$d', 'order_top_$d', 'order_bottom_$d'],
        'order_score',
        'order_show_answer',
        'order_class_pos',
      ]) {
        expect(t[k], isNot(k), reason: '$lang $k');
      }
    }
  });
}
