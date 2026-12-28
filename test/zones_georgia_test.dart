import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/zones/georgia.dart';
import 'package:geoclass/zones/zone_touch.dart';
import 'package:geoclass/zones/zones.dart';
import 'package:geoclass/zones/zones_page.dart';
import 'package:geoclass/zones/zones_setup_page.dart';

/// "Which zone is it?" on the map of Georgia.
void main() {
  final touch = ZoneTouch.parse(File('assets/zones_ge/touch.bin').readAsBytesSync(), georgiaZones);

  /// Where a place is on the picture (tool/zones/build_georgia_zones.py prints the frame).
  Offset at(double lon, double lat) => Offset((lon - 39.92) / 7.06, (43.7 - lat) / 2.7);

  test('seven zones, each with its map and its words in both languages', () {
    final ids = {for (final z in georgiaZones) z.id};
    expect(ids, hasLength(7));
    expect(ids.intersection({for (final z in zones) z.id}), isEmpty);
    for (final lang in ['ka', 'en']) {
      expect({for (final z in georgiaZones) z.name(lang)}, hasLength(7));
      for (final z in georgiaZones) {
        expect(z.fact(lang), endsWith('.'), reason: z.id);
        // Said before the answer: the place must not give the name away.
        expect(z.where(lang).toLowerCase(), isNot(contains(z.name(lang).toLowerCase())), reason: z.id);
      }
    }
    for (final z in georgiaZones) {
      expect(z.near.length, greaterThanOrEqualTo(2), reason: z.id);
      expect(ids.containsAll(z.near), isTrue, reason: z.id);
      expect(z.near, isNot(contains(z.id)));
    }
    expect(
      {for (final f in Directory('assets/zones_ge').listSync()) f.uri.pathSegments.last},
      {
        for (final n in ['land_light', 'land_dark', 'relief', 'relief_pale', ...ids])
          '${n.replaceFirst('ge_', '')}.webp',
        'touch.bin',
      },
    );
  });

  test('the levels: five zones that differ, then all with look-alikes', () {
    for (final (level, count) in [(ZoneLevel.easy, 5), (ZoneLevel.hard, 7)]) {
      for (var seed = 0; seed < 100; seed++) {
        final quiz = zoneQuiz(level, Random(seed), ZonePlace.georgia);
        expect({for (final q in quiz) q.zone.id}, hasLength(count));
        for (final q in quiz) {
          expect({for (final c in q.choices) c.id}, hasLength(4));
          expect(q.choices, contains(q.zone));
          expect(zonesOf(level, ZonePlace.georgia), containsAll(q.choices));
          if (level == ZoneLevel.hard) {
            expect(q.choices.where((c) => q.zone.near.contains(c.id)).length, greaterThanOrEqualTo(2));
          }
        }
      }
    }
  });

  test('well-known places lie in their zones', () {
    for (final (name, lon, lat, zone) in const [
      ('Poti', 41.67, 42.15, 'colchis'),
      ('Samtredia', 42.34, 42.16, 'colchis'),
      ('Marneuli', 44.80, 41.475, 'dry'),
      ('the middle of Tbilisi', 44.80, 41.70, 'dry'),
      ('Shiraki', 46.25, 41.38, 'dry'),
      ('Vashlovani', 46.6, 41.2, 'dry'),
      ('Telavi', 45.47, 41.92, 'forest'),
      ('Gori', 44.11, 41.98, 'forest'),
      ('Borjomi', 43.4, 41.84, 'forest'),
      ('Akhalkalaki', 43.48, 41.41, 'msteppe'),
      ('Tsalka', 44.09, 41.60, 'msteppe'),
      ('the Jvari pass', 44.45, 42.505, 'subalpine'),
      ('the Abano pass', 45.52, 42.29, 'alpine'),
      ('Mkinvartsveri', 44.52, 42.70, 'nival'),
      ('Shkhara', 43.11, 43.0, 'nival'),
    ]) {
      expect(
        touch.hits(georgiaZones.firstWhere((z) => z.id == 'ge_$zone'), at(lon, lat), near: 0.003),
        isTrue,
        reason: name,
      );
    }
    expect(touch.at(at(41.0, 42.0)), isEmpty, reason: 'the Black Sea');
    expect(touch.at(at(45.0, 43.3)), isEmpty, reason: 'beyond the border');
  });

  test('the whole country is in some zone, and nowhere in two', () {
    var cells = 0;
    for (var y = 0; y < touch.height; y++) {
      for (var x = 0; x < touch.width; x++) {
        final here = touch.at(Offset((x + 0.5) / touch.width, (y + 0.5) / touch.height));
        expect(here.length, lessThan(2));
        cells += here.length;
      }
    }
    // 69 700 km2 of 583 by 300 km.
    expect(cells / (touch.width * touch.height), closeTo(0.4, 0.02));
  });

  group('on the screen', () {
    setUp(() {
      rootBundle.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', (
        m,
      ) async {
        final key = Uri.decodeFull(String.fromCharCodes(m!.buffer.asUint8List(m.offsetInBytes, m.lengthInBytes)));
        return key.startsWith('assets/zones') ? ByteData.sublistView(File(key).readAsBytesSync()) : null;
      });
    });
    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(
        'flutter/assets',
        null,
      ),
    );

    Future<void> show(WidgetTester t, Widget page, {Size size = const Size(1200, 1600), double text = 1}) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
            child: child!,
          ),
          home: page,
        ),
      );
      await t.pumpAndSettle();
    }

    Future<void> tap(WidgetTester t, String key) async {
      await t.ensureVisible(find.byKey(Key(key)));
      await t.pumpAndSettle();
      await t.tap(find.byKey(Key(key)));
      await t.pumpAndSettle();
    }

    ZonesPageState state(WidgetTester t) => t.state<ZonesPageState>(find.byType(ZonesPage));
    List<Uint8List> shown(WidgetTester t) => [
      for (final i in t.widgetList<Image>(find.byType(Image))) (i.image as MemoryImage).bytes,
    ];
    Uint8List file(String n) => File('assets/zones_ge/$n.webp').readAsBytesSync();

    testWidgets('chosen in the setup: its own maps, sources and words, and a new game stays there', (t) async {
      const s = S('ka');
      await show(t, const ZonesSetupPage(s: s));
      expect(find.text(s['zones_how_both']), findsOneWidget);
      await tap(t, 'zones_place_georgia');
      expect(find.text(s['zones_how_both']), findsNothing);
      expect(find.text(s['zones_how_both_ge']), findsOneWidget);
      expect(find.text(s['zones_easy_hint_ge']), findsOneWidget);
      expect(find.text(s['zones_scheme']), findsOneWidget);
      await tap(t, 'zones_play');
      expect(state(t).quiz, hasLength(5));
      expect(shown(t), [file('land_light'), file(state(t).quiz[0].zone.id.substring(3))]);
      expect(find.textContaining('SRTM'), findsOneWidget);
      expect(find.textContaining('GLWD'), findsNothing);
      expect(find.text(s['zones_scheme']), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        await tap(t, 'zones_answer_${state(t).quiz[i].zone.id}');
        await tap(t, 'zones_next');
      }
      expect(find.text(s['zones_all']), findsOneWidget);
      await tap(t, 'zones_new');
      expect(georgiaZones, contains(state(t).quiz[0].zone));
    });

    testWidgets('on relief, and a screen reader hears where on the map of Georgia', (t) async {
      const s = S('en');
      final handle = t.ensureSemantics();
      await show(t, ZonesPage(s: s, level: ZoneLevel.hard, place: ZonePlace.georgia, relief: true, random: Random(1)));
      final zone = state(t).quiz[0].zone;
      expect(shown(t), [file('relief_pale'), file(zone.id.substring(3))]);
      expect(find.bySemanticsLabel(s.f('zones_map_ge', [zone.whereEn])), findsOneWidget);
      expect(find.textContaining('OpenTopoMap'), findsNothing, reason: 'its relief is our own');
      handle.dispose();
    });

    testWidgets('finding: a right touch, and a wrong one that says what is there', (t) async {
      const s = S('ka');
      Future<void> check(Offset p) async {
        final map = t.getRect(find.byKey(const Key('zones_map')));
        await t.tapAt(map.topLeft + Offset(p.dx * map.width, p.dy * map.height));
        await t.pumpAndSettle();
        await tap(t, 'zones_check');
      }

      const places = {
        'ge_colchis': (41.8, 42.2),
        'ge_dry': (46.25, 41.38),
        'ge_forest': (43.6, 42.2),
        'ge_msteppe': (43.45, 41.38),
        'ge_nival': (44.52, 42.70),
      };
      await show(
        t,
        ZonesPage(s: s, level: ZoneLevel.easy, mode: ZoneMode.find, place: ZonePlace.georgia, random: Random(3)),
      );
      final wrong = state(t).quiz[0].zone;
      final other = wrong.id == 'ge_colchis' ? 'ge_dry' : 'ge_colchis';
      await check(at(places[other]!.$1, places[other]!.$2));
      expect(
        find.textContaining(s.f('zones_find_other', [georgiaZones.firstWhere((z) => z.id == other).ka])),
        findsOneWidget,
      );
      await tap(t, 'zones_next');
      for (var i = 1; i < 5; i++) {
        final p = places[state(t).quiz[i].zone.id]!;
        await check(at(p.$1, p.$2));
        await tap(t, 'zones_next');
      }
      expect(state(t).missed, [wrong]);
    });

    testWidgets('the contest is still played on the world only', (t) async {
      await show(t, const ZonesSetupPage(s: S('ka'), contest: true));
      expect(find.byKey(const Key('zones_place_georgia')), findsNothing);
    });

    for (final lang in ['ka', 'en']) {
      for (final (size, text) in const [(Size(320, 568), 1.0), (Size(360, 740), 2.0), (Size(740, 360), 2.0)]) {
        testWidgets('fits $size at $text, $lang', (t) async {
          for (final mode in ZoneMode.values) {
            await show(
              t,
              ZonesPage(
                s: S(lang),
                level: ZoneLevel.hard,
                mode: mode,
                place: ZonePlace.georgia,
                relief: true,
                random: Random(2),
              ),
              size: size,
              text: text,
            );
            expect(t.takeException(), isNull);
            if (mode == ZoneMode.guess) {
              for (var i = 0; i < 7; i++) {
                await tap(t, 'zones_answer_${state(t).quiz[i].choices[0].id}');
                expect(t.takeException(), isNull);
                await tap(t, 'zones_next');
              }
              expect(t.takeException(), isNull);
            }
          }
          await show(
            t,
            ZonesSetupPage(s: S(lang)),
            size: size,
            text: text,
          );
          expect(t.takeException(), isNull);
        });
      }
    }
  });
}
