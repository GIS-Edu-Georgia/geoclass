import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/api.dart';
import 'package:geoclass/games/game.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/mountains/mountains_play.dart';
import 'package:geoclass/mountains/mountains_session_page.dart';
import 'package:geoclass/mountains/mountains_setup_page.dart';
import 'package:geoclass/mountains/peaks.dart';
import 'package:geoclass/puzzle.dart';
import 'package:geoclass/queue.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stage 5 of the mountains game: templates, more than one try, hints and a time limit.
void main() {
  const s = S('ka');
  final peaks = parsePeaks(File('assets/features/ge_peaks.json').readAsStringSync());
  final ranges = parsePeaks(File('assets/features/ge_ranges.json').readAsStringSync());
  final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());

  void size(WidgetTester tester, Size v) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = v;
    addTearDown(tester.view.reset);
  }

  http.Response json(Object body, [int status = 200]) => http.Response.bytes(utf8.encode(jsonEncode(body)), status);
  Finder key(String k) => find.byKey(Key(k));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SubmissionQueue.forgetRunning();
  });

  group('the setup', () {
    /// The templates of a teacher on a server of one test.
    late Map<String, Map<String, dynamic>> kept;
    late bool offline;
    setUp(() {
      kept = {};
      offline = false;
    });

    Future<Map<String, dynamic>? Function()> open(WidgetTester tester) async {
      size(tester, const Size(700, 3200));
      final api = Api(
        teacherKey: 'key',
        client: MockClient((req) async {
          if (offline) throw http.ClientException('offline');
          final id = req.url.pathSegments.last;
          Map<String, dynamic> one(String id) => {
            'template': {'id': id, ...kept[id]!},
          };
          switch (req.method) {
            case 'POST':
              final b = jsonDecode(req.body) as Map<String, dynamic>;
              expect(b['game'], 'mountains');
              kept['t${kept.length}'] = {'name': b['name'], 'data': b['data']};
              return json(one('t${kept.length - 1}'), 201);
            case 'PATCH':
              kept[id]!.addAll((jsonDecode(req.body) as Map).cast<String, dynamic>());
              return json(one(id));
            case 'DELETE':
              kept.remove(id);
              return json({'ok': true});
          }
          if (id != 'templates') return json(one(id));
          return json({
            'templates': [
              for (final MapEntry(:key, :value) in kept.entries) {'id': key, 'name': value['name']},
            ],
          });
        }),
      );
      Map<String, dynamic>? made;
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => made = await Navigator.of(context).push<Map<String, dynamic>>(
                MaterialPageRoute(
                  builder: (_) => MountainsSetupPage(
                    s: s,
                    lang: 'ka',
                    api: api,
                    loadPeaksOf: () async => peaks,
                    loadGlaciersOf: () async => const [],
                    loadRangesOf: () async => ranges,
                    loadRegions: () async => units.regions,
                    random: Random(1),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return () => made;
    }

    Future<void> press(WidgetTester tester, String k) async {
      await tester.ensureVisible(key(k));
      await tester.tap(key(k));
      await tester.pumpAndSettle();
    }

    Future<Map<String, dynamic>> create(WidgetTester tester, Map<String, dynamic>? Function() made) async {
      await press(tester, 'mountains_create');
      return made()!['mountains'] as Map<String, dynamic>;
    }

    testWidgets('the rules go with the session, and only those that were changed', (tester) async {
      var made = await open(tester);
      expect(
        (await create(tester, made)).keys,
        isNot(anyOf(contains('tries'), contains('hints'), contains('minutes'))),
      );

      made = await open(tester);
      await press(tester, 'mountains_rules');
      expect(find.textContaining(RegExp('^[a-z]+_[a-z_]+\$')), findsNothing, reason: 'a text without words');
      await press(tester, 'mountains_time_10');
      await press(tester, 'mountains_tries_3');
      await press(tester, 'mountains_hints_5');
      expect(find.text('10 წთ · ცდა: 3 · მინიშნება: 5'), findsOneWidget);
      expect(
        await create(tester, made),
        allOf(containsPair('tries', 3), containsPair('hints', 5), containsPair('minutes', 10)),
      );
    });

    testWidgets('no second try where the student is not told the result', (tester) async {
      final made = await open(tester);
      await press(tester, 'mountains_rules');
      await press(tester, 'mountains_tries_2');
      await press(tester, 'mountains_show');
      expect(tester.widget<ChoiceChip>(key('mountains_tries_2')).onSelected, isNull);
      expect(find.text(s['mountains_tries_shown']), findsOneWidget);
      expect((await create(tester, made)).containsKey('tries'), isFalse);
    });

    testWidgets('saved as a template, opened another day, changed and used', (tester) async {
      await open(tester);
      await press(tester, 'mountains_what_ranges');
      await press(tester, 'mountains_pool_2');
      await press(tester, 'mountains_rules');
      await press(tester, 'mountains_tries_2');
      await press(tester, 'mountains_template_new');
      await tester.enterText(key('mountains_template_name'), ' კავკასიონი ');
      await press(tester, 'mountains_template_ok');
      expect(kept['t0']!['name'], 'კავკასიონი');
      final data = kept['t0']!['data'] as Map<String, dynamic>;
      expect(data, containsPair('tries', 2));
      expect(
        data,
        allOf(containsPair('pool', 2), containsPair('what', ['peaks', 'ranges']), containsPair('region', null)),
      );

      final made = await open(tester);
      await press(tester, 'mountains_templates');
      await press(tester, 'mountains_template_t0');
      expect(find.text(s.f('mountains_template_open', ['კავკასიონი'])), findsOneWidget);
      expect(tester.widget<FilterChip>(key('mountains_what_ranges')).selected, isTrue);
      expect(tester.widget<ChoiceChip>(key('mountains_pool_2')).selected, isTrue);
      await press(tester, 'mountains_drag');
      await press(tester, 'mountains_template_change');
      expect(kept, hasLength(1));
      expect((kept['t0']!['data'] as Map)['drag'], isFalse);
      final m = await create(tester, made);
      expect(m['peaks'], data['peaks']);
      expect(m['tries'], 2);
    });

    testWidgets('one from memory comes back whole', (tester) async {
      final data = {
        'mode': 'recall',
        'map': 'topo',
        'show': true,
        'minutes': 15,
        'region': 'ge_samtskhe_javakheti',
        'count': 3,
        'level': 'hard',
        'typos': true,
        'what': ['peaks', 'ranges'],
        'draw': true,
      };
      kept['t0'] = {'name': 'მეხსიერება', 'data': data};
      final made = await open(tester);
      await press(tester, 'mountains_templates');
      await press(tester, 'mountains_template_t0');
      expect(await create(tester, made), data);
    });

    testWidgets('a place no longer in the lists is left out and said; a damaged template changes nothing', (
      tester,
    ) async {
      final known = [for (final p in peaksIn(peaks, null, 1).take(4)) p.id];
      kept['t0'] = {
        'name': 'ძველი',
        'data': {
          'mode': 'match',
          'map': 'plain',
          'show': true,
          'drag': true,
          'peaks': [...known, 'osm-gone'],
        },
      };
      kept['t1'] = {
        'name': 'სხვა',
        'data': {'mode': 'race', 'map': 'plain', 'show': true},
      };
      final made = await open(tester);
      await press(tester, 'mountains_templates');
      await press(tester, 'mountains_template_t0');
      expect(find.text(s.f('mountains_template_less', [1])), findsOneWidget);
      await press(tester, 'mountains_templates');
      await press(tester, 'mountains_template_t1');
      await tester.pumpAndSettle(const Duration(seconds: 5));
      expect(find.text(s.f('mountains_template_open', ['ძველი'])), findsOneWidget);
      expect((await create(tester, made))['peaks'], known);
    });

    testWidgets('deleting asks first; without a connection it is said', (tester) async {
      kept['t0'] = {'name': 'ძველი', 'data': <String, dynamic>{}};
      await open(tester);
      await press(tester, 'mountains_templates');
      await press(tester, 'mountains_template_delete_t0');
      expect(kept, hasLength(1));
      await press(tester, 'mountains_template_delete');
      expect(kept, isEmpty);
      expect(find.text(s['mountains_template_none']), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      offline = true;
      await press(tester, 'mountains_templates');
      expect(find.text(s.f('failed', [s['no_connection']])), findsOneWidget);
    });
  });

  const match = {
    'mode': 'match',
    'map': 'plain',
    'show': true,
    'drag': true,
    'spots': [
      [40.5, 43.5],
      [43.1, 43.0],
      [44.5, 42.7],
    ],
    'names': [
      {
        'ka': 'გამა',
        'en': 'Gamma',
        'hint': {
          'regions': ['ge_kakheti'],
          'metres': 4100,
        },
      },
      {'ka': 'ალფა', 'en': 'Alpha'},
      {'ka': 'ბეტა', 'en': 'Beta'},
    ],
  };
  const recall = {
    'mode': 'recall',
    'map': 'plain',
    'show': true,
    'region': null,
    'count': 2,
    'level': 'normal',
    'typos': false,
  };

  late DateTime now;
  setUp(() => now = DateTime(2027, 1, 1, 10));

  /// Every answer sent gets the next of the replies.
  Future<List<Map<String, dynamic>>> play(
    WidgetTester tester,
    Map<String, dynamic> settings, [
    List<Map<String, dynamic>> replies = const [],
    double text = 1,
    Future<Map<String, dynamic>>? later,
  ]) async {
    final sent = <Map<String, dynamic>>[];
    final api = Api(
      client: MockClient((req) async {
        sent.add(jsonDecode(req.body) as Map<String, dynamic>);
        return json({'ok': true, ...(later == null ? replies[sent.length - 1] : await later)}, 201);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: Scaffold(
          body: MountainsPlay(
            key: UniqueKey(),
            now: () => now,
            ctx: PlayContext(
              s: s,
              lang: 'ka',
              token: 'token-rules',
              settings: settings,
              now: 0,
              resetAt: 0,
              api: api,
              onStopped: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    return sent;
  }

  Future<void> tap(WidgetTester tester, String k) async {
    await tester.ensureVisible(key(k));
    await tester.pumpAndSettle();
    await tester.tap(key(k));
    await tester.pumpAndSettle();
  }

  Future<void> put(WidgetTester tester, int name, int spot) async {
    await tap(tester, 'mountains_name_$name');
    await tester.tap(key('mountains_spot_$spot'));
    await tester.pumpAndSettle();
  }

  Future<void> mark(WidgetTester tester, Offset by, String name) async {
    await tester.tapAt(tester.getRect(find.byType(FlutterMap)).center + by);
    await tester.pumpAndSettle();
    await tester.enterText(key('mountains_typed'), name);
    await tap(tester, 'mountains_add');
  }

  testWidgets('a second try keeps what was right; the last one brings the answers', (tester) async {
    size(tester, const Size(1200, 900));
    final sent = await play(
      tester,
      {...match, 'tries': 2},
      [
        {
          'score': 33,
          'more': true,
          'marks': [true, false, false],
        },
        {
          'score': 100,
          'right': [1, 2, 0],
        },
      ],
    );
    expect(find.text(s.f('mountains_try_of', [1, 2])), findsOneWidget);
    await put(tester, 1, 0);
    await put(tester, 0, 1);
    await put(tester, 2, 2);
    await tap(tester, 'mountains_send');
    expect(find.text(s.f('order_score', [33])), findsOneWidget);
    expect(find.textContaining('შენი პასუხი'), findsNothing);
    await tap(tester, 'mountains_try_again');
    expect(find.text(s.f('mountains_try_of', [2, 2])), findsOneWidget);
    expect(find.text(s.f('mountains_send', [1, 3])), findsOneWidget);
    await put(tester, 2, 1);
    await put(tester, 0, 2);
    await tap(tester, 'mountains_send');
    expect(find.text(s.f('order_score', [100])), findsOneWidget);
    expect(key('mountains_try_again'), findsNothing);
    expect([for (final x in sent) x['round']], [0, 1]);
    expect(
      [for (final x in sent) (x['answer'] as Map)['pairs']],
      [
        [1, 0, 2],
        [1, 2, 0],
      ],
    );
  });

  testWidgets('while an answer is on its way the page does not say the connection is lost', (tester) async {
    size(tester, const Size(1200, 900));
    final answer = Completer<Map<String, dynamic>>();
    await play(tester, match, const [], 1, answer.future);
    await put(tester, 1, 0);
    await put(tester, 0, 1);
    await put(tester, 2, 2);
    await tester.tap(key('mountains_send'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(s['contest_sending']), findsOneWidget);
    expect(find.text(s['emergency_queued']), findsNothing);
    answer.complete({
      'score': 33,
      'right': [1, 2, 0],
    });
    await tester.pumpAndSettle();
    expect(find.text(s.f('order_score', [33])), findsOneWidget);
  });

  testWidgets('finishing early sends the same answer as the last try, also after a reload', (tester) async {
    size(tester, const Size(1200, 900));
    final more = {
      'score': 33,
      'more': true,
      'marks': [true, false, null],
    };
    final first = await play(tester, {...match, 'tries': 3}, [more]);
    await put(tester, 1, 0);
    await put(tester, 0, 1);
    await tap(tester, 'mountains_send');
    expect(find.text(s.f('mountains_unfinished_try', [2, 3])), findsOneWidget);
    await tap(tester, 'mountains_send_anyway');
    expect(first, hasLength(1));
    final sent = await play(
      tester,
      {...match, 'tries': 3},
      [
        {
          'score': 33,
          'right': [1, 2, 0],
        },
      ],
    );
    expect(sent, isEmpty);
    await tap(tester, 'mountains_try_end');
    expect(sent.single['round'], 2);
    expect(sent.single['answer'], first.single['answer']);
    expect(find.text(s.f('mountains_you_said', ['გამა'])), findsOneWidget);
  });

  testWidgets('from memory: what earned nothing goes, a wrong name at a good place stays with a sign', (tester) async {
    size(tester, const Size(1200, 900));
    final sent = await play(
      tester,
      {...recall, 'count': 3, 'tries': 2},
      [
        {
          'score': 50,
          'more': true,
          'items': [
            {'lat': 42.3, 'lon': 43.4, 'name': 'შხარა', 'named': true, 'place': 1, 'm': 300},
            {'lat': 42.3, 'lon': 44.4, 'name': 'ევერესტი', 'named': false, 'place': 1, 'why': 'unknown'},
            {'lat': 42.0, 'lon': 44.4, 'name': 'არარა', 'named': false, 'place': 0, 'why': 'unknown'},
          ],
        },
      ],
    );
    await mark(tester, Offset.zero, 'შხარა');
    await mark(tester, const Offset(80, 0), 'ევერესტი');
    await mark(tester, const Offset(80, 80), 'არარა');
    await tap(tester, 'mountains_send');
    expect(sent, hasLength(1));
    expect(find.text(s['mountains_try_place']), findsOneWidget);
    await tap(tester, 'mountains_try_again');
    expect(find.text('1. შხარა'), findsOneWidget);
    expect(find.text('2. ევერესტი'), findsOneWidget);
    expect(find.textContaining('არარა'), findsNothing);
    expect(find.bySemanticsLabel(s['mountains_try_wrong']), findsOneWidget);
  });

  testWidgets('a hint: the region of the chosen name and its height, counted once', (tester) async {
    size(tester, const Size(1200, 900));
    await tester.runAsync(loadGeoUnits);
    final sent = await play(
      tester,
      {...match, 'hints': 1},
      [
        {
          'score': 0,
          'right': [1, 2, 0],
        },
      ],
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(tester.widget<OutlinedButton>(key('mountains_hint')).onPressed, isNull);
    await tap(tester, 'mountains_name_0');
    await tap(tester, 'mountains_hint');
    final region = units.region('ge_kakheti')!.name('ka');
    expect(find.text('გამა: $region, 4100 მ'), findsOneWidget);
    bool outlined() => tester
        .widgetList<PolygonLayer<Object>>(find.byWidgetPredicate((w) => w is PolygonLayer))
        .any((l) => l.polygons.any((p) => p.borderColor == const Color(0xFFAD1457)));
    expect(outlined(), isTrue);
    expect(key('mountains_hint'), findsNothing, reason: 'it was the only one');
    // Another name has none; back at the first, the hint is still there.
    await tap(tester, 'mountains_name_1');
    expect(find.textContaining('გამა: '), findsNothing);
    expect(outlined(), isFalse);
    await tap(tester, 'mountains_name_0');
    expect(find.text('გამა: $region, 4100 მ'), findsOneWidget);
    await tester.tap(key('mountains_spot_2'));
    await tester.pumpAndSettle();
    await tap(tester, 'mountains_send');
    await tap(tester, 'mountains_send_anyway');
    expect((sent.single['answer'] as Map)['hints'], 1);
  });

  test('hints from memory are about well-known places of the session, each kind in turn', () {
    const kinds = [PlaceKind.peak, PlaceKind.range];
    final all = hintPlaces([...peaks, ...ranges], kinds, null);
    expect(all.every((p) => p.level == 1), isTrue);
    expect([for (final p in all.take(4)) p.kind], [...kinds, ...kinds]);
    expect(all.first.ka, 'შხარა');
    expect(all.map((p) => p.id).toSet(), hasLength(all.length));
    expect(hintPlaces(peaks, const [PlaceKind.range], null), isEmpty);
    for (final u in units.regions) {
      final here = hintPlaces(peaks, const [PlaceKind.peak], u.id);
      expect(here.every((p) => p.regions.contains(u.id)), isTrue);
      expect(here.isEmpty, peaksIn(peaks, u.id, 3).isEmpty);
    }
  });

  testWidgets('from memory: a hint gives the first letter, never the name, and skips what is already named', (
    tester,
  ) async {
    size(tester, const Size(1200, 900));
    await tester.runAsync(() async => (await loadGeoUnits(), await loadPeaks()));
    await play(tester, {...recall, 'hints': 3});
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    await mark(tester, Offset.zero, 'შხარა');
    await tap(tester, 'mountains_hint');
    final told = tester
        .widget<Text>(find.descendant(of: key('mountains_hint_text_0'), matching: find.byType(Text)))
        .data!;
    final second = hintPlaces(peaks, const [PlaceKind.peak], null)[1];
    expect(told, startsWith(s.f('mountains_hint_first', ['მთა', second.ka[0]])));
    expect(told, contains('${second.metres} მ'));
    expect(told, contains(units.region(second.regions.first)!.name('ka')));
    expect(told, isNot(contains(second.ka)));
    expect(find.text(s.f('mountains_hint', [2])), findsOneWidget);
  });

  group('time', () {
    Future<void> later(WidgetTester tester, Duration d) async {
      now = now.add(d);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
    }

    testWidgets('at the end what is filled in goes as the last try', (tester) async {
      size(tester, const Size(1200, 900));
      final sent = await play(
        tester,
        {...match, 'minutes': 5, 'tries': 3},
        [
          {
            'score': 33,
            'right': [1, 2, 0],
          },
        ],
      );
      expect(find.text(s.f('mountains_left', ['5:00'])), findsOneWidget);
      await put(tester, 1, 0);
      await later(tester, const Duration(minutes: 4, seconds: 30));
      expect(find.text(s.f('mountains_left', ['0:30'])), findsOneWidget);
      expect(sent, isEmpty);
      // Even while the question about an unfinished answer is open.
      await tap(tester, 'mountains_send');
      expect(find.byType(AlertDialog), findsOneWidget);
      await later(tester, const Duration(seconds: 31));
      expect(find.byType(AlertDialog), findsNothing);
      expect(sent.single['round'], 2);
      expect((sent.single['answer'] as Map)['pairs'], [1, null, null]);
      expect(key('mountains_over'), findsOneWidget);
      await later(tester, const Duration(minutes: 1));
      expect(sent, hasLength(1));
    });

    testWidgets('closing the page does not stop it; with nothing filled in nothing is sent', (tester) async {
      size(tester, const Size(1200, 900));
      await play(tester, {...match, 'minutes': 5});
      now = now.add(const Duration(minutes: 2));
      await play(tester, {...match, 'minutes': 5});
      expect(find.text(s.f('mountains_left', ['3:00'])), findsOneWidget);
      now = now.add(const Duration(minutes: 9));
      final sent = await play(tester, {...match, 'minutes': 5});
      expect(find.text(s['mountains_time_nothing']), findsOneWidget);
      expect(sent, isEmpty);
    });

    testWidgets('between two tries, and in a try begun but empty, the earlier answer stays', (tester) async {
      size(tester, const Size(1200, 900));
      final sent = await play(
        tester,
        {...match, 'minutes': 5, 'tries': 2},
        [
          {
            'score': 0,
            'more': true,
            'marks': [false, null, null],
          },
          {
            'score': 0,
            'right': [1, 2, 0],
          },
        ],
      );
      await put(tester, 0, 0);
      await tap(tester, 'mountains_send');
      await tap(tester, 'mountains_send_anyway');
      await tap(tester, 'mountains_try_again');
      await later(tester, const Duration(minutes: 6));
      expect([for (final x in sent) x['round']], [0, 1]);
      expect(sent.last['answer'], sent.first['answer']);
      expect(find.text(s.f('mountains_you_said', ['გამა'])), findsOneWidget);
    });

    testWidgets('from memory: a name being typed and a line being drawn are not lost', (tester) async {
      size(tester, const Size(1200, 900));
      final sent = await play(
        tester,
        {...recall, 'minutes': 5},
        [
          {'score': 0, 'items': <Object>[], 'others': <Object>[]},
        ],
      );
      await tester.tapAt(tester.getRect(find.byType(FlutterMap)).center);
      await tester.pumpAndSettle();
      await tester.enterText(key('mountains_typed'), 'შხარა');
      await later(tester, const Duration(minutes: 5));
      expect((((sent.single['answer'] as Map)['items'] as List).single as Map)['name'], 'შხარა');
    });
  });

  testWidgets('a small phone with text twice as large: the rules fit too', (tester) async {
    size(tester, const Size(320, 568));
    await play(
      tester,
      {...match, 'minutes': 5, 'tries': 3, 'hints': 3},
      [
        {
          'score': 0,
          'more': true,
          'marks': [false, null, null],
        },
      ],
      2,
    );
    expect(tester.takeException(), isNull);
    await put(tester, 0, 0);
    await tap(tester, 'mountains_send');
    await tap(tester, 'mountains_send_anyway');
    expect(key('mountains_try_again'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('the teacher sees each student once, with the last try; finishing early is not one more', () {
    Map<String, dynamic> row(String who, int round, int score, List<int?> pairs, [int hints = 0]) => {
      'participantId': who,
      'round': round,
      'score': score,
      'answer': {'pairs': pairs, 'hints': hints},
    };
    final (rows, tries) = MountainRow.last([
      for (final r in [
        row('a', 2, 80, [1, 0], 2),
        row('a', 0, 50, [0, 1]),
        row('b', 0, 60, [0, 1]),
        row('b', 2, 60, [0, 1]),
        row('c', 0, 100, [1, 0]),
      ])
        MountainRow.of(r)!,
    ]);
    expect({for (final r in rows) r.participantId: r.score}, {'a': 80, 'b': 60, 'c': 100});
    expect(tries, {'a': 2, 'b': 1, 'c': 1});
    expect(rows.first.hints, 2);
  });
}
