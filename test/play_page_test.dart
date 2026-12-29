import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/home_page.dart';
import 'package:geoclass/main.dart';
import 'package:geoclass/play_page.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/turning/turning_setup_page.dart';
import 'package:geoclass/zones/zones_setup_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// `/play`: the one-screen games for a visitor who has neither a teacher's key nor a session.
void main() {
  Future<void> show(WidgetTester t, {Size size = const Size(360, 640), String lang = 'ka', double text = 1}) async {
    SharedPreferences.setMockInitialValues({'lang': lang});
    final settings = Settings();
    await settings.load();
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const SizedBox()); // Else the pages opened before stay.
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: PlayPage(settings: settings),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> open(WidgetTester t, String key) async {
    await t.ensureVisible(find.byKey(Key(key)));
    await t.tap(find.byKey(Key(key)));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  }

  test('the page has its own address', () {
    for (final name in ['/play', '/#/play', '/play/', 'https://geoclass.qgis.ge/#/play']) {
      expect(isPlayRoute(name), isTrue, reason: name);
    }
    for (final name in ['/', null, '/play/x', '/join/play', '/areas']) {
      expect(isPlayRoute(name), isFalse, reason: '$name');
    }
  });

  testWidgets('the address opens it without a key, and "/" is still the home page', (t) async {
    SharedPreferences.setMockInitialValues({});
    final settings = Settings();
    await settings.load();
    expect(settings.isTeacher, isFalse);
    t.platformDispatcher.defaultRouteNameTestValue = '/play';
    addTearDown(t.platformDispatcher.clearDefaultRouteNameTestValue);
    await t.pumpWidget(App(settings: settings));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(PlayPage), findsOneWidget);
    expect(find.byType(HomePage), findsNothing);

    await t.pumpWidget(const SizedBox());
    t.platformDispatcher.defaultRouteNameTestValue = '/';
    await t.pumpWidget(App(settings: settings));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(HomePage), findsOneWidget);
    expect(find.byType(PlayPage), findsNothing);
  });

  testWidgets('each card opens its game on this screen, not a contest', (t) async {
    await show(t);
    await open(t, 'play_turning');
    var turning = t.widget<TurningSetupPage>(find.byType(TurningSetupPage));
    expect((turning.rings, turning.contest), (false, false));

    await show(t);
    await open(t, 'play_rings');
    turning = t.widget<TurningSetupPage>(find.byType(TurningSetupPage));
    expect((turning.rings, turning.contest), (true, false));

    await show(t);
    await open(t, 'play_zones');
    expect(t.widget<ZonesSetupPage>(find.byType(ZonesSetupPage)).contest, isFalse);
  });

  for (final lang in ['ka', 'en']) {
    testWidgets('fits a small phone with text twice as large: $lang', (t) async {
      await show(t, size: const Size(320, 568), lang: lang, text: 2);
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.byKey(const Key('play_zones')));
      expect(t.takeException(), isNull);
    });
  }

  test('geoclass.qgis.ge/play leads to the page, by a rule the site\'s security policy allows', () {
    final html = File('web/play/index.html').readAsStringSync();
    expect(html, contains('http-equiv="refresh" content="0; url=/#/play"'));
    expect(html, contains('href="/#/play"'));
    expect(html, isNot(contains('<script')));
  });
}
