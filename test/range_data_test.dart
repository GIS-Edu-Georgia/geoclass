// The ranges of Georgia prepared for the mountains game (tool/features/build_ranges.py and
// build_drawn_ranges.py).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/mountains/peaks.dart';
import 'package:geoclass/puzzle.dart';
import 'package:latlong2/latlong.dart';

/// Written by hand from a map, not from the script: a place each range runs by, and a region it is in.
const known = {
  'კავკასიონის მთავარი ქედი': (42.505, 44.455, 'ge_mtskheta_mtianeti'), // the Cross Pass
  'რაჭის ქედი': (42.45, 43.10, 'ge_racha_lechkhumi_and_kvemo_svaneti'), // above Nikortsminda
  'სვანეთის ქედი': (42.92, 42.93, 'ge_samegrelo_upper_svaneti'), // Laila
  'მესხეთის ქედი': (41.83, 42.87, 'ge_imereti'), // the Zekari Pass
  'თრიალეთის ქედი': (41.69, 43.52, 'ge_samtskhe_javakheti'), // the Tskhratskaro Pass
  'ლიხის ქედი': (42.06, 43.49, 'ge_imereti'), // the Rikoti Pass
  'ცივ-გომბორის ქედი': (41.86, 45.28, 'ge_kakheti'), // the Gombori Pass
  'არსიანის ქედი': (41.63, 42.52, 'ge_adjara'), // the Goderdzi Pass
  'სამსრის ქედი': (41.50, 43.65, 'ge_samtskhe_javakheti'), // between Abuli and Samsari
};

void main() {
  final file = File('assets/features/ge_ranges.json');
  final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final drawnFile = File('assets/features/ge_ranges_drawn.json');
  final drawn = parsePeaks(drawnFile.readAsStringSync());
  final ranges = [...parsePeaks(file.readAsStringSync()), ...drawn];
  final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());
  const metres = Distance();
  double nearest(Peak r, LatLng at) =>
      r.lines.expand((l) => l).map((p) => metres(p, at)).reduce((a, b) => a < b ? a : b);

  test('its source and licence are in the file', () {
    final source = (data['sources'] as List).single as Map;
    expect(source['licence'], 'ODbL 1.0');
    expect(source['attribution'], '© OpenStreetMap contributors');
    expect(source['changes'], isNotEmpty);
  });

  test('the ranges drawn for GeoClass are a file of their own, with nothing from OpenStreetMap', () {
    expect(drawnFile.readAsStringSync(), isNot(contains('OpenStreetMap')));
    expect((jsonDecode(drawnFile.readAsStringSync()) as Map)['sources'], hasLength(1));
    expect(drawn.every((r) => r.id.startsWith('rd-') && r.lines.length == 1), isTrue);
    // These wait for the owner's check.
    for (final name in ['ერუშეთის', 'ლოქის', 'ალევის', 'ხარულის', 'ჩხალთის']) {
      expect(ranges.map((r) => r.ka), isNot(contains('$name ქედი')));
    }
  });

  test('a name is Georgian, whole and on one range only', () {
    for (final r in ranges) {
      expect(r.range, isTrue);
      expect(r.ka, matches(RegExp(r'^[ა-ჰ][ა-ჰ \-]*$')));
      expect(r.ka, isNot(contains('საზღვარი')));
      // Lines along the border of two regions are tagged as ridges too, with the names of the regions.
      expect(units.regions.map((u) => u.name('ka')), isNot(contains(r.ka)));
    }
    expect(namesIn(ranges), ranges.length);
    expect({for (final r in ranges) r.id}, hasLength(ranges.length));
  });

  test('lines, never points: long enough, and as long as the source says', () {
    for (final r in ranges) {
      expect(r.lines, isNotEmpty, reason: r.ka);
      var long = 0.0;
      for (final line in r.lines) {
        expect(line.length, greaterThanOrEqualTo(2), reason: r.ka);
        for (var i = 1; i < line.length; i++) {
          long += metres(line[i - 1], line[i]) / 1000;
        }
      }
      expect(r.km, greaterThanOrEqualTo(5), reason: r.ka);
      expect(long / r.km!, inInclusiveRange(0.85, 1.05), reason: '${r.ka}: $long of ${r.km}');
    }
  });

  test('the number stands on the line, in one of its regions', () {
    for (final r in ranges) {
      final line = r.lines.first;
      var best = double.infinity;
      for (var i = 1; i < line.length; i++) {
        for (var k = 0; k <= 50; k++) {
          final t = k / 50, a = line[i - 1], b = line[i];
          final at = LatLng(a.latitude + t * (b.latitude - a.latitude), a.longitude + t * (b.longitude - a.longitude));
          final d = metres(at, r.at);
          if (d < best) best = d;
        }
      }
      expect(best, lessThan(200), reason: r.ka);
      expect(r.regions, isNotEmpty, reason: r.ka);
      for (final id in r.regions) {
        expect(units.region(id), isNotNull, reason: r.ka);
      }
    }
  });

  test('well-known ranges are where they should be', () {
    for (final MapEntry(key: name, value: (lat, lon, region)) in known.entries) {
      final r = ranges.singleWhere((r) => r.ka == name);
      expect(nearest(r, LatLng(lat, lon)), lessThan(8000), reason: name);
      expect(r.regions, contains(region), reason: name);
      expect(r.level, 1, reason: name);
    }
  });

  test('enough well-known ones for a game, and small enough to come with the app', () {
    expect(ranges.where((r) => r.level == 1).length, greaterThanOrEqualTo(5));
    expect(file.lengthSync() + drawnFile.lengthSync(), lessThan(100 * 1024));
  });
}
