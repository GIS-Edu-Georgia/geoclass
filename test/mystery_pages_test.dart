// "Mystery country" on one screen: set up, played to the end, on a phone and a projector, in both languages.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/mystery/mystery.dart';
import 'package:geoclass/mystery/mystery_screen_page.dart';
import 'package:geoclass/mystery/mystery_setup_page.dart';

void main() {
  final all = parseMystery(
    File('assets/mystery/countries.json').readAsStringSync(),
    File('assets/mystery/heritage.json').readAsStringSync(),
    File('assets/countries.json').readAsStringSync(),
  );
  MysteryCountry country(String id) => all.firstWhere((c) => c.id == id);
  final peru = country('PER'), france = country('FRA');

  Future<void> open(
    WidgetTester t,
    Widget home, {
    Size size = const Size(1280, 720),
    double text = 1,
    bool dark = false,
  }) async {
    for (final font in ['Roboto', 'NotoSansGeorgian']) {
      await (FontLoader(font)..addFont(rootBundle.load('assets/fonts/$font-Regular.ttf'))).load();
    }
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          fontFamily: 'Roboto',
          fontFamilyFallback: const ['NotoSansGeorgian'],
          brightness: dark ? Brightness.dark : Brightness.light,
        ),
        home: home,
      ),
    );
    await t.pumpAndSettle();
  }

  MysteryScreenPage page(String lang, List<MysteryCountry> secrets, {List<String> teams = const ['ა', 'ბ']}) =>
      MysteryScreenPage(s: S(lang), teams: teams, secrets: secrets, all: all);

  Future<void> press(WidgetTester t, String key) async {
    final f = find.byKey(Key(key));
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> pick(WidgetTester t, String search, String id) async {
    await t.enterText(find.byKey(const Key('mystery_search')), search);
    await t.pumpAndSettle();
    await press(t, 'mystery_pick_$id');
    await press(t, 'mystery_pick_ok');
  }

  String score(WidgetTester t, int team) => t.widget<Text>(find.byKey(Key('mystery_score_$team'))).data!;
  bool enabled(WidgetTester t, String key) => t.widget<ButtonStyleButton>(find.byKey(Key(key))).enabled;

  for (final (name, size, text) in [
    ('phone', const Size(360, 740), 1.0),
    ('small phone with twice as large text', const Size(320, 640), 2.0),
    ('phone on its side', const Size(800, 360), 1.0),
    ('projector', const Size(1280, 720), 1.0),
  ]) {
    for (final lang in ['ka', 'en']) {
      testWidgets('two rounds on a $name, $lang', (t) async {
        final s = S(lang);
        await open(t, page(lang, [peru, france]), size: size, text: text);
        await press(t, 'mystery_start');
        expect(find.textContaining(peru.name(lang)), findsNothing);
        expect(enabled(t, 'mystery_guess'), isFalse);

        // A clue: everyone sees it, and the right answer is worth less.
        await press(t, 'mystery_card_sea');
        expect(find.text(s.f('mystery_worth', [1, 4])), findsOneWidget);
        expect(enabled(t, 'mystery_guess'), isTrue);
        expect(enabled(t, 'mystery_yes'), isFalse);

        // Wrong: no point lost, the next team plays.
        await press(t, 'mystery_guess');
        await pick(t, 'fran', 'FRA');
        expect(find.byKey(const Key('mystery_missed')), findsOneWidget);
        expect(find.text(s.f('mystery_turn', ['ბ'])), findsOneWidget);
        expect(score(t, 0), '0');

        // A card that asks back.
        await press(t, 'mystery_card_continent');
        await press(t, 'mystery_choice_Africa');
        expect(find.text(s.f('mystery_worth', [2, 3])), findsOneWidget);
        await press(t, 'mystery_guess');
        await t.enterText(find.byKey(const Key('mystery_search')), 'ფრა');
        await t.pumpAndSettle();
        expect(find.byKey(const Key('mystery_pick_FRA')), findsNothing, reason: 'named already');
        await pick(t, 'პერუ', 'PER');
        expect(score(t, 1), '3');
        await press(t, 'mystery_capital');
        await pick(t, 'lima', 'Lima');
        expect(score(t, 1), '4');
        expect(find.byKey(const Key('mystery_name')), findsOneWidget);
        expect(find.textContaining(s.lang == 'ka' ? 'ლიმა' : 'Lima'), findsOneWidget);
        expect(find.byKey(const Key('mystery_landmark')), findsOneWidget);
        expect(find.text(s.f('mystery_by', ['ბ', 4])), findsOneWidget);

        // The other team starts the second round; nothing is left of the first.
        await press(t, 'mystery_next');
        expect(find.text(s.f('mystery_turn', ['ბ'])), findsOneWidget);
        expect(find.text(s.f('mystery_worth', [0, 5])), findsOneWidget);
        await press(t, 'mystery_end');
        expect(find.byKey(const Key('mystery_name')), findsNothing, reason: 'asked first');
        await press(t, 'mystery_sure');
        expect(find.text(s['mystery_nobody']), findsOneWidget);
        await press(t, 'mystery_next');
        expect(find.text(s.f('mystery_winner', ['ბ'])), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('the secret is on the screen only while it is held, by the finger or the space bar', (t) async {
    await open(t, page('ka', [peru, france]));
    final list = find.textContaining('1. პერუ');
    expect(list, findsNothing);
    final all = await t.startGesture(t.getCenter(find.byKey(const Key('mystery_peek_all'))));
    await t.pump();
    expect(list, findsOneWidget);
    await all.up();
    await t.pump();
    expect(list, findsNothing);

    await press(t, 'mystery_start');
    final name = find.textContaining('პერუ');
    final one = await t.startGesture(t.getCenter(find.byKey(const Key('mystery_peek'))));
    await t.pump();
    expect(name, findsOneWidget);
    await one.cancel();
    await t.pump();
    expect(name, findsNothing);

    Focus.of(
      t.element(find.descendant(of: find.byKey(const Key('mystery_peek')), matching: find.byType(Row))),
    ).requestFocus();
    await t.pump();
    await t.sendKeyDownEvent(LogicalKeyboardKey.space);
    await t.pump();
    expect(name, findsOneWidget);
    await t.sendKeyUpEvent(LogicalKeyboardKey.space);
    await t.pump();
    expect(name, findsNothing);
  });

  testWidgets('the answer button names what is chosen, also when the search has hidden it', (t) async {
    const s = S('ka');
    await open(t, page('ka', [peru]));
    await press(t, 'mystery_start');
    await press(t, 'mystery_yes');
    await press(t, 'mystery_guess');
    await t.enterText(find.byKey(const Key('mystery_search')), 'პერუ');
    await t.pumpAndSettle();
    await press(t, 'mystery_pick_PER');
    await t.enterText(find.byKey(const Key('mystery_search')), 'ფრანგ');
    await t.pumpAndSettle();
    expect(find.text('${s['mystery_answer']}: პერუ'), findsOneWidget);
  });

  testWidgets('a spoken question is free, its answer can be changed, and a pause stops everything', (t) async {
    const s = S('ka');
    await open(t, page('ka', [peru]));
    await press(t, 'mystery_start');
    await press(t, 'mystery_yes');
    expect(find.text(s.f('mystery_last', ['კი', 'ა'])), findsOneWidget);
    expect(find.text(s.f('mystery_worth', [0, 5])), findsOneWidget);
    await press(t, 'mystery_fix');
    expect(find.text(s.f('mystery_last', ['არა', 'ა'])), findsOneWidget);
    await press(t, 'mystery_pause');
    for (final b in ['mystery_guess', 'mystery_pass', 'mystery_fix', 'mystery_end']) {
      expect(enabled(t, b), isFalse, reason: b);
    }
    await press(t, 'mystery_pause');
    await press(t, 'mystery_pass');
    expect(find.text(s.f('mystery_turn', ['ბ'])), findsOneWidget);
  });

  testWidgets('the back button asks before the points are lost', (t) async {
    await open(
      t,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page('ka', [peru]))),
          child: const Text('open'),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await press(t, 'mystery_start');
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text(const S('ka')['mystery_leave_ask']), findsOneWidget);
    await press(t, 'mystery_sure');
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('a screen reader gets each card with its answer, and each team with its points', (t) async {
    final handle = t.ensureSemantics();
    const s = S('ka');
    await open(t, page('ka', [peru]));
    await press(t, 'mystery_start');
    final question = s['mystery_card_sea'];
    expect(find.bySemanticsLabel('$question დახურულია'), findsOneWidget);
    await press(t, 'mystery_card_sea');
    expect(find.bySemanticsLabel('$question კი'), findsOneWidget);
    expect(find.bySemanticsLabel(s.f('mystery_info', [question])), findsNothing, reason: 'it is a tooltip');
    expect(find.byTooltip(s.f('mystery_info', [question])), findsOneWidget);
    expect(find.bySemanticsLabel(s.f('mystery_score_turn', ['ა', 0])), findsOneWidget);
    expect(find.bySemanticsLabel(s.f('mystery_score', ['ბ', 0])), findsOneWidget);
    await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  for (final dark in [false, true]) {
    testWidgets('the words are easy to read on the ${dark ? 'dark' : 'light'} theme', (t) async {
      final handle = t.ensureSemantics();
      await open(t, page('ka', [peru]), dark: dark);
      await press(t, 'mystery_start');
      await press(t, 'mystery_card_sea');
      await expectLater(t, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  }

  testWidgets('with large text no question on a card is cut', (t) async {
    await open(t, page('ka', [peru]), size: const Size(320, 640), text: 2);
    await press(t, 'mystery_start');
    for (final card in mysteryCards.values.expand((c) => c)) {
      final p = t.renderObject<RenderParagraph>(
        find.descendant(of: find.text(const S('ka')['mystery_card_$card']), matching: find.byType(RichText)),
      );
      expect(p.getMinIntrinsicHeight(p.size.width), lessThanOrEqualTo(p.size.height + 1), reason: card);
    }
  });

  group('the setup', () {
    // Read outside a test: what a test begins to read stays tied to its own clock.
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      await loadMystery();
    });

    /// Presses what waits for the data files, which takes real time.
    Future<void> pressAndLoad(WidgetTester t, String key) async {
      await t.tap(find.byKey(Key(key)));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pumpAndSettle();
    }

    testWidgets('two to eight teams, one to twenty rounds', (t) async {
      await open(t, const MysterySetupPage(s: S('ka')), size: const Size(500, 1600));
      for (var i = 0; i < 6; i++) {
        await press(t, 'mystery_add');
      }
      expect(enabled(t, 'mystery_add'), isFalse);
      expect(find.byKey(const Key('mystery_name_7')), findsOneWidget);
      for (var i = 7; i > 1; i--) {
        await press(t, 'mystery_remove_$i');
      }
      expect(find.byKey(const Key('mystery_remove_0')), findsNothing);
      for (var i = 0; i < 20; i++) {
        await press(t, 'mystery_more');
      }
      expect(t.widget<Text>(find.byKey(const Key('mystery_rounds'))).data, '20');
      for (var i = 0; i < 25; i++) {
        await press(t, 'mystery_fewer');
      }
      expect(t.widget<Text>(find.byKey(const Key('mystery_rounds'))).data, '1');
    });

    testWidgets('the teacher chooses the countries and their order', (t) async {
      await open(t, const MysterySetupPage(s: S('ka')), size: const Size(500, 1400));
      await t.enterText(find.byKey(const Key('mystery_name_0')), ' არწივები ');
      await t.tap(find.text(const S('ka')['mystery_chosen']));
      await t.pumpAndSettle();
      expect(enabled(t, 'mystery_play'), isFalse);
      await pressAndLoad(t, 'mystery_choose');
      for (final (search, id) in [('პერუ', 'PER'), ('საფრ', 'FRA')]) {
        await t.enterText(find.byKey(const Key('mystery_search')), search);
        await t.pumpAndSettle();
        await press(t, 'mystery_pick_$id');
      }
      await press(t, 'mystery_pick_ok');
      await pressAndLoad(t, 'mystery_play');
      final game = t.widget<MysteryScreenPage>(find.byType(MysteryScreenPage));
      expect([for (final c in game.secrets) c.id], ['PER', 'FRA']);
      expect(game.teams, ['არწივები', 'გუნდი 2']);
    });

    testWidgets('by chance: as many different countries as rounds', (t) async {
      await open(t, const MysterySetupPage(s: S('en')), size: const Size(360, 740), text: 2);
      expect(t.takeException(), isNull);
      await pressAndLoad(t, 'mystery_play');
      final game = t.widget<MysteryScreenPage>(find.byType(MysteryScreenPage));
      expect({for (final c in game.secrets) c.id}, hasLength(5));
      expect(t.takeException(), isNull);
    });
  });
}
