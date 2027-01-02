import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import '../terrain/elevation.dart';
import '../terrain/relief3d.dart';

/// The geometry of the river game's 3D map, apart from the widgets so that it can be tested. It sees the model just
/// as lib/terrain/relief3d.dart does, with two things that page has no need of: places on the ground (names, marks,
/// the moving water) with whether a ridge hides them, and a drawing order read off the grid instead of sorted anew
/// for every frame, which was the slowest step in the stage 0 trial.
class RiverScene {
  final ReliefMesh mesh;
  final ElevationGrid grid;

  /// Which of a mesh cell's two triangles are there: 1 the upper left, 2 the lower right.
  final Uint8List _cells;

  RiverScene(this.mesh, this.grid) : _cells = _present(mesh);

  static Uint8List _present(ReliefMesh m) {
    final nc = m.cols.length;
    final out = Uint8List(m.heights.length);
    for (var k = 0; k < m.triangles.length; k += 3) {
      final a = m.triangles[k], d = m.triangles[k + 1];
      if (d - a == nc) {
        out[a] |= 1;
      } else {
        out[a - 1] |= 2;
      }
    }
    return out;
  }

  RiverCamera camera(ReliefView view, Size size, [Offset shift = Offset.zero]) => RiverCamera(this, view, size, shift);

  /// The zoom at which the whole model is just inside the screen in this view.
  double fit(ReliefView view, Size size) {
    final xy = positions(camera(view.copyWith(zoom: 1), size));
    var most = 1e-6;
    for (var i = 0; i < xy.length; i += 2) {
      most = max(most, (xy[i] - size.width / 2).abs() / size.width);
      most = max(most, (xy[i + 1] - size.height / 2).abs() / size.height);
    }
    return 0.48 / most;
  }

  /// x, y on screen per mesh point.
  Float32List positions(RiverCamera cam) {
    final nr = mesh.rows.length, nc = mesh.cols.length;
    final out = Float32List(nr * nc * 2);
    for (var r = 0, i = 0; r < nr; r++) {
      final y = cam.worldY(mesh.rows[r].toDouble());
      for (var c = 0; c < nc; c++, i++) {
        final h = mesh.heights[i];
        final p = cam.screen(cam.worldX(mesh.cols[c].toDouble()), y, h.isNaN ? 0 : cam.worldZ(h));
        out[i * 2] = p.dx;
        out[i * 2 + 1] = p.dy;
      }
    }
    return out;
  }

  /// The triangles' corners, far to near: rows and columns are walked from the edges towards the one under the eye,
  /// so that ground is always drawn before what may stand in front of it.
  Uint16List indices(RiverCamera cam) {
    final nr = mesh.rows.length, nc = mesh.cols.length;
    final eye = cam.eyeCell;
    List<int> towards(int n, double at) {
      final k = at.floor().clamp(-1, n);
      return [for (var i = 0; i < min(k, n); i++) i, for (var i = n - 1; i >= max(k, 0); i--) i];
    }

    final rows = towards(nr - 1, eye.dy), cols = towards(nc - 1, eye.dx);
    final out = Uint16List(mesh.triangles.length);
    var n = 0;
    void add(int a, int b, int c) {
      out[n] = a;
      out[n + 1] = b;
      out[n + 2] = c;
      n += 3;
    }

    for (final r in rows) {
      for (final c in cols) {
        final a = r * nc + c;
        final has = _cells[a];
        if (has == 0) continue;
        final upperFirst = (eye.dx - c) + (eye.dy - r) > 1;
        if (upperFirst && has & 1 != 0) add(a, a + nc, a + 1);
        if (has & 2 != 0) add(a + 1, a + nc, a + nc + 1);
        if (!upperFirst && has & 1 != 0) add(a, a + nc, a + 1);
      }
    }
    return out;
  }
}

/// One view of the scene, with the same numbers project() uses. Places are given in cells of the window's grid, a
/// cell's centre at + 0.5.
class RiverCamera {
  final RiverScene scene;
  final ReliefView view;
  final Size size;

  /// How far the model has been pushed from the middle of the screen.
  final Offset shift;
  late final double _width, _depth, _unit, _mid, _ca, _sa, _ct, _st, _eye, _s;

