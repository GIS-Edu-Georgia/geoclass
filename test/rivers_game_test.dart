import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/api.dart';
import 'package:geoclass/games/game.dart';
import 'package:geoclass/games/registry.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/models.dart';
import 'package:geoclass/queue.dart';
import 'package:geoclass/rivers/river_data.dart';
import 'package:geoclass/rivers/river_map_view.dart';
import 'package:geoclass/rivers/river_tasks.dart';
import 'package:geoclass/rivers/rivers_play.dart';
import 'package:geoclass/rivers/rivers_session_page.dart';
import 'package:geoclass/rivers/rivers_setup_page.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/state_border.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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
  final server = jsonDecode(File('assets/rivers/tasks.json').readAsStringSync()) as Map<String, dynamic>;
  River byName(String ka) => data.rivers.firstWhere((r) => r.ka == ka);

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

  Map<String, dynamic> session(List<Map<String, dynamic>> tasks, {bool show = true, bool names = true}) => {
    'mode': 'find',
    'system': null,
    'kinds': ['source', 'mouth', 'main'],
    'level': 'normal',
    'names': names,
    'show': show,
    'least': 25,
    'tasks': tasks,
  };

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

  Future<List<Map<String, dynamic>>> play(
    WidgetTester tester,
    Map<String, dynamic> settings,
    Map<String, dynamic> Function(Map<String, dynamic> body) reply, {
    String lang = 'ka',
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
        home: Scaffold(
          body: SafeArea(
            child: RiversPlay(
              load: () async => data,
              ctx: PlayContext(
                s: S(lang),
                lang: lang,
                token: 'tok',
                settings: settings,
                now: 0,
                resetAt: 0,
                api: api,
                onStopped: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    return sent;
  }

  Offset screen(WidgetTester tester, Offset cells) =>
      tester.getTopLeft(find.byKey(const Key('rivers_model'))) + view(tester).screenOf(cells)!;

  test('the server and the app know the same rivers and systems', () {
    expect([for (final x in server['systems'] as List) x['id']], [for (final r in riverSystems) r.id]);
    for (final r in riverSystems) {
      expect((data.byId(r.id)!.ka, data.byId(r.id)!.en), (r.ka, r.en));
    }
    for (final r in server['rivers'] as List) {
      expect(data.byId(r['id'] as String)?.ka, r['ka']);
    }
    expect(gameModule('rivers'), isNotNull);
  });

  testWidgets('a source: the mark, the points and the explanation', (tester) async {
    size(tester, const Size(1200, 800));
    final r = byName('სუფსა');
    final sent = await play(
      tester,
      session([
        {'kind': 'source', 'river': r.id},
        {'kind': 'mouth', 'river': r.id},
      ]),
      (b) => {'score': 62, 'm': 9300, 'touched': r.id},
    );
    await ready(tester);
    expect(find.text('მდინარე სუფსა: მონიშნე სათავე'), findsOneWidget);
    // Nothing on the map may say where it is.
    final map = tester.widget<RiverMapView>(find.byType(RiverMapView));
    expect((map.ends, map.divide, map.picked), (false, false, null));
    // But which river is meant may be read from afar.
    expect(map.named, r);
    expect(tester.widget<FilledButton>(find.byKey(const Key('rivers_answer'))).onPressed, isNull);

    final at = data.toMap(r.line.first);
    await tester.tapAt(screen(tester, r.line.first));
    await tester.pump();
    await tester.tap(find.byKey(const Key('rivers_answer')));
    await wait(tester, () => find.byKey(const Key('rivers_score')).evaluate().isNotEmpty);
    expect(sent.single['round'], 0);
    // Through the 3D model and back, within three kilometres: two or three pixels of this screen.
    expect(sent.single['lat'] as double, closeTo(at.latitude, 0.03));
    expect(sent.single['lon'] as double, closeTo(at.longitude, 0.04));
    expect(sent.single['answer'], {'lat': sent.single['lat'], 'lon': sent.single['lon']});
    expect(find.text('62 ქულა'), findsOneWidget);
    expect(find.text('სწორ ადგილამდე: 9.3 კმ'), findsOneWidget);
    expect(find.text(s['rivers_about_source']), findsOneWidget);
    expect(tester.widget<RiverMapView>(find.byType(RiverMapView)).marks.map((m) => m.right), [false, true]);

    await tester.tap(find.byKey(const Key('rivers_next')));
    await tester.pump();
    expect(find.text('მდინარე სუფსა: მონიშნე შესართავი'), findsOneWidget);
  });

  testWidgets('a river is meant by touching it, and a wrong one is explained', (tester) async {
    size(tester, const Size(1200, 800));
    final q = byName('ყვირილა'), rioni = byName('რიონი'), ts = byName('ცხენისწყალი');
    final sent = await play(
      tester,
      session([
        {'kind': 'main', 'river': q.id},
      ]),
      (b) => {
        'score': 0,
        'm': 21000,
        'right': [rioni.id],
        'touched': ts.id,
      },
    );
    await ready(tester);
    expect(tester.widget<RiverMapView>(find.byType(RiverMapView)).picked, q);
    final mid = ts.line[ts.line.length ~/ 2];
    await tester.tapAt(screen(tester, mid) + const Offset(3, 3));
    await tester.pump();
    final mark = tester.widget<RiverMapView>(find.byType(RiverMapView)).marks.single.at;
    final near = [
      for (final r in data.rivers)
        if (r.km >= 25)
          for (final p in r.line) (p - mark).distance,
    ].reduce((a, b) => a < b ? a : b);
    expect(near, lessThan(8));
    await tester.tap(find.byKey(const Key('rivers_answer')));
    await wait(tester, () => find.byKey(const Key('rivers_score')).evaluate().isNotEmpty);
    expect(sent, hasLength(1));
    expect(find.text('შენ მონიშნე: ცხენისწყალი. ის უერთდება მდინარეს: რიონი.'), findsOneWidget);
    expect(find.text('სწორი პასუხი: რიონი'), findsOneWidget);
    expect(tester.widget<RiverMapView>(find.byType(RiverMapView)).lit, [rioni]);

    await tester.tap(find.byKey(const Key('rivers_next')));
    await tester.pump();
    expect(find.text('საშუალო: 0 ქულა 100-დან'), findsOneWidget);
  });

  testWidgets('a test goes straight on and shows no points, also after a reload', (tester) async {
    size(tester, const Size(1200, 800));
    final r = byName('სუფსა');
    final tasks = session([
      {'kind': 'source', 'river': r.id},
      {'kind': 'divide'},
    ], show: false);
    await play(tester, tasks, (b) => {'stored': true});
    await ready(tester);
    await tester.tapAt(screen(tester, r.line.last));
    await tester.pump();
    await tester.tap(find.byKey(const Key('rivers_answer')));
    await wait(tester, () => find.text(s['rivers_ask_divide']).evaluate().isNotEmpty);
    expect(find.byKey(const Key('rivers_score')), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await play(tester, tasks, (b) => {'stored': true});
    await ready(tester);
    expect(find.text(s['rivers_ask_divide']), findsOneWidget);
    await tester.tapAt(screen(tester, r.line.last));
    await tester.pump();
    await tester.tap(find.byKey(const Key('rivers_answer')));
    await wait(tester, () => find.text(s['rivers_exam_done']).evaluate().isNotEmpty);
    expect(find.byKey(const Key('rivers_total')), findsNothing);
  });

  for (final lang in ['ka', 'en']) {
    testWidgets('fits a phone in $lang, with large text too', (tester) async {
      size(tester, const Size(360, 720));
      tester.platformDispatcher.textScaleFactorTestValue = lang == 'ka' ? 1.5 : 1;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final q = byName('ყვირილა');
      await play(
        tester,
        session([
          {'kind': 'main', 'river': q.id},
        ]),
        (b) => {
          'score': 0,
          'm': 21000,
          'right': [byName('რიონი').id],
          'touched': q.id,
        },
        lang: lang,
      );
      await ready(tester);
      await tester.tapAt(screen(tester, q.line[q.line.length ~/ 2]));
      await tester.pump();
      await tester.tap(find.byKey(const Key('rivers_answer')));
      await wait(tester, () => find.byKey(const Key('rivers_score')).evaluate().isNotEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('settings of a newer version are refused in words', (tester) async {
    await play(tester, {...session(const []), 'mode': 'later'}, (b) => {});
    await tester.pump();
    expect(find.text(s['session_unreadable']), findsOneWidget);
  });

  testWidgets('the setup gives what the server wants', (tester) async {
    size(tester, const Size(420, 2000));
    Map<String, dynamic>? made;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => made = await Navigator.of(
              context,
            ).push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => const RiversSetupPage(s: s))),
            child: const Text('go'),
          ),
        ),
      ),
    );
    Future<void> open() async {
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
    }

    await open();
    await tester.tap(find.byKey(const Key('rivers_create')));
    await tester.pumpAndSettle();
    expect(made!['rivers'], {
      'mode': 'find',
      'system': null,
      'kinds': ['source', 'mouth', 'tributary', 'main', 'divide'],
      'count': 10,
      'level': 'normal',
      'names': true,
      'show': true,
    });
    // One system: the divide is not on its map.
    await open();
    await tester.tap(find.text('რიონი'));
    await tester.tap(find.byKey(const Key('rivers_kind_source')));
    await tester.tap(find.byKey(const Key('rivers_count_5')));
    await tester.tap(find.byKey(const Key('rivers_with_names')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('rivers_create')));
    await tester.pumpAndSettle();
    final r = made!['rivers'] as Map;
    expect(r['system'], riverSystems[1].id);
    expect(r['kinds'], ['mouth', 'tributary', 'main']);
    expect((r['count'], r['names']), (5, false));
  });

  testWidgets('the teacher sees the points at once and the tasks when opened', (tester) async {
    size(tester, const Size(1300, 1400));
    final r = byName('სუფსა');
    await tester.pumpWidget(
      MaterialApp(
        home: RiversSessionPage(
          load: () async => data,
          settings: Settings(),
          session: SessionInfo.fromJson({
            'id': 's1',
            'name': 'x',
            'game': 'rivers',
            'status': 'open',
            'createdAt': 0,
            'rev': 1,
            'archived': false,
            'settings': session([
              {'kind': 'source', 'river': r.id},
              {'kind': 'mouth', 'river': r.id},
            ]),
          }),
        ),
      ),
    );
    await tester.pump();
    final state = tester.state(find.byType(RiversSessionPage)) as dynamic;
    row(String who, int round, int score) => {
      'participantId': who,
      'round': round,
      'score': score,
      'distanceM': 1200,
      'lat': 42.0,
      'lon': 42.0,
      'answer': <String, dynamic>{},
    };
    state.onRows([row('a', 0, 20), row('a', 1, 100), row('b', 0, 40)]);
    state.setState(() {});
    await tester.pump();
    expect(find.byKey(const Key('rivers_task_0')), findsNothing);
    // The hardest term first.
    expect(
      tester.getTopLeft(find.byKey(const Key('rivers_term_source'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('rivers_term_mouth'))).dy),
    );
    expect(find.descendant(of: find.byKey(const Key('rivers_total_0')), matching: find.text('60')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('rivers_total_1')), matching: find.text('20')), findsOneWidget);
    expect(find.text('სწორი: 1, არასწორი: 2'), findsOneWidget);

    await tester.tap(find.byKey(const Key('rivers_open')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('1. მდინარე სუფსა: მონიშნე სათავე'), findsOneWidget);
    expect(state.exportCsv(), contains('"მდინარე სუფსა: მონიშნე სათავე",20,1200'));
    await tester.tap(find.byKey(const Key('rivers_task_0')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(const SizedBox());
  });
}
