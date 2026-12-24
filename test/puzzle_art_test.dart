import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/puzzle.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// GeoClass's own map pictures for the puzzle (assets/puzzle/).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final units = parseGeoUnits(File('assets/ge_units.json').readAsStringSync());
  final index = parseArtIndex(File('assets/puzzle/index.json').readAsStringSync());
  final areas = ['georgia', for (final r in units.regions) r.id];

  test('every area has a picture that covers its board, hexagons too, at the same zoom', () {
    expect(index.keys, unorderedEquals(areas));
    for (final area in areas) {
      final (zoom, at) = index[area]!;
      expect(File('assets/puzzle/$area.webp').existsSync(), isTrue, reason: area);
      final hex = PuzzleSpec(kind: 'hex', area: area, rows: 3, look: 'map', seed: 1);
      for (final spec in [
        PuzzleSpec(kind: 'grid', area: area, rows: 3, cols: 3, look: 'map', seed: 1),
        for (final n in puzzleHexSizes) hex.copyWith(rows: hexRowsFor(units, hex, n)),
      ]) {
        final b = buildBoard(units, spec);
        expect(b.zoom, zoom, reason: area);
        final board = b.rect.shift(b.origin);
        expect(at.expandToInclude(board), at, reason: '$area ${spec.kind} ${spec.rows}');
      }
    }
  });

  test('the map look needs no network', () async {
    final offline = MockClient((r) async => throw http.ClientException('offline'));
    for (final area in areas) {
      final board = buildBoard(units, PuzzleSpec(kind: 'grid', area: area, rows: 3, cols: 3, look: 'map', seed: 1));
      final (art, map) = await puzzleArt(board, client: offline);
      expect(map, isTrue, reason: area);
      expect(Size(art.width.toDouble(), art.height.toDouble()), board.size);
      art.dispose();
    }
  });

  test('the picture lies where the map does: lakes and the sea are blue, forest green', () async {
    final board = buildBoard(units, const PuzzleSpec(kind: 'regions', look: 'map', seed: 1));
    final (art, _) = await puzzleArt(board);
    final bytes = (await art.toByteData())!;
    (int, int, int) at(double lon, double lat) {
      final p = mercator(Offset(lon, lat), board.zoom) - board.origin;
      final i = (p.dy.floor() * art.width + p.dx.floor()) * 4;
      return (bytes.getUint8(i), bytes.getUint8(i + 1), bytes.getUint8(i + 2));
    }

    for (final (lon, lat) in [(43.80, 41.45), (41.2, 42.2)]) {
      final (r, _, b) = at(lon, lat);
      expect(b, greaterThan(r + 40), reason: '$lon $lat'); // Lake Paravani, the Black Sea
    }
    final (r, g, b) = at(42.85, 41.90); // forest south of Kutaisi
    expect(g, greaterThan(r));
    expect(g, greaterThan(b));
  });

  test('an area only earlier sessions have still gets a map', () async {
    final gone = units.before!.regions.firstWhere((r) => units.region(r.id) == null);
    final board = buildBoard(units, PuzzleSpec(kind: 'grid', area: gone.id, rows: 4, cols: 4, look: 'map', seed: 1));
    expect((await puzzleArt(board)).$2, isTrue);
  });

  test('a picture that is missing: the puzzle goes on in plain colours', () async {
    final board = buildBoard(units, const PuzzleSpec(kind: 'regions', look: 'map', seed: 1));
    expect((await puzzleArt(board, bundle: _Empty())).$2, isFalse);
  });
}

class _Empty extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => throw StateError('no $key');
}
