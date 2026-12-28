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
import 'package:geoclass/queue.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/turning/turning_session_page.dart';
import 'package:geoclass/zones/zone_touch.dart';
import 'package:geoclass/zones/zones.dart';
import 'package:geoclass/zones/zones_play.dart';
import 'package:geoclass/zones/zones_setup_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "Which zone is it?" as a contest on phones.
void main() {
  const s = S('ka');
  final quiz = zonesContest(ZoneLevel.easy, Random(4));
  final rounds = (quiz['rounds'] as List).cast<Map<String, dynamic>>();
  final finding = zonesContest(ZoneLevel.easy, Random(4), ZoneMode.find);
  final toFind = (finding['rounds'] as List).cast<Map<String, dynamic>>();
  final touch = ZoneTouch.parse(File('assets/zones/touch.bin').readAsBytesSync());

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', (
      m,
    ) async {
      final file = File(Uri.decodeFull(utf8.decode(m!.buffer.asUint8List(m.offsetInBytes, m.lengthInBytes))));
      return file.path.startsWith('assets/') && file.existsSync() ? ByteData.sublistView(file.readAsBytesSync()) : null;
    });
  });
  tearDown(
    () =>
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', null),
  );

  /// The settings as a student gets them (worker/src/games/contest.ts, shown).
  Map<String, dynamic> student({int? left, bool find = false}) => {
    ...(find ? finding : quiz),
    'count': rounds.length,
    if (left == null) 'rounds': const <Object>[],
    if (left != null) ...{'startedAt': deviceSeconds() - 10, 'endsAt': deviceSeconds() + left},
  };

  test('the settings are what the server takes, and make the same questions again', () {
    for (final level in ZoneLevel.values) {
      final c = jsonDecode(jsonEncode(zonesContest(level, Random(1)))) as Map<String, dynamic>;
      expect(zoneLevelOf(c), level);
      final questions = contestQuestions(c);
      expect(questions, hasLength(zonesOf(level).length));
      for (final q in questions) {
        expect(q.choices, contains(q.zone));
      }
      for (final z in zones) {
        expect(z.id, matches(r'^[a-z0-9_-]{1,60}$'));
      }
    }
    // Apps from before finding know no mode.
    expect(quiz.keys, ['level', 'rounds']);
    expect(zoneModeOf(quiz), ZoneMode.guess);
    expect(zoneModeOf(finding), ZoneMode.find);
    expect(toFind.first.keys, ['zone']);
    expect(contestQuestions(finding).map((q) => q.zone.id), toFind.map((r) => r['zone']));
    expect(() => contestQuestions({...finding, 'mode': 'new'}), throwsArgumentError);
    // Without relief nothing is said of it, as before.
    expect(quiz.containsKey('relief'), isFalse);
    expect(zoneReliefOf(quiz), isFalse);
    expect(zoneReliefOf(zonesContest(ZoneLevel.easy, Random(1), ZoneMode.guess, true)), isTrue);
    expect(gameModule('zones')!.timed, isTrue);
    expect(pickableGames(), contains('zones'));
  });

  test('neighbours have another order, one student always the same', () {
    List<int> order(String who) => List.generate(12, (i) => i)..shuffle(randomOf(who));
    expect(order('par-0000-aaaa'), order('par-0000-aaaa'));
    expect({for (var i = 0; i < 30; i++) order('par-0000-$i').join(' ')}.length, greaterThan(28));
  });

  group('student', () {
    final sent = <Map<String, dynamic>>[];
    final stopped = <String>[];
    var online = true;
    String? refuse;
    setUp(() {
      SubmissionQueue.forgetRunning();
      sent.clear();
      stopped.clear();
      online = true;
      refuse = null;
    });

    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> show(
      WidgetTester t,
      Map<String, dynamic> settings, {
      int resetAt = 0,
      Size size = const Size(411, 800),
      double text = 1,
      String lang = 'ka',
    }) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final api = Api(
        client: MockClient((req) async {
          if (!online) throw http.ClientException('offline');
          if (refuse != null) return http.Response(jsonEncode({'error': refuse}), 409);
          final item = jsonDecode(req.body) as Map<String, dynamic>;
          sent.add(item);
          final answer = item['answer'] as Map;
          final Object? asked = rounds[item['round'] as int]['zone'];
          // As the server does it (worker/src/games/zone_touch.ts).
          final right = answer.containsKey('x')
              ? touch.hits(
                  zones.firstWhere((z) => z.id == toFind[item['round'] as int]['zone']),
                  Offset(answer['x'] as double, answer['y'] as double),
                  near: answer['near'] as double,
                )
              : answer['pick'] == asked;
          return http.Response(jsonEncode({'ok': true, 'duplicate': false, 'score': right ? 100 : 0}), 201);
        }),
      );
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: size, textScaler: TextScaler.linear(text), disableAnimations: true),
            child: Scaffold(
              body: ZonesPlay(
                ctx: PlayContext(
                  s: S(lang),
                  lang: lang,
                  token: 'token-zone',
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
      await settle(t);
    }

    Future<void> tap(WidgetTester t, String key) async {
      await t.ensureVisible(find.byKey(Key(key)));
      await t.pump();
      await t.tap(find.byKey(Key(key)));
      await settle(t);
    }

    /// The zone on the map, by its picture.
    Zone shown(WidgetTester t) {
      final bytes = (t.widgetList<Image>(find.byType(Image)).last.image as MemoryImage).bytes;
      return zones.firstWhere((z) => File('assets/zones/${z.id}.webp').lengthSync() == bytes.length);
    }

    Future<void> answer(WidgetTester t, {bool right = true}) async {
      final zone = shown(t);
      final choices = rounds.firstWhere((r) => r['zone'] == zone.id)['choices'] as List;
      await tap(t, 'zones_answer_${right ? zone.id : choices.firstWhere((c) => c != zone.id)}');
    }

    testWidgets('waits for the clock under a nickname, without a map', (t) async {
      await show(t, student());
      expect(find.text(s['mapping_wait']), findsOneWidget);
      final pid = (await SharedPreferences.getInstance()).getString('pid_token-zone')!;
      expect(find.textContaining(nickname(pid, 'ka')), findsOneWidget);
      expect(find.byKey(const Key('zones_map')), findsNothing);
      await show(t, student(left: 100));
      expect(find.byKey(const Key('zones_map')), findsOneWidget);
      expect(find.text(s.f('zones_question', [1, 7])), findsOneWidget);
    });

    testWidgets('every answer is sent at once under its own number; at the end the count', (t) async {
      await show(t, student(left: 300));
      for (var i = 0; i < 7; i++) {
        expect(find.text(s.f('zones_question', [i + 1, 7])), findsOneWidget);
        final zone = shown(t);
        await answer(t, right: i != 2);
        expect(sent, hasLength(i + 1));
        expect(rounds[sent.last['round'] as int]['zone'], zone.id);
        expect(find.text(zone.factKa), findsOneWidget);
        await tap(t, 'zones_next');
      }
      expect({for (final x in sent) x['round']}, hasLength(7));
      expect(find.text(s['zones_done']), findsOneWidget);
      expect(find.text(s.f('zones_right', [6, 7])), findsOneWidget);
      expect(find.textContaining(s['zones_again']), findsOneWidget);
    });

    testWidgets('a page opened again goes on, with no second try; a clearing starts anew', (t) async {
      await show(t, student(left: 300));
      final first = shown(t);
      await answer(t, right: false);
      await t.pumpWidget(const SizedBox());
      await show(t, student(left: 300));
      expect(shown(t).id, isNot(first.id));
      expect(find.text(s.f('zones_question', [2, 7])), findsOneWidget);
      await show(t, student(left: 300), resetAt: 5);
      expect(shown(t).id, first.id);
      expect(find.text(s.f('zones_question', [1, 7])), findsOneWidget);
    });

    testWidgets('when the time is up the rest cannot be answered', (t) async {
      await show(t, student(left: 300));
      await answer(t);
      await show(t, student(left: 0));
      // The explanation stays until it is read.
      expect(find.text(s['contest_finish']), findsOneWidget);
      await tap(t, 'zones_next');
      expect(find.text(s['mapping_time_up']), findsOneWidget);
      expect(find.text(s.f('zones_right', [1, 7])), findsOneWidget);
    });

    testWidgets('without a connection the answers wait and go later', (t) async {
      online = false;
      await show(t, student(left: 300));
      await answer(t);
      expect(find.text(s['contest_sending']), findsOneWidget);
      await tap(t, 'zones_next');
      await answer(t);
      await show(t, student(left: 0));
      await tap(t, 'zones_next');
      expect(find.text(s['emergency_queued']), findsOneWidget);
      online = true;
      await t.pump(const Duration(seconds: 11));
      await settle(t);
      expect(sent, hasLength(2));
      expect(find.text(s.f('zones_right', [2, 7])), findsOneWidget);
    });

    testWidgets('a refused answer says why, and a paused session is passed on', (t) async {
      refuse = 'time_up';
      await show(t, student(left: 300));
      await answer(t);
      expect(find.text(s['contest_sending']), findsNothing);
      expect(find.text(s['time_up']), findsOneWidget);
      refuse = 'session_paused';
      await tap(t, 'zones_next');
      await answer(t);
      expect(stopped, ['paused']);
    });

    /// The zone asked for, by its name.
    Zone asked(String lang) =>
        zones.firstWhere((z) => find.text(S(lang).f('zones_find', [z.name(lang)])).evaluate().isNotEmpty);

    /// Touches the map in the zone, or in the middle of the Atlantic, where there is none.
    Future<void> point(WidgetTester t, Zone? zone) async {
      var at = const Offset(0.358, 0.361);
      if (zone != null) {
        at = [
          for (var y = 0.05; y < 0.95; y += 0.01)
            for (var x = 0.05; x < 0.95; x += 0.01) Offset(x, y),
        ].firstWhere((p) => touch.at(p).any((z) => z.id == zone.id));
      }
      final map = t.getRect(find.byKey(const Key('zones_map')));
      await t.tapAt(map.topLeft + Offset(at.dx * map.width, at.dy * map.height));
      // The map waits for a second touch, which would not be one.
      await t.pump(const Duration(milliseconds: 400));
      await settle(t);
    }

    testWidgets('finding: the place is sent only when checked, and can be changed before', (t) async {
      await show(t, student(find: true));
      expect(find.textContaining(s['zones_how_find']), findsOneWidget);
      await show(t, student(left: 300, find: true));
      expect(t.widget<FilledButton>(find.byKey(const Key('zones_check'))).onPressed, isNull);
      // The zone is not given away: only the plain map is there.
      expect(find.byType(Image), findsOneWidget);
      for (var i = 0; i < 7; i++) {
        expect(find.text(s.f('zones_question', [i + 1, 7])), findsOneWidget);
        expect(find.byKey(const Key('zones_mark')), findsNothing);
        final zone = asked('ka');
        await point(t, null);
        expect(sent, hasLength(i));
        if (i != 2) await point(t, zone);
        expect(find.byKey(const Key('zones_mark')), findsOneWidget);
        await tap(t, 'zones_check');
        expect(sent, hasLength(i + 1));
        expect(toFind[sent.last['round'] as int]['zone'], zone.id);
        final answer = sent.last['answer'] as Map;
        expect(answer.keys, ['x', 'y', 'near']);
        expect(answer['near'], inInclusiveRange(0.001, ZoneTouch.maxNear));
        expect(find.text(s.f(i == 2 ? 'zones_find_no' : 'rings_yes', [zone.ka])), findsOneWidget);
        expect(find.byType(Image), findsNWidgets(2));
        // No more touches after the answer.
        await point(t, null);
        expect(sent, hasLength(i + 1));
        await tap(t, 'zones_next');
      }
      expect(find.text(s['zones_done']), findsOneWidget);
      expect(find.text(s.f('zones_right', [6, 7])), findsOneWidget);
      expect(find.textContaining(s['zones_again']), findsOneWidget);
    });

    testWidgets('finding: a page opened again goes on; a clearing starts anew without the mark', (t) async {
      await show(t, student(left: 300, find: true));
      final first = asked('ka');
      await point(t, null);
      await tap(t, 'zones_check');
      await t.pumpWidget(const SizedBox());
      await show(t, student(left: 300, find: true));
      expect(asked('ka').id, isNot(first.id));
      await point(t, null);
      await show(t, student(left: 300, find: true), resetAt: 5);
      expect(asked('ka').id, first.id);
      expect(find.byKey(const Key('zones_mark')), findsNothing);
    });

    testWidgets('relief: bright while the zone is to be found, pale under a zone in colour', (t) async {
      List<int> sizes() => [
        for (final i in t.widgetList<Image>(find.byType(Image))) (i.image as MemoryImage).bytes.length,
      ];
      int size(String name) => File('assets/zones/$name.webp').lengthSync();
      await show(t, {...student(left: 300, find: true), 'relief': true});
      final zone = asked('ka');
      expect(sizes(), [size('relief')]);
      expect(find.text(s['zones_relief_key']), findsOneWidget);
      expect(find.textContaining('OpenTopoMap'), findsOneWidget);
      await point(t, zone);
      await tap(t, 'zones_check');
      expect(sizes(), [size('relief_pale'), size(zone.id)]);
      expect(sent.single['answer'], isNot(contains('relief')));
    });

    testWidgets('finding: a way of playing from a newer version asks to update', (t) async {
      await show(t, {...student(left: 300, find: true), 'mode': 'new'});
      expect(find.text(s['contest_other_version']), findsOneWidget);
    });

    testWidgets('a zone this version does not know: asks to update', (t) async {
      await show(t, {
        ...student(left: 300),
        'rounds': [
          {
            'zone': 'new',
            'choices': ['new', 'taiga', 'ice', 'desert'],
          },
        ],
      });
      expect(find.text(s['contest_other_version']), findsOneWidget);
    });

    for (final (size, text) in const [(Size(320, 568), 1.0), (Size(360, 740), 2.0), (Size(740, 360), 1.0)]) {
      for (final lang in ['ka', 'en']) {
        testWidgets('fits $size at $text, $lang', (t) async {
          await show(t, student(), size: size, text: text, lang: lang);
          expect(t.takeException(), isNull);
          await show(t, student(left: 300), size: size, text: text, lang: lang);
          for (var i = 0; i < 7; i++) {
            expect(t.takeException(), isNull);
            await answer(t, right: false);
            expect(t.takeException(), isNull);
            await tap(t, 'zones_next');
          }
          expect(find.byKey(const Key('contest_total')), findsOneWidget);
          expect(t.takeException(), isNull);
        });

        testWidgets('finding fits $size at $text, $lang', (t) async {
          await show(t, student(find: true), size: size, text: text, lang: lang);
          expect(t.takeException(), isNull);
          await show(t, student(left: 300, find: true), size: size, text: text, lang: lang);
          for (var i = 0; i < 7; i++) {
            await point(t, i.isEven ? asked(lang) : null);
            expect(t.takeException(), isNull);
            await tap(t, 'zones_check');
            expect(t.takeException(), isNull);
            await tap(t, 'zones_next');
          }
          expect(find.byKey(const Key('contest_total')), findsOneWidget);
          expect(t.takeException(), isNull);
        });
      }
    }
  });

  testWidgets('setup: a contest gives back its settings', (t) async {
    t.view.physicalSize = const Size(800, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Object? got;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => got = await gameModule('zones')!.setup(context, s, 'ka'),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.byType(ZonesSetupPage), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('zones_level_hard')));
    await t.tap(find.byKey(const Key('zones_level_hard')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('zones_play')));
    await t.pumpAndSettle();
    final settings = (got! as Map)['zones'] as Map;
    expect(settings.containsKey('mode'), isFalse);
    expect(settings.containsKey('relief'), isFalse);
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.text(s['zones_find_sight']), findsNothing);
    await t.tap(find.byKey(const Key('zones_mode_find')));
    await t.pumpAndSettle();
    expect(find.text(s['zones_find_sight']), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('zones_map_relief')));
    await t.tap(find.byKey(const Key('zones_map_relief')));
    await t.pumpAndSettle();
    expect(find.text(s['zones_ground_relief_hint']), findsOneWidget);
    await t.tap(find.byKey(const Key('zones_play')));
    await t.pumpAndSettle();
    expect(((got! as Map)['zones'] as Map)['mode'], 'find');
    expect(((got! as Map)['zones'] as Map)['relief'], isTrue);
    expect(settings['level'], 'hard');
    expect(settings['rounds'], hasLength(12));
  });

  testWidgets('teacher: the leaderboard, and the zones by name only when the time is up', (t) async {
    final now = deviceSeconds();
    Map<String, dynamic> row(String pid, int round, int score, int at) => {
      'id': 'r-$pid-$round',
      'participantId': pid,
      'round': round,
      'answer': {'pick': 'taiga'},
      'score': score,
      'createdAt': at,
    };
    final rows = [
      row('par-0000-aaaa', 0, 0, now - 90),
      row('par-0000-bbbb', 0, 100, now - 80),
      row('par-0000-bbbb', 1, 100, now - 60),
    ];
    final first = zones.firstWhere((z) => z.id == rounds[0]['zone']).ka;
    t.view.physicalSize = const Size(360, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'lang': 'ka'});
    final appSettings = Settings();
    await t.runAsync(appSettings.load);
    for (final left in [100, -5]) {
      final session = {
        'id': 's1',
        'name': 'VII',
        'game': 'zones',
        'status': 'open',
        'rev': 1,
        'archived': false,
        'settings': {...quiz, if (left > 0) 'relief': true, 'startedAt': now - 120, 'endsAt': now + left},
        'createdAt': 1,
        'now': now,
      };
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({'changed': true, 'session': session, 'responses': rows}),
          200,
          headers: {'content-type': 'application/json'},
        ),
      );
      await http.runWithClient(() async {
        final page = gameModule('zones')!.teacherSession(appSettings, SessionInfo.fromJson(session));
        expect(page, isA<TurningSessionPage>());
        await t.pumpWidget(MaterialApp(home: page));
        await t.pump(const Duration(milliseconds: 100));
        await t.pump(const Duration(milliseconds: 100));
      }, () => client);
      expect(find.textContaining(s['zones_mode_guess']), findsOneWidget);
      expect(find.textContaining(s['zones_ground_relief']), left > 0 ? findsOneWidget : findsNothing);
      final top = find.byKey(const Key('contest_rank_0'));
      expect(find.descendant(of: top, matching: find.text(nickname('par-0000-bbbb', 'ka'))), findsOneWidget);
      expect(find.descendant(of: top, matching: find.textContaining(s.f('zones_answered', [2, 7]))), findsOneWidget);
      expect(find.descendant(of: top, matching: find.text('200')), findsOneWidget);
      expect(find.textContaining(s.f('turning_moves', [0])), findsNothing);
      await t.tap(find.text(s['zones_by_question']));
      await t.pump();
      final question = find.byKey(const Key('contest_round_0'));
      expect(find.descendant(of: question, matching: find.text(s.f('zones_right', [1, 2]))), findsOneWidget);
      expect(find.descendant(of: question, matching: find.text(first)), left > 0 ? findsNothing : findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    }
  });
}
