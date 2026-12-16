import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/coordinates_setup_page.dart';
import 'package:geoclass/evidence_setup_page.dart';
import 'package:geoclass/layout.dart';
import 'package:geoclass/places.dart';
import 'package:geoclass/plates.dart';
import 'package:geoclass/puzzle.dart';
import 'package:geoclass/thematic/thematic.dart';
import 'package:geoclass/thematic/thematic_map.dart';

/// All of Georgia takes part in every game by the same rules. Each check runs for Abkhazia and for the Tskhinvali
/// Region on its own, and for an ordinary region beside them.
void main() {
  final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());
  final shapes = parsePlateShapes(File('assets/plates.json').readAsStringSync());
  final places = PlaceIndex.parse(File('assets/places.txt').readAsStringSync(), const {});

  for (final (id, ka, en, town, km2) in const [
    ('ge_abkhazia', 'აფხაზეთი', 'Abkhazia', 'სოხუმი', 8660.0),
    ('ge_tskhinvali_region', 'ცხინვალის რეგიონი', 'Tskhinvali Region', 'ცხინვალი', 3855.0),
    ('ge_kakheti', 'კახეთი', 'Kakheti', 'თელავი', 11310.0),
  ]) {
    group(en, () {
      final at = units.regions.indexWhere((r) => r.id == id);
      bool inside(double lat, double lon) => insideRings(Offset(lon, lat), units.regions[at].rings);

      test('data: a region like the others, of the right size, with no holes', () {
        final raw = jsonDecode(File('assets/ge_units.json').readAsStringSync()) as Map<String, dynamic>;
        expect(raw.keys, unorderedEquals(['regions', 'municipalities']));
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

  test('sessions made with 12 regions still work: their pieces and colours keep their places', () {
    final before = buildBoard(units, const PuzzleSpec(kind: 'regions', seed: 1, pieces: 12));
    expect(before.pieces.map((p) => p.id), units.regions.take(12).map((r) => r.id));
    expect(before.later.map((p) => p.id), units.regions.skip(12).map((r) => r.id));
    final towns = buildBoard(units, const PuzzleSpec(kind: 'municipalities', seed: 1, pieces: 65));
    expect(towns.pieces, hasLength(65));
    expect(towns.pieces.last.id, 'ge_abkhazia');
    final map = SheetMap.of(units, 'georgia', legend: 12);
    expect(map.units, hasLength(12));
    expect(map.later, hasLength(1));
  });
}
