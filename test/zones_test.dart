import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/zones/zones.dart';

void main() {
  test('twelve zones, each with its map and its words in both languages', () {
    expect(zones, hasLength(12));
    final ids = {for (final z in zones) z.id};
    expect(ids, hasLength(12));
    for (final lang in ['ka', 'en']) {
      expect({for (final z in zones) z.name(lang)}, hasLength(12));
      for (final z in zones) {
        expect(z.fact(lang), endsWith('.'), reason: z.id);
        expect(z.where(lang), isNotEmpty, reason: z.id);
        // Said before the answer: the place must not give the name away.
        expect(z.where(lang).toLowerCase(), isNot(contains(z.name(lang).toLowerCase())), reason: z.id);
        for (final hint in ['ხმელთაშუა', 'ეკვატორ', 'mediterranean', 'equator', 'tropic', 'ტროპიკ']) {
          expect(z.where(lang).toLowerCase(), isNot(contains(hint)), reason: z.id);
        }
      }
    }
    for (final z in zones) {
      expect(z.near.length, greaterThanOrEqualTo(2), reason: z.id);
      expect(ids.containsAll(z.near), isTrue, reason: z.id);
      expect(z.near, isNot(contains(z.id)));
    }
    final files = {for (final f in Directory('assets/zones').listSync()) f.uri.pathSegments.last};
    expect(files, {
      'land_light.webp',
      'land_dark.webp',
      'touch.bin',
      'relief.webp',
      'relief_pale.webp',
      for (final id in ids) '$id.webp',
    });
  });

  test('every zone of the level is asked once, with four different answers', () {
    for (final (level, count) in [(ZoneLevel.easy, 7), (ZoneLevel.hard, 12)]) {
      for (var seed = 0; seed < 200; seed++) {
        final quiz = zoneQuiz(level, Random(seed));
        expect(quiz, hasLength(count));
        expect({for (final q in quiz) q.zone.id}, hasLength(count));
        for (final q in quiz) {
          final ids = {for (final c in q.choices) c.id};
          expect(ids, hasLength(4));
          expect(ids, contains(q.zone.id));
          expect(ids.difference({for (final z in zonesOf(level)) z.id}), isEmpty);
          expect(ids.containsAll({'rainforest', 'equatorial'}), isFalse, reason: 'both would be right');
        }
      }
    }
  });

  test('the hard level offers look-alikes', () {
    for (final q in zoneQuiz(ZoneLevel.hard, Random(1))) {
      expect(q.choices.where((c) => q.zone.near.contains(c.id)).length, greaterThanOrEqualTo(2), reason: q.zone.id);
    }
  });

  test('the right answer is not always in the same place', () {
    final places = {
      for (var seed = 0; seed < 20; seed++)
        for (final q in zoneQuiz(ZoneLevel.easy, Random(seed))) q.choices.indexOf(q.zone),
    };
    expect(places, {0, 1, 2, 3});
  });
}
