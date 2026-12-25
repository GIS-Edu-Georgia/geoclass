import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/zones/zone_touch.dart';
import 'package:geoclass/zones/zones.dart';

void main() {
  final touch = ZoneTouch.parse(File('assets/zones/touch.bin').readAsBytesSync());
  Zone zone(String id) => zones.firstWhere((z) => z.id == id);
  List<String> at(double x, double y) => [for (final z in touch.at(Offset(x, y))) z.id];

  test('well-known places lie in their zones', () {
    // Where the places are on the picture was worked out from their coordinates by the Patterson projection.
    expect(at(0.497, 0.401), ['desert'], reason: 'the Sahara');
    expect(at(0.297, 0.543), ['rainforest', 'equatorial'], reason: 'the Amazon');
    expect(at(0.817, 0.145), ['taiga'], reason: 'Yakutia');
    expect(at(0.747, 0.067), ['tundra'], reason: 'Taimyr');
    expect(at(0.358, 0.074), ['ice'], reason: 'Greenland');
    expect(at(0.566, 0.540), ['savanna'], reason: 'the Serengeti');
    expect(at(0.653, 0.230), ['steppe'], reason: 'Kazakhstan');
    expect(at(0.504, 0.288), ['mediterranean'], reason: 'Rome');
    expect(at(0.497, 0.226), ['broadleaf'], reason: 'Germany');
    expect(at(0.878, 0.625), ['reefs'], reason: 'the Great Barrier Reef');
    expect(at(0.236, 0.205), ['taiga', 'wetlands'], reason: 'the lowland at Hudson Bay');
    expect(at(0.358, 0.361), isEmpty, reason: 'the Atlantic');
  });

  test('every zone has a place to touch', () {
    for (final z in zones) {
      var found = false;
      for (var y = 0; y < touch.height && !found; y++) {
        for (var x = 0; x < touch.width && !found; x++) {
          found = touch.at(Offset((x + 0.5) / touch.width, (y + 0.5) / touch.height)).any((o) => o.id == z.id);
        }
      }
      expect(found, isTrue, reason: z.id);
    }
  });

  test('beside the zone is near enough for a finger, farther is not', () {
    // From the Sahara west into the ocean.
    const y = 0.401;
    var edge = 0.497;
    while (at(edge, y).contains('desert')) {
      edge -= 0.001;
    }
    expect(at(edge, y), isEmpty);
    expect(touch.hits(zone('desert'), Offset(edge - 0.005, y)), isFalse);
    expect(touch.hits(zone('desert'), Offset(edge - 0.005, y), near: 0.015), isTrue);
    expect(touch.hits(zone('desert'), Offset(edge - 0.03, y), near: 0.015), isFalse);
    expect(touch.hits(zone('taiga'), const Offset(0.497, 0.401), near: 0.015), isFalse);
  });

  test('outside the map there is nothing, and no error', () {
    for (final p in const [Offset(-0.1, 0.5), Offset(1, 1), Offset(1.2, 0.5), Offset(0.5, -1)]) {
      expect(touch.at(p), isEmpty);
      expect(touch.hits(zone('taiga'), p, near: 0.02), isFalse);
    }
  });
}
