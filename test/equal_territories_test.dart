import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/coordinates_setup_page.dart';
import 'package:geoclass/evidence_setup_page.dart';
import 'package:geoclass/layout.dart';
import 'package:geoclass/places.dart';
import 'package:geoclass/plates.dart';
import 'package:geoclass/puzzle.dart';
import 'package:geoclass/thematic/thematic.dart';
import 'package:geoclass/thematic/thematic_map.dart';

/// All of Georgia takes part in every game by the same rules, divided the way Georgia divides it. Each check runs for
/// Abkhazia, for Shida Kartli with Tskhinvali in it, and for an ordinary region beside them.
void main() {
  final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());
  final shapes = parsePlateShapes(File('assets/plates.json').readAsStringSync());
  final places = PlaceIndex.parse(File('assets/places.txt').readAsStringSync(), const {});

  for (final (id, ka, en, town, km2) in const [
    ('ge_abkhazia', 'აფხაზეთი', 'Abkhazia', 'სოხუმი', 8660.0),
    ('ge_shida_kartli', 'შიდა ქართლი', 'Shida Kartli', 'ცხინვალი', 5670.0),
    ('ge_kakheti', 'კახეთი', 'Kakheti', 'თელავი', 11310.0),
  ]) {
    group(en, () {
      final at = units.regions.indexWhere((r) => r.id == id);
      bool inside(double lat, double lon) => insideRings(Offset(lon, lat), units.regions[at].rings);

      test('data: a region like the others, of the right size, with no holes', () {
        final raw = jsonDecode(File('assets/ge_units.json').readAsStringSync()) as Map<String, dynamic>;
        expect(raw.keys, unorderedEquals(['regions', 'municipalities', 'before']));
        final records = raw['regions'] as List;
        expect((records[at] as Map).keys, (records.first as Map).keys);
        expect(units.region(id)!.ka, ka);
        expect(units.region(id)!.en, en);
        expect(units.region(id)!.rings, hasLength(1));
        expect(unitAreaKm2(units.region(id)!), closeTo(km2, km2 * 0.01));
      });

      test('puzzle, regions: an ordinary piece that the student places', () {
        final board = buildBoard(units, const PuzzleSpec(kind: 'regions', seed: 1));
        final piece = board.pieces.singleWhere((p) => p.id == id);
        expect(piece.index, at);
        expect(insideRings(piece.labelAt, piece.rings), isTrue);
        expect(board.pieces.map((p) => p.color), contains(piece.color));
        expect(board.later, isEmpty);
      });

      test('puzzle, municipalities of Georgia: its ground is covered by pieces', () {
        final board = buildBoard(units, const PuzzleSpec(kind: 'municipalities', seed: 1));
        final own = units.municipalitiesOf(id).map((m) => m.id).toList();
        expect(board.pieces.map((p) => p.id), containsAll(own.isEmpty ? [id] : own));
        expect(board.later, isEmpty);
      });

      test('puzzle, jigsaw and hexagons: in the picture of Georgia, and an area of its own', () {
        for (final kind in ['grid', 'hex']) {
          final all = buildBoard(units, PuzzleSpec(kind: kind, rows: 4, cols: 5, seed: 1, look: 'color'));
          expect(all.picture.map((p) => p.id), contains(id));
          final own = buildBoard(units, PuzzleSpec(kind: kind, area: id, rows: 4, cols: 5, seed: 1, look: 'color'));
          expect(own.pieces.length, greaterThan(5));
        }
      });

      test('map layout: it can be tapped, has its own colour and counts in the score', () {
        final map = SheetMap.of(units, 'georgia');
        expect(map.units[at].id, id);
        expect(map.unitAt(PuzzlePiece(0, '', '', '', map.rings[at]).labelAt), at);
        final legend = makeLegend(map.units.length, Random(3));
        expect(legend.where((c) => c == legend[at]), hasLength(1));
        final full = Sheet(List.of(legend), []);
        final without = Sheet(List.of(legend)..[at] = -1, []);
        expect(layoutScore(legend, full), 70);
        expect(layoutScore(legend, without), (70 * (legend.length - 1) / legend.length).round());
      });

      for (final level in ['regions', 'municipalities']) {
        test('thematic map, $level: its row is matched, classified and coloured', () {
          final level0 = levelUnits(units, level);
          final own = units.municipalitiesOf(id).map((m) => m.id).toSet();
          final mine = level == 'regions' || own.isEmpty ? {id} : own;
          expect(level0.map((u) => u.id).toSet().containsAll(mine), isTrue);
          for (final lang in ['ka', 'en']) {
            final table = readTable(utf8.encode(sampleCsv(level0, lang)), 'areas.csv');
            final m = matchUnits(table, level0);
            expect(m.units, level0.map((u) => u.id));
            final st = settingsFrom(
              table: table,
              level: level,
              title: '',
              mode: 'free',
              rowUnits: m.units,
              columns: [1],
              kinds: ['count'],
            );
            final base = ThematicBase.of(units, st);
            expect(base.others, isEmpty);
            final view = ThematicView.of(base, st, const ThematicChoice(field: 0));
            for (final u in mine) {
              expect(view.fillOf(st.units.indexOf(u)), isNot(thematicNoData));
            }
          }
        });
      }

      test('colour plates: hidden in a plate like any other region', () {
        final shape = shapes.singleWhere((x) => x.id == id);
        expect((shape.group, shape.ka, shape.en), ('ge_region', ka, en));
        final count = shapes.where((x) => x.group == 'ge_region').length;
        expect(makeDeck(shapes, {'ge_region'}, count, 'red_green', Random(1)).map((p) => p.shape), contains(id));
        expect(makePlate(shape, platePalettes.first, 1).length, greaterThan(800));
      });

      test('places: the search finds its town, and random tasks come from it too', () {
        final found = places.places.where((p) => p.ka == town && inside(p.lat, p.lon));
        expect(found, isNotEmpty);
        expect(found.first.country, 'GE');
        final r = Random(5);
        final tasks = randomTasks(places, 400, 'mix', 'mix', random: r);
        expect(tasks.where((t) => inside(t.lat, t.lon)), isNotEmpty);
        final evidence = randomEvidenceTasks(places, 400, random: r);
        expect(evidence.where((t) => inside(t.lat, t.lon)), isNotEmpty);
      });
    });
  }

  test('no code and no server rule names either territory', () {
    final names = RegExp('abkhazia|tskhinvali|ossetia|აფხაზ|ცხინვალ|ოსეთ', caseSensitive: false);
    for (final dir in ['lib', 'worker/src']) {
      for (final f in Directory(dir).listSync(recursive: true).whereType<File>()) {
        // Texts: the legal note on the map data page.
        if (f.path.endsWith('l10n.dart') || !RegExp(r'\.(dart|ts)$').hasMatch(f.path)) continue;
        expect(names.hasMatch(f.readAsStringSync()), isFalse, reason: f.path);
      }
    }
  });

  test('names painted on the board, the sheet and the thematic page have the app font, so Georgian shows', () {
    for (final path in ['lib/puzzle.dart', 'lib/layout.dart', 'lib/thematic/thematic_map.dart']) {
      final painters = File(path).readAsStringSync().split('TextPainter(').skip(1).toList();
      expect(painters, isNotEmpty, reason: path);
      for (final p in painters) {
        expect(p.substring(0, p.indexOf('layout(')), contains('fontFamily: canvasFont'), reason: path);
      }
    }
  });

  test('Georgia is divided the way Georgia divides it: each town in its region and municipality', () {
    String? of(List<GeoUnit> list, double lat, double lon) =>
        list.where((u) => insideRings(Offset(lon, lat), u.rings)).map((u) => u.en).singleOrNull;
    for (final (town, lat, lon, region) in const [
      ('Tskhinvali', 42.228, 43.966, 'Shida Kartli'),
      ('Java', 42.390, 43.924, 'Shida Kartli'),
      ('Eredvi', 42.245, 44.02, 'Shida Kartli'),
      ('Akhalgori', 42.124, 44.483, 'Mtskheta-Mtianeti'),
      ('Oni', 42.52, 43.65, 'Racha-Lechkhumi and Kvemo Svaneti'), // Kvaisa
    ]) {
      expect(of(units.regions, lat, lon), region, reason: town);
      expect(of(units.municipalities, lat, lon), town);
    }
    expect(units.regions, hasLength(12));
    expect(units.municipalities, hasLength(70));
    expect(units.municipalitiesOf('ge_shida_kartli'), hasLength(9));
    expect(units.municipalitiesOf('ge_mtskheta_mtianeti'), hasLength(5));
  });

  test('the regions cover the same ground as before, and municipalities fill their regions', () {
    double km2(Iterable<GeoUnit> list) => list.fold(0, (sum, u) => sum + unitAreaKm2(u));
    expect(km2(units.regions), closeTo(km2(units.before!.regions), 1));
    for (final r in units.regions) {
      final own = units.municipalitiesOf(r.id);
      if (own.isNotEmpty) expect(km2(own), closeTo(unitAreaKm2(r), 1), reason: r.id);
    }
    // Every other unit is the very one it was.
    for (final (now, was) in [
      (units.regions, units.before!.regions),
      (units.municipalities, units.before!.municipalities),
    ]) {
      final old = {for (final u in was) u.id: u};
      final same = now.where((u) => old[u.id] != null && listEquals(old[u.id]!.rings.first, u.rings.first));
      expect(same, hasLength(now == units.regions ? 8 : 62));
    }
  });

  group('sessions made before the regions were joined', () {
    final before = units.before!;

    test('a puzzle has the pieces it was made with, in their places', () {
      final regions = buildBoard(units, const PuzzleSpec(kind: 'regions', seed: 1, pieces: 13));
      expect(regions.pieces.map((p) => p.id), before.regions.map((r) => r.id));
      expect(regions.later, isEmpty);
      final towns = buildBoard(units, const PuzzleSpec(kind: 'municipalities', seed: 1, pieces: 66));
      expect(towns.pieces.map((p) => p.id), before.allMunicipalities.map((r) => r.id));
      final older = buildBoard(units, const PuzzleSpec(kind: 'municipalities', seed: 1, pieces: 65));
      expect(older.pieces, hasLength(65));
      expect(older.pieces.last.id, 'ge_abkhazia');
      expect(older.later, hasLength(1));
      final own = buildBoard(
        units,
        const PuzzleSpec(kind: 'municipalities', area: 'ge_shida_kartli', seed: 1, pieces: 4),
      );
      expect(own.pieces.map((p) => p.id), before.municipalitiesOf('ge_shida_kartli').map((m) => m.id));
      expect(own.later, isEmpty);
    });

    test('hexagons and a jigsaw of a region that changed or is gone', () {
      for (final area in before.regions.map((r) => r.id)) {
        for (final kind in ['hex', 'grid']) {
          PuzzleSpec spec(int pieces) =>
              PuzzleSpec(kind: kind, area: area, rows: 5, cols: 5, seed: 1, look: 'color', pieces: pieces);
          final made = buildBoard(before, spec(0)).pieces.length;
          expect(buildBoard(units, spec(made)).pieces, hasLength(made), reason: '$area $kind');
        }
      }
    });

    test('12 regions, as first made, are the 12 of now', () {
      final board = buildBoard(units, const PuzzleSpec(kind: 'regions', seed: 1, pieces: 12));
      expect(board.pieces.map((p) => p.id), units.regions.map((r) => r.id));
      expect(board.later, isEmpty);
    });

    test('a sheet can still be coloured in full', () {
      final map = SheetMap.of(units, 'georgia', legend: 13);
      expect(map.units.map((u) => u.id), before.regions.map((r) => r.id));
      final legend = makeLegend(13, Random(3));
      expect(layoutScore(legend, Sheet(List.of(legend), [])), 70);
      expect(SheetMap.of(units, 'ge_shida_kartli', legend: 4).units, hasLength(4));
      expect(SheetMap.of(units, 'georgia').units, hasLength(12));
      expect(SheetMap.of(units, 'georgia', legend: 12).later, isEmpty);
    });

    test('a thematic map colours every unit of its table', () {
      for (final level in thematicLevels) {
        final was = levelUnits(before, level);
        final table = readTable(utf8.encode(sampleCsv(was, 'ka')), 'areas.csv');
        final m = matchUnits(table, was);
        final st = settingsFrom(
          table: table,
          level: level,
          title: '',
          mode: 'free',
          rowUnits: m.units,
          columns: [1],
          kinds: ['count'],
        );
        final base = ThematicBase.of(units, st);
        expect(base.units, isNot(contains(null)));
        expect(base.others, isEmpty);
      }
    });

    test('a colour plate of a unit the games no longer have still has its outline, and no new deck takes it', () {
      final gone = shapes.where((x) => !plateGroups.contains(x.group)).toList();
      expect(gone, hasLength(1));
      expect(before.regions.map((r) => r.id), contains(gone.single.id));
      expect(units.region(gone.single.id), isNull);
      final deck = makeDeck(shapes, plateGroups.toSet(), shapes.length, 'mix', Random(1));
      expect(deck.map((p) => p.shape), isNot(contains(gone.single.id)));
    });
  });
}
