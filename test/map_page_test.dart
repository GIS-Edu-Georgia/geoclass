import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/a11y.dart';
import 'package:geoclass/geo_map.dart';
import 'package:geoclass/home_page.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/main.dart';
import 'package:geoclass/map/map_page.dart';
import 'package:geoclass/map/map_view.dart';
import 'package:geoclass/map_credit.dart';
import 'package:geoclass/places.dart';
import 'package:geoclass/settings.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "Map": the map by itself, without a game, a key or a session.
void main() {
  final places = PlaceIndex.parse(
    'Batman\tბათმანი\tTR\t37.88\t41.13\n'
    'Paris\tპარიზი\tFR\t48.85\t2.35\n'
    'Tbilisi\tთბილისი\tGE\t41.69\t44.83\n'
    'Batumi\tბათუმი\tGE\t41.64\t41.64\n'
    'Batumi Beach\t\tGE\t41.65\t41.63\n',
    const {
      'GE': ['Georgia', 'საქართველო'],
      'FR': ['France', 'საფრანგეთი'],
    },
  );
  final search = find.byKey(const Key('map_search'));

  Future<void> show(
    WidgetTester t, {
    Size size = const Size(360, 740),
    String lang = 'ka',
    double text = 1,
    MapView view = MapView.home,
    Future<PlaceIndex> Function()? load,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(
      MaterialApp(
        locale: Locale(lang),
        supportedLocales: const [Locale('ka'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: MapPage(s: S(lang), view: view, places: load ?? () async => places),
      ),
    );
    await t.pumpAndSettle();
  }

  MapCamera camera(WidgetTester t) => MapCamera.of(t.element(find.byType(MapZoom)));
  List<String?> tiles(WidgetTester t) => [
    for (final x in t.widgetList<TileLayer>(find.byType(TileLayer))) x.urlTemplate,
  ];

  test('the page has its own address', () {
    for (final name in ['/map', '/#/map', '/map/', 'https://geoclass.qgis.ge/#/map']) {
      expect(isMapRoute(name), isTrue, reason: name);
    }
    for (final name in ['/', null, '/map/x', '/join/map', '/areas']) {
      expect(isMapRoute(name), isFalse, reason: '$name');
    }
  });

  testWidgets('the address opens it without a key, and from there one gets home', (t) async {
    SharedPreferences.setMockInitialValues({});
    final settings = Settings();
    await settings.load();
    t.platformDispatcher.defaultRouteNameTestValue = '/map';
    addTearDown(t.platformDispatcher.clearDefaultRouteNameTestValue);
    await t.pumpWidget(App(settings: settings));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(MapPage), findsOneWidget);
    await t.tap(find.byKey(const Key('map_to_home')));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(HomePage), findsOneWidget);
    expect(find.byType(MapPage), findsNothing);
  });

  testWidgets('the first page leads to it, the teacher\'s too', (t) async {
    for (final key in ['', 'local-check-key']) {
      SharedPreferences.setMockInitialValues({'lang': 'ka', if (key.isNotEmpty) 'teacher_key': key});
      final settings = Settings();
      await settings.load();
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(MaterialApp(home: HomePage(settings: settings)));
      await t.pump(const Duration(seconds: 1));
      final way = find.byKey(const Key('open_map'));
      expect(way, findsOneWidget, reason: key);
      await t.ensureVisible(way);
      await t.tap(way);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(MapPage), findsOneWidget, reason: key);
    }
  });

  testWidgets('starts with the whole of Georgia, on a phone and on a big screen', (t) async {
    for (final size in const [Size(320, 568), Size(360, 740), Size(640, 360), Size(768, 1024), Size(1280, 800)]) {
      await show(t, size: size);
      final seen = camera(t).visibleBounds;
      expect(seen.contains(const LatLng(43.5, 40.0)), isTrue, reason: '$size');
      expect(seen.contains(const LatLng(41.1, 46.7)), isTrue, reason: '$size');
      expect(seen.east - seen.west, lessThan(30), reason: '$size');
      // The search box and the two maps lie beside the country, not on its north-western corner.
      final map = t.getTopLeft(find.byType(FlutterMap));
      final top = [
        for (final p in const [LatLng(43.58, 40.0), LatLng(43.4, 40.3), LatLng(43.2, 42.5)])
          camera(t).latLngToScreenOffset(p).dy + map.dy,
      ];
      for (final y in top) {
        expect(y, greaterThan(t.getRect(find.byType(Segments<BaseMap>)).bottom), reason: '$size');
      }
    }
  });

  testWidgets('switches between the two maps, each with its own credits', (t) async {
    await show(t);
    expect(tiles(t), [baseSources[BaseMap.osm]!.url]);
    for (final base in [BaseMap.topo, BaseMap.osm]) {
      await t.tap(find.byKey(Key('map_${base.name}')));
      await t.pumpAndSettle();
      expect(tiles(t), [baseSources[base]!.url]);
      for (final c in baseSources[base]!.credits) {
        expect(find.text(c.text), findsOneWidget);
      }
    }
  });

  testWidgets('the three credits of the topographic map leave the buttons and the scale free', (t) async {
    for (final size in const [Size(320, 568), Size(375, 740), Size(640, 360), Size(1280, 800)]) {
      await show(
        t,
        size: size,
        view: const MapView(base: BaseMap.topo),
      );
      final credits = t.getRect(find.byType(MapCredit));
      for (final other in [find.byKey(const Key('map_zoom_out')), find.byKey(const Key('map_reset'))]) {
        expect(t.getRect(other).overlaps(credits), isFalse, reason: '$size');
      }
      // The scale bar's text, which is where the bar is.
      final scale = find.descendant(of: find.byType(Scalebar), matching: find.byType(CustomPaint));
      final bar = t.getRect(scale.first);
      expect(bar.overlaps(credits), isFalse, reason: '$size $bar $credits');
    }
  });

  testWidgets('finds a place in Georgian and in Latin letters, goes there and marks it', (t) async {
    await show(t);
    for (final (typed, name, at) in const [
      ('ბათ', 'ბათუმი', LatLng(41.64, 41.64)),
      ('par', 'პარიზი', LatLng(48.85, 2.35)),
    ]) {
      await t.enterText(search, typed);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('map_osm')), findsNothing, reason: 'the list has the room');
      await t.tap(find.text(name));
      await t.pumpAndSettle();
      expect(camera(t).center.latitude, closeTo(at.latitude, 0.01));
      expect(camera(t).center.longitude, closeTo(at.longitude, 0.01));
      expect(camera(t).zoom, greaterThan(9));
      expect(find.byKey(const Key('map_place')), findsOneWidget);
      expect(find.byType(ListTile), findsNothing, reason: 'the list is closed');
      expect(t.widget<TextField>(search).controller!.text, name);
    }
  });

  testWidgets('Enter takes the first place found; the cross clears the search and the mark', (t) async {
    await show(t);
    await t.enterText(search, 'თბილ');
    await t.pumpAndSettle();
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    expect(camera(t).center.longitude, closeTo(44.83, 0.01));
    await t.tap(find.byKey(const Key('map_clear')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('map_place')), findsNothing);
    expect(t.widget<TextField>(search).controller!.text, isEmpty);
  });

  testWidgets('of names that begin alike, those in Georgia come first', (t) async {
    await show(t);
    await t.enterText(search, 'ბათ');
    await t.pumpAndSettle();
    final names = [for (final x in t.widgetList<ListTile>(find.byType(ListTile))) (x.title! as Text).data];
    expect(names, ['ბათუმი', 'ბათმანი']);
    // But a name that begins so is before one that only has it inside.
    await t.enterText(search, 'bat');
    await t.pumpAndSettle();
    expect(find.byType(ListTile), findsNWidgets(3));
    expect((t.widget<ListTile>(find.byType(ListTile).last).title! as Text).data, 'ბათმანი');
    await t.enterText(search, 'მან');
    await t.pumpAndSettle();
    expect(find.text('ბათმანი'), findsOneWidget);
  });

  testWidgets('says when nothing is found, and only then', (t) async {
    await show(t);
    final none = find.text(const S('ka')['map_not_found']);
    await t.enterText(search, 'q');
    await t.pumpAndSettle();
    expect(none, findsNothing);
    await t.enterText(search, 'qqq');
    await t.pumpAndSettle();
    expect(none, findsOneWidget);
  });

  testWidgets('a list of places that can\'t be read leaves the map working', (t) async {
    await show(t, load: () async => throw const FormatException('broken'));
    await t.enterText(search, 'ბათ');
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text(const S('ka')['map_search_failed']), findsOneWidget);
    expect(find.byType(FlutterMap), findsOneWidget);
  });

  testWidgets('a list that did not load is asked for again, not remembered as failed', (t) async {
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (_) async => null);
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));
    rootBundle.clear();
    await t.runAsync(() => expectLater(PlaceIndex.load(), throwsA(anything)));
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      final path = utf8.decode(message!.buffer.asUint8List(message.offsetInBytes, message.lengthInBytes));
      return ByteData.sublistView(File(path).readAsBytesSync());
    });
    final index = await t.runAsync(PlaceIndex.load);
    expect(index!.search('ბათუმი'), isNotEmpty);
  });

  testWidgets('back to the first view', (t) async {
    await show(t);
    final start = camera(t);
    await t.tap(find.byKey(const Key('map_zoom_in')));
    await t.pumpAndSettle();
    await t.drag(find.byType(FlutterMap), const Offset(80, 60));
    await t.pumpAndSettle();
    expect(camera(t).zoom, isNot(closeTo(start.zoom, 0.1)));
    await t.tap(find.byKey(const Key('map_reset')));
    await t.pumpAndSettle();
    expect(camera(t).zoom, closeTo(start.zoom, 0.01));
    expect(camera(t).center.latitude, closeTo(start.center.latitude, 0.01));
    expect(camera(t).center.longitude, closeTo(start.center.longitude, 0.01));
  });

  testWidgets('can start at a given view', (t) async {
    await show(
      t,
      view: const MapView(center: LatLng(48.85, 2.35), zoom: 10, base: BaseMap.topo),
    );
    expect(camera(t).zoom, 10);
    expect(camera(t).center.latitude, closeTo(48.85, 0.01));
    expect(tiles(t), [baseSources[BaseMap.topo]!.url]);
  });

  testWidgets('everything fits and can be touched, also with large text', (t) async {
    for (final size in const [Size(320, 568), Size(360, 740), Size(640, 360), Size(768, 1024), Size(1280, 800)]) {
      for (final lang in ['ka', 'en']) {
        for (final text in [1.0, 2.0]) {
          final why = '$size $lang $text';
          await show(t, size: size, lang: lang, text: text);
          expect(t.takeException(), isNull, reason: why);
          final boxes = {
            for (final key in ['map_search', 'map_osm', 'map_topo', 'map_reset', 'map_zoom_in', 'map_zoom_out'])
              key: t.getRect(find.byKey(Key(key))),
          };
          for (final MapEntry(key: name, value: box) in boxes.entries) {
            expect(
              box.left >= 0 && box.top >= 0 && box.right <= size.width && box.bottom <= size.height,
              isTrue,
              reason: '$why: $name $box',
            );
            for (final MapEntry(key: other, value: b) in boxes.entries) {
              if (other == name) continue;
              expect(box.deflate(1).overlaps(b.deflate(1)), isFalse, reason: '$why: $name and $other');
            }
          }
          await t.enterText(search, 'ბათ');
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: '$why, results');
        }
      }
    }
  });

  test('a session has no way to the map: students would look up the answers', () {
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.startsWith('lib/map/')) continue;
      if (!f.readAsStringSync().contains('map/map_page.dart')) continue;
      expect(f.path, anyOf('lib/main.dart', 'lib/home_page.dart'));
    }
  });

  // Runs the worker itself, in node: what it answers and what it keeps.
  test(
    'the service worker keeps the app\'s files but not the map tiles',
    () async {
      final result = await Process.run('node', ['test/fixtures/sw_check.mjs']);
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    },
    skip: Process.runSync('sh', ['-c', 'command -v node']).exitCode == 0 ? false : 'needs node',
  );
}
