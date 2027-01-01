import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/licences_page.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The fonts and the cat travel with the app, so their licences must travel with it too.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // A file first read inside a widget test stays tied to that test, and the next one would wait for it for ever.
    rootBundle.clear();
    LicenseRegistry.reset();
    registerLicences();
  });

  Future<String> text(String name) async {
    final entries = await LicenseRegistry.licenses.where((e) => e.packages.contains(name)).toList();
    expect(entries, hasLength(1), reason: name);
    return entries.single.paragraphs.map((p) => p.text).join('\n');
  }

  test('Noto Sans Georgian comes with the whole Open Font License', () async {
    final t = await text('Noto Sans Georgian');
    expect(t, contains('Copyright 2022 The Noto Project Authors (https://github.com/notofonts/georgian)'));
    expect(t, contains('SIL OPEN FONT LICENSE Version 1.1 - 26 February 2007'));
    expect(t, contains('PERMISSION & CONDITIONS'));
    expect(t, contains('OTHER DEALINGS IN THE FONT SOFTWARE.'));
    expect(t, isNot(contains('\r')));
  });

  test('Roboto comes with its copyright, the note that it was changed and the whole Apache License', () async {
    final t = await text('Roboto');
    expect(t, contains('Copyright 2011 Google Inc. All Rights Reserved.'));
    expect(t, contains('GeoClass changed this font'));
    expect(t, contains('Version 2.0, January 2004'));
    expect(t, contains('9. Accepting Warranty or Additional Liability.'));
  });

  test('the cat comes with its author and the whole Lottie Simple License', () async {
    final t = await text('Cat playing animation');
    expect(t, contains('Abdul Latif'));
    expect(t, contains('Lottie Simple License (FL 9.13.21)'));
    expect(t, contains('FILES ARE PROVIDED “AS IS”'));
  });

  test('the flags and the facts of Mystery country come with their sources and licences', () async {
    expect(await text('flag-icons'), contains('Copyright (c) 2013 Panayiotis Lipiridis'));
    final facts = await text('Mystery country: data');
    for (final source in ['GeoNames', 'Natural Earth', 'RESOLVE Ecoregions 2017', 'UNESCO World Heritage Centre']) {
      expect(facts, contains(source));
    }
    expect(facts, contains('https://creativecommons.org/licenses/by-sa/4.0/'));
    expect(facts, contains('https://creativecommons.org/licenses/by/4.0/'));
  });

  test('every font of the app has a licence', () async {
    final fonts = [for (final f in jsonDecode(await rootBundle.loadString('FontManifest.json')) as List) f['family']];
    final names = {for (final n in bundledLicences.keys) n.replaceAll(' ', '')};
    for (final font in fonts.where((f) => !'$f'.startsWith('packages/') && f != 'MaterialIcons')) {
      expect(names, contains(font));
    }
  });

  for (final (lang, title) in [('ka', 'მესამე მხარის ლიცენზიები'), ('en', 'Third-party licenses')]) {
    testWidgets('a student opens the licences from the settings in $lang', (tester) async {
      tester.view.physicalSize = const Size(500, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      LicenseRegistry.addLicense(() => Stream.value(const LicenseEntryWithLineBreaks(['archive'], 'MIT text')));
      SharedPreferences.setMockInitialValues({'lang': lang});
      final settings = Settings();
      await tester.runAsync(settings.load);
      await tester.pumpWidget(MaterialApp(home: SettingsPage(settings: settings, teacherTools: false)));
      await tester.pump();

      Future<void> open(String label) async {
        await tester.tap(find.text(label));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        // The licence files are read one after another.
        for (var i = 0; i < 20 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump();
        }
      }

      await open(title);
      expect(find.widgetWithText(AppBar, title), findsOneWidget);
      expect(find.text(S(lang)['licences_about']), findsOneWidget);
      double top(String name) => tester.getTopLeft(find.text(name)).dy;
      for (final name in bundledLicences.keys) {
        expect(top(name), lessThan(top('archive')), reason: 'own files first');
      }
      await open('Cat playing animation');
      expect(find.textContaining('Permission is hereby granted, free of charge'), findsOneWidget);
    });
  }
}
