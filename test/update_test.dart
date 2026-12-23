import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/app_version.dart';
import 'package:geoclass/home_page.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/settings_page.dart';
import 'package:geoclass/update.dart';
import 'package:geoclass/update_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How people get a new version: the page in the settings, and the notice on the site.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void size(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  test('the version the app says is the one it is built with', () {
    final version = RegExp(r'^version: (\S+)', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())![1];
    expect(appVersion, version);
  });

  test('newer is by number, and the build number counts', () {
    expect(isNewer('1.5.1+18', than: '1.5.0+17'), isTrue);
    expect(isNewer('1.10.0+30', than: '1.9.0+29'), isTrue);
    expect(isNewer('1.5.0+18', than: '1.5.0+17'), isTrue);
    expect(isNewer('1.5.0+17', than: '1.5.0+17'), isFalse);
    // A saved copy of an older version.json, from the service worker.
    expect(isNewer('1.4.0+99', than: '1.5.0+17'), isFalse);
    expect(isNewer('nonsense', than: '1.5.0+17'), isFalse);
  });

  group('asking the site for its version', () {
    Future<String?> ask(Future<http.Response> Function(http.Request) answer) =>
        newerVersion(client: MockClient(answer), current: '1.5.0+17');

    test('a newer one is named', () async {
      late Uri asked;
      final found = await ask((r) async {
        asked = r.url;
        return http.Response('{"app_name":"geoclass","version":"1.6.0","build_number":"20"}', 200);
      });
      expect(found, '1.6.0');
      // No query: the service worker would keep a copy for each.
      expect(asked.path, '/version.json');
      expect(asked.hasQuery, isFalse);
    });

    test('the same one, an error or no connection is nothing', () async {
      expect(await ask((_) async => http.Response('{"version":"1.5.0","build_number":"17"}', 200)), isNull);
      expect(await ask((_) async => http.Response('gone', 500)), isNull);
      expect(await ask((_) async => http.Response('<html>', 200)), isNull);
      expect(await ask((_) async => http.Response('[]', 200)), isNull);
      expect(await ask((_) async => throw http.ClientException('offline')), isNull);
    });
  });

  group('the notice', () {
    Widget app(Future<String?> Function() check, {VoidCallback? refresh, bool web = true}) => MaterialApp(
      home: UpdateNotice(
        s: const S('ka'),
        web: web,
        check: check,
        refresh: refresh ?? () {},
        child: const Scaffold(body: Text('home')),
      ),
    );
    final notice = find.byKey(const Key('update_notice'));

    testWidgets('comes while the page is open, and only its button loads the page again', (tester) async {
      String? newer;
      var refreshed = 0;
      await tester.pumpWidget(app(() async => newer, refresh: () => refreshed++));
      await tester.pump();
      expect(notice, findsNothing);

      newer = '1.6.0';
      await tester.pump(updateCheckEvery);
      await tester.pump();
      expect(notice, findsOneWidget);
      expect(find.text('home'), findsOneWidget);
      expect(refreshed, 0);

      await tester.tap(find.byKey(const Key('update_refresh')));
      expect(refreshed, 1);
    });

    testWidgets('coming back to the tab asks again, but not each time', (tester) async {
      var asked = 0;
      await tester.pumpWidget(
        app(() async {
          asked++;
          return null;
        }),
      );
      await tester.pump();
      expect(asked, 1);
      void back() {
        for (final x in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
          tester.binding.handleAppLifecycleStateChanged(x);
        }
      }

      back();
      await tester.pump();
      expect(asked, 1);
      await tester.pump(const Duration(minutes: 6));
      back();
      await tester.pump();
      expect(asked, 2);
    });

    testWidgets('the Android app never asks: Play updates it', (tester) async {
      var asked = 0;
      await tester.pumpWidget(
        app(() async {
          asked++;
          return '9.9.9';
        }, web: false),
      );
      await tester.pump(updateCheckEvery);
      await tester.pump();
      expect(asked, 0);
      expect(notice, findsNothing);
    });

    testWidgets('it is on the home page, so never over a game', (tester) async {
      SharedPreferences.setMockInitialValues({'lang': 'ka'});
      final settings = Settings();
      await tester.runAsync(settings.load);
      await tester.pumpWidget(MaterialApp(home: HomePage(settings: settings)));
      expect(find.byType(UpdateNotice), findsOneWidget);
    });

    for (final lang in ['ka', 'en']) {
      testWidgets('fits a narrow phone in $lang', (tester) async {
        size(tester, const Size(320, 640));
        await tester.pumpWidget(
          MaterialApp(
            home: UpdateNotice(
              s: S(lang),
              web: true,
              check: () async => '1.6.0',
              refresh: () {},
              child: const Scaffold(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(notice, findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('the page', () {
    for (final lang in ['ka', 'en']) {
      testWidgets('a student finds it in the settings, with the version and the steps, in $lang', (tester) async {
        size(tester, const Size(500, 4200));
        SharedPreferences.setMockInitialValues({'lang': lang});
        final settings = Settings();
        await tester.runAsync(settings.load);
        await tester.pumpWidget(MaterialApp(home: SettingsPage(settings: settings, teacherTools: false)));
        await tester.pump();
        final s = S(lang);
        await tester.tap(find.text(s['update_title']));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(UpdatePage), findsOneWidget);
        expect(find.textContaining(appVersion.split('+').first), findsOneWidget);
        for (final text in ['F5', 'Ctrl + Shift + R', 'Cmd + Shift + R', 'Cmd + Option + R', 'Play']) {
          expect(find.textContaining(text), findsWidgets, reason: text);
        }
        expect(find.text(s['update_warn_game']), findsOneWidget);
        expect(find.text(s['update_warn_data']), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    for (final lang in ['ka', 'en']) {
      testWidgets('fits a narrow phone in $lang', (tester) async {
        size(tester, const Size(360, 2400));
        await tester.pumpWidget(
          MaterialApp(
            home: UpdatePage(s: S(lang), web: true, check: () async => '1.6.0'),
          ),
        );
        await tester.pump();
        expect(find.text(S(lang)['update_warn_data']), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('on the site its button loads the page again, and a newer version is named', (tester) async {
      size(tester, const Size(500, 2000));
      var refreshed = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: UpdatePage(s: const S('ka'), web: true, check: () async => '99.0.0', refresh: () => refreshed++),
        ),
      );
      await tester.pump();
      expect(find.textContaining('99.0.0'), findsOneWidget);
      expect(find.byKey(const Key('update_play')), findsNothing);
      await tester.tap(find.byKey(const Key('update_now')));
      expect(refreshed, 1);
    });

    testWidgets('in the Android app its button opens Play', (tester) async {
      size(tester, const Size(500, 2000));
      await tester.pumpWidget(MaterialApp(home: UpdatePage(s: const S('ka'), web: false)));
      await tester.pump();
      expect(find.byKey(const Key('update_now')), findsNothing);
      expect(find.byKey(const Key('update_play')), findsOneWidget);
      expect('$playUrl', 'https://play.google.com/store/apps/details?id=ge.qgis.geoclass');
    });
  });
}
