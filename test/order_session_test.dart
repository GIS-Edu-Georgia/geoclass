import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/api.dart';
import 'package:geoclass/duel/duel.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/models.dart';
import 'package:geoclass/nicknames.dart';
import 'package:geoclass/order/order.dart';
import 'package:geoclass/order/order_answer.dart';
import 'package:geoclass/order/order_screen_page.dart';
import 'package:geoclass/order/order_session_page.dart';
import 'package:geoclass/sessions/create_session_page.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/puzzle.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const s = S('ka');
  final world = parseDuelWorld(File('assets/world.json').readAsStringSync());
  final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());
  final worldPlaces = worldOrderPlaces(File('assets/world.json').readAsStringSync());
  final places = orderPlacesOf('ge_regions', world, units, worldPlaces);
  final qs = pickQuestions(places, 'ge_regions', 'we', 4, 2, Random(3));
  Future<DuelMap> loadMap() async => DuelMap.of('ge_regions', world, units);

  testWidgets('the teacher sees averages and totals, and the answer with the class and one student', (tester) async {
    final right0 = qs[0].rightOrder('we');
    final settingsJson = orderSettings('ge_regions', 'we', qs);
    Map<String, dynamic> row(String pid, int round, List<String> order, int score) => {
      'id': 'r-$pid-$round',
      'participantId': pid,
      'round': round,
      'answer': {'order': order},
      'score': score,
      'createdAt': 1,
    };
    final rows = [
      row('par-0000-aaaa', 0, right0, 100),
      row('par-0000-bbbb', 0, [right0[1], right0[0], ...right0.skip(2)], 83),
      row('par-0000-aaaa', 1, qs[1].rightOrder('we'), 100),
    ];
    Map<String, dynamic> session() => {
      'id': 's1',
      'name': 'Order',
      'game': 'order',
      'status': 'open',
      'rev': 1,
      'archived': false,
      'settings': settingsJson,
      'createdAt': 1,
      'now': DateTime.now().millisecondsSinceEpoch ~/ 1000,
    };
    final client = MockClient(
      (request) async => http.Response(
        jsonEncode({'changed': true, 'session': session(), 'responses': rows}),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    tester.view.physicalSize = const Size(1100, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'lang': 'ka'});
    final settings = Settings();
    await tester.runAsync(settings.load);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: OrderSessionPage(
            settings: settings,
            session: SessionInfo.fromJson(session()),
            loadPlaces: (_) async => places,
            loadMap: loadMap,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
    }, () => client);

    expect(find.text('${s.f('order_answered', [2])} · ${s.f('order_average', [92])}'), findsOneWidget);
    expect(find.text('${s.f('order_answered', [1])} · ${s.f('order_average', [100])}'), findsOneWidget);
    expect(find.byKey(const Key('order_total_0')), findsOneWidget);
    expect(find.byKey(const Key('order_total_1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('order_show_0')));
    await tester.pumpAndSettle();
    expect(find.byType(OrderAnswerView), findsOneWidget);
    // The class: the first two at 1.5 rounded to 2, so one right and one wrong; the rest right.
    expect(find.byKey(const Key('order_mark_right')), findsNWidgets(3));
    expect(find.byKey(const Key('order_mark_wrong')), findsNWidgets(1));

    expect(find.bySemanticsLabel('${s['order_student']}\n${s['order_class']}'), findsOneWidget);
    await tester.tap(find.byKey(const Key('order_who')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(' · 83').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('order_mark_wrong')), findsNWidgets(2));

    // A student answers while the answer is open: it shows without going back.
    rows.add(row('par-0000-cccc', 0, right0, 100));
    await http.runWithClient(() async {
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 100));
    }, () => client);
    expect(find.textContaining(nickname('par-0000-cccc', 'ka')), findsNothing);
    await tester.tap(find.byKey(const Key('order_who')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(nickname('par-0000-cccc', 'ka')).last);
    await tester.pumpAndSettle();
    expect(find.textContaining('${nickname('par-0000-cccc', 'ka')} · 100'), findsWidgets);
    expect(tester.widget<OrderAnswerView>(find.byType(OrderAnswerView)).who, nickname('par-0000-cccc', 'ka'));

    // Their answer goes (hidden): the class again; when it comes back, still the class.
    Future<void> poll() => http.runWithClient(() async {
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 100));
    }, () => client);
    final theirs = rows.removeLast();
    await poll();
    expect(tester.widget<OrderAnswerView>(find.byType(OrderAnswerView)).who, isNull);
    rows.add(theirs);
    await poll();
    expect(tester.widget<OrderAnswerView>(find.byType(OrderAnswerView)).who, isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the big screen: order, check, the answer, next, results, with no network', (tester) async {
    tester.view.physicalSize = const Size(1100, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: OrderScreenPage(s: s, lang: 'ka', map: 'ge_regions', direction: 'we', questions: qs, loadMap: loadMap),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(s['order_task_we']), findsOneWidget);
      await tester.tap(find.byKey(const Key('order_check')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('order_screen_score')), findsOneWidget);
      expect(find.byType(OrderAnswerView), findsOneWidget);
      await tester.tap(find.byKey(const Key('order_next')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('order_check')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('order_next')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('order_screen_summary')), findsOneWidget);
    }, () => MockClient((_) async => throw StateError('no network expected')));
  });

  testWidgets('picking the game asks how to play', (tester) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: CreateSessionPage(s: s, api: Api()),
      ),
    );
    await tester.pumpAndSettle();
    final tile = find.text(s['game_order']);
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('order_mode_phones')), findsOneWidget);
    expect(find.byKey(const Key('order_mode_screen')), findsOneWidget);
    // Which way works without internet.
    expect(
      find.descendant(of: find.byKey(const Key('order_mode_screen')), matching: find.text(s['mode_offline'])),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byKey(const Key('order_mode_phones')), matching: find.text(s['mode_online'])),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('order_mode_phones')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('order_mode_phones')), findsNothing);
  });
}
