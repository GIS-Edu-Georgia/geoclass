// "Mystery country" with phones: the teacher's page and the teams' phones on one server, played together.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/api.dart';
import 'package:geoclass/games/game.dart';
import 'package:geoclass/games/registry.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/models.dart';
import 'package:geoclass/mystery/mystery.dart';
import 'package:geoclass/mystery/mystery_play.dart';
import 'package:geoclass/mystery/mystery_screen_page.dart';
import 'package:geoclass/mystery/mystery_session_page.dart';
import 'package:geoclass/mystery/mystery_setup_page.dart';
import 'package:geoclass/sessions/create_session_page.dart';
import 'package:geoclass/settings.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const s = S('ka');

/// Stands in for the Worker: the same rules (held to the server's by test/fixtures/mystery_rules.json), its
/// addresses and its refusals (worker/src/index.ts: playStudent, playTeacher).
class FakeServer {
  final List<MysteryCountry> all;
  final List<String> secrets;
  late Mystery game;
  int n = 0, rev = 1, joins = 0;
  String status = 'open';
  final seen = <String>{};

  /// What to do with the next requests instead of answering, by path.
  http.Response? Function(http.Request)? trouble;

  /// How long the answer of a join is on its way.
  Duration slow = Duration.zero;

  /// Takes the next move but loses the reply.
  bool loseReply = false;

  FakeServer(this.all, this.secrets, {List<String> teams = const ['ა', 'ბ', 'გ']}) {
    game = Mystery(teams, [for (final id in secrets) all.firstWhere((c) => c.id == id)], {for (final c in all) c.id});
  }

  Map<String, dynamic> _common() => {
    'n': n,
    'teams': game.teams,
    'round': game.round,
    'turn': game.turn,
    'acted': game.acted,
    'phase': game.phase.name,
    'scores': game.scores,
    'steps': [
      for (final x in game.steps) {'team': x.team, 'kind': x.kind, 'what': x.what, 'yes': x.yes},
    ],
    'foundBy': game.foundBy,
    'capitalFound': game.capitalFound,
  };
  Map<String, dynamic> forPhone() => {
    ..._common(),
    'rounds': secrets.length,
    if (game.phase != MysteryPhase.play) 'country': game.secret.id,
  };
  Map<String, dynamic> session() => {
    'id': 's1',
    'name': 'გაკვეთილი',
    'game': 'mystery',
    'status': status,
    'rev': rev,
    'archived': false,
    'settings': {..._common(), 'secrets': secrets, 'random': true, 'done': <String>[]},
    'createdAt': 1,
    'now': 1,
  };

  static http.Response _json(Object o, [int code = 200]) => http.Response.bytes(utf8.encode(jsonEncode(o)), code);

  late final client = MockClient((r) async {
    if (trouble?.call(r) case final no?) return no;
    final path = r.url.path.replaceFirst('/api/', '');
    final body = r.body.isEmpty ? const <String, dynamic>{} : jsonDecode(r.body) as Map<String, dynamic>;
    Map<String, dynamic> phone() => {'status': status, 'settings': forPhone(), 'now': 1};
    if (path == 'join') {
      joins++;
      final answer = _json({'name': 'გაკვეთილი', 'game': 'mystery', ...phone()});
      if (slow > Duration.zero) await Future<void>.delayed(slow);
      return answer;
    }
    if (path == 'play' || path == 'sessions/s1/play') {
      final teacher = path != 'play';
      Map<String, dynamic> state() => teacher ? {'session': session()} : phone();
      final id = body['moveId'] as String;
      if (seen.contains(id)) return _json({'ok': true, 'duplicate': true, ...state()});
      if (status != 'open') return _json({'error': 'session_$status', ...state()}, 409);
      if (body['n'] != n) return _json({'error': 'moved_on', ...state()}, 409);
      if (!teacher && body['team'] != game.turn) return _json({'error': 'not_your_turn', ...state()}, 409);
      if (!game.act(body['move'] as Map<String, dynamic>)) return _json({'error': 'bad_turn', ...state()}, 409);
      seen.add(id);
      n++;
      rev++;
      if (loseReply) {
        loseReply = false;
        throw http.ClientException('lost');
      }
      return _json({'ok': true, 'duplicate': false, ...state()});
    }
    if (r.method == 'PATCH') {
      status = body['status'] as String;
      rev++;
      return _json({'session': session()});
    }
    return _json({'changed': true, 'session': session(), 'responses': <Object>[]});
  });
}

