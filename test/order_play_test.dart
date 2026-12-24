import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/api.dart';
import 'package:geoclass/duel/duel.dart';
import 'package:geoclass/games/game.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/order/order.dart';
import 'package:geoclass/order/order_answer.dart';
import 'package:geoclass/order/order_play.dart';
import 'package:geoclass/puzzle.dart';
import 'package:geoclass/queue.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const s = S('ka');
  final world = parseDuelWorld(File('assets/world.json').readAsStringSync());
  final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());
  final worldPlaces = worldOrderPlaces(File('assets/world.json').readAsStringSync());

  Map<String, dynamic> item(String id) => {'id': id, 'ka': 'ka-$id', 'en': 'en-$id'};

  testWidgets('drags, sends the order, and sees only the score', (tester) async {
    SharedPreferences.setMockInitialValues({});
    SubmissionQueue.forgetRunning();
    await tester.binding.setSurfaceSize(const Size(600, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final sent = <Map<String, dynamic>>[];
    final api = Api(
      client: MockClient((req) async {
        sent.add(jsonDecode(req.body) as Map<String, dynamic>);
        return http.Response(jsonEncode({'ok': true, 'duplicate': false, 'score': 83}), 201);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrderPlay(
            ctx: PlayContext(
              s: s,
              lang: 'ka',
              token: 'token-order',
              settings: {
                'map': 'world',
                'direction': 'ns',
                'questions': [
                  {
                    'items': [item('a'), item('b'), item('c'), item('d')],
                  },
                  {
                    'items': [item('e'), item('f'), item('g'), item('h')],
                  },
                ],
              },
              now: 0,
              resetAt: 0,
              api: api,
              onStopped: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(s['order_task_ns']), findsOneWidget);
    expect(find.text(s['order_top_ns']), findsOneWidget);

    // The first name to the end.
    final first = tester.getCenter(find.text('ka-a'));
    final gesture = await tester.startGesture(first);
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveBy(const Offset(0, 400));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('order_send')));
    await tester.pumpAndSettle();
    expect(sent, hasLength(1));
    expect(sent.single['round'], 0);
    expect((sent.single['answer'] as Map)['order'], ['b', 'c', 'd', 'a']);
    expect(find.text(s.f('order_score', [83])), findsOneWidget);
    // Nothing of the right order on the phone.
    expect(find.textContaining(s.f('order_right_pos', ['']).trim()), findsNothing);
    expect(find.byType(OrderAnswerView), findsNothing);

    await tester.tap(find.byKey(const Key('order_next')));
    await tester.pumpAndSettle();
    expect(find.text('ka-e'), findsOneWidget);
  });

  testWidgets('after the teacher clears the answers, whoever joins again starts anew', (tester) async {
    SharedPreferences.setMockInitialValues({});
    SubmissionQueue.forgetRunning();
    await tester.binding.setSurfaceSize(const Size(600, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = Api(
      client: MockClient((_) async => http.Response(jsonEncode({'ok': true, 'duplicate': false, 'score': 83}), 201)),
    );
    Future<void> join(int resetAt) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OrderPlay(
              ctx: PlayContext(
                s: s,
                lang: 'ka',
                token: 'token-reset',
                settings: {
                  'map': 'world',
                  'direction': 'ns',
                  'questions': [
                    {
                      'items': [item('a'), item('b'), item('c'), item('d')],
                    },
                  ],
                },
                now: 0,
                resetAt: resetAt,
                api: api,
                onStopped: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await join(0);
    await tester.tap(find.byKey(const Key('order_send')));
    await tester.pumpAndSettle();
    await join(0);
    expect(find.byKey(const Key('order_done')), findsOneWidget);
    await join(5);
    expect(find.byKey(const Key('order_done')), findsNothing);
    expect(find.byKey(const Key('order_send')), findsOneWidget);
  });

  testWidgets('no total while an answer still waits for the connection', (tester) async {
    SharedPreferences.setMockInitialValues({});
    SubmissionQueue.forgetRunning();
    await tester.binding.setSurfaceSize(const Size(600, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var online = false;
    final api = Api(
      client: MockClient((req) async {
        if (!online) throw http.ClientException('offline');
        return http.Response(jsonEncode({'ok': true, 'duplicate': false, 'score': 83}), 201);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrderPlay(
            ctx: PlayContext(
              s: s,
              lang: 'ka',
              token: 'token-wait',
              settings: {
                'map': 'world',
                'direction': 'ns',
                'questions': [
                  {
                    'items': [item('a'), item('b'), item('c'), item('d')],
                  },
                ],
              },
              now: 0,
              resetAt: 0,
              api: api,
              onStopped: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('order_send')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('order_next')));
    await tester.pumpAndSettle();
    // A zero here would read as the score.
    expect(find.text(s['order_done_waiting']), findsOneWidget);
    expect(find.text(s.f('order_done', [0])), findsNothing);
    expect(find.text(s['emergency_queued']), findsOneWidget);

    online = true;
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    expect(find.text(s.f('order_done', [83])), findsOneWidget);
    expect(find.text(s['emergency_queued']), findsNothing);
  });

  test('names on the answer map keep off the numbers and each other', () {
    // Four regions as they lie on a phone, 396 × 338.
    const points = [Offset(212, 128), Offset(153, 164), Offset(285, 184), Offset(102, 206)];
    const sizes = [Size(134, 16), Size(106, 16), Size(54, 16), Size(124, 16)];
    const area = Size(396, 338);
    final labels = placeLabels(points, sizes, area);
    for (final (i, l) in labels.indexed) {
      expect(l.size, sizes[i]);
      expect((Offset.zero & area).intersect(l), l, reason: 'name $i runs off the map');
      for (final p in points) {
        expect(l.overlaps(badgeRect(p)), isFalse, reason: 'name $i covers a number');
      }
      for (final other in labels.skip(i + 1)) {
        expect(l.overlaps(other), isFalse, reason: 'name $i covers another');
      }
    }
    // With room all round, a name stays under its place.
    expect(placeLabels(const [Offset(200, 150)], const [Size(60, 16)], area).single.center, const Offset(200, 164));
  });

  testWidgets('an answer the server refuses opens the question again instead of waiting forever', (tester) async {
    SharedPreferences.setMockInitialValues({});
    SubmissionQueue.forgetRunning();
    await tester.binding.setSurfaceSize(const Size(600, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var refuse = true;
    final api = Api(
      client: MockClient(
        (req) async => refuse
            ? http.Response(jsonEncode({'error': 'bad_answer'}), 400)
            : http.Response(jsonEncode({'ok': true, 'duplicate': false, 'score': 100}), 201),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrderPlay(
            ctx: PlayContext(
              s: s,
              lang: 'ka',
              token: 'token-order-refused',
              settings: {
                'map': 'world',
                'direction': 'ns',
                'questions': [
                  {
                    'items': [item('a'), item('b'), item('c'), item('d')],
                  },
                ],
              },
              now: 0,
              resetAt: 0,
              api: api,
              onStopped: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('order_send')));
    await tester.pumpAndSettle();
    expect(find.text(s['bad_answer']), findsOneWidget);
    expect(find.text(s['emergency_queued']), findsNothing);
    // The same question can be sent again.
    refuse = false;
    await tester.tap(find.byKey(const Key('order_send')));
    await tester.pumpAndSettle();
    expect(find.text(s.f('order_score', [100])), findsOneWidget);
  });

  group('answer view', () {
    final places = orderPlacesOf('world', world, units, worldPlaces);
    final q = pickQuestions(places, 'world', 'ns', 4, 1, Random(1)).single;
    final right = q.rightOrder('ns');

    Future<void> show(WidgetTester tester, double width, {Map<String, int>? marks}) async {
      await tester.binding.setSurfaceSize(Size(width, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: OrderAnswerView(
                s: s,
                lang: 'ka',
                map: 'world',
                direction: 'ns',
                items: q.items,
                marks: marks,
                loadMap: () async => DuelMap.of('world', world, units),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('side by side when wide, stacked when narrow', (tester) async {
      await show(tester, 1000);
      expect(find.byKey(const Key('order_answer_wide')), findsOneWidget);
      expect(find.byKey(const Key('order_answer_map')), findsOneWidget);
      await show(tester, 400);
      expect(find.byKey(const Key('order_answer_narrow')), findsOneWidget);
    });

    testWidgets('the class marks: right and wrong', (tester) async {
      // The first two swapped, the rest right.
      final marks = positionsOf([right[1], right[0], ...right.skip(2)]);
      await show(tester, 1000, marks: marks);
      expect(find.byKey(const Key('order_mark_right')), findsNWidgets(2));
      expect(find.byKey(const Key('order_mark_wrong')), findsNWidgets(2));
    });
  });
}
