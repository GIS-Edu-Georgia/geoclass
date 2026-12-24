import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/puzzle.dart';
import 'package:geoclass/turning/names_page.dart';
import 'package:geoclass/turning/rings_page.dart';
import 'package:geoclass/turning/turning.dart';
import 'package:geoclass/turning/turning_setup_page.dart';

/// The pages of the two turned games: every button works, and nothing overflows on small screens or at large text.
void main() {
  final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());
  final data = TurningData.parse(File('assets/turning.json').readAsStringSync());
  final regions = NamesMap.of(units, NamesKind.regions);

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
        home: MediaQuery(
          data: MediaQueryData(size: size, textScaler: TextScaler.linear(text)),
          child: page,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  NamesPage names(TurningLevel level, {String lang = 'ka', int seed = 3}) =>
      NamesPage(s: S(lang), map: regions, level: level, random: Random(seed));
  RingsPage rings(TurningLevel level, {String lang = 'ka', int seed = 3}) =>
      RingsPage(s: S(lang), level: level, places: data.places, random: Random(seed));

  Future<void> tap(WidgetTester t, String key) async {
    await t.ensureVisible(find.byKey(Key(key)));
    await t.pumpAndSettle();
    await t.tap(find.byKey(Key(key)));
    await t.pumpAndSettle();
  }

  testWidgets('names: pick a point, turn, undo, start again', (t) async {
    const s = S('ka');
    await show(t, names(TurningLevel.medium));
    final game = t.state<NamesPageState>(find.byType(NamesPage)).game;
    final start = [...game.at];
    expect(find.text(s['turning_pick']), findsOneWidget);
    expect(t.widget<FilledButton>(find.byKey(const Key('turning_right'))).onPressed, isNull);
    await tap(t, 'turning_next');
    expect(find.byKey(const Key('turning_now')), findsOneWidget);
    await tap(t, 'turning_right');
    expect(game.at, isNot(start));
    expect(find.text(s.f('turning_moves', [1])), findsOneWidget);
    await tap(t, 'turning_undo');
    expect(game.at, start);
    await tap(t, 'turning_left');
    await tap(t, 'turning_restart');
    expect(game.at, start);
    expect(find.text(s.f('turning_moves', [0])), findsOneWidget);
  });

  testWidgets('names: a touch on the map picks the nearest point', (t) async {
    await show(t, names(TurningLevel.easy));
    final state = t.state<NamesPageState>(find.byType(NamesPage));
    for (final i in [0, 5, 10]) {
      await t.tapAt(state.onScreen(regions.points[i].at));
      await t.pumpAndSettle();
      expect(state.point, i);
    }
  });

  testWidgets('names: help differs by level', (t) async {
    const s = S('ka');
    await show(t, names(TurningLevel.easy));
    final right = t.state<NamesPageState>(find.byType(NamesPage)).game.right;
    expect(find.text(s.f('turning_right_names', [right, 12])), findsOneWidget);
    expect(find.byKey(const Key('turning_check')), findsNothing);
    await t.pumpWidget(const SizedBox());
    await show(t, names(TurningLevel.medium));
    expect(find.textContaining(' / 12'), findsNothing);
    await tap(t, 'turning_check');
    expect(find.textContaining(' / 12'), findsOneWidget);
    await tap(t, 'turning_next');
    await tap(t, 'turning_left');
    expect(find.textContaining(' / 12'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await show(t, names(TurningLevel.hard));
    expect(find.byKey(const Key('turning_check')), findsNothing);
    expect(find.textContaining(' / 12'), findsNothing);
  });

  /// Turns the way the mixing went, backwards, found by trying: two turns are few enough.
  List<(int, bool)>? path(NamesGame g, int depth) {
    if (g.solved) return [];
    if (depth == 0) return null;
    for (var p = 0; p < g.triples.length; p++) {
      for (final cw in [true, false]) {
        g.turn(p, clockwise: cw);
        final rest = path(g, depth - 1);
        g.undo();
        if (rest != null) return [(p, cw), ...rest];
      }
    }
    return null;
  }

  testWidgets('names: winning shows the result, and a new game starts', (t) async {
    const s = S('ka');
    await show(t, names(TurningLevel.easy));
    final state = t.state<NamesPageState>(find.byType(NamesPage));
    for (final (p, cw) in path(state.game, 2)!) {
      while (state.point != p) {
        await tap(t, 'turning_next');
      }
      await tap(t, cw ? 'turning_right' : 'turning_left');
    }
    expect(find.text(s['turning_won']), findsOneWidget);
    expect(find.byKey(const Key('turning_right')), findsNothing);
    await tap(t, 'turning_new');
    expect(state.game.solved, isFalse);
    expect(find.text(s['turning_won']), findsNothing);
  });

  testWidgets('rings: buttons, undo, check, win and the question', (t) async {
    const s = S('ka');
    await show(t, rings(TurningLevel.medium));
    final state = t.state<RingsPageState>(find.byType(RingsPage));
    final start = [...state.game.at];
    await tap(t, 'turning_right');
    expect(state.game.at[0], start[0] + 1);
    await tap(t, 'turning_undo');
    expect(state.game.at, start);
    await tap(t, 'turning_check');
    expect(find.text(s.f('rings_right', [0, 4])), findsOneWidget);
    for (var ring = 0; ring < 4; ring++) {
      while (state.game.at[ring] > 0) {
        await tap(t, 'turning_left');
      }
      if (ring < 3) await tap(t, 'rings_out');
    }
    expect(find.text(s['rings_won']), findsOneWidget);
    final place = state.place;
    expect(find.byKey(Key('rings_answer_${place.id}')), findsOneWidget);
    expect(find.text(place.factKa), findsNothing);
    await tap(t, 'rings_answer_${place.id}');
    expect(find.text(s.f('rings_yes', [place.ka])), findsOneWidget);
    expect(find.text(place.factKa), findsOneWidget);
    await tap(t, 'turning_new');
    expect(state.place.id, isNot(place.id));
    expect(state.game.solved, isFalse);
  });

  testWidgets('rings: a wrong answer names the right place', (t) async {
    const s = S('en');
    await show(t, rings(TurningLevel.easy, lang: 'en'));
    final state = t.state<RingsPageState>(find.byType(RingsPage));
    for (var ring = 0; ring < 3; ring++) {
      while (state.game.at[ring] > 0) {
        await tap(t, 'turning_left');
      }
      if (ring < 2) await tap(t, 'rings_out');
    }
    final wrong = state.choices.firstWhere((p) => p.id != state.place.id);
    await tap(t, 'rings_answer_${wrong.id}');
    expect(find.text(s.f('rings_no', [state.place.en])), findsOneWidget);
    expect(find.text(state.place.factEn), findsOneWidget);
  });

  testWidgets('rings: dragging a ring turns it to the nearest step', (t) async {
    await show(t, rings(TurningLevel.easy));
    final state = t.state<RingsPageState>(find.byType(RingsPage));
    final disc = t.getRect(find.byKey(const Key('rings_disc')));
    final start = [...state.game.at];
    // Near the edge: the outer ring; a quarter turn clockwise is two of eight steps.
    final r = disc.width / 2 * 0.92;
    final g = await t.startGesture(disc.center + Offset(0, -r));
    for (var a = 0; a <= 90; a += 5) {
      await g.moveTo(disc.center + Offset(sin(a * pi / 180), -cos(a * pi / 180)) * r);
      await t.pump();
    }
    await g.up();
    await t.pumpAndSettle();
    expect(state.game.at, [start[0], start[1], start[2] + 2]);
    expect(state.game.moves, 1);
  });

  testWidgets('rings: a map that cannot be loaded gives way to another', (t) async {
    const good = 'gori';
    final messenger = t.binding.defaultBinaryMessenger;
    final bytes = File('assets/rings/$good.webp').readAsBytesSync();
    messenger.setMockMessageHandler('flutter/assets', (m) async {
      final key = Uri.decodeFull(String.fromCharCodes(m!.buffer.asUint8List(m.offsetInBytes, m.lengthInBytes)));
      return key.endsWith('$good.webp') ? ByteData.sublistView(bytes) : null;
    });
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));
    for (var seed = 0; seed < 4; seed++) {
      await t.pumpWidget(const SizedBox());
      await show(t, rings(TurningLevel.easy, seed: seed));
      final state = t.state<RingsPageState>(find.byType(RingsPage));
      expect(state.place.id, good);
      expect(state.choices.map((p) => p.id), contains(good));
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('setup: names of a region, then the game', (t) async {
    await show(
      t,
      TurningSetupPage(s: const S('ka'), rings: false, units: units, data: data),
      size: const Size(700, 2400),
    );
    expect(find.byKey(const Key('turning_region_ge_imereti')), findsNothing);
    await tap(t, 'turning_kind_municipalities');
    await tap(t, 'turning_region_ge_imereti');
    await tap(t, 'turning_level_hard');
    await tap(t, 'turning_play');
    final page = t.widget<NamesPage>(find.byType(NamesPage));
    expect(page.map.places, hasLength(12));
    expect(page.level, TurningLevel.hard);
  });

  testWidgets('setup: rings', (t) async {
    await show(t, TurningSetupPage(s: const S('ka'), rings: true, units: units, data: data));
    expect(find.byKey(const Key('turning_kind_regions')), findsNothing);
    await tap(t, 'turning_play');
    expect(find.byType(RingsPage), findsOneWidget);
  });

  testWidgets('names: on a phone the whole map is seen at the start, enlarged only if the names would not fit', (
    t,
  ) async {
    for (final (size, text, whole) in const [
      (Size(360, 740), 1.0, true),
      (Size(411, 800), 1.0, true),
      (Size(411, 800), 1.15, true),
      (Size(740, 360), 1.0, true),
      (Size(1200, 800), 2.0, true),
      (Size(320, 568), 1.0, false),
      (Size(411, 800), 2.0, false),
    ]) {
      await t.pumpWidget(const SizedBox());
      await show(t, names(TurningLevel.easy), size: size, text: text);
      final page = t.state<NamesPageState>(find.byType(NamesPage));
      final west = page.onScreen(Offset(0, regions.size.height / 2)).dx;
      final east = page.onScreen(Offset(regions.size.width, regions.size.height / 2)).dx;
      expect(west >= 0 && east <= size.width, whole, reason: '$size, text $text: $west to $east');
      // Whoever needs the names larger can still enlarge the map.
      await tap(t, 'turning_zoom_in');
      expect(page.onScreen(Offset(regions.size.width, 0)).dx - page.onScreen(Offset.zero).dx, greaterThan(east - west));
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
        for (final page in [
          names(TurningLevel.medium, lang: lang),
          rings(TurningLevel.hard, lang: lang),
          TurningSetupPage(s: S(lang), rings: false, units: units, data: data),
          TurningSetupPage(s: S(lang), rings: true, units: units, data: data),
        ]) {
          await t.pumpWidget(const SizedBox());
          await show(t, page, size: size, text: text, dark: lang == 'en');
          expect(t.takeException(), isNull);
          if (page is NamesPage) await tap(t, 'turning_next');
          if (page is! TurningSetupPage) await tap(t, 'turning_right');
          expect(t.takeException(), isNull);
        }
      });
    }
  }

  testWidgets('every control has a name for a screen reader and is large enough', (t) async {
    final handle = t.ensureSemantics();
    for (final page in [names(TurningLevel.medium), rings(TurningLevel.medium)]) {
      await t.pumpWidget(const SizedBox());
      await show(t, page, size: const Size(360, 740));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    }
    handle.dispose();
  });
}
