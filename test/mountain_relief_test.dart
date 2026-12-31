import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/mountains/mountain_map.dart';
import 'package:geoclass/mountains/relief_tiles.dart';

/// A map that opens when the relief is already in memory, as after sending an answer.
void main() {
  for (final gap in [16, 160, 1000]) {
    testWidgets('the next map has its relief when a frame takes $gap ms', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(ReliefPack.load);

      Future<void> show(String name, double height) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                height: height,
                child: MountainMap(key: Key(name), s: const S('ka'), map: 'plain', fit: const [], layers: const []),
              ),
            ),
          ),
        );
        for (var i = 0; i < 12; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
          await tester.pump(Duration(milliseconds: gap));
        }
        final tiles = tester.widgetList<RawImage>(find.byType(RawImage)).toList();
        expect(tiles, isNotEmpty);
        expect(tiles.every((t) => t.image != null && (t.opacity?.value ?? 1) == 1), isTrue, reason: name);
      }

      await show('the task', 552);
      await show('the result', 394);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
