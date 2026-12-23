import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/api.dart';
import 'package:geoclass/duel/duel.dart';
import 'package:geoclass/duel/duel_map.dart';
import 'package:geoclass/duel/duel_page.dart';
import 'package:geoclass/duel/duel_remote_page.dart';
import 'package:geoclass/duel/duel_setup_page.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/home_page.dart';
import 'package:geoclass/main.dart';
import 'package:geoclass/puzzle.dart';
import 'package:geoclass/settings.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final text = File('assets/world.json').readAsStringSync();
  final world = parseDuelWorld(text);
  final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());
  DuelShape country(String id) => world.singleWhere((c) => c.id == id);

  group('rules', () {
    Duel duel(int players, {int seconds = 45, int places = 10}) =>
        Duel([for (var i = 0; i < players; i++) 'P$i'], seconds, DuelDeck(places, Random(1)));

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
        final d = Duel(['a', 'b'], 60, DuelDeck(5, Random(seed)));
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
      expect(DuelMap.of('ge_municipalities', world, units).asked, hasLength(71));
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
    testWidgets('a screen reader gets the source as a small link, and each clock and score with its name', (t) async {
      final handle = t.ensureSemantics();
      t.view.physicalSize = const Size(360, 740);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: DuelPage(
            s: const S('ka'),
            lang: 'ka',
            names: const ['ანა', 'ლუკა'],
            seconds: 45,
            map: DuelMap.of('world', world, units),
            api: Api(client: MockClient((_) async => fail('Nothing is sent without the phone'))),
          ),
        ),
      );
      await t.pump();
      await t.tap(find.byKey(const Key('duel_start')));
      await t.pump();
      final link = find.semantics.byLabel('Natural Earth').evaluate().single;
      expect(link.getSemanticsData().flagsCollection.isLink, isTrue);
      expect(link.rect.width, lessThan(200));
      expect(link.rect.height, lessThan(60));
      expect(find.semantics.byLabel('ჯერი: ანა'), findsOne);
      expect(find.semantics.byLabel('ანა. დრო: 45 წამი. ქულა: 0'), findsOne);
      expect(find.semantics.byLabel('ლუკა. დრო: 45 წამი. ქულა: 0'), findsOne);
      expect(find.semantics.byLabel('45'), findsNothing);
      await t.pumpWidget(const SizedBox());
      handle.dispose();
    });

    for (final (name, size) in [('phone', const Size(360, 740)), ('projector', const Size(1280, 720))]) {
      for (final lang in ['ka', 'en']) {
        testWidgets('a whole game on a $name, $lang', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final s = S(lang);
          final map = DuelMap.of('ge_regions', world, units);
          // On a phone this label has two lines.
          String way(String key) => name == 'phone' ? s[key].replaceFirst(': ', ':\n') : s[key];
          await tester.pumpWidget(
            MaterialApp(
              home: DuelPage(
                s: s,
                lang: lang,
                names: const ['ანა', 'ლუკა'],
                seconds: 30,
                map: map,
                api: Api(client: MockClient((_) async => fail('Nothing is sent without the phone'))),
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
          expect(find.text(way('duel_to_correct')), findsOneWidget);
          await tester.tap(find.byKey(const Key('duel_rejudge')));
          await tester.pump();
          expect(find.text(way('duel_to_pass')), findsOneWidget);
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
        });
      }
    }

    testWidgets('without a phone: the answer on the big screen, then right or wrong', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const s = S('ka');
      await tester.pumpWidget(
        MaterialApp(
          home: DuelPage(
            s: s,
            lang: 'ka',
            names: const ['ანა', 'ლუკა'],
            seconds: 30,
            map: DuelMap.of('ge_regions', world, units),
            api: Api(client: MockClient((_) async => fail('Nothing is sent without the phone'))),
          ),
        ),
      );
      Future<void> wait(int ms) async {
        for (var i = 0; i < ms; i += 50) {
          await tester.pump(const Duration(milliseconds: 50));
        }
      }

      String textOf(String key) => tester.widget<Text>(find.byKey(Key(key))).data!;
      String lit() => tester.widget<DuelMapView>(find.byType(DuelMapView)).lit!.ka!;
      await wait(100);
      await tester.tap(find.byKey(const Key('duel_start')));
      await wait(2500);
      final first = lit();
      expect(find.text(first), findsNothing);
      await tester.tap(find.byKey(const Key('duel_show')));
      await tester.pump();
      expect(find.text(first), findsOneWidget);
      expect(find.text(s['duel_wrong']), findsOneWidget);
      // The clock stands for as long as the teacher needs.
      final held = textOf('duel_clock_0');
      await wait(5000);
      expect(textOf('duel_clock_0'), held);
      expect(textOf('duel_score_0'), '0');
      await tester.tap(find.byKey(const Key('duel_correct')));
      await wait(2300);
      expect(textOf('duel_score_0'), '1');
      // By the keyboard, and wrong this time.
      final second = lit();
      expect(second, isNot(first));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.pump();
      expect(find.text(second), findsOneWidget);
      final before = int.parse(textOf('duel_clock_1'));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await wait(2300);
      expect(textOf('duel_score_1'), '0');
      expect(int.parse(textOf('duel_clock_1')), before - 3);
      expect(lit(), isNot(second));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the phone shows the answer and judges; the big screen follows', (tester) async {
      tester.view.physicalSize = const Size(1500, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final server = _Room();
      final api = Api(teacherKey: 'k', client: MockClient(server.answer));
      const s = S('ka');
      final screen = GlobalKey(), phone = GlobalKey();
      Widget both(String? room) => MaterialApp(
        home: Row(
          children: [
            SizedBox(
              width: 1100,
              child: Navigator(
                key: screen,
                onGenerateRoute: (_) => MaterialPageRoute<void>(
                  builder: (_) => DuelPage(
                    s: s,
                    lang: 'ka',
                    names: const ['ანა', 'ლუკა'],
                    seconds: 30,
                    map: DuelMap.of('ge_regions', world, units),
                    api: api,
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 360,
              child: room == null ? null : DuelRemotePage(key: phone, s: s, lang: 'ka', api: api, room: room),
            ),
          ],
        ),
      );
      Future<void> wait(int ms) async {
        for (var i = 0; i < ms; i += 50) {
          await tester.pump(const Duration(milliseconds: 50));
        }
      }

      String textOf(String key) => tester.widget<Text>(find.byKey(Key(key))).data!;
      String lit() => tester.widget<DuelMapView>(find.byType(DuelMapView)).lit!.ka!;
      Future<void> press(String what) async {
        await tester.tap(find.byKey(Key('remote_$what')));
        await wait(150);
      }

      await tester.pumpWidget(both(null));
      await wait(100);
      expect(server.room, isNull);
      await tester.tap(find.byKey(const Key('duel_phone_first')));
      await wait(500);
      expect(find.byKey(const Key('duel_qr')), findsOneWidget);
      expect(server.room, hasLength(22));
      expect(duelRoom('https://geoclass.qgis.ge/duel#/duel/${server.room}'), server.room);

      // The phone comes: the code goes away by itself.
      await tester.pumpWidget(both(server.room));
      await wait(600);
      expect(find.byKey(const Key('duel_qr')), findsNothing);
      expect(find.byKey(const Key('duel_phone_on')), findsOneWidget);

      await press('start');
      await wait(1500);
      final first = lit();
      expect(textOf('remote_answer'), first);
      // On the phone only.
      expect(find.text(first), findsOneWidget);
      await press('right');
      expect(textOf('duel_score_0'), '1');
      await wait(2500);
      final second = lit();
      expect(second, isNot(first));
      expect(textOf('remote_answer'), second);
      await press('pass');
      expect(int.parse(textOf('duel_clock_1')), lessThanOrEqualTo(27));
      await press('undo');
      expect(textOf('duel_score_1'), '1');
      await wait(3500);
      await press('pause');
      final held = textOf('duel_clock_0');
      await wait(2000);
      expect(textOf('duel_clock_0'), held);
      await press('resume');

      // A press for a place that is gone judges nothing.
      final scores = (textOf('duel_score_0'), textOf('duel_score_1'));
      server.leave('phone', {'do': 'right', 'n': 1});
      await wait(200);
      expect((textOf('duel_score_0'), textOf('duel_score_1')), scores);

      // The server forgets everything: both say it again.
      server.restart();
      await wait(2600);
      expect(server.values['screen'], isNotNull);
      expect(textOf('remote_answer'), lit());

      expect(server.sent, isNot(contains('ანა')));
      expect(server.sent, isNot(contains('ლუკა')));

      // The big screen's clocks run out; a new game is started from the phone.
      await wait(70000);
      expect(find.byKey(const Key('duel_result')), findsOneWidget);
      await press('again');
      expect(find.byKey(const Key('duel_start')), findsOneWidget);
      expect(find.byKey(const Key('remote_start')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 20));
    });

    testWidgets('a phone without the key gets the sign-in, not the answers', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: DuelRemoteRoute(settings: Settings(), room: 'a' * 22),
        ),
      );
      expect(find.byType(TeacherKeyPage), findsOneWidget);
      expect(find.byType(DuelRemotePage), findsNothing);
    });

    for (final (name, size) in [
      ('phone', const Size(360, 740)),
      ('phone on its side', const Size(800, 360)),
      ('projector', const Size(1280, 720)),
    ]) {
      testWidgets('the way back from a wrong press is large enough to read on a $name', (tester) async {
        // The test font is twice as wide as the real one, so the app's own are needed here.
        for (final font in ['Roboto', 'NotoSansGeorgian']) {
          await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font-Regular.ttf'))).load();
        }
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        for (final lang in ['ka', 'en']) {
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(fontFamily: 'Roboto', fontFamilyFallback: const ['NotoSansGeorgian']),
              home: DuelPage(
                key: ValueKey(lang),
                s: S(lang),
                lang: lang,
                names: const ['ანა', 'ლუკა'],
                seconds: 120,
                map: DuelMap.of('ge_regions', world, units),
                api: Api(client: MockClient((_) async => fail('Nothing is sent without the phone'))),
              ),
            ),
          );
          Future<void> wait() async {
            for (var i = 0; i < 100; i++) {
              await tester.pump(const Duration(milliseconds: 50));
            }
          }

          await tester.tap(find.byKey(const Key('duel_start')));
          await wait();
          for (final press in ['duel_correct', 'duel_pass']) {
            await tester.tap(find.byKey(Key(press)));
            await wait();
            final text = find.descendant(
              of: find.byKey(const Key('duel_rejudge')),
              matching: find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().length > 5),
            );
            final box = tester.renderObject<RenderParagraph>(text);
            final scale = tester.getRect(text).height / box.size.height;
            expect(box.text.style!.fontSize! * scale, greaterThanOrEqualTo(11.5), reason: '$lang, $press');
          }
        }
        await tester.pumpWidget(const SizedBox());
      });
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
            api: Api(),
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
        MaterialApp(
          home: DuelSetupPage(s: const S('ka'), lang: 'ka', api: Api()),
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
      expect((page.seconds, page.map.asked.length), (45, 12));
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

/// worker/src/duel.ts in small.
class _Room {
  String? room;
  final values = <String, Map<String, dynamic>>{};
  final _revs = <String, String>{};
  final _waiting = <String, List<Completer<void>>>{'screen': [], 'phone': []};
  String sent = '';
  int _n = 0;

  static String _other(String side) => side == 'screen' ? 'phone' : 'screen';

  void leave(String side, Map<String, dynamic> value) {
    values[side] = value;
    _revs[side] = 'r${++_n}';
    _wake(_other(side));
  }

  void _wake(String side) {
    for (final w in [..._waiting[side]!]) {
      w.complete();
    }
    _waiting[side]!.clear();
  }

  void restart() {
    values.clear();
    _revs.clear();
    _wake('screen');
    _wake('phone');
  }

  Future<http.Response> answer(http.Request request) async {
    final [_, _, name, side] = request.url.pathSegments;
    room ??= name;
    expect(name, room);
    if (request.method == 'POST') {
      sent += request.body;
      leave(side, jsonDecode(request.body) as Map<String, dynamic>);
      return http.Response('{"ok":true}', 200);
    }
    final from = _other(side);
    if (_revs[from] == request.url.queryParameters['seen']) {
      final w = Completer<void>();
      _waiting[side]!.add(w);
      await Future.any([w.future, Future<void>.delayed(const Duration(seconds: 8))]);
      _waiting[side]!.remove(w);
    }
    return http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'rev': _revs[from],
          'value': values[from],
          'mine': values.containsKey(side),
          'peer': values.containsKey(from) || _waiting[from]!.isNotEmpty,
        }),
      ),
      200,
    );
  }
}
