import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/api.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/puzzle.dart';
import 'package:geoclass/puzzle_play.dart';
import 'package:geoclass/puzzle_setup_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());

  test('Georgia: 12 regions, the municipalities each in a region', () {
    expect(units.regions, hasLength(12));
    expect(units.municipalities.length, greaterThanOrEqualTo(64));
    final regions = units.regions.map((r) => r.id).toSet();
    for (final m in units.municipalities) {
      expect(regions, contains(m.region), reason: m.id);
      expect(m.ka, isNotEmpty);
    }
    expect(units.municipalitiesOf('ge_guria').map((m) => m.ka), containsAll(['ოზურგეთი', 'ლანჩხუთი', 'ჩოხატაური']));
    expect(units.divisible.map((r) => r.id), isNot(contains('ge_tbilisi')));
  });

  test('the board fits, pieces lie on it, and the same settings cut the same pieces', () {
    for (final spec in [
      const PuzzleSpec(kind: 'regions', seed: 1),
      const PuzzleSpec(kind: 'municipalities', seed: 1),
      const PuzzleSpec(kind: 'municipalities', area: 'ge_imereti', seed: 1),
      const PuzzleSpec(kind: 'grid', area: 'ge_kakheti', rows: 4, cols: 5, seed: 3),
    ]) {
      final board = buildBoard(units, spec);
      expect(board.size.longestSide, inInclusiveRange(700, 1601), reason: spec.kind);
      final area = board.rect.inflate(board.size.longestSide * 0.2);
      for (final p in board.pieces) {
        expect(area.contains(p.bounds.topLeft) && area.contains(p.bounds.bottomRight), isTrue, reason: p.id);
        expect(insideRings(p.labelAt, p.rings), isTrue, reason: p.id);
      }
      final again = buildBoard(units, spec);
      expect(again.pieces.map((p) => p.bounds), board.pieces.map((p) => p.bounds));
    }
    expect(buildBoard(units, const PuzzleSpec(kind: 'regions', seed: 1)).pieces, hasLength(12));
    // A region without municipalities in the data is one piece among them.
    final all = buildBoard(units, const PuzzleSpec(kind: 'municipalities', seed: 1));
    final whole = units.regions.where((r) => units.municipalitiesOf(r.id).isEmpty).map((r) => r.id);
    expect(all.pieces.map((p) => p.id), [...units.municipalities.map((m) => m.id), ...whole]);
    expect(all.later, isEmpty);
  });

  test('neighbours get different colours', () {
    final board = buildBoard(units, const PuzzleSpec(kind: 'regions', seed: 1));
    final imereti = board.pieces.firstWhere((p) => p.id == 'ge_imereti');
    final racha = board.pieces.firstWhere((p) => p.id == 'ge_racha_lechkhumi_and_kvemo_svaneti');
    expect(imereti.color, isNot(racha.color));
  });

  test('jigsaw pieces cover the board once, and neighbours share their knob', () {
    const size = Size(600, 400);
    final pieces = jigsaw(size, 4, 6, 9);
    expect(pieces, hasLength(24));
    final random = Random(1);
    for (var i = 0; i < 2000; i++) {
      final p = Offset(random.nextDouble() * size.width, random.nextDouble() * size.height);
      final hits = pieces.where((x) => insideRings(p, x.rings)).length;
      // A point exactly on an edge may count for none or two; those are rare.
      expect(hits, lessThanOrEqualTo(1));
    }
    var area = 0.0;
    for (final x in pieces) {
      final r = x.rings.single;
      var a = 0.0;
      for (var i = 0, j = r.length - 1; i < r.length; j = i++) {
        a += (r[j].dx + r[i].dx) * (r[j].dy - r[i].dy);
      }
      area += a.abs() / 2;
    }
    expect(area, closeTo(size.width * size.height, 1));
    expect(pieces.first.id, 'A1');
    expect(pieces.last.id, 'D6');
  });

  test('hexagons: equal, whole on the board, mostly on the area, and the count follows the rows', () {
    for (final area in ['georgia', 'ge_kakheti', 'ge_guria']) {
      const base = PuzzleSpec(kind: 'hex', seed: 1);
      final spec = PuzzleSpec.fromSettings({...base.toJson(), 'area': area, 'rows': 5});
      final board = buildBoard(units, spec);
      expect(board.pieces.length, greaterThanOrEqualTo(2), reason: area);
      final first = board.pieces.first.bounds.size;
      for (final p in board.pieces) {
        expect(p.rings.single, hasLength(6));
        expect(p.bounds.width, closeTo(first.width, 0.01));
        expect(p.bounds.height, closeTo(first.height, 0.01));
        // Whole on the board, so the picture is under all of it.
        expect(
          board.rect.contains(p.bounds.topLeft) && board.rect.contains(p.bounds.bottomRight),
          isTrue,
          reason: p.id,
        );
        expect(insideRings(p.labelAt, p.rings), isTrue, reason: p.id);
      }
      // Neighbours touch without overlapping: no point is inside two hexagons.
      final random = Random(2);
      for (var i = 0; i < 1000; i++) {
        final q = Offset(random.nextDouble() * board.size.width, random.nextDouble() * board.size.height);
        expect(board.pieces.where((p) => insideRings(q, p.rings)).length, lessThanOrEqualTo(1));
      }
      expect(buildBoard(units, spec).pieces.map((p) => p.id), board.pieces.map((p) => p.id));
      final more = buildBoard(units, spec.copyWith(rows: 9)).pieces.length;
      expect(more, greaterThan(board.pieces.length), reason: area);
    }
    // The rows are chosen for a piece count near the teacher's, never above what the server keeps.
    for (final count in puzzleHexSizes) {
      const spec = PuzzleSpec(kind: 'hex', seed: 1);
      final n = buildBoard(units, spec.copyWith(rows: hexRowsFor(units, spec, count))).pieces.length;
      expect(n, lessThanOrEqualTo(maxPuzzlePieces));
      expect((n - count).abs(), lessThanOrEqualTo(count ~/ 3 + 2), reason: '$count → $n');
    }
    expect(const PuzzleSpec(kind: 'hex', rotation: 'any', seed: 1).step, 60);
    expect(const PuzzleSpec(kind: 'grid', rotation: 'any', seed: 1).step, 30);
    expect(puzzleRotationLabel('any', hex: true), 'puzzle_rot_hex');
    expect(puzzleRotationLabel('any'), 'cards_rot_any');
  });

  test('grid size follows the board shape', () {
    expect(gridFor(const Size(1600, 800), 16), (3, 6));
    expect(gridFor(const Size(800, 800), 25), (5, 5));
    expect(gridFor(const Size(1600, 400), 64), (4, 8));
  });

  test('leaderboard: finished first by time, then by pieces placed', () {
    final tries = [
      const PuzzleTry('a', true, 0, 110),
      const PuzzleTry('a', true, 1, 130),
      const PuzzleTry('b', false, 1, 105),
      const PuzzleTry('b', true, 0, 120),
      const PuzzleTry('b', true, 1, 125),
      const PuzzleTry('c', true, 0, 140),
      const PuzzleTry('c', true, 0, 141),
    ];
    final rows = puzzleLeaderboard(tries, 2, 100);
    expect(rows.map((r) => r.participantId), ['b', 'a', 'c']);
    expect(rows.first.seconds, 25);
    expect(rows.first.mistakes, 1);
    expect(rows.last.seconds, isNull);
    final hard = hardestPieces(tries, 2);
    expect(hard.first, (piece: 1, placed: 2, mistakes: 1));
    expect(hard.last.placed, 3);
  });

  widgetTests(units);
}

