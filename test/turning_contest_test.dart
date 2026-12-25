import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/api.dart';
import 'package:geoclass/games/game.dart';
import 'package:geoclass/games/registry.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/models.dart';
import 'package:geoclass/nicknames.dart';
import 'package:geoclass/puzzle.dart';
import 'package:geoclass/queue.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/turning/contest.dart';
import 'package:geoclass/turning/names_page.dart';
import 'package:geoclass/turning/rings_page.dart';
import 'package:geoclass/turning/turning.dart';
import 'package:geoclass/turning/turning_play.dart';
import 'package:geoclass/turning/turning_session_page.dart';
import 'package:geoclass/turning/turning_setup_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const s = S('ka');
  final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());
  final data = TurningData.parse(File('assets/turning.json').readAsStringSync());
  final map = NamesMap.of(units, NamesKind.regions);

  Map<String, dynamic> names([int rounds = 2]) =>
      namesContest(map, NamesKind.regions, TurningLevel.easy, rounds, Random(3));
  Map<String, dynamic> discs([int rounds = 2]) => ringsContest(data.places, TurningLevel.hard, rounds, Random(3));

  /// The settings as a student gets them; [left] seconds on the clock, null before the start.
  Map<String, dynamic> student(Map<String, dynamic> full, {int? left}) => {
    ...full,
    'count': (full['rounds'] as List).length,
    'rounds': left == null ? const [] : full['rounds'],
    if (left != null) ...{'startedAt': deviceSeconds() - 60, 'endsAt': deviceSeconds() + left},
  };

  group('settings', () {
    test('names: every round is another mix of the same places', () {
      final c = jsonDecode(jsonEncode(names(5))) as Map<String, dynamic>;
      final rounds = (c['rounds'] as List).map((r) => (r['at'] as List).join(' ')).toSet();
      expect(rounds, hasLength(5));
      expect(c['places'], [for (final p in map.places) p.id]);
      expect(utf8.encode(jsonEncode(c)).length, lessThan(6000), reason: 'the server takes 8 KB');
      for (final kind in NamesKind.values) {
        for (final String? region
            in kind == NamesKind.municipalities ? turningAreas(units).map((u) => u.id) : const [null]) {
          final m = NamesMap.of(units, kind, region: region, data: data);
          final j = namesContest(m, kind, TurningLevel.hard, 5, Random(1), region: region);
          expect((j['triples'] as List).length, lessThanOrEqualTo(60), reason: '$region');
          expect(m.places.length, lessThanOrEqualTo(30), reason: '$region');
          expect(j.containsKey('region'), kind == NamesKind.municipalities);
        }
      }
    });

    test('rings: another place each round, and it is among the four', () {
      final rounds = (discs(5)['rounds'] as List).cast<Map<String, dynamic>>();
      expect(rounds.map((r) => r['place']).toSet(), hasLength(5));
      for (final r in rounds) {
        expect((r['choices'] as List).toSet(), hasLength(4));
        expect(r['choices'], contains(r['place']));
      }
    });

    test('both are registered, with their strings in both languages', () {
      for (final id in ['turning', 'rings']) {
        expect(gameModule(id)!.timed, isTrue);
        expect(pickableGames(), contains(id));
      }
      expect(screenGames, isNot(anyElement(isIn(['turning', 'rings']))));
      final source = [
        for (final f in [
          'contest',
          'turning_play',
          'turning_session_page',
          'turning_setup_page',
          'names_page',
          'rings_page',
        ])
          File('lib/turning/$f.dart').readAsStringSync(),
      ].join();
      for (final m in RegExp(r"'(contest_[a-z_]+[a-z]|turning_limit)'").allMatches(source)) {
        final key = m[1]!;
        if (source.contains("Key('$key')") || key.endsWith('_')) continue;
        for (final lang in ['ka', 'en']) {
          expect(S(lang)[key], isNot(key), reason: '$lang $key');
        }
      }
    });
  });

  test('ranks: points, then who finished sooner; moves only shown', () {
    const rows = [
      ContestRow('a', 0, 100, 9, 110),
      ContestRow('b', 0, 100, 2, 130),
      ContestRow('b', 1, 100, 2, 190),
      ContestRow('a', 1, 100, 9, 180),
      ContestRow('c', 0, 100, 1, 105),
    ];
    final r = contestRanks(rows, 100);
    expect(r.map((x) => x.participantId), ['a', 'b', 'c']);
    expect(r.map((x) => x.seconds), [80, 90, 5]);
    expect((r[0].score, r[0].rounds, r[0].moves), (200, 2, 18));
    // The clock was started again: the old times say nothing.
    expect(contestRanks(rows, 1000).first.seconds, isNull);
  });

  group('student', () {
    final sent = <Map<String, dynamic>>[];
    final stopped = <String>[];
    var reply = 100;
    var online = true;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      SubmissionQueue.forgetRunning();
      sent.clear();
      stopped.clear();
      reply = 100;
      online = true;
    });

    Future<void> show(
      WidgetTester t,
      Map<String, dynamic> settings, {
      bool rings = false,
      int resetAt = 0,
      Size size = const Size(1100, 800),
      double text = 1,
      String lang = 'ka',
    }) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final api = Api(
        client: MockClient((req) async {
          if (!online) throw http.ClientException('offline');
          sent.add(jsonDecode(req.body) as Map<String, dynamic>);
          return http.Response(jsonEncode({'ok': true, 'duplicate': false, 'score': reply}), 201);
        }),
      );
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: size, textScaler: TextScaler.linear(text), disableAnimations: true),
            child: Scaffold(
              body: TurningPlay(
                rings: rings,
                units: units,
                data: data,
                ctx: PlayContext(
                  s: S(lang),
                  lang: lang,
                  token: 'token-turn',
                  settings: settings,
                  now: deviceSeconds(),
                  resetAt: resetAt,
                  api: api,
                  onStopped: stopped.add,
                ),
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> tap(WidgetTester t, String key) async {
      await t.ensureVisible(find.byKey(Key(key)));
      await t.pump();
      await t.tap(find.byKey(Key(key)));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    NamesPageState names0(WidgetTester t) => t.state<NamesPageState>(find.byType(NamesPage));

    /// Turns back what mixed the names: breadth first, at most two turns on the easy level.
    List<(int, bool)> solution(NamesGame g) {
      final all = [
        for (var p = 0; p < g.triples.length; p++) ...[(p, true), (p, false)],
      ];
      for (final a in all) {
        for (final b in [null, ...all]) {
          final x = NamesGame.from(g.at, g.triples)..turn(a.$1, clockwise: a.$2);
          if (b != null) x.turn(b.$1, clockwise: b.$2);
          if (x.solved) return [a, ?b];
        }
      }
      throw StateError('no solution');
    }

    Future<void> solve(WidgetTester t) async {
      for (final (p, clockwise) in solution(names0(t).game)) {
        while (names0(t).point != p) {
          await tap(t, 'turning_next');
        }
        await tap(t, clockwise ? 'turning_right' : 'turning_left');
      }
    }

    testWidgets('waits for the clock under a nickname, without a map', (t) async {
      await show(t, student(names()));
      expect(find.text(s['mapping_wait']), findsOneWidget);
      final pid = (await SharedPreferences.getInstance()).getString('pid_token-turn')!;
      expect(find.textContaining(nickname(pid, 'ka')), findsOneWidget);
      expect(find.byType(NamesPage), findsNothing);
      // The start brings the maps.
      await show(t, student(names(), left: 100));
      expect(find.byType(NamesPage), findsOneWidget);
      expect(find.text(s.f('contest_round', [1, 2])), findsOneWidget);
    });

    testWidgets('names: a round put right is sent as its turns, then the next one, then the total', (t) async {
      final c = names();
      await show(t, student(c, left: 300));
      await solve(t);
      expect(sent, hasLength(1));
      expect(sent.single['round'], 0);
      final at = NamesGame.from(((c['rounds'] as List)[0]['at'] as List).cast<int>(), names0(t).game.triples);
      for (final m in ((sent.single['answer'] as Map)['moves'] as List).cast<List>()) {
        at.turn(m[0] as int, clockwise: m[1] == 1);
      }
      expect(at.solved, isTrue, reason: 'the server does the same turns');
      expect(find.text(s.f('contest_points', [100])), findsOneWidget);
      await tap(t, 'contest_next');
      expect(find.text(s.f('contest_round', [2, 2])), findsOneWidget);
      expect(names0(t).game.solved, isFalse);
      await solve(t);
      expect(find.text(s['contest_finish']), findsOneWidget);
      await tap(t, 'contest_next');
      expect(find.text(s.f('contest_total', [200, 200])), findsOneWidget);
      expect(sent, hasLength(2));
    });

    testWidgets('a page opened again goes on from the same turns', (t) async {
      await show(t, student(names(), left: 300));
      await tap(t, 'turning_next');
      await tap(t, 'turning_right');
      final before = [...names0(t).game.at];
      await t.pumpWidget(const SizedBox());
      await show(t, student(names(), left: 300));
      expect(names0(t).game.at, before);
      expect(names0(t).game.moves, 1);
      // Cleared by the teacher: from the start.
      await show(t, student(names(), left: 300), resetAt: 5);
      expect(names0(t).game.moves, 0);
    });

    testWidgets('what stands is handed in when the time is up', (t) async {
      reply = 40;
      await show(t, student(names(), left: 300));
      await tap(t, 'turning_next');
      await tap(t, 'turning_right');
      expect(names0(t).game.solved, isFalse);
      await show(t, student(names(), left: 0));
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(milliseconds: 100));
      expect(sent, hasLength(1));
      expect(((sent.single['answer'] as Map)['moves'] as List), hasLength(1));
      expect(find.text(s.f('contest_points', [40])), findsOneWidget);
      await tap(t, 'contest_next');
      expect(find.text(s['mapping_time_up']), findsOneWidget);
      expect(find.text(s.f('contest_total', [40, 200])), findsOneWidget);
    });

    testWidgets('a phone that slept at the end still hands in, but only once and not much later', (t) async {
      for (final (late, count) in [(-8, 1), (-40, 0)]) {
        SharedPreferences.setMockInitialValues({});
        sent.clear();
        await show(t, student(names(), left: 300));
        await tap(t, 'turning_next');
        await tap(t, 'turning_right');
        await show(t, student(names(), left: late));
        for (var i = 0; i < 3; i++) {
          await t.pump(const Duration(seconds: 1));
        }
        expect(sent, hasLength(count), reason: '$late');
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('stuck: hands in on purpose, asked first', (t) async {
      reply = 0;
      await show(t, student(names(), left: 300));
      await tap(t, 'contest_hand_in');
      expect(sent, isEmpty);
      await tap(t, 'contest_hand_in_yes');
      expect(sent, hasLength(1));
      expect(find.byKey(const Key('turning_right')), findsNothing);
      await tap(t, 'contest_next');
      expect(find.text(s.f('contest_round', [2, 2])), findsOneWidget);
    });

    testWidgets('without a connection the round waits and goes later', (t) async {
      online = false;
      await show(t, student(names(1), left: 300));
      await solve(t);
      expect(find.text(s['contest_sending']), findsOneWidget);
      await tap(t, 'contest_next');
      expect(find.text(s['emergency_queued']), findsOneWidget);
      online = true;
      await t.pump(const Duration(seconds: 11));
      await t.pump(const Duration(milliseconds: 100));
      expect(sent, hasLength(1));
      expect(find.text(s.f('contest_total', [100, 100])), findsOneWidget);
    });

    testWidgets('rings: whole, then the place, sent together', (t) async {
      await show(t, student(discs(), left: 300), rings: true);
      final page = t.state<RingsPageState>(find.byType(RingsPage));
      final place = page.place.id;
      for (var r = 0; r < page.game.at.length; r++) {
        while (page.game.at[r] % 12 != 0) {
          await tap(t, 'turning_right');
        }
        if (r + 1 < page.game.at.length) await tap(t, 'rings_out');
      }
      expect(page.game.solved, isTrue);
      expect(sent, isEmpty);
      await tap(t, 'rings_answer_$place');
      expect(sent, hasLength(1));
      expect((sent.single['answer'] as Map)['pick'], place);
      expect(find.text(s.f('contest_points', [100])), findsOneWidget);
      await tap(t, 'contest_next');
      expect(find.text(s.f('contest_round', [2, 2])), findsOneWidget);
      expect(t.state<RingsPageState>(find.byType(RingsPage)).place.id, isNot(place));
    });

    testWidgets('rings: on a phone all four answers are seen at once', (t) async {
      // A 411 x 707 page of a phone's browser, less the bar of the student's screen.
      const size = Size(411, 651);
      // The app's own letters: the test font is far wider and would wrap everything.
      await t.runAsync(() async {
        final font = FontLoader('Roboto');
        for (final f in ['Roboto-Regular', 'NotoSansGeorgian-Regular']) {
          font.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$f.ttf').readAsBytesSync())));
        }
        await font.load();
      });
      for (final lang in ['ka', 'en']) {
        SharedPreferences.setMockInitialValues({});
        await show(t, student(discs(), left: 300), rings: true, size: size, lang: lang);
        final page = t.state<RingsPageState>(find.byType(RingsPage));
        for (var r = 0; r < page.game.at.length; r++) {
          while (page.game.at[r] % 12 != 0) {
            await tap(t, 'turning_right');
          }
          if (r + 1 < page.game.at.length) await tap(t, 'rings_out');
        }
        // As the student finds it, without scrolling.
        t.state<ScrollableState>(find.byType(Scrollable).last).position.jumpTo(0);
        await t.pump();
        for (final p in page.choices) {
          expect(t.getBottomLeft(find.byKey(Key('rings_answer_${p.id}'))).dy, lessThanOrEqualTo(size.height));
        }
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('another version of the map says so instead of mixing names up', (t) async {
      await show(
        t,
        student({
          ...names(),
          'places': ['ge_x', 'ge_y', 'ge_z'],
        }, left: 300),
      );
      expect(find.text(s['contest_other_version']), findsOneWidget);
    });

    for (final (size, text) in const [(Size(320, 568), 1.0), (Size(360, 740), 2.0), (Size(740, 360), 1.0)]) {
      for (final rings in [false, true]) {
        for (final lang in ['ka', 'en']) {
          testWidgets('fits $size at $text, $lang, ${rings ? 'rings' : 'names'}', (t) async {
            final c = rings ? discs() : names();
            await show(t, student(c), rings: rings, size: size, text: text, lang: lang);
            expect(t.takeException(), isNull);
            await show(t, student(c, left: 300), rings: rings, size: size, text: text, lang: lang);
            expect(t.takeException(), isNull);
            await tap(t, 'contest_hand_in');
            await tap(t, 'contest_hand_in_yes');
            expect(t.takeException(), isNull);
            await tap(t, 'contest_next');
            await tap(t, 'contest_hand_in');
            await tap(t, 'contest_hand_in_yes');
            await tap(t, 'contest_next');
            expect(find.byKey(const Key('contest_total')), findsOneWidget);
            expect(t.takeException(), isNull);
          });
        }
      }
    }
  });

  testWidgets('setup: a contest gives back its settings', (t) async {
    t.view.physicalSize = const Size(900, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final rings in [false, true]) {
      Object? got;
      await t.pumpWidget(
        MaterialApp(
          key: ValueKey(rings),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => got = await Navigator.of(context).push<Map<String, dynamic>>(
                MaterialPageRoute(
                  builder: (_) => TurningSetupPage(s: s, rings: rings, contest: true, units: units, data: data),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('contest_rounds_2')));
      await t.tap(find.byKey(const Key('turning_level_medium')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('turning_play')));
      await t.pumpAndSettle();
      final settings = (got! as Map)[rings ? 'rings' : 'turning'] as Map;
      expect(settings['level'], 'medium');
      expect(settings['rounds'], hasLength(2));
    }
  });

  group('teacher', () {
    Future<List<Map<String, dynamic>>> page(
      WidgetTester t,
      Map<String, dynamic> settings,
      List<Map<String, dynamic>> rows, {
      Size size = const Size(1000, 1200),
    }) async {
      final timers = <Map<String, dynamic>>[];
      Map<String, dynamic> session() => {
        'id': 's1',
        'name': 'VII',
        'game': settings.containsKey('places') ? 'turning' : 'rings',
        'status': 'open',
        'rev': 1,
        'archived': false,
        'settings': settings,
        'createdAt': 1,
        'now': deviceSeconds(),
      };
      final client = MockClient((req) async {
        if (req.url.path.endsWith('/timer')) timers.add(jsonDecode(req.body) as Map<String, dynamic>);
        return http.Response(
          jsonEncode({'changed': true, 'session': session(), 'responses': rows}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      SharedPreferences.setMockInitialValues({'lang': 'ka'});
      final appSettings = Settings();
      await t.runAsync(appSettings.load);
      await http.runWithClient(() async {
        await t.pumpWidget(
          MaterialApp(
            home: TurningSessionPage(settings: appSettings, session: SessionInfo.fromJson(session()), data: data),
          ),
        );
        await t.pump(const Duration(milliseconds: 100));
        await t.pump(const Duration(milliseconds: 100));
        final start = find.byKey(const Key('contest_start'));
        if (start.evaluate().isNotEmpty) {
          await t.tap(start);
          await t.pump(const Duration(milliseconds: 100));
        }
      }, () => client);
      return timers;
    }

    Map<String, dynamic> row(String pid, int round, int score, int at) => {
      'id': 'r-$pid-$round',
      'participantId': pid,
      'round': round,
      'answer': {
        'moves': [
          [0, 1],
        ],
      },
      'score': score,
      'createdAt': at,
    };

    testWidgets('starts the clock', (t) async {
      final timers = await page(t, names(), const []);
      expect(timers.single['seconds'], 300);
      expect(find.text(s['no_results']), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('the leaderboard, with nicknames and times', (t) async {
      final now = deviceSeconds();
      await page(
        t,
        {...names(), 'startedAt': now - 90, 'endsAt': now + 200},
        [row('par-0000-aaaa', 0, 60, now - 50), row('par-0000-bbbb', 0, 100, now - 30)],
        size: const Size(360, 740),
      );
      Finder at(int i) => find.byKey(Key('contest_rank_$i'));
      expect(find.descendant(of: at(0), matching: find.text(nickname('par-0000-bbbb', 'ka'))), findsOneWidget);
      expect(find.descendant(of: at(0), matching: find.textContaining('1:00')), findsOneWidget);
      expect(find.descendant(of: at(1), matching: find.text('60')), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('the place of a round map is told only when the time is up', (t) async {
      final now = deviceSeconds();
      final c = discs();
      final place = data.places.firstWhere((p) => p.id == (c['rounds'] as List)[0]['place']).ka;
      for (final left in [100, -100]) {
        await page(t, {...c, 'startedAt': now - 200, 'endsAt': now + left}, [row('par-0000-aaaa', 0, 80, now - 150)]);
        await t.tap(find.text(s['contest_rounds']));
        await t.pump();
        expect(find.textContaining(s.f('contest_whole', [1, 1])), findsOneWidget);
        expect(find.textContaining(place), left > 0 ? findsNothing : findsOneWidget);
        await t.pumpWidget(const SizedBox());
      }
    });
  });
}
