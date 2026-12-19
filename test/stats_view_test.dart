import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/stats_view.dart';

Map<String, dynamic> _stats(int? days) => {
  'days': days,
  'totals': {'sessions': 6, 'students': 120, 'answers': 340},
  'teachers': [
    {
      'id': 't1',
      'owner': false,
      'name': 'ნინო',
      'sessions': 3,
      'students': 60,
      'answers': 200,
      'last': 1797588000,
      'games': ['travel', 'order'],
    },
    {
      'id': '',
      'owner': true,
      'name': null,
      'sessions': 2,
      'students': 40,
      'answers': 100,
      'last': 1797500000,
      'games': ['duel'],
    },
    {
      'id': 't9',
      'owner': false,
      'name': null,
      'sessions': 1,
      'students': 20,
      'answers': 40,
      'last': 1790000000,
      'games': [],
    },
  ],
  'games': [
    {'game': 'travel', 'sessions': 4, 'students': 80, 'answers': 260, 'teachers': 2},
    {'game': 'order', 'sessions': 0, 'students': 0, 'answers': 0, 'teachers': 0},
  ],
  'weeks': [
    {'week': '2026-12-07', 'sessions': 2},
    {'week': '2026-12-14', 'sessions': 4},
  ],
};

void main() {
  const s = S('ka');

  testWidgets('totals, teachers (the owner and a deleted one too), games and the period', (tester) async {
    final asked = <int?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatsView(
            s: s,
            load: (days) async {
              asked.add(days);
              return _stats(days);
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(asked, [30]);
    expect(find.text('120'), findsOneWidget);
    expect(find.text('340'), findsOneWidget);
    expect(find.text('ნინო'), findsOneWidget);
    expect(find.text(s['stats_owner']), findsOneWidget);
    expect(find.text(s['stats_deleted_teacher']), findsOneWidget);
    expect(find.textContaining(s['game_travel']), findsWidgets);
    await tester.scrollUntilVisible(find.byKey(const Key('stats_game_order')), 200);
    expect(
      find.descendant(of: find.byKey(const Key('stats_game_order')), matching: find.text(s['game_order'])),
      findsOneWidget,
    );
    expect(find.byKey(const Key('stats_weeks')), findsOneWidget);
    await tester.scrollUntilVisible(find.text(s['stats_screen_note']), 200);
    expect(find.text(s['stats_screen_note']), findsOneWidget);

    await tester.scrollUntilVisible(find.byKey(const Key('stats_days_7')), -200);
    await tester.tap(find.byKey(const Key('stats_days_7')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('stats_days_all')));
    await tester.pumpAndSettle();
    expect(asked, [30, 7, null]);
  });

  testWidgets('says so when nothing was played in the period', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatsView(
            s: s,
            load: (days) async => {
              'days': days,
              'totals': {'sessions': 0, 'students': 0, 'answers': 0},
              'teachers': <Map<String, dynamic>>[],
              'games': <Map<String, dynamic>>[],
              'weeks': <Map<String, dynamic>>[],
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(s['stats_none']), findsOneWidget);
  });

  testWidgets('a late failure of an earlier period does not replace the current one', (tester) async {
    final pending = <int?, Completer<Map<String, dynamic>>>{};
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatsView(s: s, load: (days) => (pending[days] = Completer<Map<String, dynamic>>()).future),
        ),
      ),
    );
    pending[30]!.complete(_stats(30));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('stats_days_7')));
    await tester.pump();
    // The old numbers go while the new period loads.
    expect(find.text('120'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byKey(const Key('stats_days_all')));
    await tester.pump();
    pending[null]!.complete({
      ..._stats(null),
      'teachers': [
        {..._stats(null)['teachers'][0] as Map<String, dynamic>, 'last': 1797588000.0},
      ],
    });
    await tester.pumpAndSettle();
    pending[7]!.completeError(Exception('late'));
    await tester.pumpAndSettle();
    expect(find.text('120'), findsOneWidget);
    expect(find.text('ნინო'), findsOneWidget);
  });
}
