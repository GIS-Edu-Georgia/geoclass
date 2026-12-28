import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/licences_page.dart';
import 'package:geoclass/rights_page.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Who may do what with GeoClass, in plain words, before the list of other people's licences.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void size(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  const said = {
    'ka': [
      'GeoClass უფასოა სწავლისთვის, სწავლებისთვის და ყველა სხვა არაკომერციული მიზნისთვის.',
      'საჯარო ან კერძო სკოლა, კოლეჯი, უნივერსიტეტი',
      'რეპეტიტორი, ფასიანი კურსი ან ტრენინგი',
      'ლიცენზიის შეცვლამდე გამოქვეყნებული ყველა ვერსია და კოდი MIT ლიცენზიით რჩება.',
    ],
    'en': [
      'GeoClass is free for learning, teaching and every other non-commercial purpose.',
      'Public or private school, college, university',
      'Tutor, paid course or training',
      'Every version and all code published before the license change stay under the MIT License',
    ],
  };

  for (final lang in said.keys) {
    testWidgets('a student finds the rights in the settings, above the other licences, in $lang', (tester) async {
      size(tester, const Size(500, 4200));
      SharedPreferences.setMockInitialValues({'lang': lang});
      final settings = Settings();
      await tester.runAsync(settings.load);
      await tester.pumpWidget(MaterialApp(home: SettingsPage(settings: settings, teacherTools: false)));
      await tester.pump();
      final s = S(lang);
      final tile = find.text(s['rights_title']);
      expect(find.text(s['credits']), findsNothing, reason: 'it stands with the other licences');
      expect(tester.getTopLeft(tile).dy, lessThan(tester.getTopLeft(find.text(s['licences_title'])).dy));

      await tester.tap(tile);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.widgetWithText(AppBar, s['rights_title']), findsOneWidget);
      for (final text in said[lang]!) {
        expect(find.textContaining(text), findsOneWidget, reason: text);
      }

      await tester.tap(find.text(s['licences_title']));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(LicencesPage), findsOneWidget);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
      await tester.pump();
      expect(find.text(s['credits']), findsOneWidget);
    });

    testWidgets('the rights fit a narrow phone with large text in $lang', (tester) async {
      size(tester, const Size(320, 9000));
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(320, 9000), textScaler: TextScaler.linear(2)),
            child: RightsPage(s: S(lang)),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  }

  test('both languages say the same number of things', () {
    final ka = rightsTexts['ka']!, en = rightsTexts['en']!;
    expect(ka.who.length, en.who.length);
    expect([for (final w in ka.who) w.free], [for (final w in en.who) w.free]);
    expect(ka.forbidden.length, en.forbidden.length);
    expect(ka.sharing.length, en.sharing.length);
    expect(ka.changing.length, en.changing.length);
    expect(ka.others.length, en.others.length);
  });
}