const _s = S('ka');
final _json = {'content-type': 'application/json'};

void widgetTests(GeoUnits units) {
  testWidgets('setup: the teacher picks a region by municipalities and gets the settings', (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    PuzzleSpec? spec;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => spec = await Navigator.of(context).push<PuzzleSpec>(
              MaterialPageRoute(
                builder: (_) => PuzzleSetupPage(s: _s, lang: 'ka', units: units, loadMap: false),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text(_s.f('puzzle_pieces', [12])), findsOneWidget);

    await tester.tap(find.text(_s['puzzle_kind_municipalities']));
    await tester.pumpAndSettle();
    // A screen reader hears what is chosen, not only "Georgia".
    expect(find.bySemanticsLabel('${_s['puzzle_area']}\n${_s['puzzle_georgia']}'), findsOneWidget);
    await tester.tap(find.text(_s['puzzle_georgia']));
    await tester.pumpAndSettle();
    await tester.tap(find.text('გურია').last);
    await tester.pumpAndSettle();
    expect(find.text(_s.f('puzzle_pieces', [3])), findsOneWidget);
    await tester.tap(find.text(_s['cards_rot_quarter']));
    await tester.tap(find.text(_s['puzzle_help_frame']));
    await tester.pump();
    await tester.tap(find.text(_s['create']));
    await tester.pumpAndSettle();
    expect(spec!.toJson(), {
      ...spec!.toJson(),
      'kind': 'municipalities',
      'area': 'ge_guria',
      'rotation': 'quarter',
      'help': 'frame',
      'pieces': 3,
    });
  });

  testWidgets('setup: hexagons over a region, a count and a turn by sixths', (tester) async {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    PuzzleSpec? spec;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => spec = await Navigator.of(context).push<PuzzleSpec>(
              MaterialPageRoute(
                builder: (_) => PuzzleSetupPage(s: _s, lang: 'ka', units: units, loadMap: false),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_s['cards_rot_quarter']));
    await tester.tap(find.text(_s['puzzle_kind_hex']));
    await tester.pumpAndSettle();
    // No quarter turn for a hexagon: it became a turn by sixths.
    expect(find.text(_s['cards_rot_quarter']), findsNothing);
    expect(find.text(_s['puzzle_names']), findsNothing);
    await tester.tap(find.text(_s['puzzle_georgia']));
    await tester.pumpAndSettle();
    await tester.tap(find.text('კახეთი').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('20'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('puzzle_sample')), findsOneWidget);
    await tester.tap(find.byKey(const Key('puzzle_sample')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_s['create']));
    await tester.pumpAndSettle();
    expect(spec!.kind, 'hex');
    expect(spec!.sample, isFalse);
    expect(spec!.area, 'ge_kakheti');
    expect(spec!.rotation, 'any');
    expect(spec!.names, isFalse);
    expect(spec!.pieces, buildBoard(units, spec!).pieces.length);
    expect(spec!.pieces, inInclusiveRange(14, 27));
  });

  testWidgets('student: waits for the clock, a wrong drop counts, the right one stays', (tester) async {
    tester.view.physicalSize = const Size(420, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final spec = const PuzzleSpec(kind: 'municipalities', area: 'ge_guria', look: 'color', seed: 4, pieces: 3);
    var settings = <String, dynamic>{...spec.toJson()};
    final sent = <Map<String, dynamic>>[];
    final api = Api(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/submit')) {
          sent.add((jsonDecode(request.body) as Map<String, dynamic>)['answer'] as Map<String, dynamic>);
          return http.Response(jsonEncode({'ok': true, 'duplicate': false}), 201, headers: _json);
        }
        return http.Response(
          jsonEncode({'name': 'P', 'game': 'puzzle', 'status': 'open', 'settings': settings, 'now': 1000}),
          200,
          headers: _json,
        );
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PuzzlePlay(
            s: _s,
            lang: 'ka',
            token: 'tok',
            settings: settings,
            now: 1000,
            api: api,
            onStopped: (_) {},
            units: units,
          ),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(find.text(_s['puzzle_wait_body']), findsOneWidget);

    settings = {...settings, 'endsAt': 1300, 'startedAt': 1000};
    await tester.pump(const Duration(seconds: 4));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(find.text(_s.f('puzzle_placed', [0, 3])), findsOneWidget);

    final board = buildBoard(units, spec);
    final names = {for (final p in board.pieces) p.index: p.name('ka')};
    expect(names.values, contains('ოზურგეთი'));
    final paint = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is BoardPainter);
    final painter = tester.widget<CustomPaint>(paint).painter! as BoardPainter;
    final origin = tester.getTopLeft(paint);

    Future<void> drag(int pieceIndex, Offset boardPoint) async {
      final from = tester.getCenter(find.byKey(ValueKey('piece-$pieceIndex')));
      final to = origin + boardPoint * painter.scale + const Offset(0, 28);
      final g = await tester.startGesture(from);
      await g.moveBy(const Offset(0, -30));
      await tester.pump();
      await g.moveTo(to);
      await tester.pump();
      await g.up();
      await tester.pump();
    }

    final first = board.pieces.first;
    final other = board.pieces.last;
    await drag(first.index, other.center);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(find.text(_s['puzzle_wrong']), findsOneWidget);

    await drag(first.index, first.center);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(find.text(_s.f('puzzle_placed', [1, 3])), findsOneWidget);
    expect(sent, [
      {'ok': false, 'piece': first.index},
      {'ok': true, 'piece': first.index},
    ]);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });

  Future<void> play(WidgetTester tester, PuzzleSpec spec, {Size size = const Size(420, 860)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final settings = {...spec.toJson(), 'startedAt': 1000, 'endsAt': 1300};
    final api = Api(
      client: MockClient(
        (request) async => http.Response(
          jsonEncode({'name': 'P', 'game': 'puzzle', 'status': 'open', 'settings': settings, 'now': 1000}),
          200,
          headers: _json,
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PuzzlePlay(
            s: _s,
            lang: 'ka',
            token: 'tok',
            settings: settings,
            now: 1000,
            api: api,
            onStopped: (_) {},
            units: units,
          ),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
  }

  const guria = PuzzleSpec(kind: 'municipalities', area: 'ge_guria', look: 'color', names: true, seed: 4, pieces: 3);
  final paint = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is BoardPainter);

  testWidgets('student: the board zooms by buttons and one shows it whole again', (tester) async {
    await play(tester, guria);
    final whole = tester.getRect(paint);
    await tester.tap(find.byTooltip(_s['puzzle_zoom_in']));
    await tester.pump();
    await tester.tap(find.byTooltip(_s['puzzle_zoom_in']));
    await tester.pump();
    expect(tester.getRect(paint).width, closeTo(whole.width * 1.6 * 1.6, 0.5));
    expect(tester.getRect(paint).center, offsetMoreOrLessEquals(whole.center, epsilon: 0.5));
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.byTooltip(_s['puzzle_zoom_in']));
      await tester.pump();
    }
    expect(tester.getRect(paint).width, closeTo(whole.width * 8, 1));
    await tester.tap(find.byTooltip(_s['puzzle_whole']));
    await tester.pump();
    expect(tester.getRect(paint), rectMoreOrLessEquals(whole, epsilon: 0.5));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('student: bigger pieces in the tray still land where they are let go, zoomed too', (tester) async {
    await play(tester, guria);
    final piece = buildBoard(units, guria).pieces.first;
    final tile = find.byKey(ValueKey('piece-${piece.index}'));
    final before = tester.getSize(tile);
    await tester.tap(find.byTooltip(_s['puzzle_zoom_in']));
    await tester.pump();
    await tester.tap(find.byTooltip(_s['puzzle_pieces_bigger']));
    await tester.pump();
    await tester.tap(find.byTooltip(_s['puzzle_pieces_bigger']));
    await tester.pump();
    expect(tester.getSize(tile).width, greaterThan(before.width * 1.9));
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(tile);
    await tester.pump();
    final painter = tester.widget<CustomPaint>(paint).painter! as BoardPainter;
    final box = tester.renderObject<RenderBox>(paint);
    final to = box.localToGlobal(piece.center * painter.scale) + const Offset(0, 28);
    final g = await tester.startGesture(tester.getTopLeft(tile) + const Offset(85, 85));
    await g.moveBy(const Offset(0, -30));
    await tester.pump();
    await g.moveTo(to);
    await tester.pump();
    await g.up();
    await tester.pump();
    expect(find.text(_s.f('puzzle_placed', [1, 3])), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('student: a tap opens a piece large, the arrows go through the tray', (tester) async {
    await play(tester, guria);
    await tester.tap(find.byTooltip(_s['puzzle_browse']));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 / 3'), findsOneWidget);
    expect(find.byTooltip(_s['puzzle_turn_piece']), findsNothing);
    await tester.tap(find.byTooltip(_s['puzzle_next']));
    await tester.pump();
    expect(find.textContaining('2 / 3'), findsOneWidget);
    await tester.tap(find.byTooltip(_s['close']));
    await tester.pumpAndSettle();
    final last = buildBoard(units, guria).pieces.last;
    await tester.tap(find.byKey(ValueKey('piece-${last.index}')));
    await tester.pumpAndSettle();
    expect(find.textContaining('/ 3 · ${last.name('ka')}'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('student: turning works in the large view, and hidden names stay hidden there', (tester) async {
    final spec = PuzzleSpec.fromSettings({...guria.toJson(), 'rotation': 'quarter', 'names': false});
    await play(tester, spec);
    await tester.tap(find.byTooltip(_s['puzzle_browse']));
    await tester.pumpAndSettle();
    expect(find.text('1 / 3'), findsOneWidget);
    final large = find.descendant(of: find.byType(Dialog), matching: find.byType(PieceView));
    final angle = tester.widget<PieceView>(large).angle;
    await tester.tap(find.byTooltip(_s['puzzle_turn_piece']));
    await tester.pump();
    expect(tester.widget<PieceView>(large).angle, (angle + 90) % 360);
    await tester.pumpWidget(const SizedBox());
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('student: fits a phone held sideways, with the largest pieces, text x$scale', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await play(tester, guria, size: const Size(740, 360));
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byTooltip(_s['puzzle_pieces_bigger']), warnIfMissed: false);
        await tester.pump();
      }
      expect(tester.takeException(), isNull);
      expect(tester.getSize(paint).height, greaterThan(scale == 1 ? 90 : 80));
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('student: the finished picture is there unless the teacher turned it off', (tester) async {
    // As in a session made before there was a choice.
    expect(PuzzleSpec.fromSettings({...guria.toJson()}..remove('sample')).sample, isTrue);
    await play(tester, PuzzleSpec.fromSettings({...guria.toJson(), 'sample': false}));
    expect(find.byKey(const Key('puzzle_sample_small')), findsNothing);
    expect(find.text(_s['puzzle_sample_show']), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the finished picture shows the borders of the units, but not the cuts of a jigsaw', (tester) async {
    for (final (spec, borders) in [
      (guria, 3),
      (const PuzzleSpec(kind: 'grid', rows: 3, cols: 4, look: 'color', seed: 1), 0),
      (const PuzzleSpec(kind: 'hex', area: 'ge_guria', rows: 3, look: 'color', seed: 1), 0),
    ]) {
      final board = buildBoard(units, spec);
      final (art, _) = (await tester.runAsync(() => puzzleArt(board)))!;
      final pattern = paints;
      for (var i = 0; i < borders; i++) {
        pattern.path(style: PaintingStyle.stroke);
      }
      void draw(Canvas canvas) => SamplePainter(board, art).paint(canvas, board.size);
      expect(draw, borders > 0 ? pattern : isNot(paints..path(style: PaintingStyle.stroke)), reason: spec.kind);
      art.dispose();
    }
  });

  testWidgets('student: the finished picture is in the corner, opens large, and folds away', (tester) async {
    final small = find.byKey(const Key('puzzle_sample_small'));
    for (final kind in [
      guria.toJson(),
      const PuzzleSpec(kind: 'grid', rows: 3, cols: 4, look: 'color', seed: 1).toJson(),
    ]) {
      await play(tester, PuzzleSpec.fromSettings(kind));
      expect(tester.getCenter(small).dx, greaterThan(250));
      expect(tester.getCenter(small).dy, lessThan(200));
      await tester.tap(small);
      await tester.pumpAndSettle();
      final large = find.byKey(const Key('puzzle_sample_large'));
      expect(tester.getSize(large).longestSide, greaterThan(400));
      expect(find.descendant(of: find.byType(Dialog), matching: find.byType(PuzzleCredit)), findsOneWidget);
      await tester.tap(find.byTooltip(_s['close']));
      await tester.pumpAndSettle();
      final usual = tester.getSize(small);
      await tester.tap(find.byTooltip(_s['puzzle_sample_smaller']));
      await tester.pump();
      expect(tester.getSize(small).width, lessThan(usual.width * 0.6));
      await tester.tap(find.byTooltip(_s['puzzle_sample_bigger']));
      await tester.pump();
      expect(tester.getSize(small), usual);
      await tester.tap(find.byTooltip(_s['puzzle_sample_hide']));
      await tester.pump();
      expect(small, findsNothing);
      await tester.tap(find.text(_s['puzzle_sample_show']));
      await tester.pump();
      expect(small, findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
