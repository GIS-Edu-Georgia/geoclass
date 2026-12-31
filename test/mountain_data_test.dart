// The peaks of Georgia prepared for the game "mountains, glaciers and ranges" (tool/features/build_peaks.py).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/puzzle.dart';
import 'package:latlong2/latlong.dart';

/// Written by hand from a map, not from the script: where a few well-known summits are and about how high.
const known = {
  'შხარა': (43.0, 43.11, 5193, 'ge_samegrelo_upper_svaneti'),
  'მყინვარწვერი': (42.70, 44.52, 5054, 'ge_mtskheta_mtianeti'),
  'თებულოსმთა': (42.57, 45.32, 4494, 'ge_kakheti'),
  'დიდი აბული': (41.44, 43.65, 3300, 'ge_samtskhe_javakheti'),
  'აგეფსთა': (43.55, 40.48, 3257, 'ge_abkhazia'),
};

void main() {
  final data = jsonDecode(File('assets/features/ge_peaks.json').readAsStringSync()) as Map<String, dynamic>;
  final peaks = (data['features'] as List).cast<Map<String, dynamic>>();
  final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());
  String ka(Map<String, dynamic> p) => (p['name'] as Map)['ka'] as String;
  LatLng at(Map<String, dynamic> p) => LatLng((p['at'] as List)[1] as double, (p['at'] as List)[0] as double);

  test('says where it comes from and under which licence', () {
    expect(data['dataset'], 'ge_peaks');
    expect(data['version'], 1);
    final source = (data['sources'] as List).single as Map;
    expect(source['id'], 'osm');
    expect(source['licence'], 'ODbL 1.0');
    expect(source['attribution'], '© OpenStreetMap contributors');
    expect(source['url'], 'https://www.openstreetmap.org/copyright');
  });

  test('every peak is once in the file, with a clean Georgian name, a height, a region and a source', () {
    expect(peaks.map((p) => p['id']).toSet().length, peaks.length);
    final regions = {for (final r in units.regions) r.id};
    for (final p in peaks) {
      final name = ka(p);
      expect(p['kind'], 'peak', reason: name);
      expect(name, matches(RegExp(r'^[ა-ჰ][ა-ჰ \-]*$')), reason: name);
      expect(name, isNot(matches(RegExp(r'^მ[ .]'))), reason: name);
      expect(p['elevationM'], inInclusiveRange(100, 5203), reason: name);
      expect(p['regions'], isNotEmpty, reason: name);
      expect(regions.containsAll(p['regions'] as List), isTrue, reason: name);
      expect(p['from'], {'geometry': 'osm', 'name': 'osm', 'elevation': 'osm'}, reason: name);
      expect(p['level'], isIn([1, 2, 3]), reason: name);
    }
  });

  test('a summit lies in the first of its regions or on the border', () {
    const metres = Distance();
    for (final p in peaks) {
      final region = units.region((p['regions'] as List).first as String)!;
      final q = at(p);
      final inside = insideRings(Offset(q.longitude, q.latitude), region.rings);
      if (inside) continue;
      final near = region.rings.expand((r) => r).any((v) => metres(LatLng(v.dy, v.dx), q) < 3000);
      expect(near, isTrue, reason: ka(p));
    }
  });

  test('all regions take part', () {
    final used = peaks.expand((p) => (p['regions'] as List).cast<String>()).toSet();
    expect(used, {for (final r in units.regions) r.id});
  });

  test('well-known summits are where they should be', () {
    const metres = Distance();
    for (final MapEntry(key: name, value: (lat, lon, height, region)) in known.entries) {
      final p = peaks.singleWhere((p) => ka(p) == name);
      expect(metres(LatLng(lat, lon), at(p)), lessThan(3000), reason: name);
      expect(p['elevationM'], height, reason: name);
      expect(p['regions'], contains(region), reason: name);
      expect(p['level'], 1, reason: name);
    }
  });

  test('a namesake is told apart by its region, and two in one region are not both offered', () {
    final seen = <String>{};
    for (final p in peaks) {
      for (final r in p['regions'] as List) {
        expect(seen.add('${ka(p)} $r'), isTrue, reason: '${ka(p)} $r');
      }
    }
  });

  test('another name to accept is not the name of another summit', () {
    final names = {for (final p in peaks) ka(p)};
    final also = peaks.expand((p) => (p['also'] as List? ?? const []).cast<String>()).toList();
    expect(also, isNotEmpty);
    expect(also.where(names.contains), isEmpty);
  });
}
