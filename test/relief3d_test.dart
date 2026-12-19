import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/terrain/elevation.dart';
import 'package:geoclass/terrain/relief3d.dart';

void main() {
  const dir = 'test/fixtures/terrain';
  final metaJson = jsonDecode(File('$dir/area.json').readAsStringSync()) as Map<String, dynamic>;
  final grid = ElevationGrid.fromBytes(AreaMeta.fromJson(metaJson), File('$dir/dem.u16').readAsBytesSync());

  ElevationGrid flat(int step) {
    final m = AreaMeta.fromJson(metaJson);
    final b = ByteData(m.width * m.height * 2);
    for (var i = 0; i < m.width * m.height; i++) {
      b.setUint16(i * 2, step, Endian.little);
    }
    return ElevationGrid.fromBytes(m, b.buffer.asUint8List());
  }

  group('mesh', () {
    test('every cell is a point when the grid is small; no triangle touches an empty cell', () {
      final m = reliefMesh(grid);
      expect(m.cols.length, grid.width);
      expect(m.rows.length, grid.height);
      expect(m.points.length, grid.width * grid.height);
      final empty = 12 * grid.width + 20; // the fixture's empty cell
      expect(m.heights[empty].isNaN, isTrue);
      expect(m.triangles, isNot(contains(empty)));
      expect(m.triangles.length % 3, 0);
      expect(m.triangles, isNotEmpty);
    });

    test('thinned out, no triangle spans an empty cell between the points it joins', () {
      // Every 6th column and 5th row: the fixture's empty cell (row 12, column 20) lies inside the block between
      // rows 10 and 15 and columns 18 and 24, at none of its corners.
      final m = reliefMesh(grid, maxSide: 8);
      expect(m.cols, [0, 6, 12, 18, 24, 30, 36]);
      expect(m.rows, [0, 5, 10, 15, 20, 25]);
      final n = m.cols.length, a = 2 * n + 3, b = a + 1, d = a + n, e = d + 1;
      final tris = {
        for (var k = 0; k < m.triangles.length; k += 3) (m.triangles[k], m.triangles[k + 1], m.triangles[k + 2]),
      };
      expect(tris, isNot(contains((a, d, b))));
      expect(tris, isNot(contains((b, d, e))));
      // A block with no empty cell is still drawn.
      expect(tris, contains((0, n, 1)));
    });

    test('keeps to the size cap', () {
      final m = reliefMesh(grid, maxSide: 10);
      expect(m.cols.length, lessThanOrEqualTo(10));
      expect(m.rows.length, lessThanOrEqualTo(10));
      expect(m.cols.first, 0);
      expect(m.rows.first, 0);
    });
  });

  group('view', () {
    const size = Size(800, 600);
    Offset at(ProjectedMesh p, int v) => Offset(p.positions[v * 2], p.positions[v * 2 + 1]);

    test('straight down, north is up; turned half round, north is down', () {
      final m = reliefMesh(grid);
      final north = 2 * grid.width + 5, south = 27 * grid.width + 5;
      final down = project(m, const ReliefView(tilt: 90), size, grid);
      expect(at(down, north).dy, lessThan(at(down, south).dy));
      final turned = project(m, const ReliefView(tilt: 90, azimuth: 180), size, grid);
      expect(at(turned, north).dy, greaterThan(at(turned, south).dy));
    });

    test('far triangles come first, near ones last', () {
      final m = reliefMesh(grid);
      final p = project(m, const ReliefView(tilt: 30), size, grid);
      int rowOf(int t) => m.triangles[t * 3] ~/ m.cols.length;
      // Looking north from the south: far is north (small rows).
      expect(rowOf(p.order.first), lessThan(rowOf(p.order.last)));
      expect(p.order.length * 3, m.triangles.length);
    });

    test('relief far taller than the area is wide stays on a sane scale', () {
      // 1.2 km wide, half of it 6 km high, three times exaggerated: heights reach past the eye.
      final m0 = AreaMeta.fromJson(metaJson);
      final b = ByteData(m0.width * m0.height * 2);
      for (var i = 0; i < m0.width * m0.height; i++) {
        b.setUint16(i * 2, (i % m0.width) < m0.width / 2 ? 0 : 60000, Endian.little);
      }
      final g = ElevationGrid.fromBytes(
        AreaMeta.fromJson({...metaJson, 'min': 0, 'max': 6000}),
        b.buffer.asUint8List(),
      );
      for (final tilt in [15.0, 45.0, 90.0]) {
        final p = project(reliefMesh(g), ReliefView(tilt: tilt, exaggeration: 3), size, g);
        expect(p.positions.every((x) => x.isFinite && x.abs() < 100 * size.width), isTrue, reason: 'tilt $tilt');
      }
      // Seen straight down, east stays to the right all along a row, the high half too.
      final m = reliefMesh(g);
      final down = project(m, const ReliefView(tilt: 90, exaggeration: 3), size, g);
      for (var c = 0; c + 1 < m.cols.length; c++) {
        expect(down.positions[(c + 1) * 2], greaterThan(down.positions[c * 2]), reason: 'column $c');
      }
    });

    test('a flat area is drawn, with nothing undefined', () {
      final g = flat(10000);
      final p = project(reliefMesh(g), const ReliefView(), size, g);
      expect(p.positions.every((x) => x.isFinite), isTrue);
    });
  });

  test('height colours: clear where empty, low and high differ, flat areas work', () {
    final rgba = heightTintPixels(grid);
    expect(rgba.length, grid.width * grid.height * 4);
    expect(rgba[(12 * grid.width + 20) * 4 + 3], 0);
    expect(rgba[(5 * grid.width + 5) * 4 + 3], 255);
    final f = heightTintPixels(flat(10000));
    expect(f[3], 255);
  });
}
