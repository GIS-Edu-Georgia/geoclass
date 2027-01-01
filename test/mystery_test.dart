// The rules of the "mystery country" game. The moves are in test/fixtures/mystery_rules.json, shared with the server.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/l10n.dart';
import 'package:geoclass/mystery/mystery.dart';

void main() {
  final rules = jsonDecode(File('test/fixtures/mystery_rules.json').readAsStringSync()) as Map<String, dynamic>;
  final some = {
    for (final c in (rules['countries'] as List).cast<Map<String, dynamic>>())
      c['id'] as String: MysteryCountry(
        id: c['id'] as String,
        iso: '',
        ka: c['id'] as String,
        en: c['id'] as String,
        continents: (c['continents'] as List).cast<String>(),
        hemispheres: (c['hemispheres'] as List).cast<String>(),
        capitals: [for (final x in c['capitals'] as List) (ka: x['ka'] as String, en: x['en'] as String)],
        cards: (c['cards'] as Map).cast<String, bool>(),
      ),
  };

  group('the shared games:', () {
    for (final game in (rules['games'] as List).cast<Map<String, dynamic>>()) {
      test(game['name'] as String, () {
        final m = Mystery(
          [for (var i = 0; i < (game['teams'] as int); i++) 'T$i'],
          [for (final id in game['secrets'] as List) some[id]!],
          some.keys.toSet(),
        );
        for (final (i, move) in (game['moves'] as List).cast<Map<String, dynamic>>().indexed) {
          final ok = m.act(move['do'] as Map<String, dynamic>);
          final now = {
            'ok': ok,
            'phase': m.phase.name,
            'round': m.round,
            'turn': m.turn,
            'acted': m.acted,
            'paused': m.paused,
            'hints': m.hints,
            'worth': m.worth,
            'scores': m.scores,
            'answer': m.steps.isEmpty ? null : m.steps.last.yes,
          };
          for (final MapEntry(:key, :value) in (move['then'] as Map<String, dynamic>).entries) {
            expect(now.containsKey(key), isTrue, reason: key);
            expect(now[key], value, reason: 'move ${i + 1} ${move['do']}: $key');
          }
        }
      });
    }
  });

  test('the winners: the most points, all of them if equal, nobody without a point', () {
    final m = Mystery(['A', 'B', 'C'], [some['FRA']!], some.keys.toSet());
    expect(m.winners, isEmpty);
    m.scores.setAll(0, [3, 5, 5]);
    expect(m.winners, [1, 2]);
    expect(m.ranking, [1, 2, 0]);
  });

  test('chance never brings the same country twice', () {
    final all = [for (var i = 0; i < 25; i++) i];
    for (var seed = 0; seed < 50; seed++) {
      final picked = pickSecrets(all, 20, Random(seed));
      expect(picked, hasLength(20));
      expect(picked.toSet(), hasLength(20));
    }
    expect({for (var seed = 0; seed < 50; seed++) pickSecrets(all, 1, Random(seed)).single}.length, greaterThan(10));
  });

  group('the real countries:', () {
    final list = parseMystery(
      File('assets/mystery/countries.json').readAsStringSync(),
      File('assets/mystery/heritage.json').readAsStringSync(),
      File('assets/countries.json').readAsStringSync(),
    );

    test('each has names, a flag and an answer to every card', () {
      expect(list.length, greaterThanOrEqualTo(100));
      for (final c in list) {
        expect(c.ka, matches(RegExp('[ა-ჰ]')), reason: c.id);
        expect(c.en, isNotEmpty);
        expect(File(c.flag).existsSync(), isTrue, reason: c.flag);
        for (final card in mysteryAllCards) {
          expect(c.answer(card), isNotNull, reason: '${c.id} $card');
        }
      }
      final georgia = list.firstWhere((c) => c.id == 'GEO');
      expect([georgia.answer('continent:Europe'), georgia.answer('continent:Asia')], [true, true]);
      expect(georgia.answer('cultural'), isTrue);
      expect(georgia.landmark, isNotNull);
    });

    test('no two have the same name', () {
      expect({for (final c in list) c.ka}.length, list.length);
      expect({for (final c in list) c.en}.length, list.length);
    });
  });

  test('every card has its question and its rule in both languages', () {
    for (final lang in ['ka', 'en']) {
      for (final card in mysteryCards.values.expand((c) => c)) {
        expect(S.keys[lang], contains('mystery_card_$card'));
        expect(S.keys[lang], contains('mystery_rule_$card'));
        expect(mysterySources, contains(card));
      }
      for (final group in mysteryCards.keys) {
        expect(S.keys[lang], contains('mystery_group_$group'));
      }
      for (final x in [...mysteryContinents, ...mysteryHemispheres]) {
        expect(S.keys[lang], contains('mystery_$x'));
      }
    }
  });
}
