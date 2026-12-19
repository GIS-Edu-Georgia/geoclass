import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/settings_page.dart';
import 'package:lottie/lottie.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the playing cat is a valid animation, with its licence beside it', () async {
    final composition = await LottieComposition.fromBytes(File('assets/lottie/playing_cat.json').readAsBytesSync());
    expect(composition.duration, greaterThan(Duration.zero));
    expect(File('assets/lottie/LICENSE.txt').readAsStringSync(), contains('Lottie Simple License'));
  });

  testWidgets('the GitHub card shows the cat and the link', (tester) async {
    const s = S('ka');
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: GithubCard(s: s)),
      ),
    );
    expect(find.byType(LottieBuilder), findsOneWidget);
    expect(find.text(s['github']), findsOneWidget);
    expect(find.text(githubUrl.replaceFirst('https://', '')), findsOneWidget);
  });

  for (final lang in ['ka', 'en']) {
    testWidgets('settings say what AI did and what a human checked ($lang)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 6000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues({'lang': lang});
      final settings = Settings();
      await tester.runAsync(settings.load);
      await tester.pumpWidget(MaterialApp(home: SettingsPage(settings: settings, teacherTools: false)));
      await tester.pump();
      expect(find.textContaining('Claude Code'), findsOneWidget);
      expect(find.text(S(lang)['about_ai']), findsOneWidget);
    });
  }
}
