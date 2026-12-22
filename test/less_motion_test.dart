import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/a11y.dart';
import 'package:geoclass/main.dart';
import 'package:geoclass/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The test binding with the app's own addition, as in main().
class _Binding extends AutomatedTestWidgetsFlutterBinding with LessMotionBinding {}

void main() {
  _Binding();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => LessMotionBinding.still = false);

  for (final still in [false, true]) {
    testWidgets('a dialog, a sheet and a menu ${still ? 'open at once with' : 'move without'} less motion', (t) async {
      await t.pumpWidget(App(settings: Settings()..reduceMotion = still));
      await t.pumpAndSettle();
      final page = t.element(find.byType(Scaffold).first);
      for (final (name, open) in [
        ('dialog', () => showDialog<void>(context: page, builder: (_) => const Text('x'))),
        ('sheet', () => showModalBottomSheet<void>(context: page, builder: (_) => const Text('x'))),
        (
          'menu',
          () => showMenu<int>(
            context: page,
            position: RelativeRect.fill,
            items: const [PopupMenuItem(value: 1, child: Text('x'))],
          ),
        ),
      ]) {
        open();
        await t.pump();
        await t.pump(const Duration(milliseconds: 20));
        final route = ModalRoute.of(t.element(find.text('x')))!;
        expect(route.animation!.isCompleted, still, reason: name);
        await t.pumpAndSettle();
        Navigator.of(page, rootNavigator: true).pop();
        await t.pumpAndSettle();
      }
    });
  }
}
