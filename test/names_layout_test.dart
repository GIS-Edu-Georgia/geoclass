import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/puzzle.dart';
import 'package:geoclass/turning/names_page.dart';
import 'package:geoclass/turning/turning.dart';

/// Name carousel: on a phone every name can be read, whichever place it stands on.
void main() {
  final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());
  final data = TurningData.parse(File('assets/turning.json').readAsStringSync());
  setUpAll(() async {
    final font = FontLoader(canvasFont);
    for (final f in ['Regular', 'Bold']) {
      font.addFont(Future.value(ByteData.sublistView(File('assets/fonts/NotoSansGeorgian-$f.ttf').readAsBytesSync())));
    }
    await font.load();
  });

  Future<NamesPageState> show(WidgetTester t, NamesMap map, Size size, String lang, int seed) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(
      MaterialApp(
        home: NamesPage(s: S(lang), map: map, level: TurningLevel.easy, random: Random(seed)),
      ),
    );
    await t.pump();
    return t.state<NamesPageState>(find.byType(NamesPage));
  }

  final maps = {
    'regions': NamesMap.of(units, NamesKind.regions),
    'centres': NamesMap.of(units, NamesKind.centres, data: data),
    for (final r in turningAreas(units)) r.id: NamesMap.of(units, NamesKind.municipalities, region: r.id),
  };

  for (final size in const [Size(360, 640), Size(375, 812), Size(412, 915), Size(1280, 720)]) {
    for (final lang in ['ka', 'en']) {
      testWidgets('no name lies on another at $size, $lang', (t) async {
        final bad = <String>[];
        for (final MapEntry(key: name, value: map) in maps.entries) {
          for (var seed = 0; seed < 6; seed++) {
            final state = await show(t, map, size, lang, seed);
            final boxes = state.covered;
            expect(boxes, hasLength(map.places.length));
            for (var i = 0; i < boxes.length; i++) {
              if (!state.stage.contains(boxes[i].topLeft) || !state.stage.contains(boxes[i].bottomRight)) {
                bad.add('$name/$seed: $i is cut by the edge');
              }
              for (var j = 0; j < i; j++) {
                final over = boxes[i].intersect(boxes[j]);
                if (over.width > 0.5 && over.height > 0.5) bad.add('$name/$seed: $i on $j');
              }
            }
          }
        }
        expect(bad, isEmpty);
      });
    }
  }
}
