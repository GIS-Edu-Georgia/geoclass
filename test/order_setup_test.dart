import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/duel/duel.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/order/order.dart';
import 'package:geoclass/order/order_setup_page.dart';
import 'package:geoclass/puzzle.dart';

void main() {
  final world = parseDuelWorld(File('assets/world.json').readAsStringSync());
  final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());
  final worldPlaces = worldOrderPlaces(File('assets/world.json').readAsStringSync());
  final cache = <String, List<OrderPlace>>{};
  Future<List<OrderPlace>> load(String map, bool small) async =>
      cache.putIfAbsent('$map $small', () => orderPlacesOf(map, world, units, worldPlaces, small: small));

  Future<Map<String, dynamic>?> open(WidgetTester tester, {void Function()? then}) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Map<String, dynamic>? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await Navigator.of(context).push<Map<String, dynamic>>(
              MaterialPageRoute(
                builder: (_) =>
                    OrderSetupPage(s: const S('ka'), lang: 'ka', screen: false, load: load, random: Random(7)),
              ),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    then?.call();
    return result;
  }

  testWidgets('defaults: world, north to south, five places, five questions', (tester) async {
    await open(tester);
    expect(tester.widget<ChoiceChip>(find.byKey(const Key('order_map_world'))).selected, isTrue);
    expect(tester.widget<ChoiceChip>(find.byKey(const Key('order_dir_ns'))).selected, isTrue);
    expect(tester.widget<ChoiceChip>(find.byKey(const Key('order_count_5'))).selected, isTrue);
    expect(tester.widget<ChoiceChip>(find.byKey(const Key('order_questions_5'))).selected, isTrue);
    expect(find.byKey(const Key('order_question_4')), findsOneWidget);
    expect(find.byKey(const Key('order_question_5')), findsNothing);
  });

  testWidgets('Oceania cannot give six: the count is off', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('order_map_Oceania')));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(find.byKey(const Key('order_count_6'))).onSelected, isNull);
    await tester.tap(find.byKey(const Key('order_small')));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(find.byKey(const Key('order_count_4'))).onSelected, isNotNull);
  });

  testWidgets('a swap offers only places that keep the gap, and the list changes', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('order_map_ge_regions')));
    await tester.pumpAndSettle();
    final first = find.byKey(const Key('order_place_0_0'));
    final before = tester.widget<InputChip>(first).label as Text;
    await tester.tap(find.descendant(of: first, matching: find.byIcon(Icons.swap_horiz)));
    await tester.pumpAndSettle();
    final options = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('order_swap_'),
    );
    expect(options, findsWidgets);
    await tester.tap(options.first);
    await tester.pumpAndSettle();
    final after = tester.widget<InputChip>(find.byKey(const Key('order_place_0_0'))).label as Text;
    expect(after.data, isNot(before.data));
  });

  testWidgets('create gives settings whose order is the right one', (tester) async {
    Map<String, dynamic>? got;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => got = await Navigator.of(context).push<Map<String, dynamic>>(
              MaterialPageRoute(
                builder: (_) =>
                    OrderSetupPage(s: const S('ka'), lang: 'ka', screen: false, load: load, random: Random(7)),
              ),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('order_dir_we')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('order_go')));
    await tester.pumpAndSettle();
    expect(got, isNotNull);
    final order = got!['order'] as Map<String, dynamic>;
    expect(order['map'], 'world');
    expect(order['direction'], 'we');
    final places = {for (final p in cache['world false']!) p.id: p};
    for (final q in (order['questions'] as List).cast<Map<String, dynamic>>()) {
      final ids = [for (final i in (q['items'] as List).cast<Map<String, dynamic>>()) i['id'] as String];
      expect(q['order'], OrderQuestion([for (final id in ids) places[id]!]).rightOrder('we'));
    }
  });
}
