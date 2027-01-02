import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/rivers/river_data.dart';
import 'package:geoclass/rivers/river_map_page.dart';
import 'package:geoclass/rivers/river_map_view.dart';
import 'package:geoclass/state_border.dart';

void main() {
  List<int> read(String f) => File('assets/rivers/$f').readAsBytesSync();
  final data = RiverData.decode((
    area: File('assets/rivers/area.json').readAsStringSync(),
    dem: read('dem.u16.gz'),
    rivers: read('rivers.json.gz'),
    basins: read('basins.u16.gz'),
  ));
  River byName(String ka) => data.rivers.firstWhere((r) => r.ka == ka);

  TestWidgetsFlutterBinding.ensureInitialized();
  // Kept by the app once read: read here, outside the tests' own clocks, or only the first test would get it.
  setUpAll(loadStateBorder);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 100; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
      final view = find.byType(RiverMapView);
      if (view.evaluate().isNotEmpty && tester.state<RiverMapViewState>(view).ready) return;
    }
    fail('the map did not get ready');
  }

  Future<void> open(WidgetTester tester, {String lang = 'ka', Size size = const Size(360, 720)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cache = Directory.systemTemp.createTempSync('geoclass-tiles-');
    addTearDown(() => cache.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => cache.path,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: RiverMapPage(s: S(lang), load: () async => data),
      ),
    );
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 50));
  }

  RiverMapViewState state(WidgetTester tester) => tester.state<RiverMapViewState>(find.byType(RiverMapView));

  for (final lang in ['ka', 'en']) {
    testWidgets('fits a phone in $lang, in 3D and flat, without overflow', (tester) async {
      await open(tester, lang: lang);
      expect(find.byKey(const Key('rivers_model')), findsOneWidget);
      await tester.tap(find.byKey(const Key('rivers_flat')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('rivers_model')), findsNothing);
      expect(find.byKey(const Key('rivers_flat_water')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a drag turns the model and the button brings the first view back', (tester) async {
    await open(tester);
    final first = state(tester).view;
    await tester.drag(find.byKey(const Key('rivers_model')), const Offset(120, 0));
    await tester.pump(const Duration(milliseconds: 50));
    expect(state(tester).view.azimuth, isNot(first.azimuth));
    await tester.tap(find.byKey(const Key('rivers_reset')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(state(tester).view.azimuth, first.azimuth);
    expect(state(tester).view.zoom, first.zoom);
  });

  testWidgets('touching a river opens its card, touching away from all closes it', (tester) async {
    await open(tester, size: const Size(1000, 800));
    final box = find.byKey(const Key('rivers_model'));
    final rioni = byName('რიონი');
    final at = state(tester).screenOf(rioni.line[rioni.line.length ~/ 2])!;
    await tester.tapAt(tester.getTopLeft(box) + at);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(RiverCard), findsOneWidget);
    expect(find.descendant(of: find.byType(RiverCard), matching: find.text('რიონი')), findsOneWidget);
    await tester.tapAt(tester.getBottomRight(box) - const Offset(5, 5));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(RiverCard), findsNothing);
  });

  testWidgets('a system shows only its own rivers', (tester) async {
    await open(tester, size: const Size(1000, 800));
    await tester.tap(find.byKey(const Key('rivers_system')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('რიონი').last);
    await tester.pump(const Duration(milliseconds: 500));
    await settle(tester);
    final inside = data.system(byName('რიონი'));
    expect(state(tester).shown, contains(byName('ყვირილა')));
    expect(state(tester).shown.every((r) => inside.contains(r.index)), isTrue);
  });

  testWidgets('the card says where the water goes, and nothing more than the catalogue knows', (tester) async {
    Future<void> card(River r) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RiverCard(data: data, river: r, s: const S('ka')),
        ),
      ),
    );
    await card(byName('ყვირილა'));
    expect(find.textContaining('უერთდება: რიონი'), findsOneWidget);
    expect(find.textContaining('ყვირილა > რიონი > შავი ზღვა'), findsOneWidget);
    await card(byName('მტკვარი'));
    expect(find.textContaining('საზღვარს კვეთს'), findsOneWidget);
    expect(find.textContaining('კასპიის ზღვა'), findsOneWidget);
  });

  testWidgets('files that cannot be read give a message and another try', (tester) async {
    var tries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: RiverMapPage(
          s: const S('ka'),
          load: () async {
            tries++;
            throw const FormatException('broken');
          },
        ),
      ),
    );
    await tester.pump();
    expect(find.text(const S('ka')['rivers_failed']), findsOneWidget);
    await tester.tap(find.text(const S('ka')['retry']));
    await tester.pump();
    expect(tries, 2);
  });

  testWidgets('a device that asks for less motion gets a still map', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(tester);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
