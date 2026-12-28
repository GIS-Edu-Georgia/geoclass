import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/zones/zone_touch.dart';
import 'package:geoclass/zones/zones.dart';
import 'package:geoclass/zones/zones_page.dart';
import 'package:geoclass/zones/zones_setup_page.dart';

void main() {
  /// The pictures come from the disk at once; [online] false is a browser without internet.
  var online = true;
  setUp(() {
    online = true;
    rootBundle.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', (
      m,
    ) async {
      final key = Uri.decodeFull(String.fromCharCodes(m!.buffer.asUint8List(m.offsetInBytes, m.lengthInBytes)));
      final file = File(key);
      return online && key.startsWith('assets/zones/') ? ByteData.sublistView(file.readAsBytesSync()) : null;
    });
  });
  tearDown(
    () =>
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', null),
  );

  Future<void> show(
    WidgetTester t,
    Widget page, {
    Size size = const Size(1200, 800),
    double text = 1,
    bool dark = false,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: page,
      ),
    );
    await t.pumpAndSettle();
  }

  ZonesPage game(ZoneLevel level, {String lang = 'ka', int seed = 3}) =>
      ZonesPage(s: S(lang), level: level, random: Random(seed));
  ZonesPageState state(WidgetTester t) => t.state<ZonesPageState>(find.byType(ZonesPage));

  Future<void> tap(WidgetTester t, String key) async {
    await t.ensureVisible(find.byKey(Key(key)));
    await t.pumpAndSettle();
    await t.tap(find.byKey(Key(key)));
    await t.pumpAndSettle();
  }

  testWidgets('relief fits a small screen with enlarged text', (t) async {
    for (final lang in ['ka', 'en']) {
      for (final (size, text) in const [(Size(320, 568), 1.0), (Size(360, 740), 2.0), (Size(740, 360), 2.0)]) {
        await t.pumpWidget(const SizedBox());
        final page = ZonesPage(s: S(lang), level: ZoneLevel.hard, mode: ZoneMode.find, relief: true, random: Random(3));
        await show(t, page, size: size, text: text);
        expect(t.takeException(), isNull);
      }
    }
  });

  Future<void> answer(WidgetTester t, {required bool right}) async {
    final q = state(t).quiz[state(t).at];
    await tap(t, 'zones_answer_${right ? q.zone.id : q.choices.firstWhere((c) => c.id != q.zone.id).id}');
  }

  testWidgets('a right answer, a wrong one, and the explanation only after them', (t) async {
    const s = S('ka');
    await show(t, game(ZoneLevel.easy));
    final first = state(t).quiz[0].zone, second = state(t).quiz[1].zone;
    expect(find.text(s.f('zones_question', [1, 7])), findsOneWidget);
    expect(find.text(first.factKa), findsNothing);
    await answer(t, right: true);
    expect(find.text(s.f('rings_yes', [first.ka])), findsOneWidget);
    expect(find.text(first.factKa), findsOneWidget);
    expect(find.byKey(Key('zones_answer_${first.id}')), findsNothing, reason: 'one answer to a question');
    await tap(t, 'zones_next');
    expect(find.text(s.f('zones_question', [2, 7])), findsOneWidget);
    await answer(t, right: false);
    expect(find.text(s.f('rings_no', [second.ka])), findsOneWidget);
    expect(find.text(second.factKa), findsOneWidget);
    expect(state(t).missed, [second]);
  });

  testWidgets('to the end: the count, what to look at again, and a new game', (t) async {
    const s = S('en');
    await show(t, game(ZoneLevel.hard, lang: 'en'));
    final wrong = {2, 5};
    final names = [for (final i in wrong) state(t).quiz[i].zone.en];
    for (var i = 0; i < 12; i++) {
      await answer(t, right: !wrong.contains(i));
      await tap(t, 'zones_next');
    }
    expect(find.text(s.f('zones_right', [10, 12])), findsOneWidget);
    for (final n in names) {
      expect(find.textContaining('• $n:'), findsOneWidget);
    }
    await tap(t, 'zones_new');
    expect(find.text(s.f('zones_question', [1, 12])), findsOneWidget);
    expect(state(t).missed, isEmpty);
    for (var i = 0; i < 12; i++) {
      await answer(t, right: true);
      await tap(t, 'zones_next');
    }
    expect(find.text(s['zones_all']), findsOneWidget);
  });

  testWidgets('the map follows the theme and shows only the zone asked', (t) async {
    for (final dark in [false, true]) {
      await t.pumpWidget(const SizedBox());
      await show(t, game(ZoneLevel.easy), dark: dark);
      List<Uint8List> shown() => [
        for (final i in t.widgetList<Image>(find.byType(Image))) (i.image as MemoryImage).bytes,
      ];
      Uint8List file(String n) => File('assets/zones/$n.webp').readAsBytesSync();
      expect(shown(), [file(dark ? 'land_dark' : 'land_light'), file(state(t).quiz[0].zone.id)]);
    }
  });

  testWidgets('on relief: pale under the zones, bright at the end, in both themes, with its credit', (t) async {
    const s = S('ka');
    for (final dark in [false, true]) {
      await t.pumpWidget(const SizedBox());
      await show(
        t,
        ZonesPage(s: s, level: ZoneLevel.easy, relief: true, random: Random(3)),
        dark: dark,
      );
      List<Uint8List> shown() => [
        for (final i in t.widgetList<Image>(find.byType(Image))) (i.image as MemoryImage).bytes,
      ];
      Uint8List file(String n) => File('assets/zones/$n.webp').readAsBytesSync();
      expect(shown(), [file('relief_pale'), file(state(t).quiz[0].zone.id)]);
      expect(find.text(s['zones_relief_key']), findsOneWidget);
      expect(find.textContaining('OpenTopoMap'), findsOneWidget);
      for (var i = 0; i < 7; i++) {
        await answer(t, right: true);
        await tap(t, 'zones_next');
      }
      expect(shown(), [file('relief')]);
    }
    await t.pumpWidget(const SizedBox());
    await show(t, game(ZoneLevel.easy));
    expect(find.text(s['zones_relief_key']), findsNothing);
    expect(find.textContaining('OpenTopoMap'), findsNothing);
  });

  testWidgets('a screen reader hears where the zone lies, not its name', (t) async {
    final handle = t.ensureSemantics();
    await show(t, game(ZoneLevel.easy));
    final zone = state(t).quiz[0].zone;
    expect(find.bySemanticsLabel(const S('ka').f('zones_map', [zone.whereKa])), findsOneWidget);
    handle.dispose();
  });

  testWidgets('the buttons enlarge the map, and the next question starts whole again', (t) async {
    await show(t, game(ZoneLevel.easy), size: const Size(360, 740));
    double zoom() =>
        t.widget<InteractiveViewer>(find.byType(InteractiveViewer)).transformationController!.value.getMaxScaleOnAxis();
    await tap(t, 'zones_zoom_in');
    await tap(t, 'zones_zoom_in');
    expect(zoom(), closeTo(2.56, 0.01));
    for (var i = 0; i < 5; i++) {
      await tap(t, 'zones_zoom_in');
    }
    expect(zoom(), closeTo(6, 0.01));
    await tap(t, 'zones_zoom_out');
    expect(zoom(), closeTo(3.75, 0.01));
    await answer(t, right: true);
    expect(zoom(), closeTo(3.75, 0.01), reason: 'the answer can be looked at closely');
    await tap(t, 'zones_next');
    expect(zoom(), 1);
  });

  testWidgets('without internet the first time: says so, and tries again', (t) async {
    online = false;
    await show(t, game(ZoneLevel.easy));
    expect(find.text(const S('ka')['zones_failed']), findsOneWidget);
    expect(t.takeException(), isNull);
    online = true;
    await tap(t, 'zones_retry');
    expect(find.byKey(const Key('zones_map')), findsOneWidget);
  });

  testWidgets('pictures that are there at once are taken too, from the app\'s own files', (t) async {
    // Flutter's own way to the files, which may answer without any wait; Future.wait gave an empty list then.
    t.binding.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', (m) {
      final key = Uri.decodeFull(String.fromCharCodes(m!.buffer.asUint8List(m.offsetInBytes, m.lengthInBytes)));
      return SynchronousFuture(ByteData.sublistView(File(key).readAsBytesSync()));
    });
    await show(t, game(ZoneLevel.hard));
    expect(find.byKey(const Key('zones_map')), findsOneWidget);
  });

  group('find it', () {
    final touch = ZoneTouch.parse(File('assets/zones/touch.bin').readAsBytesSync());
    ZonesPage find0(ZoneLevel level, {String lang = 'ka', int seed = 3}) =>
        ZonesPage(s: S(lang), level: level, mode: ZoneMode.find, random: Random(seed));

    /// A place well inside [zone], or far from it, over the sea.
    Offset place(Zone zone, {bool inside = true}) {
      for (var y = 0.05; y < 0.95; y += 0.0101) {
        for (var x = 0.05; x < 0.95; x += 0.0101) {
          final p = Offset(x, y);
          if (inside ? touch.hits(zone, p) : touch.at(p).isEmpty && !touch.hits(zone, p, near: 0.05)) return p;
        }
      }
      throw StateError(zone.id);
    }

    Future<void> touchAt(WidgetTester t, Offset p) async {
      final map = t.getRect(find.byKey(const Key('zones_map')));
      await t.tapAt(map.topLeft + Offset(p.dx * map.width, p.dy * map.height));
      await t.pumpAndSettle();
    }

    bool canCheck(WidgetTester t) => t.widget<FilledButton>(find.byKey(const Key('zones_check'))).onPressed != null;

    testWidgets('the zone is not shown before the answer; a right touch, and a wrong one', (t) async {
      const s = S('ka');
      await show(t, find0(ZoneLevel.easy));
      final first = state(t).quiz[0].zone, second = state(t).quiz[1].zone;
      expect(find.text(s.f('zones_find', [first.ka])), findsOneWidget);
      expect(find.byType(Image), findsOneWidget, reason: 'the plain map only');
      expect(canCheck(t), isFalse);
      // The place can be changed until it is checked.
      await touchAt(t, place(first, inside: false));
      await touchAt(t, place(first));
      expect(find.byKey(const Key('zones_mark')), findsOneWidget);
      expect(find.text(first.factKa), findsNothing);
      await tap(t, 'zones_check');
      expect(find.text(s.f('rings_yes', [first.ka])), findsOneWidget);
      expect(find.textContaining(first.factKa), findsOneWidget);
      expect(find.byType(Image), findsNWidgets(2));
      // Touches say nothing any more.
      await touchAt(t, place(first, inside: false));
      expect(find.text(s.f('rings_yes', [first.ka])), findsOneWidget);
      await tap(t, 'zones_next');
      expect(find.byType(Image), findsOneWidget);
      expect(find.byKey(const Key('zones_mark')), findsNothing);
      await touchAt(t, place(second, inside: false));
      await tap(t, 'zones_check');
      expect(find.text(s.f('zones_find_no', [second.ka])), findsOneWidget);
      expect(state(t).missed, [second]);
    });

    testWidgets('a wrong touch says what is there', (t) async {
      const s = S('en');
      await show(t, find0(ZoneLevel.easy, lang: 'en'));
      final zone = state(t).quiz[0].zone;
      final other = zones.firstWhere((z) => z.id == (zone.id == 'desert' ? 'taiga' : 'desert'));
      await touchAt(t, other.id == 'desert' ? const Offset(0.497, 0.401) : const Offset(0.817, 0.145));
      await tap(t, 'zones_check');
      expect(find.textContaining(s.f('zones_find_other', [other.en])), findsOneWidget);
    });

    testWidgets('on an enlarged map the touch is where the finger is', (t) async {
      await show(t, find0(ZoneLevel.easy), size: const Size(360, 740));
      await tap(t, 'zones_zoom_in');
      await tap(t, 'zones_zoom_in');
      // The middle of the map stays in the middle: 2.56 times closer.
      final zone = state(t).quiz[0].zone;
      const sahara = Offset(0.497, 0.401);
      await touchAt(t, const Offset(0.5, 0.5) + (sahara - const Offset(0.5, 0.5)) * 2.56);
      await tap(t, 'zones_check');
      if (zone.id == 'desert') {
        expect(state(t).missed, isEmpty);
      } else {
        expect(find.textContaining(const S('ka').f('zones_find_other', ['უდაბნო'])), findsOneWidget);
      }
    });

    testWidgets('every zone can be found, to the end', (t) async {
      await show(t, find0(ZoneLevel.hard));
      for (var i = 0; i < 12; i++) {
        await touchAt(t, place(state(t).quiz[i].zone));
        await tap(t, 'zones_check');
        await tap(t, 'zones_next');
      }
      expect(find.text(const S('ka')['zones_all']), findsOneWidget);
    });

    for (final lang in ['ka', 'en']) {
      for (final (size, text) in const [(Size(320, 568), 1.0), (Size(360, 740), 2.0), (Size(740, 360), 2.0)]) {
        testWidgets('fits $size at $text, $lang', (t) async {
          await show(
            t,
            find0(ZoneLevel.hard, lang: lang),
            size: size,
            text: text,
            dark: lang == 'en',
          );
          for (var i = 0; i < 12; i++) {
            await touchAt(t, place(state(t).quiz[i].zone, inside: false));
            expect(t.takeException(), isNull);
            await tap(t, 'zones_check');
            expect(t.takeException(), isNull);
            await tap(t, 'zones_next');
          }
          expect(t.takeException(), isNull);
        });
      }
    }

    testWidgets('chosen in the setup, of the contest too', (t) async {
      await show(t, const ZonesSetupPage(s: S('ka')));
      await tap(t, 'zones_mode_find');
      await tap(t, 'zones_map_relief');
      await tap(t, 'zones_play');
      expect(t.widget<ZonesPage>(find.byType(ZonesPage)).mode, ZoneMode.find);
      expect(t.widget<ZonesPage>(find.byType(ZonesPage)).relief, isTrue);
      await t.pumpWidget(const SizedBox());
      await show(t, const ZonesSetupPage(s: S('ka'), contest: true));
      expect(find.byKey(const Key('zones_mode_find')), findsOneWidget);
    });
  });

  testWidgets('setup: the level, then the game', (t) async {
    await show(t, const ZonesSetupPage(s: S('ka')));
    await tap(t, 'zones_level_hard');
    await tap(t, 'zones_play');
    expect(state(t).quiz, hasLength(12));
  });

  testWidgets('on a phone all four answers are seen at once', (t) async {
    for (final size in const [Size(360, 740), Size(411, 800)]) {
      await t.pumpWidget(const SizedBox());
      await show(t, game(ZoneLevel.easy), size: size);
      for (final c in state(t).quiz[0].choices) {
        expect(t.getRect(find.byKey(Key('zones_answer_${c.id}'))).bottom, lessThan(size.height));
      }
    }
  });

  for (final lang in ['ka', 'en']) {
    for (final (size, text) in const [
      (Size(320, 568), 1.0),
      (Size(360, 740), 2.0),
      (Size(740, 360), 1.0),
      (Size(740, 360), 2.0),
      (Size(1920, 1080), 1.0),
    ]) {
      testWidgets('fits $size at $text, $lang', (t) async {
        await show(
          t,
          ZonesSetupPage(s: S(lang)),
          size: size,
          text: text,
        );
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        await show(
          t,
          game(ZoneLevel.hard, lang: lang),
          size: size,
          text: text,
          dark: lang == 'en',
        );
        for (var i = 0; i < 12; i++) {
          expect(t.takeException(), isNull);
          await answer(t, right: false);
          expect(t.takeException(), isNull);
          await tap(t, 'zones_next');
        }
        expect(find.byKey(const Key('zones_new')), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('every control has a name for a screen reader and is large enough', (t) async {
    final handle = t.ensureSemantics();
    await show(t, game(ZoneLevel.hard), size: const Size(360, 740));
    await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    handle.dispose();
  });
}