  RiverCamera(this.scene, this.view, this.size, [this.shift = Offset.zero]) {
    final m = scene.mesh, g = scene.grid;
    _width = (m.cols.last - m.cols.first) * g.cell;
    _depth = (m.rows.last - m.rows.first) * g.cell;
    _unit = 1 / max(max(_width, _depth), g.cell);
    _mid = (g.meta.min + g.meta.max) / 2;
    final a = view.azimuth * pi / 180, t = view.tilt * pi / 180;
    _ca = cos(a);
    _sa = sin(a);
    _ct = cos(t);
    _st = sin(t);
    final tallest = max((g.meta.max - _mid).abs(), (g.meta.min - _mid).abs()) * view.exaggeration * _unit;
    _eye = max(3.0, (sqrt1_2 + tallest) * 2.5);
    _s = min(size.width * 0.95, size.height * 0.85) * view.zoom;
  }

  double worldX(double col) => ((col - scene.mesh.cols.first) * scene.grid.cell - _width / 2) * _unit;
  double worldY(double row) => (_depth / 2 - (row - scene.mesh.rows.first) * scene.grid.cell) * _unit;
  double worldZ(double metres) => (metres - _mid) * view.exaggeration * _unit;

  Offset screen(double x, double y, double z) {
    final xr = x * _ca - y * _sa, yr = x * _sa + y * _ca;
    final up = yr * _st + z * _ct;
    final d = -yr * _ct + z * _st;
    final f = _eye / (_eye - d);
    return Offset(size.width / 2 + shift.dx + xr * f * _s, size.height / 2 + shift.dy - up * f * _s);
  }

  (double, double, double) get _eyeAt => (-_eye * _ct * _sa, -_eye * _ct * _ca, _eye * _st);

  /// The mesh cell the eye is over, off the mesh when the eye is.
  Offset get eyeCell {
    final (x, y, _) = _eyeAt;
    final cell = scene.grid.cell;
    return Offset((x / _unit + _width / 2) / cell / _stepX, (_depth / 2 - y / _unit) / cell / _stepY);
  }

  // Grid cells between mesh points: a long narrow area is thinned more along its longer side.
  late final int _stepX = scene.mesh.cols[1] - scene.mesh.cols[0], _stepY = scene.mesh.rows[1] - scene.mesh.rows[0];

  /// The model's own height in metres, between its mesh points: what is drawn, not the finer grid.
  double? surface(double gx, double gy) {
    final m = scene.mesh, nc = m.cols.length, nr = m.rows.length;
    final fc = (gx - 0.5 - m.cols.first) / _stepX, fr = (gy - 0.5 - m.rows.first) / _stepY;
    if (fc < -1 || fr < -1 || fc > nc || fr > nr) return null;
    final c0 = fc.floor().clamp(0, nc - 2), r0 = fr.floor().clamp(0, nr - 2);
    final x = (fc - c0).clamp(0.0, 1.0), y = (fr - r0).clamp(0.0, 1.0);
    final i = r0 * nc + c0;
    final h =
        m.heights[i] * (1 - x) * (1 - y) +
        m.heights[i + 1] * x * (1 - y) +
        m.heights[i + nc] * (1 - x) * y +
        m.heights[i + nc + 1] * x * y;
    return h.isNaN ? null : h;
  }

  /// Where a place on the ground is on screen and whether the ground hides it; null off the model.
  ({Offset screen, bool hidden})? place(double gx, double gy) {
    final h = surface(gx, gy);
    if (h == null) return null;
    final x = worldX(gx - 0.5), y = worldY(gy - 0.5), z = worldZ(h);
    return (screen: screen(x, y, z), hidden: _hidden(x, y, z));
  }

