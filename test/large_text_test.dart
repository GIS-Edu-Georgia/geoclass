import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/a11y.dart';
import 'package:geoclass/geo_map.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/sessions/session_filters.dart';
import 'package:geoclass/sessions/session_widgets.dart';
import 'package:latlong2/latlong.dart';

/// Text twice as large is not cut where its box used to have a fixed height.
void main() {
  Future<void> show(WidgetTester t, Widget child) async {
    for (final font in ['Roboto', 'NotoSansGeorgian']) {
      await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font-Regular.ttf'))).load();
    }
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'NotoSansGeorgian'),
        home: Scaffold(body: child),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  void whole(WidgetTester t, Finder texts) {
    expect(texts, findsWidgets);
    for (final p in t.renderObjectList<RenderParagraph>(texts)) {
      expect(
        p.getMinIntrinsicHeight(p.size.width),
        lessThanOrEqualTo(p.size.height + 1),
        reason: 'cut: ${p.text.toPlainText()}',
      );
      expect(p.size.width, greaterThan(20), reason: p.text.toPlainText());
    }
  }

  for (final (name, layer) in [
    ('degrees', const GraticuleLayer()),
    ('minutes', const GraticuleLayer(format: 'dm')),
    ('seconds', const GraticuleLayer(format: 'dms')),
    ('metres', const UtmGridLayer(zone: 38)),
  ]) {
    testWidgets('the numbers of the grid on the map: $name', (t) async {
      await show(
        t,
        FlutterMap(
          options: const MapOptions(initialCenter: LatLng(41.7, 44.8), initialZoom: 12),
          children: [layer],
        ),
      );
      whole(t, find.descendant(of: find.byType(MarkerLayer), matching: find.byType(RichText)));
    });
  }

  testWidgets('choices that stood beside each other: whole, one under the other, and they work', (t) async {
    final picked = <Set<int>>[];
    const words = ['DD / DM / DMS → UTM, UTM → DD / DM / DMS', 'ყველაზე რთული ნაჭრები', 'ლიდერები'];
    await show(
      t,
      SingleChildScrollView(
        child: Segments<int>(
          segments: [for (final (i, w) in words.indexed) ButtonSegment(value: i, label: Text(w))],
          selected: const {0},
          onSelectionChanged: picked.add,
        ),
      ),
    );
    for (final w in words) {
      whole(t, find.descendant(of: find.text(w), matching: find.byType(RichText)));
      expect(t.getRect(find.text(w)).right, lessThanOrEqualTo(320));
    }
    await t.tap(find.text(words[0]));
    await t.tap(find.text(words[2]));
    expect(picked, [
      {2},
    ]);
  });

  for (final lang in ['ka', 'en']) {
    testWidgets('the choices above the sessions, $lang', (t) async {
      final search = TextEditingController();
      addTearDown(search.dispose);
      await show(
        t,
        SingleChildScrollView(
          child: SessionToolbar(
            s: S(lang),
            filter: const SessionFilter(),
            search: search,
            creators: const [],
            onChanged: (_) {},
          ),
        ),
      );
      await t.tap(find.byKey(const Key('session_sort')));
      await t.pumpAndSettle();
      whole(t, find.descendant(of: find.byType(DropdownMenuItem<SessionSort>), matching: find.byType(RichText)));
    });
  }
}
