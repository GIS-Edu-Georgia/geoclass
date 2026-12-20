import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/citation.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/licences_page.dart';
import 'package:geoclass/rights_page.dart';

/// The app carries the licence it describes, and the papers beside it agree with it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // An asset first read inside one widget test is never finished for the next one.
  setUp(rootBundle.clear);

  String read(String path) => File(path).readAsStringSync();

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  for (final (lang, first) in [
    ('ka', 'GeoClass-ის არაკომერციული ლიცენზია'),
    ('en', 'GeoClass Non-Commercial License'),
  ]) {
    testWidgets('the rights page opens the full licence, the reader\'s language first, in $lang', (tester) async {
      tester.view.physicalSize = const Size(400, 6000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final s = S(lang);
      await tester.pumpWidget(MaterialApp(home: RightsPage(s: s)));
      await tester.tap(find.text(s['licence_full']));
      await settle(tester);
      expect(find.widgetWithText(AppBar, s['licence_full']), findsOneWidget);
      expect(find.text(first), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final lang in ['ka', 'en']) {
    final s = S(lang);
    final pages = {
      s['rights_title']: RightsPage(s: s),
      s['licence_full']: GeoClassLicencePage(s: s),
      s['licences_title']: LicencesPage(s: s),
    };
    for (final MapEntry(key: title, value: page) in pages.entries) {
      testWidgets('the title "$title" is not cut on a phone', (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(home: page));
        final text = find.descendant(of: find.byType(AppBar), matching: find.text(title));
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: text, matching: find.byType(RichText)),
        );
        expect(paragraph.size.width, greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity)));
        expect(tester.getRect(text).right, lessThanOrEqualTo(360));
      });
    }
  }

  test('the licence is split into its clauses, without the ruled lines', () {
    for (final lang in ['ka', 'en']) {
      final lines = licenceLines(read('LICENSE'), lang);
      expect(lines.any((l) => l.contains('-----') || l.contains('=====')), isFalse);
      expect(lines.where((l) => RegExp(r'^\d+\. ').hasMatch(l)).length, 28, reason: 'fourteen sections, twice');
    }
    expect(
      licenceLines(read('LICENSE'), 'en'),
      contains('(a) selling, licensing for a fee, or renting the Software or a Derivative Work;'),
    );
    final words = RegExp(r'[^\s=-]+');
    int count(String text) => words.allMatches(text).length;
    expect(count(licenceLines(read('LICENSE'), 'en').join('\n')), count(read('LICENSE')), reason: 'no word is lost');
  });

  testWidgets('GeoClass itself is not among the third-party licences', (tester) async {
    LicenseRegistry.addLicense(
      () => Stream.fromIterable(const [
        LicenseEntryWithLineBreaks(['geoclass'], 'own'),
        LicenseEntryWithLineBreaks(['aaa_other'], 'other'),
      ]),
    );
    await tester.pumpWidget(const MaterialApp(home: LicencesPage(s: S('en'))));
    await settle(tester);
    expect(find.text('aaa_other'), findsOneWidget);
    expect(find.text('geoclass'), findsNothing);
  });

  test('the papers name the owner, keep the old licence and hold no draft notes', () {
    const papers = [
      'LICENSE',
      'COPYRIGHT.md',
      'TRADEMARK.md',
      'LICENSING_POLICY.md',
      'LICENSE_TRANSITION.md',
      'RIGHTS_SUMMARY.md',
      'THIRD_PARTY.md',
    ];
    for (final paper in papers) {
      expect(read(paper), isNot(matches(RegExp(r'DRAFT|LEGAL REVIEW|AUDIT\.md|\(draft\)'))), reason: paper);
    }
    for (final paper in ['LICENSE', 'COPYRIGHT.md', 'README.md']) {
      expect(read(paper), contains('GIS GEORGIA — GIORGI KAPANADZE'), reason: paper);
    }
    expect(read('LICENSES/MIT.txt'), startsWith('MIT License'));
    expect(read('vr/LICENSE'), startsWith('MIT License'));
  });

  test('the rights page and its paper say the same', () {
    final paper = read('RIGHTS_SUMMARY.md');
    for (final t in rightsTexts.values) {
      for (final w in t.who) {
        expect(paper, contains('**${w.who}**'));
        expect(paper, contains(w.may.substring(0, w.may.length - 1)));
      }
      for (final f in t.forbidden) {
        expect(paper, contains(f));
      }
    }
  });

  test('the citation gives the university as an affiliation, not as a publisher', () {
    expect(citationApa, isNot(contains('BTU')));
    expect(citationBibtex, isNot(contains('institution')));
    expect(read('CITATION.cff'), contains('affiliation: "Business and Technology University (BTU)"'));
  });
}
