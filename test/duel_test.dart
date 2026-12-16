import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/duel/duel.dart';
import 'package:geoclass/duel/duel_answers_page.dart';
import 'package:geoclass/duel/duel_map.dart';
import 'package:geoclass/duel/duel_page.dart';
import 'package:geoclass/duel/duel_setup_page.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/puzzle.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final text = File('assets/world.json').readAsStringSync();
  final world = parseDuelWorld(text);
  final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());
  DuelShape country(String id) => world.singleWhere((c) => c.id == id);

  group('rules', () {
    Duel duel(int players, {int seconds = 45, int places = 10}) =>
        Duel([for (var i = 0; i < players; i++) 'P$i'], seconds, DuelDeck(1, places));

    test('only the clock of the player whose turn it is runs', () {
      final d = duel(2)..tick(5000);
      expect(d.players.map((p) => p.left), [40000, 45000]);
    });

    test('a right answer is a point, and the next player gets a new place', () {
      final d = duel(2);
      final first = d.item;
      d.judge(true);
      expect((d.players[0].score, d.players[0].left, d.turn), (1, 45000, 1));
      expect(d.item, isNot(first));
    });

    test('a pass costs three seconds, no point, and the turn goes to the next player', () {
      final d = duel(3)..judge(false);
      expect((d.players[0].score, d.players[0].left, d.turn), (0, 42000, 1));
    });

    test('the turn goes round and skips whoever is out; the last one playing wins', () {
      final d = duel(3);
      expect(d.tick(45000), isTrue);
      expect((d.turn, d.finished), (1, false));
      d.judge(true);
      expect(d.turn, 2);
      d.judge(true);
      expect(d.turn, 1);
      d.tick(45000);
      expect((d.finished, d.winner!.name), (true, 'P2'));
      expect(d.ranking.map((p) => p.name), ['P2', 'P1', 'P0']);
      expect(d.tick(1000), isFalse);
      d.judge(true);
      expect(d.winner!.score, 1);
    });

    test('a pass with less than three seconds left is the end', () {
      final d = duel(2)
        ..tick(43000)
        ..judge(false);
      expect((d.players[0].left, d.winner!.name), (0, 'P1'));
    });

    test('a wrong press can be turned round, also when it ended the game', () {
      final d = duel(2)..judge(true);
      final (turn, item) = (d.turn, d.item);
      d.rejudge();
      expect((d.players[0].score, d.players[0].left), (0, 42000));
      d.rejudge();
      expect((d.players[0].score, d.players[0].left), (1, 45000));
      expect((d.turn, d.item), (turn, item));

      final end = duel(2)
        ..tick(43000)
        ..judge(false);
      expect(end.finished, isTrue);
      end.rejudge();
      expect((end.finished, end.turn, end.players[0].left, end.players[0].score), (false, 1, 2000, 1));
    });

    test('every place comes once before any comes back, and none twice running', () {
      for (var seed = 0; seed < 40; seed++) {
        final d = Duel(['a', 'b'], 60, DuelDeck(seed, 5));
        final seen = <int>[];
        for (var i = 0; i < 25; i++) {
          seen.add(d.item);
          d.judge(true);
        }
        for (var i = 0; i < 25; i += 5) {
          expect(seen.sublist(i, i + 5).toSet(), hasLength(5));
        }
        for (var i = 1; i < 25; i++) {
          expect(seen[i], isNot(seen[i - 1]));
        }
      }
    });
  });

  group('answer code', () {
    test('a code gives back its map and order; one wrong digit gives nothing', () {
      for (final m in [...duelWorldMaps, ...duelGeorgiaMaps]) {
        for (final small in [false, true]) {
          final code = DuelCode.random(m, small, Random(m.length));
          final text = code.toString();
          expect(text, hasLength(6));
          final back = DuelCode.parse(code.spaced)!;
          expect((back.map, back.small, back.seed), (m, small, code.seed));
          for (var i = 0; i < 6; i++) {
            for (var d = 0; d < 10; d++) {
              if (text[i] == '$d') continue;
              expect(DuelCode.parse(text.replaceRange(i, i + 1, '$d')), isNull);
            }
          }
        }
      }
      for (final bad in ['', '12345', 'abcdef', '1234567', '000000']) {
        expect(DuelCode.parse(bad), isNull);
      }
    });

    test('the order is the same on every device, forever', () {
      List<int> first(int seed) {
        final d = DuelDeck(seed, 145);
        return [
          for (var i = 0; i < 5; i++) [d.item, d.next()].first as int,
        ];
      }

      // If this fails, phones and screens of different versions would show different answers.
      expect(first(0), [36, 47, 96, 15, 45]);
      expect(first(1234), [45, 113, 64, 12, 112]);
      expect({for (var s = 0; s < 300; s++) first(s).first}.length, greaterThan(90));
    });

    testWidgets('the phone shows the name the big screen asks, number by number', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(() => Future.wait([loadDuelWorld(), loadGeoUnits()]));
      const code = DuelCode('ge_municipalities', false, 77);
      await tester.pumpWidget(
        const MaterialApp(
          home: DuelAnswersPage(s: S('ka'), lang: 'ka'),
        ),
      );
      await tester.enterText(find.byKey(const Key('duel_code_field')), '123456');
      await tester.tap(find.byKey(const Key('duel_code_open')));
      await tester.pump();
      expect(find.text(const S('ka')['duel_code_wrong']), findsOneWidget);
      await tester.enterText(find.byKey(const Key('duel_code_field')), code.spaced);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('duel_code_open')));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      final asked = DuelMap.of(code.map, world, units).asked;
      final duel = Duel(['a', 'b'], 60, DuelDeck(code.seed, asked.length));
      for (var i = 0; i < 80; i++) {
        expect(tester.widget<Text>(find.byKey(const Key('duel_answer'))).data, asked[duel.item].ka);
        expect(tester.widget<Text>(find.byKey(const Key('duel_answer_number'))).data, '№ ${duel.deck.number}');
        duel.judge(true);
        await tester.tap(find.byKey(const Key('duel_answer_next')));
        await tester.pump();
      }
      await tester.tap(find.byKey(const Key('duel_answer_back')));
      await tester.pump();
      expect(find.text('№ 80'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('maps', () {
    test('every shape of the source is there; 194 states are asked: the UN members and the Vatican', () {
      expect(world.where((c) => !c.under), hasLength(249));
      expect(world.map((c) => c.id).toSet(), hasLength(world.length));
      final asked = DuelMap.of('world', world, units, small: true).asked;
      expect(asked, hasLength(194));
      expect(asked.map((c) => c.ka).toSet(), hasLength(194));
      expect(asked.map((c) => c.en).toSet(), hasLength(194));
      expect(asked.map((c) => c.id), containsAll(['GEO', 'NOR', 'VCT', 'FRA', 'UKR', 'SDS']));
    });

    test('each continent has countries enough, and small ones only if wanted', () {
      for (final m in duelWorldMaps) {
        final few = DuelMap.of(m, world, units).asked, all = DuelMap.of(m, world, units, small: true).asked;
        expect(few.length, greaterThanOrEqualTo(4), reason: m);
        expect(all.length, greaterThanOrEqualTo(few.length), reason: m);
        expect(few.every((c) => c.km2 >= duelSmallCountry), isTrue);
      }
      final large = DuelMap.of('world', world, units).asked.map((c) => c.id);
      expect(large, containsAll(['GEO', 'ARM', 'AZE']));
      expect(large, isNot(contains('MCO')));
    });

    test('all regions and municipalities of Georgia are asked', () {
      expect(DuelMap.of('ge_regions', world, units).asked.map((r) => r.id), units.regions.map((r) => r.id));
      expect(DuelMap.of('ge_municipalities', world, units).asked, hasLength(66));
    });

    test('borders by international recognition', () {
      final shapes = DuelMap.of('world', world, units).shapes;
      List<String> at(double lon, double lat) => [
        for (final c in shapes)
          if (c.path.contains(duelProject(lon, lat))) c.id,
      ];
      for (final (place, lon, lat, id) in [
        ('Simferopol', 34.1, 44.95, 'UKR'),
        ('Kerch', 36.4, 45.3, 'UKR'),
        ('Donetsk', 37.8, 48.0, 'UKR'),
        ('Sokhumi', 41.05, 43.02, 'GEO'),
        ('Gali', 41.75, 42.63, 'GEO'),
        ('Tskhinvali', 43.97, 42.23, 'GEO'),
        ('Java', 43.92, 42.39, 'GEO'),
        ('Dnestr', 29.6, 46.85, 'MDA'),
        ('Northern Cyprus', 33.4, 35.3, 'CYP'),
        ('Hargeisa', 44.06, 9.56, 'SOM'),
        ('Stepanakert', 46.75, 39.82, 'AZE'),
      ]) {
        expect(at(lon, lat), [id], reason: place);
      }
      // Of no country in the source: land all the same, not sea.
      final land = DuelMap.of('world', world, units).land;
      for (final (lon, lat) in [(35.75, 33.0), (28.4, 9.7)]) {
        expect(at(lon, lat), isEmpty);
        expect(land.any((c) => c.path.contains(duelProject(lon, lat))), isTrue);
      }
    });

    test("Georgia's outline in the world holds all of its regions", () {
      final georgia = country('GEO');
      for (final r in units.regions) {
        final middle = DuelShape(r.id, r.rings).focus.center;
        expect(georgia.path.contains(middle), isTrue, reason: r.id);
      }
    });

    test('the map goes to the country itself, not to the far-off parts', () {
      expect(country('FRA').focus.width, lessThan(20));
      expect(country('USA').focus.width, lessThan(70));
      expect(country('RUS').focus.width, inInclusiveRange(140, 160));
    });

    test('the view keeps the whole country on the screen, neighbours around it, and stays on the map', () {
      for (final aspect in [0.6, 1.0, 1.9]) {
        for (final (map, georgia) in [('world', false), ('ge_regions', true), ('ge_municipalities', true)]) {
          for (final c in DuelMap.of(map, world, units, small: true).asked) {
            final v = DuelView.around(c.focus, aspect, georgia: georgia);
            final box = Rect.fromCenter(center: v.center, width: v.width, height: v.width / aspect);
            expect(box.contains(c.focus.topLeft) && box.contains(c.focus.bottomRight), isTrue, reason: c.id);
            expect(box.width, greaterThan(c.focus.width * 1.2), reason: c.id);
            expect(box.top >= -170.01 && box.bottom <= 170.01, isTrue, reason: c.id);
          }
        }
      }
    });

    test('a flight starts and ends exactly and takes the short way round the world', () {
      const a = DuelView(Offset(170, 10), 40), b = DuelView(Offset(-170, 20), 30);
      final start = DuelView.between(a, b, 0), middle = DuelView.between(a, b, 0.5), end = DuelView.between(a, b, 1);
      expect((start.center.dx - 170) % 360, closeTo(0, 1e-9));
      expect(start.width, closeTo(40, 1e-9));
      expect(end.center, b.center);
      expect(end.width, closeTo(30, 1e-9));
      expect(middle.center.dx.abs(), closeTo(180, 1e-6));
    });
  });

  group('screen', () {
    for (final (name, size) in [('phone', const Size(360, 740)), ('projector', const Size(1280, 720))]) {
      for (final lang in ['ka', 'en']) {
        testWidgets('a whole game on a $name, $lang', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final s = S(lang);
          final map = DuelMap.of('ge_regions', world, units);
          await tester.pumpWidget(
            MaterialApp(
              home: DuelPage(
                s: s,
                lang: lang,
                names: const ['ანა', 'ლუკა'],
                seconds: 30,
                map: map,
                code: const DuelCode('ge_regions', false, 2),
              ),
            ),
          );
          await tester.pump();
          expect(find.byKey(const Key('duel_correct')), findsNothing);
          await tester.tap(find.byKey(const Key('duel_start')));
          Future<void> wait(int ms) async {
            for (var i = 0; i < ms; i += 50) {
              await tester.pump(const Duration(milliseconds: 50));
            }
          }

          String clock(int i) => tester.widget<Text>(find.byKey(Key('duel_clock_$i'))).data!;
          DuelMapView view() => tester.widget<DuelMapView>(find.byType(DuelMapView));

          await wait(1300);
          final first = view().lit!;
          // The name is not on the screen while it is asked.
          expect(find.text(first.name(lang)!), findsNothing);
          await wait(3000);
          expect(clock(0), anyOf('27', '28'));
          expect(clock(1), '30');
          await tester.tap(find.byKey(const Key('duel_correct')));
          await tester.pump();
          expect(find.text(first.name(lang)!), findsOneWidget);
          final held = clock(0);
          await wait(2400);
          expect(clock(0), held);
          expect(view().lit!.id, isNot(first.id));
          await wait(2000);
          expect(clock(0), held);
          // By the keyboard: the second player passes.
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
          await tester.pump();
          expect(find.text(s['duel_to_correct']), findsOneWidget);
          await tester.tap(find.byKey(const Key('duel_rejudge')));
          await tester.pump();
          expect(find.text(s['duel_to_pass']), findsOneWidget);
          await wait(4000);
          await tester.tap(find.byKey(const Key('duel_pause')));
          await tester.pump();
          final paused = clock(0);
          await wait(3000);
          expect(clock(0), paused);
          await tester.tap(find.byKey(const Key('duel_pause')));
          await wait(34000);
          expect(find.byKey(const Key('duel_result')), findsOneWidget);
          expect(find.text(s.f('duel_winner', ['ლუკა'])), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.byKey(const Key('duel_again')));
          await tester.pump();
          expect(find.byKey(const Key('duel_start')), findsOneWidget);
          expect(clock(0), '30');
          // The order goes on, so the phone's numbers still fit.
          await tester.tap(find.byKey(const Key('duel_start')));
          await wait(1400);
          expect(tester.widget<Text>(find.byKey(const Key('duel_turn'))).data, contains(' 4 '));
        });
      }
    }

    testWidgets('many players fit on a narrow phone', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: DuelPage(
            s: const S('ka'),
            lang: 'ka',
            names: [for (var i = 0; i < duelMaxPlayers; i++) 'ძალიან გრძელი სახელი ნომერი $i'],
            seconds: 45,
            map: DuelMap.of('world', world, units),
            code: const DuelCode('world', false, 1),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('duel_start')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the teacher sets the players, the time and the map', (tester) async {
      tester.view.physicalSize = const Size(360, 2200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(
          home: DuelSetupPage(s: S('ka'), lang: 'ka'),
        ),
      );
      expect(find.byType(TextField), findsNWidgets(2));
      await tester.tap(find.byKey(const Key('duel_add')));
      await tester.pump();
      expect(find.byType(TextField), findsNWidgets(3));
      await tester.enterText(find.byKey(const Key('duel_name_0')), 'ანა');
      await tester.tap(find.byKey(const Key('duel_remove_1')));
      await tester.pump();
      expect(find.byType(TextField), findsNWidgets(2));
      await tester.tap(find.byKey(const Key('duel_map_ge_regions')));
      await tester.pump();
      expect(find.byKey(const Key('duel_small')), findsNothing);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('duel_play')));
        await Future.wait([loadDuelWorld(), loadGeoUnits()]);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final page = tester.widget<DuelPage>(find.byType(DuelPage));
      expect(page.names, ['ანა', 'მოსწავლე 2']);
      expect((page.seconds, page.map.asked.length), (45, 13));
      expect(tester.takeException(), isNull);
    });
  });

  test('every text of the duel is in both languages', () {
    final ka = S.keys['ka']!.keys.where((k) => k.startsWith('duel_')).toSet();
    expect(ka, S.keys['en']!.keys.where((k) => k.startsWith('duel_')).toSet());
    for (final m in [...duelWorldMaps, ...duelGeorgiaMaps]) {
      expect(ka, contains('duel_map_$m'));
    }
    expect(jsonDecode(text), isA<List<dynamic>>());
  });
}