  /// The place on the ground seen at [at] on screen, in cells of the window; null beside the model.
  Offset? ground(Offset at) {
    final m = scene.mesh, nc = m.cols.length;
    final xy = scene.positions(this), order = scene.indices(this);
    Offset p(int i) => Offset(xy[i * 2], xy[i * 2 + 1]);
    Offset cell(int i) => Offset(m.cols[i % nc] + 0.5, m.rows[i ~/ nc] + 0.5);
    // Drawn far to near, so the last triangle over the place is the one that is seen.
    for (var k = order.length - 3; k >= 0; k -= 3) {
      final a = p(order[k]), b = p(order[k + 1]) - a, c = p(order[k + 2]) - a, q = at - a;
      final area = b.dx * c.dy - b.dy * c.dx;
      if (area.abs() < 1e-9) continue;
      final u = (q.dx * c.dy - q.dy * c.dx) / area, v = (b.dx * q.dy - b.dy * q.dx) / area;
      if (u < 0 || v < 0 || u + v > 1) continue;
      final o = cell(order[k]);
      return o + (cell(order[k + 1]) - o) * u + (cell(order[k + 2]) - o) * v;
    }
    return null;
  }

  bool _hidden(double x, double y, double z) {
    if (view.tilt >= 89) return false;
    final (ex, ey, ez) = _eyeAt;
    final cell = scene.grid.cell;
    // Half a mesh step at a time towards the eye, until above the highest ground.
    final flat = sqrt((ex - x) * (ex - x) + (ey - y) * (ey - y));
    final step = 0.5 * min(_stepX, _stepY) * cell * _unit / max(flat, 1e-9);
    final top = worldZ(scene.grid.meta.max);
    for (var t = 2 * step; t < 1; t += step) {
      final pz = z + (ez - z) * t;
      if (pz > top) return false;
      final gx = ((x + (ex - x) * t) / _unit + _width / 2) / cell + 0.5 + scene.mesh.cols.first;
      final gy = (_depth / 2 - (y + (ey - y) * t) / _unit) / cell + 0.5 + scene.mesh.rows.first;
      final h = surface(gx, gy);
      if (h != null && worldZ(h) > pz + 0.0015) return true;
    }
    return false;
  }
}

/// The shift that keeps the place at [focus] on screen where it is when the zoom grows [ratio] times.
Offset shiftFor(Offset shift, Offset focus, Size size, double ratio) {
  final from = focus - size.center(Offset.zero);
  return from - (from - shift) * ratio;
}

/// Which of the labels to draw, most important first: one that would cover an earlier one is left out.
List<int> placeLabels(List<Rect> wanted) {
  final kept = <int>[];
  for (var i = 0; i < wanted.length; i++) {
    if (kept.every((k) => !wanted[k].overlaps(wanted[i]))) kept.add(i);
  }
  return kept;
}

/// Evenly spaced marks along a river that move from its source to its mouth.
class FlowLine {
  final List<Offset> line;
  final double spacing;
  final List<double> _run;

  FlowLine(this.line, this.spacing) : _run = _lengths(line);

  static List<double> _lengths(List<Offset> line) {
    var sum = 0.0;
    return [0.0, for (var i = 1; i < line.length; i++) sum += (line[i] - line[i - 1]).distance];
  }

  static const _reach = 0.6;

  double get length => _run.last;

  /// The place [at] this far down the line; the ends beyond them.
  Offset pointAt(double at) {
    var lo = 0, hi = _run.length - 1;
    while (hi - lo > 1) {
      final mid = (lo + hi) ~/ 2;
      if (_run[mid] <= at) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final span = _run[hi] - _run[lo];
    return Offset.lerp(line[lo], line[hi], span <= 0 ? 0 : ((at - _run[lo]) / span).clamp(0.0, 1.0))!;
  }

  /// The marks at [phase] (0 to 1, then over again). A mark points the way the river goes over
  /// [_reach] of the spacing on either side: by its own bend alone it could point back upstream.
  List<({Offset at, Offset direction, double along})> at(double phase) {
    final n = max(1, (length / spacing).floor());
    return [
      for (var k = 0; k < n; k++)
        if ((k + phase) * spacing < length) _mark((k + phase) * spacing, _reach * spacing),
    ];
  }

  ({Offset at, Offset direction, double along}) _mark(double s, double reach) {
    final d = pointAt(min(length, s + reach)) - pointAt(max(0, s - reach));
    return (at: pointAt(s), direction: d.distance < 1e-6 ? Offset.zero : d / d.distance, along: s);
  }
}
