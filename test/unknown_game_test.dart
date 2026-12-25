import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/coordinates_play.dart';
import 'package:geoclass/coordinates_session_page.dart';
import 'package:geoclass/games/registry.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/models.dart';
import 'package:geoclass/session_page.dart';
import 'package:geoclass/sessions/session_widgets.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/student_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A session of a game newer than this app: it must say so, not open the coordinates game with nothing in it.
void main() {
  for (final lang in ['ka', 'en']) {
    final s = S(lang);

    Future<void> student(WidgetTester t, String game, {Size size = const Size(800, 1600), double text = 1}) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final reply = {
        'name': 'VII',
        'game': game,
        'status': 'open',
        'settings': {'tasks': <Object>[]},
        'now': deviceSeconds(),
      };
      await http.runWithClient(
        () async {
          await t.pumpWidget(
            MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
                child: child!,
              ),
              home: StudentPage(settings: Settings()..lang = lang, token: 'token-new'),
            ),
          );
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
          await t.pump();
          await t.pump(const Duration(milliseconds: 50));
        },
        () => MockClient(
          (_) async => http.Response(jsonEncode(reply), 200, headers: {'content-type': 'application/json'}),
        ),
      );
    }

    testWidgets('student, $lang: asks to update', (t) async {
      await student(t, 'game-of-tomorrow');
      expect(find.text(s['game_unknown']), findsOneWidget);
      expect(find.text(s['game_unknown_student']), findsOneWidget);
      expect(find.byType(CoordinatesPlay), findsNothing);
    });

    testWidgets('student, $lang: fits a small phone at large text', (t) async {
      await student(t, 'game-of-tomorrow', size: const Size(320, 480), text: 2);
      expect(find.text(s['game_unknown']), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('teacher, $lang: asks to update, and the way back is there', (t) async {
      final session = SessionInfo(
        id: 's1',
        name: 'VII a',
        game: 'game-of-tomorrow',
        status: 'open',
        rev: 0,
        createdAt: 0,
        archived: false,
      );
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute<void>(builder: (_) => sessionPageFor(Settings()..lang = lang, session))),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      expect(find.text('VII a'), findsOneWidget);
      expect(find.text(s['game_unknown']), findsOneWidget);
      expect(find.text(s['game_unknown_teacher']), findsOneWidget);
      expect(find.byType(CoordinatesSessionPage), findsNothing);
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
    });
  }

  test('in the list it is a new game, not a code', () {
    expect(gameTitle(const S('ka'), 'game-of-tomorrow'), 'ახალი თამაში');
    expect(gameTitle(const S('en'), 'game-of-tomorrow'), 'New game');
    for (final g in [...pickableGames(), ...screenGames]) {
      expect(gameTitle(const S('en'), g), isNot(anyOf('New game', startsWith('game_'))), reason: g);
    }
  });

  test('the coordinates game itself still opens', () {
    final session = SessionInfo(
      id: 's1',
      name: 'VII a',
      game: 'coordinates',
      status: 'open',
      rev: 0,
      createdAt: 0,
      archived: false,
    );
    expect(sessionPageFor(Settings(), session), isA<CoordinatesSessionPage>());
  });
}
