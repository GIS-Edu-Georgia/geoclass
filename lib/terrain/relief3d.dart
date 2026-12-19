import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:latlong2/latlong.dart';

import '../coords.dart';
import 'elevation.dart';

/// The 3D view of a terrain area (lib/terrain/relief3d_page.dart): the geometry, kept apart so it can be tested.
///
/// The model is the grid's cell centres as a triangle mesh, drawn far to near (a height field seen from above needs
/// no depth buffer), with a picture of the flat map laid over it.

/// The mesh: every k-th cell centre, so neither side has more than maxSide points. Vertex i is at row
/// rows[i ~/ cols.length], column cols[i % cols.length].
class ReliefMesh {
  final List<int> rows, cols;

  /// Height in metres per vertex, NaN where the cell is empty.
  final Float64List heights;

  /// Three vertex indices per triangle; a triangle with an empty corner is left out.
  final Int32List triangles;

  /// Map position per vertex, for laying the flat map's picture over the mesh.
  final List<LatLng> points;

  const ReliefMesh(this.rows, this.cols, this.heights, this.triangles, this.points);
}

ReliefMesh reliefMesh(ElevationGrid g, {int maxSide = 180}) {
  List<int> sample(int n) {
    final step = n <= maxSide ? 1 : ((n - 1) / (maxSide - 1)).ceil();
    return [for (var i = 0; i < n; i += step) i];
  }

  final rows = sample(g.height), cols = sample(g.width);
  final heights = Float64List(rows.length * cols.length);
  final points = <LatLng>[];
  for (var r = 0; r < rows.length; r++) {
    for (var c = 0; c < cols.length; c++) {
      heights[r * cols.length + c] = g.cellHeight(rows[r], cols[c]) ?? double.nan;
      final u = g.cellCentre(rows[r], cols[c]);
      points.add(fromUtm(g.meta.zone, u.x, u.y));
    }
  }
  // Empty cells counted from the top-left corner, so any block of cells is counted at once: a block between mesh
  // points with an empty cell inside (not only at a corner) is left open rather than bridged.
  final w1 = g.width + 1;
  final empties = Int32List(w1 * (g.height + 1));
  for (var y = 0; y < g.height; y++) {
    for (var x = 0; x < g.width; x++) {
      empties[(y + 1) * w1 + x + 1] =
          (g.cellHeight(y, x) == null ? 1 : 0) +
          empties[y * w1 + x + 1] +
          empties[(y + 1) * w1 + x] -
          empties[y * w1 + x];
    }
  }
  int emptyIn(int r0, int c0, int r1, int c1) =>
      empties[(r1 + 1) * w1 + c1 + 1] - empties[r0 * w1 + c1 + 1] - empties[(r1 + 1) * w1 + c0] + empties[r0 * w1 + c0];

  final tri = <int>[];
  void add(int a, int b, int c) {
    if (!heights[a].isNaN && !heights[b].isNaN && !heights[c].isNaN) tri.addAll([a, b, c]);
  }

  for (var r = 0; r + 1 < rows.length; r++) {
    for (var c = 0; c + 1 < cols.length; c++) {
      final a = r * cols.length + c, b = a + 1, d = a + cols.length, e = d + 1;
      final corners =
          (heights[a].isNaN ? 1 : 0) +
          (heights[b].isNaN ? 1 : 0) +
          (heights[d].isNaN ? 1 : 0) +
          (heights[e].isNaN ? 1 : 0);
      if (emptyIn(rows[r], cols[c], rows[r + 1], cols[c + 1]) > corners) continue;
      add(a, d, b);
      add(b, d, e);
    }
  }
  // The painter's indices are 16-bit.
  assert(heights.length <= 65536, 'mesh too large for 16-bit indices');
  return ReliefMesh(rows, cols, heights, Int32List.fromList(tri), points);
}

/// How the model is seen. [azimuth]: degrees the model is turned, 0 with north up. [tilt]: degrees above the
/// horizon the eye is, 90 straight down. [zoom]: 1 fits the area. [exaggeration]: heights times this.
class ReliefView {
  final double azimuth, tilt, zoom, exaggeration;
  const ReliefView({this.azimuth = 0, this.tilt = 45, this.zoom = 1, this.exaggeration = 1.5});

  static const minTilt = 15.0, maxTilt = 90.0, minZoom = 0.5, maxZoom = 6.0;
  static const minExaggeration = 1.0, maxExaggeration = 3.0;

  ReliefView copyWith({double? azimuth, double? tilt, double? zoom, double? exaggeration}) => ReliefView(
    azimuth: (azimuth ?? this.azimuth) % 360,
    tilt: (tilt ?? this.tilt).clamp(minTilt, maxTilt),
    zoom: (zoom ?? this.zoom).clamp(minZoom, maxZoom),
    exaggeration: (exaggeration ?? this.exaggeration).clamp(minExaggeration, maxExaggeration),
  );
}