void main() {
  final all = parseMystery(
    File('assets/mystery/countries.json').readAsStringSync(),
    File('assets/mystery/heritage.json').readAsStringSync(),
    File('assets/countries.json').readAsStringSync(),
  );
  late FakeServer server;
  setUp(() {
    SharedPreferences.setMockInitialValues({'lang': 'ka'});
    server = FakeServer(all, ['PER', 'FRA']);
  });

  Widget phone(String token, {String status = 'open'}) => MysteryPlay(
    key: ValueKey(token),
    load: () async => all,
    status: status,
    ctx: PlayContext(
      s: s,
      lang: 'ka',
      token: token,
      settings: server.forPhone(),
      now: 1,
      resetAt: 0,
      api: Api(client: server.client),
      onStopped: (_) {},
    ),
  );

  Future<void> open(WidgetTester t, Widget home, {Size size = const Size(400, 1400), double text = 1}) async {
    for (final font in ['Roboto', 'NotoSansGeorgian']) {
      await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font-Regular.ttf'))).load();
    }
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(
      MaterialApp(
        key: UniqueKey(), // nothing stays from the page before
        theme: ThemeData(fontFamily: 'Roboto', fontFamilyFallback: const ['NotoSansGeorgian']),
        home: home,
      ),
    );
    await t.pump();
    await t.pump();
  }

  Widget page(Widget body) => Scaffold(body: SafeArea(child: body));
  Finder at(String where, String key) => find.descendant(of: find.byKey(Key(where)), matching: find.byKey(Key(key)));

  Future<void> press(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(f);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }

  Future<void> pick(WidgetTester t, String search, String id) async {
    await t.enterText(find.byKey(const Key('mystery_search')), search);
    await t.pump();
    await press(t, find.byKey(Key('mystery_pick_$id')));
    await press(t, find.byKey(const Key('mystery_pick_ok')));
  }

  String said(WidgetTester t, Finder f) => t.widget<Text>(f).data!;

  testWidgets('a phone chooses its team once and keeps it', (t) async {
    await open(t, page(phone('one')));
    expect(find.text(s['mystery_team_pick']), findsOneWidget);
    await press(t, find.byKey(const Key('mystery_pick_team_1')));
    expect(said(t, find.byKey(const Key('mystery_mine'))), contains(s.f('mystery_team_mine', ['ბ'])));
    await open(t, const SizedBox());
    await open(t, page(phone('one')));
    expect(find.text(s['mystery_team_pick']), findsNothing);
    await press(t, find.byKey(const Key('mystery_change')));
    expect(find.text(s['mystery_team_pick']), findsOneWidget);
    await open(t, const SizedBox());
  });

  testWidgets('the team whose turn it is has the buttons; the others see the clues and wait', (t) async {
    SharedPreferences.setMockInitialValues({'mystery_team_one': 0, 'mystery_team_two': 1});
    await open(
      t,
      page(
        Row(
          children: [
            Expanded(child: phone('one')),
            Expanded(child: phone('two')),
          ],
        ),
      ),
      size: const Size(800, 1400),
    );
    expect(said(t, at('one', 'mystery_turn')), s.f('mystery_turn_yours', ['ა']));
    expect(said(t, at('two', 'mystery_turn')), s.f('mystery_turn', ['ა']));
    expect(at('two', 'mystery_guess'), findsNothing);
    for (final key in ['mystery_yes', 'mystery_peek', 'mystery_end', 'mystery_fix']) {
      expect(find.byKey(Key(key)), findsNothing, reason: '$key is the teacher\'s');
    }
    await t.tap(at('two', 'mystery_card_sea'), warnIfMissed: false);
    await t.pump();
    expect(server.n, 0);

    await press(t, at('one', 'mystery_card_sea'));
    expect(server.game.opened, {'sea': true});
    await t.pump(const Duration(seconds: 8));
    await t.pump();
    expect(said(t, at('two', 'mystery_worth')), s.f('mystery_worth', [1, 4]));

    // Found: the phones get the country only now, and only the finder answers about the capital.
    expect(find.textContaining('პერუ'), findsNothing);
    await press(t, at('one', 'mystery_guess'));
    await pick(t, 'პერუ', 'PER');
    await t.pump(const Duration(seconds: 8));
    await t.pump();
    expect(find.text(s.f('mystery_found', ['ა', 'პერუ'])), findsNWidgets(2));
    expect(at('two', 'mystery_capital'), findsNothing);
    await press(t, at('one', 'mystery_capital'));
    await pick(t, 'ლიმა', 'Lima');
    await t.pump(const Duration(seconds: 8));
    await t.pump();
    expect(find.text(s.f('mystery_by', ['ა', 5])), findsNWidgets(2));
    expect(find.byKey(const Key('mystery_next')), findsNothing);
    expect(find.byKey(const Key('mystery_wait_next')), findsNWidgets(2));
    await open(t, const SizedBox());
  });

  testWidgets('a move whose reply was lost is sent again and counts once', (t) async {
    SharedPreferences.setMockInitialValues({'mystery_team_one': 0});
    await open(t, page(phone('one')));
    server.loseReply = true;
    await press(t, find.byKey(const Key('mystery_card_sea')));
    await t.pump(const Duration(seconds: 2));
    await t.pump();
    expect(server.n, 1);
    expect(said(t, find.byKey(const Key('mystery_worth'))), s.f('mystery_worth', [1, 4]));
    expect(find.byType(SnackBar), findsNothing);
    await open(t, const SizedBox());
  });

  testWidgets('a move made on an old state is refused, and the new state is there at once', (t) async {
    SharedPreferences.setMockInitialValues({'mystery_team_one': 0});
    await open(t, page(phone('one')));
    server.game.act({'do': 'pass'});
    server.n++;
    await press(t, find.byKey(const Key('mystery_card_sea')));
    expect(server.game.opened, isEmpty);
    expect(find.text(s.f('failed', [s['moved_on']])), findsOneWidget);
    expect(said(t, find.byKey(const Key('mystery_turn'))), s.f('mystery_turn', ['ბ']));
    await open(t, const SizedBox());
  });

  testWidgets('an old answer that comes late does not undo a newer one', (t) async {
    SharedPreferences.setMockInitialValues({'mystery_team_one': 0});
    await open(t, page(phone('one')));
    server.slow = const Duration(seconds: 2);
    await t.pump(const Duration(seconds: 3));
    expect(server.joins, 1, reason: 'asked, and on its way');
    await press(t, find.byKey(const Key('mystery_card_sea')));
    await t.pump(const Duration(seconds: 1, milliseconds: 500));
    await t.pump();
    expect(said(t, find.byKey(const Key('mystery_worth'))), s.f('mystery_worth', [1, 4]));
    await open(t, const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('a pause keeps the game on the screen, and it goes on by itself', (t) async {
    SharedPreferences.setMockInitialValues({'mystery_team_one': 0});
    server.status = 'paused';
    await open(t, page(phone('one', status: 'paused')));
    expect(said(t, find.byKey(const Key('mystery_turn'))), s['duel_paused']);
    expect(find.text(s['mystery_do']), findsNothing, reason: 'nothing can be done now');
    expect(t.widget<ButtonStyleButton>(find.byKey(const Key('mystery_pass'))).enabled, isFalse);
    server.status = 'open';
    await t.pump(const Duration(seconds: 15));
    await t.pump();
    expect(said(t, find.byKey(const Key('mystery_turn'))), s.f('mystery_turn_yours', ['ა']));
    server.status = 'closed';
    await t.pump(const Duration(seconds: 3));
    await t.pump();
    expect(find.text(s['session_closed']), findsOneWidget);
    final asked = server.joins;
    await t.pump(const Duration(minutes: 5));
    expect(server.joins, asked, reason: 'a closed session is not asked for again');
  });

  testWidgets('hidden, a phone asks for nothing; back again, it asks at once', (t) async {
    SharedPreferences.setMockInitialValues({'mystery_team_one': 0});
    await open(t, page(phone('one')));
    for (final x in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
      t.binding.handleAppLifecycleStateChanged(x);
    }
    await t.pump(const Duration(minutes: 5));
    expect(server.joins, 0);
    for (final x in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(x);
    }
    await t.pump();
    expect(server.joins, 1);
    await open(t, const SizedBox());
  });

  testWidgets('a server that refuses is asked less and less, and the one screen is advised', (t) async {
    SharedPreferences.setMockInitialValues({'mystery_team_one': 0});
    await open(t, page(phone('one')));
    var asked = 0;
    // What Cloudflare itself answers when the limit of the day is used up: not JSON.
    server.trouble = (_) {
      asked++;
      return http.Response('<html>error 1027</html>', 429);
    };
    // 3 s, then after each error 3, 6, 12, 30, 30.
    await t.pump(const Duration(seconds: 3));
    await t.pump();
    expect(asked, 1);
    expect(find.byKey(const Key('mystery_trouble')), findsNothing, reason: 'once is nothing');
    for (final wait in [3, 6, 12, 30, 30]) {
      final before = asked;
      await t.pump(Duration(seconds: wait - 1));
      await t.pump();
      expect(asked, before, reason: 'too early for $wait');
      await t.pump(const Duration(seconds: 1));
      await t.pump();
      expect(asked, before + 1, reason: '$wait');
    }
    expect(find.byKey(const Key('mystery_trouble')), findsOneWidget);
    expect(find.byKey(const Key('mystery_turn')), findsOneWidget, reason: 'the game stays');
    server.trouble = null;
    await t.pump(const Duration(seconds: 30));
    await t.pump();
    expect(find.byKey(const Key('mystery_trouble')), findsNothing);
    await open(t, const SizedBox());
  });

  testWidgets('a link that no longer works, and a game that can\'t be read, say so', (t) async {
    SharedPreferences.setMockInitialValues({'mystery_team_one': 0});
    await open(t, page(phone('one')));
    server.trouble = (_) => http.Response('{"error":"not_found"}', 404);
    await t.pump(const Duration(seconds: 3));
    await t.pump();
    expect(find.text(s['session_gone']), findsOneWidget);
    server.game.act({'do': 'end'});
    await open(
      t,
      page(
        MysteryPlay(
          load: () async => all,
          ctx: PlayContext(
            s: s,
            lang: 'ka',
            token: 'one',
            settings: {...server.forPhone(), 'country': 'XXX'},
            now: 1,
            resetAt: 0,
            api: Api(client: server.client),
            onStopped: (_) {},
          ),
        ),
      ),
    );
    expect(find.text(s['session_unreadable']), findsOneWidget);
    await open(t, const SizedBox());
  });

  test('how long a phone waits', () {
    MysteryOnline game([String status = 'open']) => MysteryOnline.of(server.forPhone(), status)!;
    int wait(int? team, {String status = 'open', int errors = 0}) =>
        mysteryWait(game(status), team, errors: errors).inSeconds;
    expect([wait(0), wait(1), wait(null)], [3, 8, 8]);
    expect(wait(0, status: 'paused'), 15);
    expect([for (var i = 1; i < 7; i++) wait(0, errors: i)], [3, 6, 12, 30, 30, 30]);
    server.game.act({'do': 'end'});
    expect([wait(0), wait(1)], [15, 15], reason: 'between rounds');
  });

  for (final (name, size, text) in [
    ('a small phone with twice as large text', const Size(320, 640), 2.0),
    ('a phone on its side', const Size(740, 360), 1.0),
  ]) {
    testWidgets('everything fits on $name', (t) async {
      await open(t, page(phone('one')), size: size, text: text);
      expect(t.takeException(), isNull);
      await press(t, find.byKey(const Key('mystery_pick_team_0')));
      await press(t, find.byKey(const Key('mystery_card_sea')));
      expect(t.takeException(), isNull);
      await open(t, const SizedBox());
    });
  }

  group('the teacher', () {
    late Settings settings;
    Future<void> teach(WidgetTester t, {Widget? beside, Size size = const Size(1200, 1400)}) async {
      settings = Settings();
      await t.runAsync(settings.load);
      final mine = MysterySessionPage(
        key: const ValueKey('teacher'),
        settings: settings,
        session: SessionInfo.fromJson(server.session()),
        load: () async => all,
      );
      await open(
        t,
        beside == null
            ? mine
            : Row(
                children: [
                  Expanded(child: mine),
                  SizedBox(width: 400, child: page(beside)),
                ],
              ),
        size: size,
      );
    }

    testWidgets('the page and a phone play one game together', (t) async {
      SharedPreferences.setMockInitialValues({'lang': 'ka', 'mystery_team_two': 1});
      await http.runWithClient(() async {
        await teach(t, beside: phone('two'));
        expect(find.byKey(const Key('mystery_before')), findsOneWidget);
        expect(find.textContaining('პერუ'), findsNothing, reason: 'hidden until held');
        final hold = await t.startGesture(t.getCenter(at('teacher', 'mystery_peek_all')));
        await t.pump();
        expect(find.text('1. პერუ\n2. საფრანგეთი'), findsOneWidget);
        await hold.up();

        // The first team has no phone: the teacher moves for it.
        await press(t, at('teacher', 'mystery_yes'));
        expect(find.byKey(const Key('mystery_before')), findsNothing);
        await press(t, at('teacher', 'mystery_pass'));
        await t.pump(const Duration(seconds: 8));
        await t.pump();
        expect(said(t, at('two', 'mystery_turn')), s.f('mystery_turn_yours', ['ბ']));
        expect(said(t, at('two', 'mystery_last')), s.f('mystery_last', ['კი', 'ა']));

        await press(t, at('two', 'mystery_card_sea'));
        await t.pump(const Duration(seconds: 3));
        await t.pump();
        expect(said(t, at('teacher', 'mystery_worth')), s.f('mystery_worth', [1, 4]));

        await press(t, at('teacher', 'mystery_pause'));
        expect(server.status, 'paused');
        expect(said(t, at('teacher', 'mystery_turn')), s['duel_paused']);
        await press(t, at('teacher', 'mystery_pause'));
        expect(server.status, 'open');

        await press(t, at('teacher', 'mystery_end'));
        await press(t, find.byKey(const Key('mystery_sure')));
        await press(t, at('teacher', 'mystery_next'));
        expect(server.game.round, 1);
        expect(said(t, at('teacher', 'mystery_round')), s.f('mystery_round', [2, 2]));
        await t.pump(const Duration(seconds: 15));
        await t.pump();
        expect(said(t, at('two', 'mystery_mine')), contains(s.f('mystery_round', [2, 2])));
        expect(t.takeException(), isNull);
        await open(t, const SizedBox());
      }, () => server.client);
    });

    testWidgets('a team that was quicker: its move is shown, the teacher\'s is not taken', (t) async {
      await http.runWithClient(() async {
        await teach(t);
        server.game.act({'do': 'card', 'card': 'sea'});
        server.n++;
        server.rev++;
        await press(t, find.byKey(const Key('mystery_yes')));
        expect(server.game.lastQuestion, isNull);
        expect(said(t, find.byKey(const Key('mystery_worth'))), s.f('mystery_worth', [1, 4]));
        expect(find.text(s.f('failed', [s['moved_on']])), findsOneWidget);
        await open(t, const SizedBox());
      }, () => server.client);
    });

    testWidgets('a server that refuses: the teacher is told about the one screen', (t) async {
      await http.runWithClient(() async {
        await teach(t);
        server.trouble = (_) => http.Response('<html>error 1027</html>', 429);
        await t.pump(const Duration(seconds: 3));
        await t.pump();
        expect(find.byKey(const Key('mystery_trouble')), findsOneWidget);
        await open(t, const SizedBox());
      }, () => server.client);
    });
  });

  testWidgets('picking the game asks how to play: a session for phones, or the one screen', (t) async {
    expect(screenGames, ['duel']);
    Map<String, dynamic>? fields;
    Future<void> ask() => open(
      t,
      CreateSessionPage(
        s: s,
        api: Api(client: server.client),
      ),
      size: const Size(900, 2400),
    );
    await ask();
    await press(t, find.text(s['game_mystery']));
    expect(find.text(s['mystery_mode_phones']), findsOneWidget);
    await press(t, find.text(s['mystery_mode_screen']));
    await t.pumpAndSettle();
    expect(t.widget<MysterySetupPage>(find.byType(MysterySetupPage)).screen, isTrue);
    expect(find.text(s['mystery_names_note']), findsOneWidget);

    await open(t, const SizedBox());
    await open(
      t,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => fields = await gameModule('mystery')!.setup(context, s, 'ka'),
          child: const Text('open'),
        ),
      ),
      size: const Size(500, 1400),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.text(s['mystery_names_note']), findsNothing, reason: 'in a session the names are sent');
    expect(find.text(s['mystery_names_note_phones']), findsOneWidget);
    await t.enterText(find.byKey(const Key('mystery_name_0')), ' არწივები ');
    await press(t, find.byKey(const Key('mystery_play')));
    await t.pumpAndSettle();
    expect(find.byType(MysteryScreenPage), findsNothing);
    expect(fields, {
      'mystery': {
        'teams': ['არწივები', 'გუნდი 2'],
        'rounds': 5,
      },
    });
  });
}
