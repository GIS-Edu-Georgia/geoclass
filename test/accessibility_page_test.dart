import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/a11y.dart';
import 'package:geoclass/accessibility_page.dart';
import 'package:geoclass/games/registry.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/main.dart';
import 'package:geoclass/settings.dart';
import 'package:geoclass/settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

/// The three accessibility settings work in the whole app and are kept; the page says how far each thing goes.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  void size(WidgetTester t, Size size) {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  /// The app with a page, a dialog, a sheet and a menu opened over it, one by one.
  Future<Map<String, BuildContext>> everywhere(WidgetTester t, Settings settings) async {
    final seen = <String, BuildContext>{};
    await t.pumpWidget(App(settings: settings));
    await t.pumpAndSettle();
    final home = seen['home'] = t.element(find.byType(Scaffold).first);
    Widget look(String name) => Builder(
      builder: (c) {
        seen[name] = c;
        return const SizedBox(width: 50, height: 50);
      },
    );
    final navigator = Navigator.of(home);
    navigator.push(MaterialPageRoute<void>(builder: (_) => Scaffold(body: look('page'))));
    await t.pumpAndSettle();
    showDialog<void>(context: seen['page']!, builder: (_) => look('dialog'));
    await t.pumpAndSettle();
    showModalBottomSheet<void>(context: seen['page']!, builder: (_) => look('sheet'));
    await t.pumpAndSettle();
    showMenu<int>(
      context: seen['page']!,
      position: RelativeRect.fill,
      items: [PopupMenuItem(value: 1, child: look('menu'))],
    );
    await t.pumpAndSettle();
    expect(seen.keys, ['home', 'page', 'dialog', 'sheet', 'menu']);
    return seen;
  }

  test('the settings are kept on the device, and a wrong saved size is ignored', () async {
    final settings = Settings();
    await settings.setTextSize(1.6);
    await settings.setHighContrast(true);
    await settings.setReduceMotion(true);
    final again = Settings();
    await again.load();
    expect((again.textSize, again.highContrast, again.reduceMotion), (1.6, true, true));
    SharedPreferences.setMockInitialValues({'text_size': 9.0});
    final wrong = Settings();
    await wrong.load();
    expect((wrong.textSize, wrong.highContrast, wrong.reduceMotion), (1.0, false, false));
  });

  test('the text grows up to twice, and never under what the phone asks for', () {
    expect(const BiggerText(TextScaler.noScaling, 1.6).scale(10), 16);
    expect(const BiggerText(TextScaler.linear(1.15), 1.3).scale(10), closeTo(14.95, 1e-9));
    expect(const BiggerText(TextScaler.linear(1.5), 2).scale(10), 20);
    expect(const BiggerText(TextScaler.linear(2.5), 1.3).scale(10), 25);
    expect(const BiggerText(TextScaler.noScaling, 2).clamp(maxScaleFactor: 1.3).scale(10), 13);
  });

  // TalkBack loses its place when the chosen button jumps, or is out of sight for even one frame.
  for (final (from, to) in [(1.0, 1.3), (1.0, 2.0), (2.0, 1.0)]) {
    for (final below in [30.0, 300.0]) {
      testWidgets('the text size $from → $to is chosen $below under the bar: the button stays there', (t) async {
        size(t, const Size(384, 853));
        final handle = t.ensureSemantics();
        final settings = Settings();
        await settings.setTextSize(from);
        await t.pumpWidget(App(settings: settings));
        await t.pumpAndSettle();
        Navigator.of(
          t.element(find.byType(Scaffold).first),
        ).push(MaterialPageRoute<void>(builder: (_) => AccessibilityPage(settings: settings)));
        await t.pumpAndSettle();
        final chip = find.byKey(Key('text_size_${(to * 100).round()}'));
        final position = Scrollable.of(t.element(chip)).position;
        position.jumpTo(position.pixels + t.getTopLeft(chip).dy - kToolbarHeight - below);
        await t.pumpAndSettle();
        final y = t.getTopLeft(chip).dy;
        await t.tap(chip);
        for (var frame = 0; frame < 5; frame++) {
          await t.pump(Duration(milliseconds: frame == 0 ? 0 : 100));
          expect(t.getTopLeft(chip).dy, closeTo(y, 1), reason: 'frame $frame');
          final flags = t.getSemantics(chip).getSemanticsData().flagsCollection;
          expect(flags.isHidden, isFalse, reason: 'frame $frame');
        }
        expect(settings.textSize, to);
        handle.dispose();
      });
    }
  }

  testWidgets('off, nothing changes', (t) async {
    final seen = await everywhere(t, Settings());
    for (final MapEntry(:key, value: c) in seen.entries) {
      expect(MediaQuery.textScalerOf(c).scale(10), 10, reason: key);
      expect(MediaQuery.highContrastOf(c), isFalse, reason: key);
      expect(MediaQuery.disableAnimationsOf(c), isFalse, reason: key);
      expect(
        Theme.of(c).colorScheme.primary,
        ColorScheme.fromSeed(seedColor: const Color(0xFF00796B)).primary,
        reason: key,
      );
    }
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('on, all three reach pages, dialogs, sheets and menus, ${mode.name}', (t) async {
      final settings = Settings()
        ..theme = mode
        ..textSize = 2
        ..highContrast = true
        ..reduceMotion = true;
      final seen = await everywhere(t, settings);
      for (final MapEntry(:key, value: c) in seen.entries) {
        final scheme = Theme.of(c).colorScheme;
        expect(scheme.brightness.name, mode.name);
        expect(MediaQuery.textScalerOf(c).scale(10), 20, reason: key);
        expect(MediaQuery.disableAnimationsOf(c), isTrue, reason: key);
        for (final (name, ink, paper) in [
          ('text', scheme.onSurface, scheme.surface),
          ('quiet text', scheme.onSurfaceVariant, scheme.surface),
          ('link', scheme.primary, scheme.surface),
          ('error', scheme.error, scheme.surface),
          ('button', scheme.onPrimary, scheme.primary),
          ('card', scheme.onPrimaryContainer, scheme.primaryContainer),
          ('border', scheme.outline, scheme.surface),
          ('right', goodColour(c), scheme.surface),
          ('partly right', halfColour(c), scheme.surface),
        ]) {
          expect(_contrast(ink, paper), greaterThan(7), reason: '$key: $name');
        }
        expect(textColour(c, Colors.orange), scheme.onSurface);
      }
    });
  }

  for (final lang in ['ka', 'en']) {
    final s = S(lang);
    final text = accessibilityTexts[lang]!;

    testWidgets('from the settings: the three controls work at once, and every status is in words, in $lang', (
      t,
    ) async {
      size(t, const Size(500, 9000));
      final settings = Settings()..lang = lang;
      await t.pumpWidget(App(settings: settings));
      Navigator.of(
        t.element(find.byType(Scaffold).first),
      ).push(MaterialPageRoute<void>(builder: (_) => SettingsPage(settings: settings, teacherTools: false)));
      // The cat of the settings never stops, so no pumpAndSettle.
      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await t.pump(const Duration(milliseconds: 200));
        }
      }

      await settle();
      await t.tap(find.byKey(const Key('accessibility')));
      await settle();
      expect(find.widgetWithText(AppBar, s['access_title']), findsOneWidget);
      for (final said in [text.intro, text.untested, text.closing, s['access_device']]) {
        expect(find.text(said), findsOneWidget);
      }
      for (final limit in ['text_size_limit', 'high_contrast_limit', 'reduce_motion_limit']) {
        expect(find.textContaining(s[limit]), findsOneWidget, reason: limit);
      }

      BuildContext page() => t.element(find.text(text.closing));
      await t.tap(find.byKey(const Key('text_size_160')));
      await settle();
      expect(MediaQuery.textScalerOf(page()).scale(10), 16);
      await t.tap(find.byKey(const Key('text_size_100')));
      await settle();
      expect(MediaQuery.textScalerOf(page()).scale(10), 10);
      await t.tap(find.byKey(const Key('high_contrast')));
      await settle();
      expect(MediaQuery.highContrastOf(page()), isTrue);
      await t.tap(find.byKey(const Key('reduce_motion')));
      await settle();
      expect(MediaQuery.disableAnimationsOf(page()), isTrue);
      final kept = Settings();
      await kept.load();
      expect((kept.textSize, kept.highContrast, kept.reduceMotion), (1.0, true, true));

      // On a phone the groups are closed; opened, each feature has its status in words.
      for (var i = 0; i < text.groups.length; i++) {
        expect(find.text(text.groups[i].features.first.about), findsNothing);
        await t.tap(find.byKey(Key('access_group_$i')));
        await settle();
        for (final f in text.groups[i].features) {
          expect(find.text(f.about), findsOneWidget);
        }
      }
      for (final support in Support.values) {
        expect(
          find.text(s['access_${support.name}']),
          findsNWidgets([for (final g in text.groups) ...g.features].where((f) => f.support == support).length),
          reason: support.name,
        );
      }
      expect(t.takeException(), isNull);
    });

    for (final width in [320.0, 1280.0]) {
      testWidgets('all of it open at 200% and ${width.round()} px, in $lang', (t) async {
        size(t, Size(width, 1200));
        final settings = Settings()
          ..lang = lang
          ..textSize = 2
          ..highContrast = true;
        await t.pumpWidget(App(settings: settings));
        await t.pumpAndSettle();
        Navigator.of(
          t.element(find.byType(Scaffold).first),
        ).push(MaterialPageRoute<void>(builder: (_) => AccessibilityPage(settings: settings)));
        await t.pumpAndSettle();
        for (final group in ['0', '1', '2', '3', '4', 'games', 'tips']) {
          final tile = find.byKey(Key('access_group_$group'));
          await t.ensureVisible(tile);
          await t.pumpAndSettle();
          if (width < 720) {
            await t.tap(find.descendant(of: tile, matching: find.byType(ListTile)).first);
            await t.pumpAndSettle();
          }
        }
        expect(find.text(text.tips.last), findsOneWidget);
        expect(find.text('• ${s['game_duel']}'), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }

    test('games and statuses are called as in the app, in $lang', () {
      final all = [
        text.untested,
        ...text.tips,
        for (final g in text.groups)
          for (final f in g.features) f.about,
      ];
      final names = [for (final a in all) ...RegExp('[„“]([^“”]+)[“”]').allMatches(a).map((m) => m[1]!)];
      expect(names, isNotEmpty);
      final known = {
        for (final id in [...partlyWithoutSight, ...needSight]) s['game_$id'],
        s['access_full'],
        // Georgian: "of the profile".
        'რელიეფის პროფილის',
      };
      expect(names.where((n) => !known.contains(n)), isEmpty);
    });
  }

  testWidgets('on a phone the choice of size stays in sight when the text grows', (t) async {
    size(t, const Size(320, 700));
    final settings = Settings();
    await t.pumpWidget(App(settings: settings));
    Navigator.of(
      t.element(find.byType(Scaffold).first),
    ).push(MaterialPageRoute<void>(builder: (_) => AccessibilityPage(settings: settings)));
    await t.pumpAndSettle();
    final chip = find.byKey(const Key('text_size_200'));
    await t.ensureVisible(chip);
    await t.pumpAndSettle();
    await t.tap(chip);
    await t.pumpAndSettle();
    expect(settings.textSize, 2);
    expect(t.getCenter(chip).dy, inInclusiveRange(60, 640));
  });

  for (final lang in ['ka', 'en']) {
    testWidgets('home and settings at 200% on a 320 px phone: no choice is cut, $lang', (t) async {
      // The test font is far wider than the real ones.
      for (final font in ['Roboto', 'NotoSansGeorgian']) {
        await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font-Regular.ttf'))).load();
      }
      size(t, const Size(320, 6000));
      final settings = Settings()
        ..lang = lang
        ..textSize = 2;
      void whole(Finder texts) {
        expect(texts, findsWidgets);
        for (final p in t.renderObjectList<RenderParagraph>(texts)) {
          final said = p.text.toPlainText();
          expect(p.getMinIntrinsicWidth(double.infinity), lessThanOrEqualTo(p.size.width + 1), reason: 'broken: $said');
          expect(p.getMinIntrinsicHeight(p.size.width), lessThanOrEqualTo(p.size.height + 1), reason: 'cut: $said');
        }
      }

      await t.pumpWidget(App(settings: settings));
      await t.pumpAndSettle();
      whole(find.descendant(of: find.byType(Card), matching: find.byType(RichText)));
      Navigator.of(
        t.element(find.byType(Scaffold).first),
      ).push(MaterialPageRoute<void>(builder: (_) => SettingsPage(settings: settings, teacherTools: false)));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      whole(find.descendant(of: find.byType(Segments<String>), matching: find.byType(RichText)));
      whole(find.descendant(of: find.byType(Segments<ThemeMode>), matching: find.byType(RichText)));
      whole(find.descendant(of: find.byKey(const Key('accessibility')), matching: find.byType(RichText)));
    });
  }

  test('nothing is called fully supported before it is checked on a real device', () {
    // Add a feature's English name here together with where and when it was checked.
    const checkedOnDevice = <String>{};
    for (final f in [for (final g in accessibilityTexts['en']!.groups) ...g.features]) {
      if (f.support == Support.full) expect(checkedOnDevice, contains(f.name));
    }
  });

  test('both languages say the same', () {
    final ka = accessibilityTexts['ka']!, en = accessibilityTexts['en']!;
    List<Object> shape(AccessibilityText t) => [
      for (final g in t.groups) [g.icon.codePoint, for (final f in g.features) f.support],
      t.tips.length,
    ];
    expect(shape(ka), shape(en));
  });

  test('every game is in the list, once', () {
    final all = [...partlyWithoutSight, ...needSight];
    expect(all.toSet().length, all.length);
    expect(all.toSet(), {...pickableGames(), ...screenGames});
  });
}
