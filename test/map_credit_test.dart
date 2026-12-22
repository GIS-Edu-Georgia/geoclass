// Only to see which page a link opens; url_launcher itself brings the package.
// ignore_for_file: depend_on_referenced_packages

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/geo_map.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/map_credit.dart';
import 'package:geoclass/map_data_page.dart';
import 'package:geoclass/puzzle.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/settings_page.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _Launcher extends UrlLauncherPlatform {
  final opened = <String>[];
  @override
  LinkDelegate? get linkDelegate => null;
  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add(url);
    return true;
  }
}

void main() {
  late _Launcher launcher;
  setUp(() => UrlLauncherPlatform.instance = launcher = _Launcher());

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(320, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('on a map: both links of OpenTopoMap with SRTM, whole on the narrowest phone', (tester) async {
    phone(tester);
    for (final base in [BaseMap.osm, BaseMap.topo]) {
      await tester.pumpWidget(
        MaterialApp(
          home: FlutterMap(
            options: const MapOptions(initialCenter: LatLng(42, 43.5), initialZoom: 7),
            children: mapFurniture(base),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final c in baseSources[base]!.credits) {
        final box = tester.getRect(find.text(c.text));
        expect(box.left >= 0 && box.right <= 320 && box.bottom <= 812, isTrue, reason: c.text);
        await tester.tap(find.text(c.text));
        expect(launcher.opened.last, c.url);
      }
    }
    expect(find.textContaining('SRTM'), findsOneWidget);
    expect(find.textContaining('OpenTopoMap (CC-BY-SA)'), findsOneWidget);
  });

  testWidgets('the puzzle credit links to what is shown: the outlines stay from OSM in plain colours', (tester) async {
    for (final (base, map, links) in [('osm', true, 1), ('topo', true, 2), ('topo', false, 1)]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PuzzleCredit(
              spec: PuzzleSpec(kind: 'regions', look: 'map', base: base, seed: 1),
              map: map,
            ),
          ),
        ),
      );
      expect(find.byType(InkWell), findsNWidgets(links), reason: '$base $map');
      await tester.tap(find.textContaining('OpenStreetMap contributors'));
      expect(launcher.opened.last, osmCopyright);
    }
  });

  testWidgets('settings end above the navigation bar Android draws over the app', (tester) async {
    tester.view.physicalSize = const Size(600, 800);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(bottom: 48);
    tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'lang': 'ka'});
    final settings = Settings();
    await tester.runAsync(settings.load);
    await tester.pumpWidget(MaterialApp(home: SettingsPage(settings: settings, teacherTools: false)));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await tester.pump(const Duration(seconds: 1));
    }
    expect(tester.getRect(find.byType(GithubCard)).bottom, lessThanOrEqualTo(800 - 48));
  });

  for (final lang in ['ka', 'en']) {
    testWidgets('settings open the page about the map data ($lang)', (tester) async {
      tester.view.physicalSize = const Size(600, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'lang': lang});
      final settings = Settings();
      await tester.runAsync(settings.load);
      final s = S(lang);
      await tester.pumpWidget(MaterialApp(home: SettingsPage(settings: settings, teacherTools: false)));
      await tester.pump();
      await tester.tap(find.text(s['mapdata_title']));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(MapDataPage), findsOneWidget);
      tester.view.physicalSize = const Size(320, 8000);
      await tester.pump();
      for (final k in [...MapDataPage.paragraphs, ...MapDataPage.sources.keys]) {
        expect(s[k], isNot(k), reason: 'missing $k');
        expect(find.text(s[k]), findsOneWidget);
      }
      if (lang == 'ka') expect(s['mapdata_units'], isNot(const S('en')['mapdata_units']));
      await tester.tap(find.text(s['mapdata_src_osm']));
      expect(launcher.opened.last, osmCopyright);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final (lang, dark) in [('ka', false), ('ka', true), ('en', false), ('en', true)]) {
    testWidgets('the law on the occupied territories: whole on a narrow phone at 200% ($lang, dark: $dark)', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      for (final font in ['Roboto', 'NotoSansGeorgian']) {
        await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font-Regular.ttf'))).load();
      }
      tester.view.physicalSize = const Size(320, 9000);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final s = S(lang);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            fontFamily: 'NotoSansGeorgian',
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.teal,
              brightness: dark ? Brightness.dark : Brightness.light,
            ),
          ),
          home: MapDataPage(s: s),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final card = find.byKey(const Key('occupied_territories'));
      for (final k in ['occupied_title', 'occupied_maps', 'occupied_law', 'occupied_outlines', 'occupied_link']) {
        expect(s[k], isNot(k), reason: 'missing $k');
        expect(
          find.descendant(of: card, matching: find.text(s[k])),
          findsOneWidget,
          reason: k,
        );
      }
      if (lang == 'en') {
        for (final k in ['occupied_title', 'occupied_maps', 'occupied_law', 'occupied_outlines', 'occupied_link']) {
          expect(s[k], isNot(matches(RegExp('[ა-ჰ]'))), reason: 'not translated: $k');
        }
      }
      for (final p in tester.renderObjectList<RenderParagraph>(
        find.descendant(of: card, matching: find.byType(RichText)),
      )) {
        expect(p.getMinIntrinsicHeight(p.size.width), lessThanOrEqualTo(p.size.height + 1));
      }

      // A screen reader: a heading, then a link that says where it leads and which article to look for.
      expect(
        tester.getSemantics(find.text(s['occupied_title'])),
        isSemantics(label: s['occupied_title'], isHeader: true),
      );
      final link = find.bySemanticsLabel('${s['occupied_link']}\n${s['occupied_article']}');
      expect(tester.getSemantics(link), isSemantics(isLink: true, hasTapAction: true));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await tester.tap(find.text(s['occupied_link']));
      expect(launcher.opened.last, 'https://matsne.gov.ge/$lang/document/view/19132');
      handle.dispose();
    });
  }
}
