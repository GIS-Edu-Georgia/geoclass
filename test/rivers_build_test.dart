import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/api.dart';
import 'package:geoclass/games/game.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/models.dart';
import 'package:geoclass/queue.dart';
import 'package:geoclass/rivers/build_play.dart';
import 'package:geoclass/rivers/river_data.dart';
import 'package:geoclass/rivers/river_map_view.dart';
import 'package:geoclass/rivers/river_tasks.dart';
import 'package:geoclass/rivers/rivers_session_page.dart';
import 'package:geoclass/rivers/rivers_setup_page.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/state_border.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stage 5 of the river game: "Put the system together".
void main() {
  const s = S('ka');
  List<int> read(String f) => File('assets/rivers/$f').readAsBytesSync();
  final data = RiverData.decode((
    area: File('assets/rivers/area.json').readAsStringSync(),
    dem: read('dem.u16.gz'),
    rivers: read('rivers.json.gz'),
    basins: read('basins.u16.gz'),
  ));
  River river(String ka) => data.rivers.where((r) => r.ka == ka).reduce((a, b) => b.km > a.km ? b : a);
  final rioni = river('რიონი'), qvirila = river('ყვირილა'), dzirula = river('ძირულა'), tekhuri = river('ტეხური');
  final ids = [
    for (final r in [dzirula, rioni, tekhuri, qvirila]) r.id,
  ];
  final right = {dzirula.id: qvirila.id, qvirila.id: rioni.id, tekhuri.id: rioni.id};
  final square = [
    for (final c in const [(42.6, 42.6), (42.6, 43.6), (41.9, 43.6), (41.9, 42.6)]) data.toCells(c.$2, c.$1),
  ];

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

  RiverMapView view(WidgetTester tester) => tester.widget(find.byType(RiverMapView));
  Future<void> ready(WidgetTester tester) => wait(
    tester,
    () =>
        find.byType(RiverMapView).evaluate().isNotEmpty &&
        tester.state<RiverMapViewState>(find.byType(RiverMapView)).ready,
  );
  Future<void> press(WidgetTester tester, Key key) async {
    await tester.ensureVisible(find.byKey(key));
    await tester.pump();
    await tester.tap(find.byKey(key));
    await tester.pump();
  }

  Future<void> touch(WidgetTester tester, {River? on, Offset? at}) async {
    view(tester).onTouch!((at: at ?? on!.line.first, river: on, onRiver: null));
    await tester.pump();
  }

  Future<List<Map<String, dynamic>>> play(
    WidgetTester tester,
    List<Map<String, dynamic>> tasks,
    Map<String, dynamic> Function(Map<String, dynamic> body) reply, {
    bool show = true,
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
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
            child: Scaffold(
              body: SafeArea(
                child: BuildPlay(
                  load: () async => data,
                  ctx: PlayContext(
                    s: s,
                    lang: 'ka',
                    token: 'tok',
                    settings: {
                      'mode': 'build',
                      'system': null,
                      'level': 'easy',
                      'area': true,
                      'names': true,
                      'show': show,
                      'least': 0,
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

  test('a task knows its main river, and refuses rivers of two systems', () {
    RiverTask task(List<String> rivers) => RiverTask.buildsOf([
      {'rivers': rivers, 'area': true},
    ]).single;
    expect(task(ids).gatherer(data), rioni);
    expect(task(ids).parts(data).map((r) => r.ka), [...task(ids).parts(data).map((r) => r.ka)]..sort());
    expect(() => task([rioni.id, river('სტორი').id]).gatherer(data), throwsFormatException);
    expect(() => task([rioni.id, 'x']).parts(data), throwsFormatException);
    expect(() => RiverTask.buildsOf([]), throwsFormatException);
  });

  test('every system the server draws from is on this map, each with its main river', () {
    final systems = (jsonDecode(File('assets/rivers/systems.json').readAsStringSync()) as Map)['systems'] as List;
    for (final x in systems.cast<Map<String, dynamic>>()) {
      final all = [x['id'] as String, ...(x['rivers'] as List).cast<String>()];
      final t = RiverTask(RiverKind.build, null, rivers: all);
      expect(t.gatherer(data).id, x['id']);
      // Names tell them apart.
      expect({for (final r in t.parts(data)) r.ka}, hasLength(all.length));
    }
  });

  testWidgets('the whole task: the main river, the links, the boundary, and what was right', (tester) async {
    size(tester, const Size(1200, 800));
    final sent = await play(tester, [
      {'rivers': ids, 'area': true},
    ], (b) => {'score': 61, 'main': rioni.id, 'links': right, 'common': 55});
    await ready(tester);
    final state = tester.state<RiverMapViewState>(find.byType(RiverMapView));
    expect({for (final r in state.shown) r.id}, {...ids}, reason: 'only the rivers of the task');
    // Nothing on the map tells the answer.
    expect(
      [view(tester).flow, view(tester).ends, view(tester).basinOf, view(tester).picked],
      [false, false, null, null],
    );
    FilledButton button(String key) => tester.widget(find.byKey(Key(key)));
    expect(button('rivers_build_next').onPressed, isNull);

    await touch(tester, on: qvirila);
    await press(tester, Key('rivers_part_${rioni.id}'));
    await press(tester, const Key('rivers_build_next'));

    // By touch: a tributary, then its river. The main river cannot be a tributary.
    await touch(tester, on: rioni);
    expect(find.text(s['rivers_build_from']), findsOneWidget);
    await touch(tester, on: dzirula);
    expect(find.text(s.f('rivers_build_into', ['ძირულა'])), findsOneWidget);
    await touch(tester, on: rioni);
    expect(find.text('ძირულა > რიონი'), findsOneWidget);
    // By names; a link can be undone.
    await press(tester, Key('rivers_part_${qvirila.id}'));
    await press(tester, Key('rivers_part_${rioni.id}'));
    await press(tester, Key('rivers_part_${tekhuri.id}'));
    await press(tester, Key('rivers_part_${qvirila.id}'));
    await tester.tap(
      find.descendant(of: find.byKey(Key('rivers_link_${tekhuri.id}')), matching: find.byType(Icon)).last,
    );
    await tester.pump();
    expect(button('rivers_build_next').onPressed, isNull);
    await press(tester, Key('rivers_part_${tekhuri.id}'));
    await press(tester, Key('rivers_part_${rioni.id}'));
    expect(find.text(s['rivers_build_all']), findsOneWidget);
    await press(tester, const Key('rivers_build_next'));

    for (final c in [...square, square.first]) {
      await touch(tester, at: c);
    }
    await press(tester, const Key('rivers_build_last'));
    expect(find.text(s.f('rivers_build_edge_hint', [4])), findsOneWidget);
    expect(find.byKey(const Key('rivers_area')), findsOneWidget);
    await press(tester, const Key('rivers_answer'));
    await wait(tester, () => find.byKey(const Key('rivers_score')).evaluate().isNotEmpty);

    final answer = sent.single['answer'] as Map<String, dynamic>;
    expect(answer['main'], rioni.id);
    expect(answer['links'], {...right, dzirula.id: rioni.id});
    expect((answer['area'] as List).first, [closeTo(42.6, 1e-4), closeTo(42.6, 1e-4)]);
    expect(answer['area'], hasLength(4));
    for (final line in [
      s.f('rivers_build_main_right', ['რიონი']),
      s.f('rivers_build_links_right', [2, 3]),
      s.f('rivers_build_link', ['ძირულა', 'ყვირილა']),
      s.f('rivers_build_common', [55]),
    ]) {
      expect(find.text(line), findsOneWidget, reason: line);
    }
    final after = view(tester);
    expect([after.flow, after.basinOf], [true, rioni]);
    expect(after.mine, [dzirula]);
    expect(after.lit, unorderedEquals([qvirila, tekhuri]));
    expect(after.area, hasLength(4));
    await press(tester, const Key('rivers_flat'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('rivers_area')), findsOneWidget);
    await press(tester, const Key('rivers_next'));
    expect(find.text('1. ${s.f('rivers_build_of', ['რიონი'])}'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('another main river takes its own link away', (tester) async {
    size(tester, const Size(1200, 800));
    await play(tester, [
      {'rivers': ids, 'area': false},
    ], (b) => {});
    await ready(tester);
    await press(tester, Key('rivers_part_${qvirila.id}'));
    await press(tester, const Key('rivers_build_next'));
    await press(tester, Key('rivers_part_${rioni.id}'));
    await press(tester, Key('rivers_part_${qvirila.id}'));
    await press(tester, const Key('rivers_build_back'));
    await press(tester, Key('rivers_part_${rioni.id}'));
    await press(tester, const Key('rivers_build_next'));
    expect(find.byKey(Key('rivers_link_${rioni.id}')), findsNothing);
    expect(find.byKey(Key('rivers_part_${qvirila.id}')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a phone with large letters, by names alone and without the boundary', (tester) async {
    size(tester, const Size(360, 640));
    final sent = await play(
      tester,
      [
        {'rivers': ids, 'area': true},
      ],
      (b) => {'stored': true},
      show: false,
      text: 2,
    );
    await ready(tester);
    await press(tester, Key('rivers_part_${rioni.id}'));
    await press(tester, const Key('rivers_build_next'));
    for (final MapEntry(:key, :value) in right.entries) {
      await press(tester, Key('rivers_part_$key'));
      await press(tester, Key('rivers_part_$value'));
    }
    await press(tester, const Key('rivers_build_next'));
    await press(tester, const Key('rivers_build_skip'));
    await wait(tester, () => find.text(s['rivers_exam_done']).evaluate().isNotEmpty);
    expect(sent.single['answer']['links'], right);
    expect(sent.single['answer']['area'], isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the setup page', (tester) async {
    size(tester, const Size(360, 2400));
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
    await tester.tap(find.byKey(const Key('rivers_mode_build')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('rivers_kind_source')), findsNothing);
    await tester.tap(find.byKey(const Key('rivers_build_area')));
    await tester.tap(find.byKey(const Key('rivers_systems_5')));
    await tester.tap(find.byKey(const Key('rivers_level_hard')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rivers_create')));
    await tester.pumpAndSettle();
    expect(got, {
      'rivers': {
        'mode': 'build',
        'system': null,
        'area': false,
        'count': 5,
        'level': 'hard',
        'names': true,
        'show': true,
      },
    });
  });

  testWidgets('the teacher sees the three parts and the boundaries of the class', (tester) async {
    size(tester, const Size(1200, 1600));
    Map<String, dynamic> row(String who, String main, Map<String, String> links, int score, Object? area) => {
      'id': 'r-$who',
      'participantId': who,
      'round': 0,
      'answer': {'lat': 42.1, 'lon': 41.6, 'main': main, 'links': links, 'area': area},
      'lat': 42.1,
      'lon': 41.6,
      'distanceM': null,
      'score': score,
      'createdAt': 1,
    };
    await tester.pumpWidget(
      MaterialApp(
        home: RiversSessionPage(
          load: () async => data,
          settings: Settings(),
          session: SessionInfo.fromJson({
            'id': 's1',
            'name': 'build',
            'game': 'rivers',
            'status': 'open',
            'createdAt': 0,
            'rev': 1,
            'archived': false,
            'settings': {
              'mode': 'build',
              'system': null,
              'level': 'easy',
              'area': true,
              'names': true,
              'show': true,
              'tasks': [
                {'rivers': ids, 'area': true},
              ],
            },
          }),
        ),
      ),
    );
    final state = tester.state(find.byType(RiversSessionPage)) as dynamic;
    await tester.pump();
    state.onRows([
      row('p-a', rioni.id, right, 85, [
        [42.6, 42.6],
        [42.6, 43.6],
        [41.9, 43.6],
      ]),
      row('p-b', qvirila.id, {dzirula.id: qvirila.id}, 17, null),
    ]);
    // ignore: invalid_use_of_protected_member
    state.setState(() {});
    await tester.pump();
    expect(find.text(s.f('rivers_build_mains', [1, 2])), findsOneWidget);
    Finder of(String key, String value) => find.descendant(of: find.byKey(Key(key)), matching: find.text(value));
    expect(of('rivers_build_links_all', '67'), findsOneWidget);
    expect(of('rivers_build_areas', '26'), findsOneWidget);
    expect(state.exportCsv(), allOf(contains('სისტემა: რიონი'), contains('ძირულა > ყვირილა')));
    final shapes = [for (final f in jsonDecode(state.exportGeoJson())['features'] as List) f['geometry']['type']];
    expect(shapes, unorderedEquals(['Polygon', 'Point']));
    await tester.tap(find.byKey(const Key('rivers_open')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('rivers_task_0')));
    await tester.pump();
    final lines = [for (final l in (state.mapLayers() as List<Widget>).whereType<PolylineLayer>()) ...l.polylines];
    expect(lines, hasLength(ids.length + 1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
