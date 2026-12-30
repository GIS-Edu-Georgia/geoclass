import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/home_page.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/play_page.dart';
import 'package:geoclass/privacy_info.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The first page: student or teacher, and the way to the app on Google Play.
void main() {
  final play = find.byKey(const Key('home_play'));

  Future<void> open(WidgetTester tester, {bool? web, bool? released, String lang = 'ka', double scale = 1}) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'lang': lang});
    final settings = Settings();
    await settings.load();
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: const Size(360, 740), textScaler: TextScaler.linear(scale)),
        child: HomePage(settings: settings, web: web, playReleased: released),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('asks nothing: two buttons say it all', (tester) async {
    await open(tester);
    expect(find.text('ვინ ხარ?'), findsNothing);
    expect(find.byKey(const Key('mode_student')), findsOneWidget);
    expect(find.byKey(const Key('mode_teacher')), findsOneWidget);
  });

  test('names no school grade', () {
    expect(const S('ka')['tagline'], 'გეოგრაფიის საკლასო თამაშები');
    expect(const S('en')['tagline'], 'Classroom geography games');
    const files = [
      'web/index.html', 'web/about/index.html', 'web/en/about/index.html', //
      'lib/l10n.dart', 'README.md', 'CITATION.cff',
    ];
    for (final f in files) {
      expect(RegExp('VI–IX|[Gg]rades 6').hasMatch(File(f).readAsStringSync()), isFalse, reason: f);
    }
  });

  testWidgets('the site leads to Google Play once the app is out', (tester) async {
    await open(tester, web: true, released: true);
    expect(play, findsOneWidget);
    // Seen without scrolling on a phone.
    expect(tester.getRect(play).bottom, lessThan(740));
    expect(find.text('ჩამოტვირთე Google Play-დან'), findsOneWidget);
  });

  testWidgets('not before it is out, and not in the Android app itself', (tester) async {
    await open(tester, web: true, released: false);
    expect(play, findsNothing);
    await open(tester, web: false, released: true);
    expect(play, findsNothing);
  });

  testWidgets('not on an iPhone, which has no Google Play', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await open(tester, web: true, released: true);
    expect(play, findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('privacy is in the settings, not in the top bar', (tester) async {
    await open(tester);
    expect(find.byType(PrivacyInfoButton), findsNothing);
    final settings = Settings();
    await settings.load();
    for (final page in [TeacherKeyPage(settings: settings), PlayPage(settings: settings)]) {
      await tester.pumpWidget(MaterialApp(home: page));
      expect(find.byType(PrivacyInfoButton), findsNothing, reason: '$page');
    }

    await tester.pumpWidget(MaterialApp(home: SettingsPage(settings: settings, teacherTools: false)));
    final entry = find.byKey(const Key('settings_privacy'));
    await tester.scrollUntilVisible(entry, 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(entry);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PrivacyInfoDialog), findsOneWidget);
    // The full policy is one tap further.
    expect(find.text('კონფიდენციალურობის პოლიტიკა'), findsOneWidget);
  });

  test('the settings name the author and nothing more', () {
    expect(const S('ka')['about_author'], 'იდეა და შემუშავება: გიორგი კაპანაძე');
    expect(const S('en')['about_author'], 'Idea and development: Giorgi Kapanadze');
  });

  for (final lang in ['ka', 'en']) {
    testWidgets('text twice as large fits ($lang)', (tester) async {
      await open(tester, web: true, released: true, lang: lang, scale: 2);
      expect(tester.takeException(), isNull);
    });
  }
}
