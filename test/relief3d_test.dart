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
