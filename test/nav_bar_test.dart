import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/coordinates_setup_page.dart';
import 'package:geoclass/evidence_setup_page.dart';
import 'package:geoclass/home_page.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/student_mode.dart';
import 'package:geoclass/travel/example_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Android draws its navigation bar over the app: what a screen ends with must end above it.
void main() {
  const s = S('ka');

  final pages = <String, Widget Function(Settings)>{
    'home': (settings) => HomePage(settings: settings),
    'teacher key': (settings) => TeacherKeyPage(settings: settings),
    'student': (settings) => StudentModePage(settings: settings),
    'coordinates setup': (_) => const CoordinatesSetupPage(s: s),
    'evidence setup': (_) => const EvidenceSetupPage(s: s),
    'travel example': (_) => const ExamplePage(s: s),
  };
  for (final MapEntry(key: name, value: page) in pages.entries) {
    testWidgets('$name ends above the navigation bar', (tester) async {
      // Short, so that every page has to scroll.
      tester.view.physicalSize = const Size(800, 400);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(bottom: 48);
      tester.view.viewPadding = const FakeViewPadding(bottom: 48);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'lang': 'ka'});
      final settings = Settings();
      await tester.runAsync(settings.load);
      await tester.pumpWidget(MaterialApp(home: page(settings)));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.getRect(find.byType(ListView).first).bottom, lessThanOrEqualTo(400 - 48));
    });
  }

  test('every screen in the app keeps clear of the navigation bar', () {
    final bad = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final code = f.readAsStringSync();
      for (final m in RegExp(r'\bScaffold\(').allMatches(code)) {
        // The Scaffold with its arguments, by counting brackets.
        var depth = 0, end = m.end - 1;
        do {
          if (code[end] == '(') depth++;
          if (code[end] == ')') depth--;
          end++;
        } while (depth > 0 && end < code.length);
        final screen = code.substring(m.start, end);
        final clear = screen.contains('SafeArea(') || screen.contains('MediaQuery.paddingOf(context).bottom');
        final onlyWaits = screen.contains('body: const Center(child: CircularProgressIndicator())');
        if (!clear && !onlyWaits) bad.add('${f.path}:${'\n'.allMatches(code.substring(0, m.start)).length + 1}');
      }
    }
    expect(bad, isEmpty);
  });
}
