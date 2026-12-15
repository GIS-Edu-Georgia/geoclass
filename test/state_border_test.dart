import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/api.dart';
import 'package:geoclass/coordinates_play.dart';
import 'package:geoclass/coordinates_session_page.dart';
import 'package:geoclass/geo_map.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/map_credit.dart';
import 'package:geoclass/models.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/state_border.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

bool _inside(LatLng p, List<LatLng> ring) {
  var c = false;
  for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    final a = ring[i], b = ring[j];
    if (a.latitude > p.latitude != b.latitude > p.latitude &&
        p.longitude <
            (b.longitude - a.longitude) * (p.latitude - a.latitude) / (b.latitude - a.latitude) + a.longitude) {
      c = !c;
    }
  }
  return c;
}

Widget _map(List<Widget> children, {double zoom = 7, MapController? controller}) => MaterialApp(
  home: FlutterMap(
    mapController: controller,
    options: MapOptions(initialCenter: const LatLng(42.2, 43.5), initialZoom: zoom),
    children: children,
  ),
);

void main() {
  final lines = parseStateBorder(File('assets/ge_border.json').readAsStringSync());

  test('four lines that meet, from the Psou to Sarpi', () {
    expect(lines, hasLength(4));
    for (var i = 1; i < lines.length; i++) {
      expect(lines[i].first, lines[i - 1].last);
    }
    expect(const Distance().as(LengthUnit.Kilometer, lines.first.first, const LatLng(43.385, 40.01)), lessThan(2));
    expect(const Distance().as(LengthUnit.Kilometer, lines.last.last, const LatLng(41.52, 41.547)), lessThan(2));
  });

  test('Abkhazia and the Tskhinvali Region are inside Georgia, with no line near them inside the country', () {
    // The coast isn't in the file: closed through the sea, far enough west to keep the whole shore.
    final ring = [for (final l in lines) ...l, const LatLng(41.5, 39.5), const LatLng(43.3, 39.5)];
    const inside = {
      'Sukhumi': LatLng(43.0015, 41.0015),
      'Gagra': LatLng(43.28, 40.265),
      'Gali': LatLng(42.626, 41.735),
      'Tskhinvali': LatLng(42.228, 43.966),
      'Akhalgori': LatLng(42.127, 44.483),
      'Java': LatLng(42.39, 43.92),
    };
    for (final MapEntry(:key, :value) in inside.entries) {
      expect(_inside(value, ring), isTrue, reason: key);
    }
    expect(_inside(const LatLng(43.03, 44.68), ring), isFalse, reason: 'Vladikavkaz');
    expect(_inside(const LatLng(43.43, 39.92), ring), isFalse, reason: 'Adler');
    // Where the occupation lines run: the Enguri, and between Gori and Tskhinvali.
    for (final p in const [LatLng(42.5, 41.65), LatLng(42.17, 43.97), LatLng(42.07, 44.4)]) {
      final nearest = [
        for (final l in lines)
          for (final q in l) const Distance()(p, q),
      ].reduce((a, b) => a < b ? a : b);
      expect(nearest, greaterThan(20000));
    }
  });

  testWidgets('the line shows from afar and leaves the close view to the base map', (tester) async {
    final controller = MapController();
    await tester.pumpWidget(_map(const [StateBorderLayer()], controller: controller));
    await tester.runAsync(loadStateBorder);
    await tester.pumpAndSettle();
    expect(tester.widget<PolylineLayer>(find.byType(PolylineLayer)).polylines, hasLength(4));
    controller.move(const LatLng(42.2, 43.5), 12);
    await tester.pumpAndSettle();
    expect(find.byType(PolylineLayer), findsNothing);
    controller.move(const LatLng(42.2, 43.5), 9);
    await tester.pumpAndSettle();
    expect(find.byType(PolylineLayer), findsOneWidget);
  });

  testWidgets('the border credit stays with the base map off, and fits the narrowest phone', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final base in BaseMap.values) {
      await tester.pumpWidget(_map(mapFurniture(base, overlays: const [borderCredit])));
      final box = tester.getRect(find.text(borderCredit.text));
      expect(box.left >= 0 && box.right <= 320, isTrue);
      expect(find.textContaining('OpenStreetMap'), base == BaseMap.none ? findsNothing : findsOneWidget);
    }
    await tester.pumpWidget(_map(mapFurniture(BaseMap.none)));
    expect(find.byType(MapCredit), findsNothing);
  });

  for (final (game, photo) in [('coordinates', ''), ('aerial', 'p.jpg')]) {
    testWidgets('$game: the border is ${photo.isEmpty ? 'there' : 'not there'}, for student and teacher', (
      tester,
    ) async {
      final matcher = photo.isEmpty ? findsOneWidget : findsNothing;
      final task = {
        'mode': photo.isEmpty ? 'to_map' : 'photo',
        'format': 'dd',
        'lat': 41.7,
        'lon': 44.8,
        if (photo.isNotEmpty) 'photo': photo,
      };
      SharedPreferences.setMockInitialValues({'lang': 'en'});
      final settings = Settings();
      await tester.runAsync(settings.load);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CoordinatesPlay(
              s: const S('en'),
              lang: 'en',
              token: 't',
              tasks: CoordTask.listFrom({
                'tasks': [task],
              }),
              resetAt: 0,
              api: Api(),
              onStopped: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.byType(StateBorderLayer), matcher);
      expect(find.text(borderCredit.text), matcher);

      await tester.pumpWidget(
        MaterialApp(
          home: CoordinatesSessionPage(
            settings: settings,
            session: SessionInfo(
              id: 's',
              name: 'n',
              game: game,
              status: 'open',
              rev: 0,
              createdAt: 0,
              archived: false,
              settings: {
                'tasks': [task],
              },
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(StateBorderLayer), matcher);
      expect(find.text(borderCredit.text), matcher);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 1));
    });
  }
}
