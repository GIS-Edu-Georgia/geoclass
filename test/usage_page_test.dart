import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/usage_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _limits = {
  'workerRequests': 100000,
  'd1RowsRead': 5000000,
  'd1RowsWritten': 100000,
  'doRequests': 100000,
  'dbBytes': 500000000,
  'r2Bytes': 10000000000,
};

Map<String, dynamic> _data({String analytics = 'ok', int requests = 2340}) => {
  'generatedAt': 1797588000,
  'resetsAt': 1797638400,
  'limits': _limits,
  'analytics': analytics,
  'problems': analytics == 'partial'
      ? [
          {'dataset': 'd1', 'message': 'x'},
        ]
      : [],
  'today': analytics == 'not_set'
      ? {'date': '2026-12-18'}
      : {
          'date': '2026-12-18',
          'workerRequests': requests,
          'workerErrors': 3,
          'd1RowsRead': 3179,
          'd1RowsWritten': 52,
          'doRequests': 40,
        },
  'days': analytics == 'not_set'
      ? []
      : [
          for (var i = 1; i <= 30; i++) {'date': '2026-12-${'$i'.padLeft(2, '0')}', 'workerRequests': i * 100},
        ],
  'classes': {'sessions': 4, 'students': 87, 'answers': 412},
  'storage': {'dbBytes': 348160, 'r2Bytes': 29400000, 'r2Objects': 182},
  'cached': false,
};

/// The resources list: the tabs beside it scroll too, sideways.
final _resources = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;

Future<Settings> _settings(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({'lang': 'ka'});
  final settings = Settings();
  await tester.runAsync(settings.load);
  return settings;
}

void main() {
  test('numbers and sizes read the way the page shows them', () {
    expect(groupDigits(2340), '2 340');
    expect(groupDigits(5000000), '5 000 000');
    expect(groupDigits(52), '52');
    expect(sizeOf(348160), '348 KB');
    expect(sizeOf(29400000), '29.4 MB');
    expect(sizeOf(10000000000), '10 GB');
    expect(const UsageMeter('x', 50000, 100000).share, 0.5);
    expect(const UsageMeter('x', null, 100000).share, isNull);
    expect(const UsageMeter('x', 300000, 100000).share, 1);
  });

  testWidgets('shows today against the limits, storage, the chart and classes', (tester) async {
    final settings = await _settings(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: UsagePage(settings: settings, load: (_) async => _data()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('ყველაფერი რიგზეა'), findsOneWidget);
    expect(find.text('2 340 / 100 000 · 2%'), findsOneWidget);
    expect(find.text('3 179 / 5 000 000 · <1%'), findsOneWidget);
    expect(find.text('სერვერის შეცდომები დღეს: 3'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('412'), 200, scrollable: _resources);
    expect(find.text('348 KB / 500 MB · <1%'), findsOneWidget);
    expect(find.text('მაქს. 3 000 დღეში'), findsOneWidget);
    expect(find.text('87'), findsOneWidget);
  });

  testWidgets('fits a phone with text twice as large', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final settings = await _settings(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: UsagePage(settings: settings, load: (_) async => _data()),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('2 340 / 100 000 · 2%'), findsOneWidget);
  });

  testWidgets('says when the analytics token is missing, and still shows the rest', (tester) async {
    final settings = await _settings(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: UsagePage(
          settings: settings,
          load: (_) async => _data(analytics: 'not_set'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('ანალიტიკის გასაღები ჯერ არ არის'), findsOneWidget);
    expect(find.text('— / 100 000'), findsNWidgets(3));
    await tester.scrollUntilVisible(find.text('348 KB / 500 MB · <1%'), 200, scrollable: _resources);
    expect(find.text('348 KB / 500 MB · <1%'), findsOneWidget);
  });

  testWidgets('turns amber past half a limit and red past 80%, and refreshes fresh', (tester) async {
    final settings = await _settings(tester);
    var requests = 60000;
    final asked = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: UsagePage(
          settings: settings,
          load: (fresh) async {
            asked.add(fresh);
            return _data(requests: requests);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('ლიმიტის ნახევარს გადასცდა'), findsOneWidget);
    requests = 85000;
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();
    expect(find.text('ლიმიტთან ახლოსაა'), findsOneWidget);
    expect(asked, [false, true]);
  });

  testWidgets('names the counters it could not read', (tester) async {
    final settings = await _settings(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: UsagePage(
          settings: settings,
          load: (_) async => _data(analytics: 'partial'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('ზოგი მთვლელი ვერ წავიკითხე: d1'), findsOneWidget);
  });

  testWidgets('a second tab holds the statistics', (tester) async {
    final settings = await _settings(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: UsagePage(
          settings: settings,
          load: (_) async => _data(),
          loadStats: (days) async => {
            'days': days,
            'totals': {'sessions': 0, 'students': 0, 'answers': 0},
            'teachers': <Map<String, dynamic>>[],
            'games': <Map<String, dynamic>>[],
            'weeks': <Map<String, dynamic>>[],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('usage_tab_stats')));
    await tester.pumpAndSettle();
    expect(find.text(settings.s['stats_none']), findsOneWidget);
  });

  testWidgets('refresh on the statistics tab reloads the statistics, not the resources', (tester) async {
    final settings = await _settings(tester);
    var resources = 0, stats = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: UsagePage(
          settings: settings,
          load: (_) async {
            resources++;
            return _data();
          },
          loadStats: (days) async {
            stats++;
            return {
              'days': days,
              'totals': {'sessions': 0, 'students': 0, 'answers': 0},
              'teachers': <Map<String, dynamic>>[],
              'games': <Map<String, dynamic>>[],
              'weeks': <Map<String, dynamic>>[],
            };
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('usage_tab_stats')));
    await tester.pumpAndSettle();
    expect((resources, stats), (1, 1));
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();
    expect((resources, stats), (1, 2));
    // Back on the first tab it refreshes the resources, and the statistics stay as they were.
    await tester.tap(find.byKey(const Key('usage_tab_resources')));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();
    expect((resources, stats), (2, 2));
  });
}
