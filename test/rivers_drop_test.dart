import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/api.dart';
import 'package:geoclass/games/game.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/models.dart';
import 'package:geoclass/queue.dart';
import 'package:geoclass/rivers/drop.dart';
import 'package:geoclass/rivers/drop_play.dart';
import 'package:geoclass/rivers/river_data.dart';
import 'package:geoclass/rivers/river_map_view.dart';
import 'package:geoclass/rivers/river_tasks.dart';
import 'package:geoclass/rivers/rivers_session_page.dart';
import 'package:geoclass/rivers/rivers_setup_page.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/state_border.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const s = S('ka');
  List<int> read(String f) => File('assets/rivers/$f').readAsBytesSync();
  final data = RiverData.decode((
    area: File('assets/rivers/area.json').readAsStringSync(),
    dem: read('dem.u16.gz'),
    rivers: read('rivers.json.gz'),
    basins: read('basins.u16.gz'),
  ));
  final places = DropPlaces.decode(File('assets/rivers/drops.json').readAsStringSync());
  // West and east of the Likhi range, as in worker/test/drop.test.ts.
  const west = LatLng(42.0, 43.25), east = LatLng(42.1, 43.65);
  List<River> way(LatLng p) => places.way(data, p.latitude, p.longitude, least: 25)!;
  Offset cells(LatLng p) => data.toCells(p.longitude, p.latitude);
  double height(Offset p) => data.grid.cellHeight(p.dy.floor(), p.dx.floor())!;

  /// How far a place is from a line.
  double off(List<Offset> line, Offset p) {
    var least = double.infinity;
    for (var i = 0; i + 1 < line.length; i++) {
      final ab = line[i + 1] - line[i], ap = p - line[i];
      final t = ab.distanceSquared == 0 ? 0.0 : (ap.dx * ab.dx + ap.dy * ab.dy) / ab.distanceSquared;
      least = min(least, (ap - ab * t.clamp(0.0, 1.0)).distance);
    }
    return least;
  }

  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadStateBorder);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SubmissionQueue.forgetRunning();
  });

  void size(WidgetTester tester, Size v) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = v;
    addTearDown(tester.view.reset);
  }

  Future<void> wait(WidgetTester tester, bool Function() until) async {
    for (var i = 0; i < 200; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
      if (until()) return;
    }
    fail('nothing came');
  }

  RiverMapViewState view(WidgetTester tester) => tester.state<RiverMapViewState>(find.byType(RiverMapView));
  Future<void> ready(WidgetTester tester) =>
      wait(tester, () => find.byType(RiverMapView).evaluate().isNotEmpty && view(tester).ready);
  Future<void> press(WidgetTester tester, Key key) async {
    await tester.ensureVisible(find.byKey(key));
    await tester.pump();
    await tester.tap(find.byKey(key));
    await tester.pump();
  }

  Future<List<Map<String, dynamic>>> play(
    WidgetTester tester,
    List<Map<String, dynamic>> tasks,
    Map<String, dynamic> Function(Map<String, dynamic> body) reply, {
    String by = 'game',
    bool show = true,
    bool still = false,
    double text = 1,
  }) async {
    final sent = <Map<String, dynamic>>[];
    final api = Api(
      client: MockClient((r) async {
        final body = jsonDecode(r.body) as Map<String, dynamic>;
        sent.add(body);
        return http.Response(
          jsonEncode({'ok': true, 'duplicate': false, ...reply(body)}),
          201,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: still, textScaler: TextScaler.linear(text)),
            child: Scaffold(
              body: SafeArea(
                child: DropPlay(
                  load: () async => data,
                  loadPlaces: () async => places,
                  ctx: PlayContext(
                    s: s,
                    lang: 'ka',
                    token: 'tok',
                    settings: {
                      'mode': 'drop',
                      'system': null,
                      'by': by,
                      'level': 'normal',
                      'names': true,
                      'show': show,
                      'least': 25,
                      'tasks': tasks,
                    },
                    now: 0,
                    resetAt: 0,
                    api: api,
                    onStopped: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return sent;
  }

  group('the way of a drop', () {
    test('two sides of the Likhi range, two seas', () {
      expect([way(west).last.ka, way(west).last.sea], ['რიონი', Sea.black]);
      expect([way(east).last.ka, way(east).last.sea], ['მტკვარი', Sea.caspian]);
      expect(places.way(data, 42, 41, least: 25), isNull);
      final rioni = way(west).last;
      expect(places.way(data, 42.0, 43.25, least: 12, system: rioni)!.last, rioni);
      expect(places.way(data, 42.1, 43.65, least: 12, system: rioni), isNull);
    });

    test('runs down its slope and along the rivers themselves', () {
      for (final p in [west, east]) {
        final drop = cells(p), route = data.fall(drop)!;
        expect(route.first, drop);
        for (var i = 1; i < route.length; i++) {
          final a = route[i - 1], b = route[i];
          if ((b - a).distance < 2) continue;
          // A longer step is a straight piece of a river's own line.
          expect(data.rivers.any((r) => r.line.contains(b) && off(r.line, a) < 1.5), isTrue, reason: 'a jump at $i');
        }
        // Every river of the way is passed, in order.
        var from = 0;
        for (final r in way(p)) {
          final at = route.indexWhere((q) => r.line.contains(q), from);
          expect(at, greaterThanOrEqualTo(from), reason: r.ka);
          from = at;
        }
        expect(height(route[route.length - 2]), lessThan(height(drop)));
      }
      // The Rioni's ends at the sea, the Mtkvari's at the border.
      expect(data.fall(cells(west))!.last, way(west).last.line.last);
      expect(data.fall(cells(east))!.last, way(east).last.line.last);
      final until = way(west)[way(west).length - 2];
      expect(data.fall(cells(west), until: until)!.last, until.line.last);
    });

    test('a sample of all the places: each has a way, and its sea is the sea of the basin', () {
      var n = 0;
      for (var lat = 41.05; lat < 43.6; lat += 0.06) {
        for (var lon = 40.05; lon < 46.7; lon += 0.06) {
          final w = places.way(data, lat, lon, least: 25);
          if (w == null) continue;
          n++;
          expect(data.seaAt(lon, lat), w.last.sea, reason: '$lat $lon');
          expect(data.fall(data.toCells(lon, lat)), isNotNull);
        }
      }
      expect(n, greaterThan(700));
    });

    test('a touch by a divide goes to the nearest sure place, not further than a finger', () {
      var touched = 0, taken = 0;
      for (var lat = 41.6; lat < 42.5; lat += 0.02) {
        for (var lon = 42.3; lon < 44.5; lon += 0.02) {
          touched++;
          final p = places.near(data, lat, lon, least: 25);
          if (p == null) continue;
          taken++;
          expect(places.way(data, p.lat, p.lon, least: 25), isNotNull);
          expect(const Distance().distance(LatLng(lat, lon), LatLng(p.lat, p.lon)), lessThan(2001));
        }
      }
      expect(taken / touched, greaterThan(0.8), reason: '$taken of $touched');
      expect(places.near(data, 42, 41, least: 25), isNull);
    });

    test('the names offered: the right ones and as many others, each once', () {
      for (final p in [west, east]) {
        final got = offered(data, way(p), cells(p), 4, least: 25);
        expect(got, hasLength(way(p).length + 4));
        expect(got, containsAll(way(p)));
        expect({for (final r in got) r.ka}, hasLength(got.length));
        expect({for (final r in got) r.sea}, {Sea.black, Sea.caspian});
      }
    });
  });

  testWidgets('a drop of the game: the sea, the rivers, the points and the way', (tester) async {
    size(tester, const Size(1200, 800));
    final right = way(west);
    final sent = await play(
      tester,
      [
        {'lat': west.latitude, 'lon': west.longitude},
        {'lat': east.latitude, 'lon': east.longitude},
      ],
      (b) => {
        'score': 77,
        'sea': 'black',
        'way': [for (final r in right) r.id],
      },
    );
    await ready(tester);
    expect(find.text(s['rivers_ask_drop']), findsOneWidget);
    expect(find.byKey(const Key('rivers_drop')), findsOneWidget);
    expect(find.byKey(const Key('rivers_route')), findsNothing);
    FilledButton answer() => tester.widget(find.byKey(const Key('rivers_answer')));
    expect(answer().onPressed, isNull);

    await press(tester, const Key('rivers_sea_caspian'));
    expect(answer().onPressed, isNull);
    for (final r in right) {
      await press(tester, Key('rivers_offer_${r.id}'));
    }
    expect(find.text('1. ${right.first.ka}'), findsOneWidget);
    // One is taken off and put back: now it is the last.
    await tester.tap(find.descendant(of: find.byKey(const Key('rivers_way_0')), matching: find.byType(Icon)).last);
    await tester.pump();
    await press(tester, Key('rivers_offer_${right.first.id}'));
    await press(tester, const Key('rivers_answer'));
    await wait(tester, () => find.byKey(const Key('rivers_score')).evaluate().isNotEmpty);
    expect(sent.single['answer'], {
      'lat': west.latitude,
      'lon': west.longitude,
      'sea': 'caspian',
      'way': [for (final r in right.skip(1)) r.id, right.first.id],
    });
    expect(find.text('77 ქულა'), findsOneWidget);
    expect(find.text(s.f('rivers_drop_sea_wrong', [s['rivers_black'], s['rivers_caspian']])), findsOneWidget);
    expect(
      find.text(s.f('rivers_way', ['${right.map((r) => r.ka).join(' > ')} > ${s['rivers_black']}'])),
      findsOneWidget,
    );
    expect(find.byKey(const Key('rivers_route')), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);

    // The flat map shows the same.
    await press(tester, const Key('rivers_flat'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('rivers_route')), findsOneWidget);
    await press(tester, const Key('rivers_next'));
    expect(find.byKey(const Key('rivers_route')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the student puts the drop: not where it is unsure, nor twice by one river', (tester) async {
    size(tester, const Size(1200, 800));
    final right = way(west);
    final sent = await play(
      tester,
      [{}, {}],
      (b) => {
        'score': 100,
        'sea': 'black',
        'way': [for (final r in right) r.id],
      },
      by: 'student',
      still: true,
    );
    await ready(tester);
    Future<void> touch(Offset at) async {
      tester.widget<RiverMapView>(find.byType(RiverMapView)).onTouch!((at: at, river: null, onRiver: null));
      await tester.pump();
    }

    FilledButton here() => tester.widget(find.byKey(const Key('rivers_drop_here')));
    await touch(data.toCells(41, 42));
    expect(find.text(s['rivers_bad_place']), findsOneWidget);
    expect(here().onPressed, isNull);
    await touch(cells(west));
    await press(tester, const Key('rivers_drop_here'));
    // From now on a touch on the map means a river.
    tester.widget<RiverMapView>(find.byType(RiverMapView)).onTouch!((
      at: right.first.line.first,
      river: right.first,
      onRiver: null,
    ));
    await tester.pump();
    for (final r in right.skip(1)) {
      await press(tester, Key('rivers_offer_${r.id}'));
    }
    await press(tester, const Key('rivers_sea_black'));
    await press(tester, const Key('rivers_answer'));
    await wait(tester, () => find.byKey(const Key('rivers_score')).evaluate().isNotEmpty);
    expect(sent.single['answer']['way'], [for (final r in right) r.id]);
    expect(sent.single['answer']['lat'], closeTo(west.latitude, 1e-4));

    await press(tester, const Key('rivers_next'));
    await touch(cells(west));
    expect(find.text(s['rivers_drop_used']), findsOneWidget);
    await touch(cells(east));
    expect(here().onPressed, isNotNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a phone with large letters: everything is within reach', (tester) async {
    size(tester, const Size(360, 640));
    await play(
      tester,
      [
        {'lat': east.latitude, 'lon': east.longitude},
      ],
      (b) => {'stored': true},
      show: false,
      text: 2,
    );
    await ready(tester);
    await press(tester, const Key('rivers_sea_caspian'));
    await press(tester, Key('rivers_offer_${way(east).first.id}'));
    await press(tester, const Key('rivers_answer'));
    await wait(tester, () => find.text(s['rivers_exam_done']).evaluate().isNotEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the setup page', (tester) async {
    size(tester, const Size(900, 1600));
    Map<String, dynamic>? got;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => got = await Navigator.of(
              context,
            ).push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => const RiversSetupPage(s: s))),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s['rivers_mode_drop']));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('rivers_kind_source')), findsNothing);
    await tester.tap(find.text(s['rivers_drop_by_student']));
    await tester.tap(find.byKey(const Key('rivers_drops_3')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rivers_create')));
    await tester.pumpAndSettle();
    expect(got, {
      'rivers': {
        'mode': 'drop',
        'system': null,
        'by': 'student',
        'count': 3,
        'level': 'normal',
        'names': true,
        'show': true,
      },
    });
  });

  testWidgets('the teacher sees the seas, the ways and the drops', (tester) async {
    size(tester, const Size(1200, 1600));
    final right = [for (final r in way(west)) r.id];
    Map<String, dynamic> row(String who, String sea, int score) => {
      'id': 'r-$who',
      'participantId': who,
      'round': 0,
      'answer': {'lat': west.latitude, 'lon': west.longitude, 'sea': sea, 'way': right},
      'lat': west.latitude,
      'lon': west.longitude,
      'distanceM': null,
      'score': score,
      'createdAt': 1,
    };
    final settings = {
      'mode': 'drop',
      'system': null,
      'by': 'game',
      'level': 'normal',
      'names': true,
      'show': true,
      'tasks': [
        {'lat': west.latitude, 'lon': west.longitude},
      ],
    };
    expect(RiverTask.ofSession(settings).single.place, west);
    await tester.pumpWidget(
      MaterialApp(
        home: RiversSessionPage(
          load: () async => data,
          settings: Settings(),
          session: SessionInfo.fromJson({
            'id': 's1',
            'name': 'drop',
            'game': 'rivers',
            'status': 'open',
            'createdAt': 0,
            'rev': 1,
            'archived': false,
            'settings': settings,
          }),
        ),
      ),
    );
    final state = tester.state(find.byType(RiversSessionPage)) as dynamic;
    await tester.pump();
    state.onRows([row('p-a', 'black', 100), row('p-b', 'caspian', 70)]);
    // ignore: invalid_use_of_protected_member
    state.setState(() {});
    await tester.pump();
    expect(find.text(s.f('rivers_drop_seas', [1, 2])), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('rivers_ways')), matching: find.text('100')), findsOneWidget);
    expect(
      state.exportCsv(),
      allOf(contains('caspian'), contains('წვეთი მდინარესთან: ${data.riverOf(cells(west))!.ka}')),
    );
    await tester.tap(find.byKey(const Key('rivers_open')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('rivers_task_0')));
    await tester.pump();
    final lines = [for (final l in (state.mapLayers() as List<Widget>).whereType<PolylineLayer>()) ...l.polylines];
    expect(lines.where((l) => l.color == riverRight), hasLength(1), reason: 'only the way is green');
    expect(lines.where((l) => l.pattern != const StrokePattern.solid()), hasLength(data.divide.length));
    await tester.pumpWidget(const SizedBox());
  });
}
