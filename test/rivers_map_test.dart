import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:geoclass/rivers/river_data.dart';
import 'package:geoclass/rivers/river_scene.dart';
import 'package:geoclass/terrain/relief3d.dart';

RiverData loadRivers() {
  List<int> read(String f) => File('assets/rivers/$f').readAsBytesSync();
  return RiverData.decode((
    area: File('assets/rivers/area.json').readAsStringSync(),
    dem: read('dem.u16.gz'),
    rivers: read('rivers.json.gz'),
    basins: read('basins.u16.gz'),
  ));
}

void main() {
  final data = loadRivers();
  River byName(String ka) => data.rivers.firstWhere((r) => r.ka == ka);

  group('the river network', () {
    test('every receiver exists, and the way down ends at a sea without going round', () {
      for (final r in data.rivers) {
        final way = data.wayDown(r);
        expect(way.length, r.level + 1, reason: r.ka);
        expect(way.last.to, isNull, reason: r.ka);
        expect(way.last.sea, r.sea, reason: r.ka);
      }
    });

    test('the systems of stage 1 hold', () {
      expect(data.wayDown(byName('ყვირილა')).map((r) => r.ka), ['ყვირილა', 'რიონი']);
      expect(data.wayDown(byName('ცხენისწყალი')).map((r) => r.ka), ['ცხენისწყალი', 'რიონი']);
      expect(data.wayDown(byName('იორი')).map((r) => r.ka), ['იორი', 'მტკვარი']);
      expect(data.system(byName('რიონი')), contains(byName('ყვირილა').index));
      expect(data.system(byName('რიონი')), isNot(contains(byName('იორი').index)));
    });

    test('names are there in both languages', () {
      for (final r in data.rivers) {
        expect(r.name('ka').trim(), isNotEmpty);
        expect(r.name('en').trim(), isNotEmpty);
      }
    });
  });

  group('basins', () {
    test('a tributary basin lies inside its river basin', () {
      final small = data.basinMask(byName('ყვირილა')), big = data.basinMask(byName('რიონი'));
      var n = 0;
      for (var i = 0; i < small.length; i++) {
        if (small[i] == 0) continue;
        n++;
        expect(big[i], 1);
      }
      // 3620 km2 by HydroRIVERS, a quarter of a km2 to the cell.
      expect(n / 4, closeTo(3620, 200));
    });

    test('the two seas part along the Likhi range', () {
      // Surami, and the two sides of the Rikoti pass: Khashuri drains east, Kharagauli west.
      expect(data.seaAt(43.60, 41.99), Sea.caspian);
      expect(data.seaAt(43.20, 42.02), Sea.black);
      expect(data.seaAt(44.80, 41.70), Sea.caspian);
      expect(data.seaAt(42.70, 42.25), Sea.black);
    });
  });

  test('a system view is cut to its basin, and its lines keep their place', () {
    final rioni = byName('რიონი');
    final w = data.window(rioni);
    expect(w.grid.width, lessThan(data.grid.width ~/ 2));
    final p = rioni.line[rioni.line.length ~/ 2];
    final whole = data.grid.cellHeight(p.dy.floor(), p.dx.floor());
    final q = p - w.origin;
    expect(w.grid.cellHeight(q.dy.floor(), q.dx.floor()), closeTo(whole!, 0.11));
    expect(data.window(null).grid.width, data.grid.width);
  });

  group('the scene', () {
    final win = data.window(byName('რიონი'));
    final mesh = reliefMesh(win.grid, maxSide: 60);
    const size = Size(800, 600);

    test('puts a mesh point where the 3D engine puts it', () {
      for (final view in const [ReliefView(tilt: 40, azimuth: 35, zoom: 2), ReliefView(tilt: 90)]) {
        final p = project(mesh, view, size, win.grid);
        final scene = RiverScene(mesh, win.grid);
        final cam = scene.camera(view, size);
        final mine = scene.positions(cam);
        for (var i = 0; i < mine.length; i++) {
          expect(mine[i], closeTo(p.positions[i], 0.01));
        }
        final at = cam.place(mesh.cols[7] + 0.5, mesh.rows[9] + 0.5)!;
        final i = 9 * mesh.cols.length + 7;
        expect(at.screen.dx, closeTo(p.positions[i * 2], 0.01));
        expect(at.screen.dy, closeTo(p.positions[i * 2 + 1], 0.01));
      }
    });

    test('draws every triangle once, and nearer ground after what it can cover', () {
      final scene = RiverScene(mesh, win.grid);
      List<int> sorted(List<int> t) => [...t]..sort();
      final all = {
        for (var k = 0; k < mesh.triangles.length; k += 3) sorted(mesh.triangles.sublist(k, k + 3)).join(','),
      };
      for (final azimuth in [0.0, 60.0, 200.0, 310.0]) {
        final view = ReliefView(tilt: 25, azimuth: azimuth);
        final order = scene.indices(scene.camera(view, size));
        expect(order.length, mesh.triangles.length);
        expect({for (var k = 0; k < order.length; k += 3) sorted(order.sublist(k, k + 3)).join(',')}, all);
        // The middle of the first tenth is farther from the eye than that of the last.
        final a = azimuth * pi / 180, nc = mesh.cols.length;
        double far(int i) {
          final x = (i % nc) - nc / 2, y = mesh.rows.length / 2 - i ~/ nc;
          return x * sin(a) + y * cos(a);
        }

        double mean(Iterable<int> v) => v.map(far).reduce((a, b) => a + b) / v.length;
        final tenth = order.length ~/ 10;
        expect(mean(order.take(tenth)), greaterThan(mean(order.skip(order.length - tenth))));
      }
    });

    test('ground in front hides a point behind it, and nothing hides it from above', () {
      // A wall across the middle of a flat field.
      const n = 41;
      final bytes = <int>[];
      for (var r = 0; r < n; r++) {
        for (var c = 0; c < n; c++) {
          final v = r == 20 ? 10000 : 0;
          bytes.addAll([v & 255, v >> 8]);
        }
      }
      final meta = win.grid.meta;
      final grid = gridOf(meta, n, n, bytes, 0, 1000);
      final scene = RiverScene(reliefMesh(grid), grid);
      final low = scene.camera(const ReliefView(tilt: 15, exaggeration: 3), size);
      expect(low.place(20.5, 18)!.hidden, isTrue); // north of the wall, seen from the south
      expect(low.place(20.5, 35)!.hidden, isFalse);
      expect(scene.camera(const ReliefView(tilt: 90), size).place(20.5, 15)!.hidden, isFalse);
    });

    test('the starting zoom shows the whole model, filling the screen one way', () {
      final scene = RiverScene(mesh, win.grid);
      for (final screen in const [Size(800, 600), Size(360, 560)]) {
        final fit = scene.fit(const ReliefView(tilt: 50), screen);
        final xy = scene.positions(scene.camera(ReliefView(tilt: 50, zoom: fit), screen));
        var wide = 0.0, high = 0.0;
        for (var i = 0; i < xy.length; i += 2) {
          wide = max(wide, (xy[i] - screen.width / 2).abs() / (screen.width / 2));
          high = max(high, (xy[i + 1] - screen.height / 2).abs() / (screen.height / 2));
        }
        expect(max(wide, high), closeTo(0.96, 0.01));
      }
    });

    test('zooming about a point keeps that point still, and a shift moves everything alike', () {
      final scene = RiverScene(mesh, win.grid);
      const view = ReliefView(tilt: 50);
      final before = scene.camera(view, size, const Offset(10, 20)).place(30, 40)!.screen;
      final shift = shiftFor(const Offset(10, 20), before, size, 1.5);
      final after = scene.camera(view.copyWith(zoom: 1.5), size, shift).place(30, 40)!.screen;
      expect((after - before).distance, lessThan(0.01));
      final moved = scene.camera(view, size, const Offset(17, 20)).place(30, 40)!.screen;
      expect((moved - before - const Offset(7, 0)).distance, lessThan(0.01));
    });

    test('labels never cover one another, and the more important one wins', () {
      final kept = placeLabels([
        (const Rect.fromLTWH(0, 0, 50, 10)),
        (const Rect.fromLTWH(40, 5, 50, 10)),
        (const Rect.fromLTWH(100, 0, 50, 10)),
      ]);
      expect(kept, [0, 2]);
    });

    test('no flow mark points back upstream in a bend', () {
      // The lines' width of a screen: the whole system about 900 points across, marks 46 points apart.
      for (final name in ['რიონი', 'მტკვარი', 'ალაზანი', 'ყვირილა']) {
        final line = [for (final p in byName(name).line) p * 2.6];
        final flow = FlowLine(line, 46);
        for (var phase = 0.0; phase < 1; phase += 0.1) {
          for (final m in flow.at(phase)) {
            final broad = flow.pointAt(m.along + 40) - flow.pointAt(m.along - 40);
            final dot = m.direction.dx * broad.dx + m.direction.dy * broad.dy;
            expect(dot, greaterThan(0), reason: '$name at ${m.along}');
          }
        }
      }
    });

    test('flow marks move downstream', () {
      final r = byName('ყვირილა');
      final flow = FlowLine(r.line, 10);
      final a = flow.at(0.0), b = flow.at(0.2);
      expect(a, hasLength(b.length));
      double along(Offset p) {
        var best = double.infinity, at = 0.0, run = 0.0;
        for (var i = 0; i + 1 < r.line.length; i++) {
          final d = (r.line[i] - p).distance;
          if (d < best) (best, at) = (d, run);
          run += (r.line[i + 1] - r.line[i]).distance;
        }
        return at;
      }

      expect(along(b[1].at), greaterThan(along(a[1].at)));
    });
  });
}
