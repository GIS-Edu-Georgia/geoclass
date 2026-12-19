import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/terrain/elevation.dart';
import 'package:geoclass/terrain/relief3d.dart';
import 'package:geoclass/terrain/relief3d_page.dart';

void main() {
  const dir = 'test/fixtures/terrain';
  final metaJson = jsonDecode(File('$dir/area.json').readAsStringSync()) as Map<String, dynamic>;
  final grid = ElevationGrid.fromBytes(AreaMeta.fromJson(metaJson), File('$dir/dem.u16').readAsBytesSync());
  const s = S('ka');

  void mockTileCache(WidgetTester tester) {
    final cache = Directory.systemTemp.createTempSync('geoclass-tiles-');
    addTearDown(() => cache.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => cache.path,
    );
  }

  /// The model is built in another isolate: real time passes for it, and pumps deliver its result.
  Future<void> ready(WidgetTester tester) async {
    var done = false;
    tester.state<Relief3DPageState>(find.byType(Relief3DPage)).prepared.then((_) => done = true);
    for (var i = 0; i < 100 && !done; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(done, isTrue);
  }

  ReliefView viewOf(WidgetTester tester) => tester.state<Relief3DPageState>(find.byType(Relief3DPage)).view;

  testWidgets('opens with the slider, the range and the north arrow; slider, drag and reset change the view', (
    tester,
  ) async {
    mockTileCache(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Relief3DPage(grid: grid, s: s),
      ),
    );
    await ready(tester);
    expect(find.byKey(const Key('relief3d_view')), findsOneWidget);
    expect(find.byKey(const Key('relief3d_north')), findsOneWidget);
    expect(find.text(s.f('relief3d_range', [grid.meta.min.round(), grid.meta.max.round()])), findsOneWidget);
    expect(find.text(grid.meta.credit), findsOneWidget);
    expect(viewOf(tester).exaggeration, 1.5);

    await tester.drag(find.byKey(const Key('relief3d_exaggeration')), const Offset(300, 0));
    await tester.pump();
    expect(viewOf(tester).exaggeration, greaterThan(1.5));

    await tester.drag(find.byKey(const Key('relief3d_view')), const Offset(120, 0));
    await tester.pump();
    expect(viewOf(tester).azimuth, isNot(0));

    await tester.drag(find.byKey(const Key('relief3d_view')), const Offset(0, 80));
    await tester.pump();
    expect(viewOf(tester).tilt, isNot(45));

    await tester.tap(find.byKey(const Key('relief3d_reset')));
    await tester.pump();
    final v = viewOf(tester);
    expect([v.azimuth, v.tilt, v.zoom, v.exaggeration], [0, 45, 1, 1.5]);
  });

  testWidgets('where the flat map hides heights, so does 3D: no range, no colours by height', (tester) async {
    mockTileCache(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Relief3DPage(grid: grid, s: s, heights: false),
      ),
    );
    await ready(tester);
    expect(find.text(s.f('relief3d_range', [grid.meta.min.round(), grid.meta.max.round()])), findsNothing);
    expect(find.byKey(const Key('relief3d_view')), findsOneWidget);
  });

  testWidgets('the model is built off the main thread; each picture it replaces, and the last, is freed', (
    tester,
  ) async {
    mockTileCache(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Relief3DPage(grid: grid, s: s),
      ),
    );
    final state = tester.state<Relief3DPageState>(find.byType(Relief3DPage));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await ready(tester);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    final first = state.texture;
    expect(first, isNotNull);
    // The captures of the hidden map follow and replace the picture from the grid.
    for (var i = 0; i < 20 && identical(state.texture, first); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(identical(state.texture, first), isFalse);
    expect(first!.debugDisposed, isTrue);
    final last = state.texture!;
    await tester.pumpWidget(const SizedBox());
    expect(last.debugDisposed, isTrue);
  });

  testWidgets('if the model can\'t be built, it says so instead of turning forever', (tester) async {
    mockTileCache(tester);
    Relief3DPageState.debugBuild = (_) => throw StateError('no model');
    addTearDown(() => Relief3DPageState.debugBuild = null);
    await tester.pumpWidget(
      MaterialApp(
        home: Relief3DPage(grid: grid, s: s),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text(s['relief3d_failed']), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('without heights the model is one plain colour, clear where empty', () {
    final rgba = plainLandPixels(grid);
    final a = (5 * grid.width + 5) * 4, b = (20 * grid.width + 30) * 4;
    expect(rgba.sublist(a, a + 4), rgba.sublist(b, b + 4));
    expect(rgba[a + 3], 255);
    expect(rgba[(12 * grid.width + 20) * 4 + 3], 0);
  });
}
