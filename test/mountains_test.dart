import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/api.dart';
import 'package:geoclass/games/game.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/models.dart';
import 'package:geoclass/mountains/mountains_play.dart';
import 'package:geoclass/mountains/mountains_session_page.dart';
import 'package:geoclass/mountains/mountains_setup_page.dart';
import 'package:geoclass/mountains/peaks.dart';
import 'package:geoclass/mountains/relief_tiles.dart';
import 'package:geoclass/puzzle.dart';
import 'package:geoclass/queue.dart';
import 'package:geoclass/settings.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const s = S('ka');
  final peaks = parsePeaks(File('assets/features/ge_peaks.json').readAsStringSync());
  final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());

  void size(WidgetTester tester, Size v) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = v;
    addTearDown(tester.view.reset);
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SubmissionQueue.forgetRunning();
  });

  group('the summits', () {
    test('a pick has no two of one name and, while it can, none side by side', () {
      const distance = Distance();
      for (var seed = 0; seed < 30; seed++) {
        final picked = pickPeaks(peaksIn(peaks, null, 1), 10, Random(seed));
        expect(picked, hasLength(10));
        expect(namesIn(picked), 10);
        for (final a in picked) {
          for (final b in picked) {
            if (a != b) expect(distance.as(LengthUnit.Meter, a.at, b.at), greaterThanOrEqualTo(5000));
          }
        }
      }
    });
    test('a pick from too few gives what there is', () {
      final three = peaks.take(3).toList();
      expect(pickPeaks(three, 10, Random(1)).length, namesIn(three));
    });
    test('the relief comes with the app: every tile a picture, the whole country at each zoom', () {
      final pack = ReliefPack(ByteData.sublistView(File('assets/features/ge_relief.pack').readAsBytesSync()));
      expect(pack.length, greaterThan(100));
      for (var z = ReliefPack.minZoom; z <= ReliefPack.maxZoom; z++) {
        for (final p in peaks) {
          final n = 1 << z, lat = p.at.latitudeInRad;
          final x = ((p.at.longitude + 180) / 360 * n).floor();
          final y = ((1 - log(tan(lat) + 1 / cos(lat)) / pi) / 2 * n).floor();
          final tile = pack.tile(z, x, y);
          expect(tile, isNotNull, reason: '${p.ka} at $z');
          expect(ascii.decode(tile!.sublist(0, 4)), 'RIFF');
        }
      }
      expect(pack.tile(6, 0, 0), isNull);
    });
  });

  group('the setup', () {
    Future<Map<String, dynamic>? Function()> open(WidgetTester tester) async {
      Map<String, dynamic>? made;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => made = await Navigator.of(context).push<Map<String, dynamic>>(
                MaterialPageRoute(
                  builder: (_) => MountainsSetupPage(
                    s: s,
                    lang: 'ka',
                    loadPeaksOf: () async => peaks,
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

    testWidgets('ready as it opens: ten well-known summits on the map without names', (tester) async {
      size(tester, const Size(700, 1800));
      final made = await open(tester);
      await tester.tap(find.byKey(const Key('mountains_create')));
      await tester.pumpAndSettle();
      final m = made()!['mountains'] as Map;
      expect({...m}..remove('peaks'), {'mode': 'match', 'map': 'plain', 'show': true, 'drag': true});
      final known = {for (final p in peaksIn(peaks, null, 1)) p.id};
      expect(m['peaks'], hasLength(10));
      expect(known.containsAll(m['peaks'] as List), isTrue);
    });

    testWidgets('from memory, and a warning about a map with names', (tester) async {
      size(tester, const Size(700, 1800));
      final made = await open(tester);
      await tester.tap(find.byKey(const Key('mountains_mode_recall')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('mountains_marks_3')));
      await tester.tap(find.byKey(const Key('mountains_near_hard')));
      await tester.tap(find.byKey(const Key('mountains_map_topo')));
      await tester.pumpAndSettle();
      expect(find.text(s['mountains_map_names']), findsOneWidget);
      await tester.tap(find.byKey(const Key('mountains_create')));
      await tester.pumpAndSettle();
      expect(made(), {
        'mountains': {
          'mode': 'recall',
          'map': 'topo',
          'show': true,
          'region': null,
          'count': 3,
          'level': 'hard',
          'typos': false,
        },
      });
    });

    testWidgets('the teacher\'s own list: a second summit of one name can\'t be taken', (tester) async {
      size(tester, const Size(700, 1800));
      final made = await open(tester);
      await tester.tap(find.byKey(const Key('mountains_choose')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('peaks_none')));
      await tester.pumpAndSettle();
      final byName = <String, List<Peak>>{};
      for (final p in peaks) {
        (byName[p.ka] ??= []).add(p);
      }
      final twins = byName.values.firstWhere((l) => l.length == 2);
      await tester.enterText(find.byKey(const Key('peaks_search')), twins.first.ka);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('peak_${twins.first.id}')));
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(find.byKey(Key('peak_${twins.last.id}'))).onChanged, isNull);
      for (final name in ['შხარა', 'თეთნულდი']) {
        await tester.enterText(find.byKey(const Key('peaks_search')), name);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(Key('peak_${byName[name]!.first.id}')));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byKey(const Key('peaks_done')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('mountains_create')));
      await tester.pumpAndSettle();
      expect((made()!['mountains'] as Map)['peaks'], [
        twins.first.id,
        byName['შხარა']!.first.id,
        byName['თეთნულდი']!.first.id,
      ]);
    });

    testWidgets('every region offered can be created, in both games', (tester) async {
      size(tester, const Size(700, 1800));
      await open(tester);
      final menu = tester.widget<DropdownButton<String?>>(find.byKey(const Key('mountains_region')));
      final offered = [for (final i in menu.items!) i.value];
      expect(offered.length, greaterThan(5));
      for (final r in offered) {
        tester.widget<DropdownButton<String?>>(find.byKey(const Key('mountains_region'))).onChanged!(r);
        await tester.pump();
        final button = tester.widget<FilledButton>(find.byKey(const Key('mountains_create')));
        expect(button.onPressed, isNotNull, reason: '$r');
        expect(peaksIn(peaks, r, 3).length, greaterThanOrEqualTo(3));
      }
    });
  });

  // Three places from west to east; the names in another order.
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
      {'ka': 'გამა', 'en': 'Gamma'},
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

  Future<List<Map<String, dynamic>>> play(
    WidgetTester tester,
    Map<String, dynamic> settings,
    Map<String, dynamic> reply, {
    double text = 1,
  }) async {
    final sent = <Map<String, dynamic>>[];
    final api = Api(
      client: MockClient((req) async {
        sent.add(jsonDecode(req.body) as Map<String, dynamic>);
        return http.Response.bytes(utf8.encode(jsonEncode({'ok': true, 'duplicate': false, ...reply})), 201);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: Scaffold(
          body: MountainsPlay(
            key: UniqueKey(),
            ctx: PlayContext(
              s: s,
              lang: 'ka',
              token: 'token-mountains',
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
    await tester.pumpAndSettle();
    return sent;
  }

  Finder name(int i) => find.byKey(Key('mountains_name_$i'));
  Finder spot(int i) => find.byKey(Key('mountains_spot_$i'));

  for (final wide in [true, false]) {
    testWidgets('names to places by dragging and by tapping, ${wide ? 'wide' : 'phone'}', (tester) async {
      size(tester, wide ? const Size(1100, 700) : const Size(390, 760));
      final sent = await play(tester, match, {
        'score': 33,
        'right': [1, 2, 0],
      });
      // Tapped: the name, then the place.
      await tester.tap(name(1));
      await tester.pumpAndSettle();
      await tester.tap(spot(0));
      await tester.pumpAndSettle();
      // Dragged.
      final drag = await tester.startGesture(tester.getCenter(name(0)));
      await drag.moveBy(wide ? const Offset(-40, 0) : const Offset(0, -40));
      await tester.pump();
      await drag.moveTo(tester.getCenter(spot(1)));
      await tester.pump();
      await drag.up();
      await tester.pumpAndSettle();
      // The place first, then the name.
      await tester.tap(spot(2));
      await tester.pumpAndSettle();
      await tester.ensureVisible(name(2));
      await tester.pumpAndSettle();
      await tester.tap(name(2));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check), findsNothing);
      await tester.tap(find.byKey(const Key('mountains_send')));
      await tester.pumpAndSettle();
      expect(sent.single['answer'], {
        'pairs': [1, 0, 2],
      });
      expect(sent.single['round'], 0);
      expect(find.text(s.f('order_score', [33])), findsOneWidget);
      expect(find.text(s.f('mountains_you_said', ['გამა'])), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(find.byIcon(Icons.close), findsNWidgets(2));
    });
  }

  testWidgets('a name moved to another place leaves the first empty; an unfinished answer is asked about', (
    tester,
  ) async {
    size(tester, const Size(1100, 700));
    final sent = await play(tester, {...match, 'drag': false}, {'stored': true});
    expect(find.byType(Draggable<int>), findsNothing);
    for (final at in [0, 1]) {
      await tester.tap(name(1));
      await tester.pumpAndSettle();
      await tester.tap(spot(at));
      await tester.pumpAndSettle();
    }
    expect(find.text(s.f('mountains_send', [1, 3])), findsOneWidget);
    await tester.tap(find.byKey(const Key('mountains_send')));
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
    await tester.tap(find.byKey(const Key('mountains_send_anyway')));
    await tester.pumpAndSettle();
    expect(sent.single['answer'], {
      'pairs': [null, 1, null],
    });
    // The teacher keeps the result: no score, no right answers.
    expect(find.text(s['mountains_taken']), findsOneWidget);
    expect(find.byKey(const Key('mountains_score')), findsNothing);
  });

  testWidgets('from memory: shown, named, kept when the page is closed, and sent', (tester) async {
    size(tester, const Size(390, 760));
    await play(tester, recall, {});
    final map = tester.getRect(find.byType(FlutterMap));
    await tester.tapAt(map.center);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('mountains_typed')), ' შხარა ');
    await tester.tap(find.byKey(const Key('mountains_add')));
    await tester.pumpAndSettle();
    expect(find.text('1. შხარა'), findsOneWidget);

    // Opened again: the first one is still there.
    final sent = await play(tester, recall, {
      'score': 50,
      'items': [
        {
          'lat': 42.3,
          'lon': 43.3,
          'name': 'შხარა',
          'named': true,
          'place': 1,
          'm': 400,
          'peak': {
            'id': 'p1',
            'ka': 'შხარა',
            'en': 'Shkhara',
            'at': [43.1, 43.0],
          },
        },
        {'lat': 42.0, 'lon': 44.0, 'name': 'არარა', 'named': false, 'place': 0, 'why': 'unknown'},
      ],
      'others': [
        {
          'id': 'p2',
          'ka': 'უშბა',
          'en': 'Ushba',
          'at': [42.6, 43.1],
        },
      ],
    });
    expect(find.text('1. შხარა'), findsOneWidget);
    await tester.tapAt(tester.getRect(find.byType(FlutterMap)).center + const Offset(60, 40));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('mountains_typed')), 'არარა');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    // No third one.
    await tester.tapAt(tester.getRect(find.byType(FlutterMap)).center + const Offset(-60, 40));
    await tester.pumpAndSettle();
    expect(find.text(s['mountains_all_marked']), findsOneWidget);
    await tester.tap(find.byKey(const Key('mountains_send')));
    await tester.pumpAndSettle();
    final items = (sent.single['answer'] as Map)['items'] as List;
    expect([for (final i in items) (i as Map)['name']], ['შხარა', 'არარა']);
    expect((items.first as Map)['lat'], closeTo(42.3, 0.3));
    expect(find.text(s.f('order_score', [50])), findsOneWidget);
    expect(find.text(s['mountains_unknown']), findsOneWidget);
    expect(find.text(s['mountains_others']), findsOneWidget);

    // And the result stays after a reload, without a second answer.
    final again = await play(tester, recall, {});
    expect(find.text(s.f('order_score', [50])), findsOneWidget);
    expect(again, isEmpty);
  });

  testWidgets('a small phone with text twice as large: nothing overflows and the map keeps room', (tester) async {
    size(tester, const Size(360, 640));
    for (final settings in [match, recall]) {
      await play(tester, settings, {}, text: 2);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(FlutterMap)).height, greaterThan(200));
    }
  });

  test('a wrong name at the right place says which mountain it is', () {
    final note = markNote(s, 'ka', {
      'named': false,
      'place': 0.5,
      'm': 8500,
      'why': 'unknown',
      'peak': {
        'id': 'p',
        'ka': 'შხარა',
        'en': 'Shkhara',
        'at': [43, 43],
      },
    });
    expect(note, s.f('mountains_only_place', ['შხარა', '8.5', 25]));
  });

  testWidgets('a session this app cannot read says so', (tester) async {
    await play(tester, {...match, 'mode': 'draw'}, {});
    expect(find.text(s['session_unreadable']), findsOneWidget);
    await play(tester, {...match, 'map': 'later'}, {});
    expect(find.text(s['session_unreadable']), findsOneWidget);
  });

  group('the teacher\'s page', () {
    Map<String, dynamic> place(String ka, double lon, double lat) => {
      'id': ka,
      'ka': ka,
      'en': ka,
      'at': [lon, lat],
    };
    Future<void> open(WidgetTester tester, Map<String, dynamic> settings, List<Map<String, dynamic>> answers) async {
      size(tester, const Size(1300, 1000));
      final info = SessionInfo(
        id: 's1',
        name: 'მთები',
        game: 'mountains',
        status: 'open',
        rev: 1,
        createdAt: 1,
        archived: false,
        settings: settings,
      );
      final client = MockClient(
        (req) async => http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'changed': true,
              'session': {
                'id': 's1',
                'name': 'მთები',
                'game': 'mountains',
                'status': 'open',
                'rev': 1,
                'archived': false,
                'settings': settings,
                'createdAt': 1,
                'now': 1,
              },
              'responses': [
                for (final (i, a) in answers.indexed)
                  {
                    'id': 'r$i',
                    'participantId': 'par-0000-000$i',
                    'round': 0,
                    'answer': a['answer'],
                    'score': a['score'],
                    'createdAt': 1,
                  },
              ],
            }),
          ),
          200,
        ),
      );
      SharedPreferences.setMockInitialValues({'lang': 'ka'});
      final loaded = Settings();
      await tester.runAsync(loaded.load);
      await http.runWithClient(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: MountainsSessionPage(settings: loaded, session: info),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 100));
      }, () => client);
    }

    testWidgets('names to places: the average at once, the names only when opened', (tester) async {
      await open(
        tester,
        {
          'mode': 'match',
          'map': 'plain',
          'show': true,
          'drag': true,
          'spots': [place('ალფა', 40.5, 43.5), place('ბეტა', 43.1, 43.0), place('გამა', 44.5, 42.7)],
          'names': [2, 0, 1],
        },
        [
          {
            'answer': {
              'pairs': [1, 2, 0],
            },
            'score': 100,
          },
          {
            'answer': {
              'pairs': [2, 1, 0],
            },
            'score': 33,
          },
        ],
      );
      expect(find.text('${s.f('order_answered', [2])} · ${s.f('order_average', [67])}'), findsOneWidget);
      expect(find.byKey(const Key('mountains_total_1')), findsOneWidget);
      expect(find.textContaining('ალფა'), findsNothing);
      expect(find.byType(FlutterMap), findsNothing);
      await tester.tap(find.byKey(const Key('mountains_open')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(FlutterMap), findsOneWidget);
      Finder line(int i, String t) =>
          find.descendant(of: find.byKey(Key('mountains_peak_$i')), matching: find.textContaining(t));
      expect(line(0, '1 / 2'), findsOneWidget);
      expect(line(0, s.f('mountains_mixed', ['ბეტა', 1])), findsOneWidget);
      expect(line(2, '2 / 2'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('from memory: what was named and what was not counted', (tester) async {
      await open(tester, recall, [
        {
          'answer': {
            'items': [
              {
                'lat': 43.0,
                'lon': 43.1,
                'name': 'შხარა',
                'named': true,
                'place': 1,
                'm': 300,
                'peak': place('შხარა', 43.1, 43.0),
              },
              {'lat': 42.0, 'lon': 43.1, 'name': 'არარა', 'named': false, 'place': 0, 'why': 'unknown'},
            ],
          },
          'score': 50,
        },
      ]);
      expect(find.textContaining('შხარა'), findsNothing);
      await tester.tap(find.byKey(const Key('mountains_open')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('1 / 1'), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const Key('mountains_missed')), matching: find.text('არარა')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    });
  });
}
