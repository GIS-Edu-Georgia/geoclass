// The glaciers of Georgia prepared for the mountains game (tool/features/build_glaciers.py).
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/mountains/peaks.dart';
import 'package:geoclass/puzzle.dart';
import 'package:latlong2/latlong.dart';

/// Written by hand from a map, not from the script: about where a few well-known glaciers are.
const known = {
  'ადიშის მყინვარი': (43.00, 43.02, 'ge_samegrelo_upper_svaneti'),
  'გერგეტის მყინვარი': (42.67, 44.50, 'ge_mtskheta_mtianeti'),
  'კირტიშოს მყინვარი': (42.82, 43.57, 'ge_racha_lechkhumi_and_kvemo_svaneti'),
};

/// Square kilometres of a ring.
double km2(List<LatLng> ring) {
  final k = cos(ring.first.latitudeInRad) * 111.32 * 110.95;
  var sum = 0.0;
  for (var i = 0; i < ring.length; i++) {
    final a = ring[i], b = ring[(i + 1) % ring.length];
    sum += a.longitude * b.latitude - b.longitude * a.latitude;
  }
  return sum.abs() / 2 * k;
}

bool crosses(List<LatLng> ring) {
  double side(LatLng a, LatLng b, LatLng c) =>
      (b.longitude - a.longitude) * (c.latitude - a.latitude) - (b.latitude - a.latitude) * (c.longitude - a.longitude);
  final n = ring.length;
  for (var i = 0; i < n; i++) {
    for (var j = i + 2; j < n; j++) {
      if (i == 0 && j == n - 1) continue;
      final (a, b, c, d) = (ring[i], ring[i + 1], ring[j], ring[(j + 1) % n]);
      if (side(a, b, c) * side(a, b, d) < 0 && side(c, d, a) * side(c, d, b) < 0) return true;
    }
  }
  return false;
}

void main() {
  final outlines = File('assets/features/ge_glaciers.json'), names = File('assets/features/ge_glacier_names.json');
  final data = jsonDecode(outlines.readAsStringSync()) as Map<String, dynamic>;
  final called = jsonDecode(names.readAsStringSync()) as Map<String, dynamic>;
  final features = (data['features'] as List).cast<Map<String, dynamic>>();
  final glaciers = parseGlaciers(outlines.readAsStringSync(), names.readAsStringSync());
  final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());

  test('two sources, two files, each with its own licence', () {
    final shape = (data['sources'] as List).single as Map, name = (called['sources'] as List).single as Map;
    expect(shape['licence'], 'CC BY 4.0');
    expect(shape['url'], 'https://doi.org/10.5281/zenodo.5116329');
    expect(shape['attribution'], contains('Tielidze'));
    expect(shape['changes'], isNotEmpty);
    expect(name['licence'], 'ODbL 1.0');
    expect(name['attribution'], '© OpenStreetMap contributors');
    expect({for (final f in features) f['id']}, (called['names'] as Map).keys.toSet());
    for (final f in features) {
      expect(f.keys, isNot(contains('name')));
    }
  });

  test('every glacier says when it was mapped', () {
    for (final f in features) {
      expect(f['kind'], 'glacier');
      expect(f['observed'], isIn(['2019', '2019–2020', '2020']), reason: '${f['id']}');
    }
  });

  test('names are Georgian and whole', () {
    expect(glaciers, hasLength(features.length));
    for (final g in glaciers) {
      expect(g.ka, matches(RegExp(r'^[ა-ჰ][ა-ჰ \-]*$')));
      if (!g.ka.contains('მყინვარი')) expect(g.ka, isNot(matches(RegExp(r'(ის|ას|ოს|უს)$'))));
    }
  });

  test('outlines are whole, do not cross themselves and keep the area of the source', () {
    for (final g in glaciers) {
      expect(g.rings, isNotEmpty, reason: g.ka);
      for (final ring in g.rings) {
        expect(ring.length, greaterThanOrEqualTo(3), reason: g.ka);
        expect(ring.first, isNot(ring.last), reason: g.ka);
        expect(crosses(ring), isFalse, reason: g.ka);
      }
      // The rocks inside are filled, so the drawn area may be a little larger.
      final drawn = g.rings.fold(0.0, (sum, r) => sum + km2(r));
      expect(drawn / g.km2!, inInclusiveRange(0.85, 1.25), reason: '${g.ka}: $drawn of ${g.km2}');
    }
  });

  test('the mark stands on the glacier, in one of its regions', () {
    const metres = Distance();
    for (final g in glaciers) {
      final at = Offset(g.at.longitude, g.at.latitude);
      final rings = [
        for (final r in g.rings) [for (final p in r) Offset(p.longitude, p.latitude)],
      ];
      expect(rings.any((r) => insideRings(at, [r])), isTrue, reason: g.ka);
      expect(g.regions, isNotEmpty, reason: g.ka);
      final near = g.regions
          .map((r) => units.region(r)!)
          .any(
            (r) =>
                insideRings(at, r.rings) ||
                r.rings.expand((v) => v).any((v) => metres(LatLng(v.dy, v.dx), g.at) < 3000),
          );
      expect(near, isTrue, reason: g.ka);
    }
  });

  test('well-known glaciers are where they should be', () {
    const metres = Distance();
    for (final MapEntry(key: name, value: (lat, lon, region)) in known.entries) {
      final g = glaciers.singleWhere((g) => g.ka == name);
      expect(metres(LatLng(lat, lon), g.at), lessThan(4000), reason: name);
      expect(g.regions, contains(region), reason: name);
      expect(g.level, 1, reason: name);
    }
  });

  test('small enough to come with the app', () {
    expect(outlines.lengthSync() + names.lengthSync(), lessThan(300 * 1024));
  });
}
