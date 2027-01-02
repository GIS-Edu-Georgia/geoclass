import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/api.dart';
import 'package:geoclass/games/game.dart';
import 'package:geoclass/geo_map.dart' show MapZoom;
import 'package:geoclass/l10n.dart';
import 'package:geoclass/models.dart';
import 'package:geoclass/nicknames.dart';
import 'package:geoclass/queue.dart';
import 'package:geoclass/rivers/build_play.dart';
import 'package:geoclass/rivers/drop.dart';
import 'package:geoclass/rivers/drop_play.dart';
import 'package:geoclass/rivers/river_data.dart';
import 'package:geoclass/rivers/river_map_view.dart';
import 'package:geoclass/rivers/river_round.dart';
import 'package:geoclass/rivers/rivers_play.dart';
import 'package:geoclass/rivers/rivers_session_page.dart';
import 'package:geoclass/rivers/rivers_setup_page.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/state_border.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stage 6 of the river game: hints, the student's own time, and one student's answers for the teacher.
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
  River river(String ka) => data.rivers.where((r) => r.ka == ka).reduce((a, b) => b.km > a.km ? b : a);
  final supsa = river('სუფსა'), rioni = river('რიონი'), qvirila = river('ყვირილა'), dzirula = river('ძირულა');
  int now() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadStateBorder);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SubmissionQueue.forgetRunning();
  });

  /// As the page left it: [since] the task on the screen came, [sent] before it.
  void saved({required int ago, List<Map<String, dynamic>> sent = const []}) => SharedPreferences.setMockInitialValues({
    'progress_tok': jsonEncode({
      'resetAt': 0,
      'sent': sent,
      'replies': {
        for (var i = 0; i < sent.length; i++) '$i': {'score': 80, 'm': 10},
      },
      'at': sent.length,
      'since': now() - ago,
    }),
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

  Future<List<Map<String, dynamic>>> play(
    WidgetTester tester,
    Map<String, dynamic> settings, {
    Map<String, dynamic> reply = const {'score': 80, 'm': 10},
    double text = 1,
  }) async {
    final sent = <Map<String, dynamic>>[];
    final ctx = PlayContext(
      s: s,
      lang: 'ka',
      token: 'tok',
      settings: {'system': null, 'level': 'easy', 'names': true, 'show': true, 'least': 25, ...settings},
      now: 0,
      resetAt: 0,
      api: Api(
        client: MockClient((r) async {
          sent.add(jsonDecode(r.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode({'ok': true, 'duplicate': false, ...reply}),
            201,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      ),
      onStopped: (_) {},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
            child: Scaffold(
              body: SafeArea(
                child: switch (settings['mode']) {
                  'drop' => DropPlay(ctx: ctx, load: () async => data, loadPlaces: () async => places),
                  'build' => BuildPlay(ctx: ctx, load: () async => data),
                  _ => RiversPlay(ctx: ctx, load: () async => data),
                },
              ),
            ),
          ),
        ),
      ),
    );
    return sent;
  }

  Map<String, dynamic> finding(List<(String, River?)> tasks, {bool hints = false, int? minutes, bool show = true}) => {
    'mode': 'find',
    'show': show,
    if (hints) 'hints': true,
    'minutes': ?minutes,
    'tasks': [
      for (final (kind, r) in tasks) {'kind': kind, 'river': ?r?.id},
    ],
  };
  Map<String, dynamic> answerOf(Map<String, dynamic> body) => body['answer'] as Map<String, dynamic>;
  String hintText(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('rivers_hint_text'))).data!;
  Future<void> touch(WidgetTester tester, Offset at) async {
    view(tester).onTouch!((at: at, river: null, onRiver: null));
    await tester.pump();
  }

  group('hints', () {
    testWidgets('without them there is no button and nothing is sent of them', (tester) async {
      size(tester, const Size(1200, 800));
      final sent = await play(tester, finding([('source', supsa)]));
      await ready(tester);
      expect(find.byKey(const Key('rivers_hint')), findsNothing);
      expect(find.byKey(const Key('rivers_clock')), findsNothing);
      await touch(tester, supsa.line.first);
      await press(tester, const Key('rivers_answer'));
      await wait(tester, () => find.byKey(const Key('rivers_score')).evaluate().isNotEmpty);
      expect(answerOf(sent.single).keys, ['lat', 'lon']);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a hint shows the river, counts for its own task only, and is there again after a reload', (
      tester,
    ) async {
      size(tester, const Size(1200, 800));
      final settings = finding([('source', supsa), ('divide', null)], hints: true);
      final sent = await play(tester, settings);
      await ready(tester);
      expect(view(tester).picked, isNull);
      await press(tester, const Key('rivers_hint'));
      expect(view(tester).picked, supsa);
      expect(hintText(tester), s.f('rivers_hint_river', ['სუფსა']));
      await tester.pumpWidget(const SizedBox());
      await play(tester, settings);
      await ready(tester);
      expect(view(tester).picked, supsa, reason: 'used already');
      await tester.pumpWidget(const SizedBox());
      SharedPreferences.setMockInitialValues({});
      final again = await play(tester, settings);
      await ready(tester);
      await press(tester, const Key('rivers_hint'));
      await touch(tester, supsa.line.first);
      await press(tester, const Key('rivers_answer'));
      await wait(tester, () => find.byKey(const Key('rivers_score')).evaluate().isNotEmpty);
      await press(tester, const Key('rivers_next'));
      expect(find.byKey(const Key('rivers_hint_text')), findsNothing);
      await touch(tester, data.divide.first.first);
      await press(tester, const Key('rivers_answer'));
      await wait(tester, () => again.length == 2);
      expect([for (final b in again) answerOf(b)['hint']], [true, null]);
      expect(sent, isEmpty);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('each kind has its own, and none names the answer', (tester) async {
      size(tester, const Size(1200, 800));
      for (final (kind, r, answer) in [
        ('mouth', supsa, null),
        ('tributary', rioni, 'ცხენისწყალი'),
        ('main', qvirila, 'რიონი'),
        ('divide', null, null),
      ]) {
        SharedPreferences.setMockInitialValues({});
        await play(tester, finding([(kind, r)], hints: true));
        await ready(tester);
        await press(tester, const Key('rivers_hint'));
        final text = hintText(tester);
        expect(text, isNot(contains('{')), reason: kind);
        if (answer != null) expect(text, allOf(contains('„${answer[0]}“'), isNot(contains(answer))));
        if (kind == 'divide') expect(view(tester).joinedUp, hasLength(2));
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a drop: the first river, and only once the drop is put', (tester) async {
      size(tester, const Size(1200, 800));
      final first = places.way(data, 42.0, 43.25, least: 25)!.first;
      await play(tester, {
        'mode': 'drop',
        'by': 'student',
        'hints': true,
        'tasks': [<String, dynamic>{}],
      });
      await ready(tester);
      expect(find.byKey(const Key('rivers_hint')), findsNothing);
      await touch(tester, data.toCells(43.25, 42.0));
      await press(tester, const Key('rivers_drop_here'));
      await press(tester, const Key('rivers_hint'));
      expect(hintText(tester), s.f('rivers_hint_drop', [first.ka]));
      expect(view(tester).joinedUp, [first]);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a system on a phone with large letters: one right link', (tester) async {
      size(tester, const Size(360, 640));
      await play(tester, {
        'mode': 'build',
        'area': true,
        'hints': true,
        'minutes': 5,
        'tasks': [
          {
            'rivers': [dzirula.id, rioni.id, qvirila.id],
            'area': true,
          },
        ],
      }, text: 2);
      await ready(tester);
      await press(tester, const Key('rivers_hint'));
      expect(hintText(tester), s.f('rivers_build_link', ['ყვირილა', 'რიონი']));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('the student sees the nickname in each mode, and at the end, also of a test', (tester) async {
    size(tester, const Size(375, 812));
    String shown() => tester.widget<Text>(find.byKey(const Key('rivers_nick'))).data!;
    for (final settings in [
      finding([('source', supsa)], show: false),
      {
        'mode': 'drop',
        'by': 'student',
        'tasks': [<String, dynamic>{}],
      },
      {
        'mode': 'build',
        'area': false,
        'tasks': [
          {
            'rivers': [dzirula.id, rioni.id, qvirila.id],
            'area': false,
          },
        ],
      },
    ]) {
      final sent = await play(tester, settings);
      await ready(tester);
      final name = nickname(await tester.runAsync(() => participantId('tok')) as String, 'ka');
      expect(shown(), 'შენი სახელი თამაშში: $name');
      if (settings['mode'] == 'find') {
        await touch(tester, supsa.line.first);
        await press(tester, const Key('rivers_answer'));
        await wait(tester, () => sent.isNotEmpty && find.text(s['rivers_exam_done']).evaluate().isNotEmpty);
        expect(nickname(sent.single['participantId'] as String, 'ka'), name);
        expect(shown(), 'შენი სახელი თამაშში: $name');
        SharedPreferences.setMockInitialValues({});
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  group('time', () {
    testWidgets('the answer says how long it took; reading what was right takes none', (tester) async {
      size(tester, const Size(1200, 800));
      saved(ago: 40);
      final sent = await play(tester, finding([('source', supsa), ('mouth', supsa)], minutes: 5));
      await ready(tester);
      expect(find.byKey(const Key('rivers_clock')), findsOneWidget);
      await touch(tester, supsa.line.first);
      await press(tester, const Key('rivers_answer'));
      await wait(tester, () => find.byKey(const Key('rivers_score')).evaluate().isNotEmpty);
      expect(answerOf(sent.single)['seconds'], inInclusiveRange(40, 60));
      final p = jsonDecode((await SharedPreferences.getInstance()).getString('progress_tok')!) as Map;
      expect(p.containsKey('since'), isFalse, reason: 'it stands still');
      await press(tester, const Key('rivers_next'));
      await tester.pump();
      final q = jsonDecode((await SharedPreferences.getInstance()).getString('progress_tok')!) as Map;
      expect(q['since'], closeTo(now(), 5));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('at the end the mark goes by itself and the other tasks earn nothing', (tester) async {
      size(tester, const Size(1200, 800));
      // Five minutes, 200 seconds of them in the answer before.
      saved(
        ago: 50,
        sent: [
          {'lat': 42.0, 'lon': 42.0, 'seconds': 200},
        ],
      );
      final sent = await play(
        tester,
        finding([('source', supsa), ('mouth', supsa), ('source', rioni), ('mouth', rioni)], minutes: 5),
      );
      await ready(tester);
      await touch(tester, supsa.line.last);
      await tester.pump(const Duration(seconds: 2));
      expect(sent, isEmpty);
      riverClock = () => DateTime.now().add(const Duration(seconds: 51));
      addTearDown(() => riverClock = DateTime.now);
      await tester.pump(const Duration(seconds: 1));
      await wait(tester, () => sent.isNotEmpty);
      expect(sent.single['round'], 1);
      expect(answerOf(sent.single)['seconds'], 100, reason: 'no more than there was');
      await wait(tester, () => find.byKey(const Key('rivers_score')).evaluate().isNotEmpty);
      expect(find.text(s['mountains_time_over']), findsOneWidget);
      // What was right can still be read; then comes the end, not a new task.
      await press(tester, const Key('rivers_next'));
      expect(find.textContaining(s.f('rivers_over', [2, 4])), findsOneWidget);
      expect(find.text(s.f('rivers_total', [40])), findsOneWidget);
      expect(find.text(s.f('rivers_good_n', [2, 2])), findsOneWidget);
      expect(find.text(s['rivers_waiting']), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('over while the page was closed: nothing is sent, and it stays over', (tester) async {
      size(tester, const Size(360, 640));
      saved(ago: 4000);
      for (var i = 0; i < 2; i++) {
        final sent = await play(tester, finding([('source', supsa)], minutes: 5, show: false));
        await wait(tester, () => find.byKey(const Key('rivers_time_over')).evaluate().isNotEmpty);
        expect(find.textContaining(s.f('rivers_over', [0, 1])), findsOneWidget);
        expect(sent, isEmpty);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('after the answer', () {
    Future<void> answer(WidgetTester tester, Offset at) async {
      await touch(tester, at);
      await press(tester, const Key('rivers_answer'));
      await wait(tester, () => find.byKey(const Key('rivers_score')).evaluate().isNotEmpty);
    }

    for (final (phone, text) in [(false, 1.0), (true, 2.0)]) {
      testWidgets('a right one brings the card of the river (large letters: $phone)', (tester) async {
        size(tester, phone ? const Size(360, 640) : const Size(1200, 800));
        await play(tester, finding([('source', supsa)]), text: text);
        await ready(tester);
        await answer(tester, supsa.line.first);
        expect(
          find.descendant(
            of: find.byKey(const Key('rivers_about')),
            matching: find.text(s.f('rivers_length', [supsa.km.round()])),
          ),
          findsOneWidget,
        );
        await press(tester, const Key('rivers_next'));
        // Nothing went wrong, so there is no map of mistakes, and one term is no list.
        expect(find.byKey(const Key('rivers_mistake_map')), findsNothing);
        expect(find.byKey(const Key('rivers_my_terms')), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('a wrong one has no card, and its place is on the map at the end', (tester) async {
      size(tester, const Size(1200, 1400));
      await play(tester, finding([('source', supsa), ('divide', null)]), reply: {'score': 10, 'm': 90000});
      await ready(tester);
      await answer(tester, supsa.line.last);
      expect(find.byKey(const Key('rivers_about')), findsNothing);
      await press(tester, const Key('rivers_next'));
      await answer(tester, rioni.line.first);
      await press(tester, const Key('rivers_next'));
      final map = tester.widget<RiverMapView>(find.byKey(const Key('rivers_mistake_map')));
      expect([for (final m in map.marks) m.right], [false, true, false]);
      expect(map.marks[1].at, supsa.line.first);
      expect(find.byType(MapZoom), findsNothing, reason: 'it cannot be moved');
      expect((map.marks[0].at - supsa.line.last).distance, lessThan(0.5));
      expect(
        tester.widget<Text>(find.byKey(const Key('rivers_my_terms'))).data,
        allOf(contains('${s['rivers_kind_source']}: 10'), contains('${s['rivers_kind_divide']}: 10')),
      );
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a system: the crosses are at the mouths wrongly joined', (tester) async {
      size(tester, const Size(1200, 1400));
      SharedPreferences.setMockInitialValues({
        'progress_tok': jsonEncode({
          'resetAt': 0,
          'sent': [
            {
              'lat': 42.0,
              'lon': 42.0,
              'main': rioni.id,
              'links': {qvirila.id: rioni.id, dzirula.id: rioni.id},
            },
          ],
          'replies': {
            '0': {
              'score': 40,
              'links': {qvirila.id: rioni.id, dzirula.id: qvirila.id},
            },
          },
          'at': 1,
        }),
      });
      await play(tester, {
        'mode': 'build',
        'area': false,
        'tasks': [
          {
            'rivers': [dzirula.id, rioni.id, qvirila.id],
            'area': false,
          },
        ],
      });
      await wait(tester, () => find.byKey(const Key('rivers_mistake_map')).evaluate().isNotEmpty);
      final map = tester.widget<RiverMapView>(find.byKey(const Key('rivers_mistake_map')));
      expect(map.marks, [(at: dzirula.line.last, right: false)]);
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('the setup page: off at first, in every mode', (tester) async {
    size(tester, const Size(420, 2600));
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
    for (final mode in ['find', 'drop', 'build']) {
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('rivers_mode_$mode')));
      await tester.tap(find.byKey(const Key('rivers_hints')));
      await tester.tap(find.byKey(const Key('rivers_time_15')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rivers_create')));
      await tester.pumpAndSettle();
      expect(
        made!['rivers'],
        allOf(containsPair('hints', true), containsPair('minutes', 15), containsPair('mode', mode)),
      );
    }
  });

  testWidgets('the teacher sees hints, times and one student alone', (tester) async {
    size(tester, const Size(1300, 1400));
    Future<dynamic> page(Map<String, dynamic> settings) async {
      await tester.pumpWidget(const SizedBox());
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
              'settings': {'system': null, 'level': 'easy', 'names': true, ...settings},
            }),
          ),
        ),
      );
      await tester.pump();
      final state = tester.state(find.byType(RiversSessionPage)) as dynamic;
      row(String who, int round, int score, Map<String, dynamic> more) => {
        'participantId': who,
        'round': round,
        'score': score,
        'distanceM': 5,
        'lat': 42.0 + round,
        'lon': 42.0,
        'answer': {'lat': 42.0 + round, 'lon': 42.0, ...more},
      };
      state.onRows([
        row('p-a', 0, 90, {'hint': true, 'seconds': 30}),
        row('p-a', 1, 80, {'seconds': 45}),
        row('p-b', 0, 10, {'seconds': 15}),
      ]);
      // ignore: invalid_use_of_protected_member
      state.setState(() {});
      await tester.pump();
      return state;
    }

    final tasks = [('source', supsa), ('mouth', supsa)];
    final state = await page(finding(tasks, hints: true, minutes: 5));
    expect(find.text(s.f('rivers_hints_used', [1, 3])), findsOneWidget);
    expect(find.text(s.f('rivers_time_average', ['0:30'])), findsOneWidget);
    expect(
      find.text(
        [
          s.f('rivers_task_n', [2, 2]),
          s.f('rivers_time_used', ['1:15']),
          s.f('mountains_hints_n', [1]),
        ].join(' · '),
      ),
      findsOneWidget,
    );
    final csv = state.exportCsv() as String;
    expect(csv.split('\r\n').first, endsWith(',hint,seconds'));
    expect(csv.split('\r\n')[1], endsWith(',true,30'));
    expect(jsonDecode(state.exportGeoJson())['features'][0]['properties'], containsPair('seconds', 30));

    int marks() => (state.mapLayers() as List<Widget>).whereType<CircleLayer>().single.circles.length;
    await tester.tap(find.byKey(const Key('rivers_open')));
    await tester.pump();
    expect(marks(), 3);
    await tester.tap(find.byKey(const Key('rivers_total_1')));
    await tester.pump();
    expect(marks(), 1);
    await tester.tap(find.byKey(const Key('rivers_total_1')));
    await tester.pump();
    expect(marks(), 3);

    final plain = await page(finding(tasks));
    expect(find.byKey(const Key('rivers_hints_used')), findsNothing);
    expect(find.byKey(const Key('rivers_time_average')), findsNothing);
    expect(plain.exportCsv().split('\r\n').first, endsWith('lat,lon'));
    await tester.pumpWidget(const SizedBox());
  });
}
