import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/geo_map.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/main.dart';
import 'package:geoclass/map/globe.dart';
import 'package:geoclass/map/map_page.dart';
import 'package:geoclass/map/globe_view.dart';
import 'package:geoclass/map_credit.dart';
import 'package:geoclass/places.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/state_border.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:shared_preferences/shared_preferences.dart';

class _Plain extends ImageProvider<_Plain> {
  final ui.Image image;
  _Plain(this.image);
  @override
  Future<_Plain> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);
  @override
  ImageStreamCompleter loadImage(_Plain key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(SynchronousFuture(ImageInfo(image: image.clone())));
}

void main() {
  const size = Size(800, 600);
  GlobeCamera camera(double lat, double lon, [double r = 280]) => GlobeCamera(LatLng(lat, lon), r, size);

  group('the sphere', () {
    test('north is up, east is right, and the far side is behind', () {
      final c = camera(0, 0);
      expect(c.project(0, 0), (at: const Offset(400, 300), facing: 1));
      expect(c.project(45, 0).at.dy, lessThan(300));
      expect(c.project(0, 45).at.dx, closeTo(400 + 280 * sqrt1_2, 1e-6));
      expect(c.project(0, 179).facing, lessThan(0));
    });
    test('a point of the screen and its place, both ways', () {
      for (final (lat, lon) in const [(0.0, 0.0), (42.0, 44.0), (-70.0, 179.0), (88.0, -120.0)]) {
        final c = camera(lat, lon);
        for (final at in const [Offset(400, 300), Offset(520, 180), Offset(200, 380)]) {
          final p = c.unproject(at)!;
          expect((c.project(p.latitude, p.longitude).at - at).distance, lessThan(1e-3));
        }
        expect(c.unproject(const Offset(5, 5)), isNull);
      }
    });
    test('a turn takes the surface along with the finger', () {
      final c = camera(20, 40), held = c.unproject(const Offset(400, 300))!;
      final moved = c.turn(const Offset(12, -7));
      expect((moved.project(held.latitude, held.longitude).at - const Offset(412, 293)).distance, lessThan(0.5));
      // Over the date line, and never over a pole.
      expect(camera(0, 179).turn(const Offset(-20, 0)).centre.longitude, lessThan(-170));
      expect(camera(80, 0).turn(const Offset(0, 900)).centre.latitude, 89);
    });
    test('zooming keeps the place under the cursor', () {
      const at = Offset(560, 220);
      final c = camera(42, 44, 4000), p = c.unproject(at)!;
      final to = c.zoomTo(9000, at);
      expect((to.project(p.latitude, p.longitude).at - at).distance, lessThan(1));
    });
  });

  group('the tiles', () {
    test('cover everything seen, each place once', () {
      for (final c in [camera(30, 43.5), camera(42, 44, 20000), camera(-60, 179, 900), camera(0, 0, 200000)]) {
        final tiles = tilesFor(c);
        expect(tiles.length, lessThan(70));
        for (var x = 20.0; x < 800; x += 76) {
          for (var y = 20.0; y < 600; y += 70) {
            final p = c.unproject(Offset(x, y));
            if (p == null || p.latitude.abs() > 85) continue;
            final over = tiles.where((t) {
              final n = 1 << t.z, l = p.latitude * pi / 180;
              final tx = (p.longitude + 180) / 360 * n, ty = (1 - log(tan(l) + 1 / cos(l)) / pi) / 2 * n;
              return tx.floor() == t.x && ty.floor() == t.y;
            });
            expect(over, hasLength(1), reason: '$p at ${c.zoom}');
          }
        }
      }
    });
    test('are as detailed as the flat map', () {
      final c = GlobeCamera(const LatLng(42, 44), GlobeCamera.radiusFor(9, 42), size);
      expect(c.zoom, closeTo(9, 1e-9));
      expect(tilesFor(c).map((t) => t.z).toSet(), {9});
      expect(tilesFor(c, maxZoom: 7).map((t) => t.z).toSet(), {7});
    });
    test('a bent tile keeps its corners, and one behind is left out', () {
      final c = camera(42, 44, 20000);
      for (final t in tilesFor(c)) {
        final b = bend(c, t);
        if (b == null) continue;
        expect(b.picture.first, 0);
        expect(b.picture.last, 1);
        expect(b.at.every((v) => v.isFinite), isTrue);
      }
      expect(bend(camera(0, 0), (z: 3, x: 0, y: 4)), isNull);
    });
  });

  final places = PlaceIndex.parse('Batumi\tბათუმი\tGE\t41.64\t41.64\nSydney\tსიდნეი\tAU\t-33.87\t151.21\n', const {});
  final asked = <(BaseMap, int, int, int)>[];
  late ui.Image picture;
  setUpAll(() async {
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(const Color(0xff00ff00), BlendMode.src);
    picture = await recorder.endRecording().toImage(256, 256);
  });
  setUp(asked.clear);

  Future<GlobeViewState> show(
    WidgetTester t, {
    Size size = const Size(360, 740),
    String lang = 'ka',
    double text = 1,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        locale: Locale(lang),
        supportedLocales: const [Locale('ka'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: MapPage(
          globe: true,
          s: S(lang),
          places: () async => places,
          tile: (base, z, x, y, _) {
            asked.add((base, z, x, y));
            return _Plain(picture);
          },
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 200));
    await t.pump();
    return t.state<GlobeViewState>(find.byType(GlobeView));
  }

  testWidgets('shows the whole globe with the credits, on every screen', (t) async {
    for (final size in const [Size(320, 568), Size(360, 740), Size(640, 360), Size(1280, 800)]) {
      for (final text in [1.0, 2.0]) {
        final globe = await show(t, size: size, text: text);
        final c = globe.camera;
        expect(c.radius * 2, lessThan(min(c.size.width, c.size.height)));
        expect(c.project(42, 43.5).facing, greaterThan(0.9));
        expect(find.byType(MapCredit), findsOneWidget);
        expect(t.takeException(), isNull, reason: '$size $text');
        await t.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('each tile is asked for once, and the other map has its own tiles and credits', (t) async {
    await show(t);
    expect(asked, isNotEmpty);
    expect(asked.toSet(), hasLength(asked.length));
    expect(asked.map((a) => a.$1).toSet(), {BaseMap.osm});
    await t.pump(const Duration(seconds: 1));
    final before = asked.length;
    await t.tap(find.byKey(const Key('map_topo')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    expect(asked.skip(before).map((a) => a.$1).toSet(), {BaseMap.topo});
    for (final c in [...baseSources[BaseMap.topo]!.credits, borderCredit]) {
      expect(find.text(c.text), findsOneWidget);
    }
  });

  testWidgets('turns by dragging, zooms by button, wheel and keys, and goes back', (t) async {
    final globe = await show(t, size: const Size(900, 700));
    final start = globe.camera;
    await t.drag(find.byKey(const Key('globe')), const Offset(-120, 0));
    await t.pump();
    expect(globe.camera.centre.longitude, greaterThan(start.centre.longitude + 10));
    await t.tap(find.byKey(const Key('globe_zoom_in')));
    await t.pump();
    expect(globe.camera.radius, closeTo(start.radius * 2, 1));
    final mouse = TestPointer(1, ui.PointerDeviceKind.mouse);
    await t.sendEventToBinding(mouse.hover(t.getCenter(find.byKey(const Key('globe')))));
    await t.sendEventToBinding(mouse.scroll(const Offset(0, -100)));
    await t.pump();
    final near = globe.camera;
    expect(near.radius, greaterThan(start.radius * 2.1));
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pump();
    expect(globe.camera.centre.latitude, greaterThan(near.centre.latitude));
    await t.tap(find.byKey(const Key('globe_map_reset')));
    await t.pump();
    expect((globe.camera.centre, globe.camera.radius), (start.centre, start.radius));
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('a place that is found comes to the middle', (t) async {
    final globe = await show(t);
    await t.enterText(find.byKey(const Key('map_search')), 'სიდ');
    await t.pumpAndSettle();
    await t.tap(find.text('სიდნეი'));
    await t.pump();
    expect(globe.camera.centre, const LatLng(-33.87, 151.21));
    expect(globe.camera.zoom, closeTo(6, 0.01));
    expect(t.widget<GlobeView>(find.byType(GlobeView)).pin, isNotNull);
    await t.pump(const Duration(seconds: 1));
  });

  test('has its own address', () {
    for (final name in ['/globe', '/#/globe', 'https://geoclass.qgis.ge/#/globe']) {
      expect(isGlobeRoute(name), isTrue, reason: name);
    }
    for (final name in ['/', null, '/map', '/globe/x']) {
      expect(isGlobeRoute(name), isFalse, reason: '$name');
    }
  });

  final flat = find.byType(FlutterMap), round = find.byType(GlobeView);
  MapCamera map(WidgetTester t) => MapCamera.of(t.element(find.byType(MapZoom)));
  Future<void> tap(WidgetTester t, String key) async {
    await t.tap(find.byKey(Key(key)));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  }

  testWidgets('the switch goes to the map and back, and what was not moved stays as it was', (t) async {
    await show(t);
    await tap(t, 'as_map');
    expect(flat, findsOneWidget);
    expect(round, findsNothing);
    final first = map(t);
    expect(first.visibleBounds.contains(const LatLng(41.7, 44.8)), isTrue, reason: 'all of Georgia, as the map starts');
    await tap(t, 'map_topo');
    await tap(t, 'map_zoom_in');
    final seen = map(t);
    await tap(t, 'as_globe');
    expect(flat, findsNothing);
    expect(round, findsOneWidget);
    final globe = t.state<GlobeViewState>(round);
    expect(globe.whole, isTrue);
    expect(globe.camera.centre.longitude, closeTo(seen.center.longitude, 0.01));
    expect(t.widget<GlobeView>(round).base, BaseMap.topo, reason: 'the base map is kept');
    await tap(t, 'as_map');
    expect(map(t).zoom, closeTo(seen.zoom, 0.01));
    expect(map(t).center.latitude, closeTo(seen.center.latitude, 0.01));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('zooming in on the globe ends on the map at the same place, and out on the globe again', (t) async {
    var globe = await show(t);
    await t.enterText(find.byKey(const Key('map_search')), 'სიდ');
    await t.pumpAndSettle();
    await t.tap(find.text('სიდნეი'));
    await t.pump(const Duration(seconds: 1));
    expect(round, findsOneWidget);
    await tap(t, 'globe_zoom_in');
    expect(flat, findsOneWidget);
    expect(map(t).center.latitude, closeTo(-33.87, 0.01));
    expect(map(t).center.longitude, closeTo(151.21, 0.01));
    expect(map(t).zoom, closeTo(7, 0.05));
    expect(find.byKey(const Key('map_place')), findsOneWidget, reason: 'the pin is kept');
    for (var i = 0; i < 4; i++) {
      await tap(t, 'map_zoom_out');
      expect(flat, findsOneWidget, reason: '$i: the flat map of the world can be seen too');
    }
    await tap(t, 'map_zoom_out');
    expect(round, findsOneWidget);
    globe = t.state<GlobeViewState>(round);
    expect(globe.camera.project(-33.87, 151.21).facing, greaterThan(0.99));
    expect(t.widget<GlobeView>(round).pin, isNotNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the map is not taken away from under the fingers', (t) async {
    await show(t);
    await tap(t, 'as_map');
    final middle = t.getCenter(flat);
    final a = await t.startGesture(middle - const Offset(0, 180), pointer: 7);
    final b = await t.startGesture(middle + const Offset(0, 250), pointer: 8);
    for (var i = 0; i < 14; i++) {
      await a.moveBy(const Offset(0, 14.8));
      await b.moveBy(const Offset(0, -14.8));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(map(t).zoom, closeTo(2, 0.01));
    expect(flat, findsOneWidget);
    await a.up();
    await t.pump();
    expect(flat, findsOneWidget);
    await b.up();
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(round, findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the switch fits every screen, also with large text', (t) async {
    for (final size in const [Size(320, 568), Size(640, 360), Size(1280, 800)]) {
      for (final lang in ['ka', 'en']) {
        for (final text in [1.0, 1.3, 2.0]) {
          await show(t, size: size, lang: lang, text: text);
          for (final to in ['as_map', 'as_globe']) {
            await tap(t, to);
            expect(t.takeException(), isNull, reason: '$size $lang $text $to');
            for (final key in ['as_map', 'as_globe']) {
              final box = t.getRect(find.byKey(Key(key)));
              expect(box.left >= 56 && box.right <= size.width && box.bottom <= 56, isTrue, reason: '$size $text $box');
            }
          }
          await t.pumpWidget(const SizedBox());
        }
      }
    }
  });

  testWidgets('its address opens the globe', (t) async {
    SharedPreferences.setMockInitialValues({});
    final settings = Settings();
    await settings.load();
    t.platformDispatcher.defaultRouteNameTestValue = '/globe';
    addTearDown(t.platformDispatcher.clearDefaultRouteNameTestValue);
    await t.pumpWidget(App(settings: settings));
    await t.pump(const Duration(seconds: 1));
    expect(round, findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