/// The mesh on screen: x, y per vertex, and the triangles' drawing order (far first).
class ProjectedMesh {
  final Float32List positions;
  final Int32List order;
  const ProjectedMesh(this.positions, this.order);
}

ProjectedMesh project(ReliefMesh m, ReliefView v, Size size, ElevationGrid g) {
  final nr = m.rows.length, nc = m.cols.length;
  // World in metres: x east, y north, z up, centred on the area and on the middle height.
  final width = (m.cols.last - m.cols.first) * g.cell, depth = (m.rows.last - m.rows.first) * g.cell;
  final unit = 1 / max(max(width, depth), g.cell);
  final mid = (g.meta.min + g.meta.max) / 2;
  final a = v.azimuth * pi / 180, t = v.tilt * pi / 180;
  final ca = cos(a), sa = sin(a), ct = cos(t), st = sin(t);
  // The eye stays well beyond the tallest point, however steep the area and the exaggeration, so nothing passes
  // behind it and turns over; ordinary areas keep the distance of 3.
  final tallest = max((g.meta.max - mid).abs(), (g.meta.min - mid).abs()) * v.exaggeration * unit;
  final camera = max(3.0, (sqrt1_2 + tallest) * 2.5);
  // A phone held upright has height to spare: the width sets the size.
  final s = min(size.width * 0.95, size.height * 0.85) * v.zoom;
  final cx = size.width / 2, cy = size.height / 2;
  final positions = Float32List(nr * nc * 2);
  final towards = Float64List(nr * nc);
  for (var r = 0; r < nr; r++) {
    for (var c = 0; c < nc; c++) {
      final i = r * nc + c;
      final x = ((m.cols[c] - m.cols.first) * g.cell - width / 2) * unit;
      final y = (depth / 2 - (m.rows[r] - m.rows.first) * g.cell) * unit;
      final h = m.heights[i];
      final z = (h.isNaN ? 0 : (h - mid) * v.exaggeration) * unit;
      final xr = x * ca - y * sa, yr = x * sa + y * ca;
      final up = yr * st + z * ct;
      final d = -yr * ct + z * st;
      final f = camera / (camera - d);
      positions[i * 2] = cx + xr * f * s;
      positions[i * 2 + 1] = cy - up * f * s;
      towards[i] = d;
    }
  }
  final n = m.triangles.length ~/ 3;
  final key = Float64List(n);
  for (var k = 0; k < n; k++) {
    key[k] = towards[m.triangles[k * 3]] + towards[m.triangles[k * 3 + 1]] + towards[m.triangles[k * 3 + 2]];
  }
  final order = List<int>.generate(n, (k) => k)..sort((p, q) => key[p].compareTo(key[q]));
  return ProjectedMesh(positions, Int32List.fromList(order));
}

/// One plain land colour per cell, see-through where the cell is empty: the model's colour in a game whose flat map
/// hides heights, so that 3D gives away no more than the map does.
Uint8List plainLandPixels(ElevationGrid g) {
  final rgba = Uint8List(g.width * g.height * 4);
  final words = rgba.buffer.asUint32List();
  for (var r = 0; r < g.height; r++) {
    for (var c = 0; c < g.width; c++) {
      // R, G, B, A as one little-endian word: #D9D4C7.
      if (g.cellHeight(r, c) != null) words[r * g.width + c] = 0xffc7d4d9;
    }
  }
  return rgba;
}

/// The model's colour under the map's layers: green low, brown higher, white highest, within the area's own range.
/// RGBA per cell, see-through where the cell is empty.
Uint8List heightTintPixels(ElevationGrid g) {
  const stops = [0.0, 0.35, 0.6, 0.85, 1.0];
  const colours = [0xff3a7d44, 0xffa8c66c, 0xffc9a86a, 0xff8b6b4a, 0xfff2f2f2];
  final lo = g.meta.min, range = g.meta.max - g.meta.min;
  final rgba = Uint8List(g.width * g.height * 4);
  for (var r = 0; r < g.height; r++) {
    for (var c = 0; c < g.width; c++) {
      final h = g.cellHeight(r, c);
      if (h == null) continue;
      final t = range <= 0 ? 0.0 : ((h - lo) / range).clamp(0.0, 1.0);
      var k = 0;
      while (k < stops.length - 2 && t > stops[k + 1]) {
        k++;
      }
      final f = (t - stops[k]) / (stops[k + 1] - stops[k]);
      final i = (r * g.width + c) * 4;
      for (var ch = 0; ch < 3; ch++) {
        final shift = 16 - ch * 8;
        final x = (colours[k] >> shift) & 0xff, y = (colours[k + 1] >> shift) & 0xff;
        rgba[i + ch] = (x + (y - x) * f).round();
      }
      rgba[i + 3] = 255;
    }
  }
  return rgba;
}
