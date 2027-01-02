import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../a11y.dart';
import '../geo_map.dart';
import '../l10n.dart';
import '../map_credit.dart';
import '../state_border.dart';
import '../terrain/hillshade.dart';
import '../terrain/map_workspace.dart' show GridImage, gridOverlay;
import '../terrain/relief3d.dart';
import 'river_data.dart';
import 'river_scene.dart';

const _blue = Color(0xff1565c0), _picked = Color(0xffc2185b), _ink = Color(0xff0d2f57);
const _dark = Color(0xff222222);
const _sourceColour = Color(0xff2e7d32), _mouthColour = Color(0xffe65100), _borderColour = Color(0xff616161);
const riverCredit = (text: 'Rivers: © EuroGeographics 2026, NAPR', url: ermLicence);

/// Where the map was touched, in cells of the whole grid; the river under the finger, if there is one, and the place
/// on its line nearest to the touch.
typedef RiverTouch = ({Offset at, River? river, Offset? onRiver});

/// A sign of the game at a place: a cross for the student's own answer, a tick for the right one.
typedef RiverMark = ({Offset at, bool right});

const riverRight = Color(0xff2e7d32), riverMine = Color(0xffad1457);

/// The river game's map: Georgia or one river's system, as a 3D model to turn or as a flat map, with the rivers,
/// the divide between the two seas, sources, mouths, names and the moving water. The three games of the module are
/// to be played on it; by itself it only shows, and tells which river was touched ([onPick]).
class RiverMapView extends StatefulWidget {
  final RiverData data;
  final S s;

  /// The river whose system fills the view; null for the whole country.
  final River? system;

  /// Drawn apart, with its basin lit and the rest dimmed.
  final River? picked;
  final bool flat, names, flow, basin;
  final ValueChanged<River?>? onPick;

  /// The same touch with its place, for a game that asks for a place.
  final ValueChanged<RiverTouch>? onTouch;

  /// What would give an answer away can be left out: the signs of sources and mouths, and the line between the seas.
  final bool ends, divide;

  /// Has its name on the map from afar too, when names are on: the river a question is about.
  final River? named;

  /// Rivers shorter than this many kilometres are left out; null: by the size of the area.
  final double? shortest;
  final List<RiverMark> marks;

  /// Drawn in the colour of a right answer.
  final List<River> lit;

  /// Drawn in the colour of the student's own answer.
  final List<River> mine;

  /// Also shows the shorter rivers that the others flow on by, so that no link is missing on the way to the sea.
  final bool joined;

  /// A drop of water lying on the ground, and the way it runs when that may be seen, both in cells.
  final Offset? drop;
  final List<Offset> route;

  /// Only these rivers, all drawn alike, so that their width does not tell the main one; null: by their length.
  final List<River>? only;

  /// Drawn dark: the rivers the student has already joined, or the main one.
  final List<River> joinedUp;

  /// Everything outside this river's basin is dimmed.
  final River? basinOf;

  /// The corners of an area that the student marks, in cells; drawn closed.
  final List<Offset> area;

  /// A flat map only to look at, without the buttons to zoom.
  final bool still;

  /// Called once when turning the model stays slower than about 20 frames a second.
  final VoidCallback? onSlow;

  const RiverMapView({
    super.key,
    required this.data,
    required this.s,
    this.system,
    this.picked,
    this.flat = false,
    this.names = true,
    this.flow = true,
    this.basin = true,
    this.onPick,
    this.onTouch,
    this.ends = true,
    this.divide = true,
    this.named,
    this.shortest,
    this.marks = const [],
    this.lit = const [],
    this.mine = const [],
    this.joined = false,
    this.drop,
    this.route = const [],
    this.only,
    this.joinedUp = const [],
    this.basinOf,
    this.area = const [],
    this.still = false,
    this.onSlow,
  });

  @override
  State<RiverMapView> createState() => RiverMapViewState();
}

/// What one window (the country or a system) needs, made once and kept while it is on show.
class _Scene {
  final RiverWindow window;
  final RiverScene scene;

  /// Heights in colour under shaded relief, one pixel to the cell.
  final Uint8List ground;
  final List<River> rivers; // longest first
  final bool alike;
  _Scene(this.window, this.scene, this.ground, this.rivers, {this.alike = false});

  double width(River r) => alike ? 2.2 : (r.level == 0 ? 3 : (r.km > 60 ? 2 : 1.3));

  final _lines = <River, List<LatLng>>{};

  /// The river's line on the flat map, worked out once.
  List<LatLng> onMap(RiverData data, River r) => _lines[r] ??= [for (final p in r.line) data.toMap(p)];
}

class RiverMapViewState extends State<RiverMapView> with TickerProviderStateMixin {
  static const start = ReliefView(tilt: 50, exaggeration: 2.5);
  ReliefView view = start;
  Offset shift = Offset.zero;

  /// The zoom that shows the whole model; 0 until the screen's size is known.
  double _whole = 0;

  /// The lines' width follows the zoom in steps, one to each half of a doubling.
  int _lineStep = 0;
  double get _closer => _whole == 0 ? 1 : view.zoom / _whole;

  void _fitLines() {
    final step = max(0, (2 * log(_closer) / ln2).round());
    if (step == _lineStep) return;
    _lineStep = step;
    _paintPicture();
  }

  late final AnimationController _water = AnimationController(vsync: this, duration: const Duration(seconds: 3));
  late final AnimationController _fall = AnimationController(vsync: this, duration: const Duration(seconds: 9));
  final _map = MapController();

  /// The flat map opens with its own fit; before it is on the screen it cannot be moved.
  bool _mapReady = false;

  _Scene? _scene;
  ui.Image? _ground, _picture;
  double _scale = 1;
  int _job = 0;
  double _zoomStart = 1;
  Size _size = Size.zero;
  bool _touching = false, _saidSlow = false;
  final _spans = <int>[];

  RiverData get data => widget.data;

  /// For tests.
  @visibleForTesting
  bool get ready => _picture != null;
  @visibleForTesting
  List<River> get shown => _scene?.rivers ?? const [];
  @visibleForTesting
  Offset? screenOf(Offset cells) {
    final scene = _scene!, at = cells - scene.window.origin;
    return scene.scene.camera(view, _size, shift).place(at.dx, at.dy)?.screen;
  }

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_timings);
    _open();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _runWater();
  }

  @override
  void didUpdateWidget(RiverMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.system != widget.system || oldWidget.data != data || !listEquals(oldWidget.only, widget.only)) {
      _whole = 0;
      _lineStep = 0;
      _open();
    } else if (oldWidget.picked != widget.picked ||
        oldWidget.basin != widget.basin ||
        oldWidget.divide != widget.divide ||
        oldWidget.basinOf != widget.basinOf ||
        !listEquals(oldWidget.joinedUp, widget.joinedUp) ||
        !listEquals(oldWidget.mine, widget.mine) ||
        !listEquals(oldWidget.lit, widget.lit)) {
      _paintPicture();
    }
    _runWater();
  }

  @override
  void dispose() {
    _job++;
    SchedulerBinding.instance.removeTimingsCallback(_timings);
    _water.dispose();
    _fall.dispose();
    _ground?.dispose();
    _picture?.dispose();
    super.dispose();
  }

  void _runWater() {
    // Nothing moves for someone who has asked their device for less motion.
    final still = MediaQuery.disableAnimationsOf(context), run = widget.flow && !still;
    if (run && !_water.isAnimating) _water.repeat();
    if (!run && _water.isAnimating) _water.stop();
    final falls = widget.route.length > 1 && !still;
    if (falls && !_fall.isAnimating) _fall.repeat();
    if (!falls && _fall.isAnimating) _fall.stop();
  }

  void _timings(List<ui.FrameTiming> frames) {
    if (!_touching || widget.flat || _saidSlow || widget.onSlow == null) return;
    for (final f in frames) {
      _spans.add((f.buildDuration + f.rasterDuration).inMilliseconds);
    }
    if (_spans.length < 30) return;
    final last = _spans.sublist(_spans.length - 30)..sort();
    if (last[15] > 50) {
      _saidSlow = true;
      widget.onSlow!();
    }
  }

  /// Short rivers are left out where they would only clutter; a whole-country view keeps the long ones.
  double _shortest(RiverWindow w) {
    final side = max(w.grid.width, w.grid.height);
    return side > 700 ? 25 : (side > 300 ? 12 : 6);
  }

  void _open() {
    final window = data.window(widget.system);
    final grid = window.grid;
    final mesh = reliefMesh(grid, maxSide: 150);
    final ground = _groundPixels(window);
    final least = widget.shortest ?? _shortest(window);
    final inside = widget.system == null ? null : data.system(widget.system!);
    final on = {
      for (final r in data.rivers)
        if (r.km >= least || r == widget.system) r.index,
    };
    if (widget.joined) {
      for (final i in on.toList()) {
        on.addAll(data.wayDown(data.rivers[i]).map((r) => r.index));
      }
    }
    final rivers = [
      for (final r in widget.only ?? data.rivers)
        if (widget.only != null) r else if (on.contains(r.index) && (inside == null || inside.contains(r.index))) r,
    ]..sort((a, b) => b.km.compareTo(a.km));
    _scene = _Scene(window, RiverScene(mesh, grid), ground, rivers, alike: widget.only != null);
    final job = ++_job;
    ui.decodeImageFromPixels(ground, grid.width, grid.height, ui.PixelFormat.rgba8888, (image) {
      if (!mounted || job != _job) return image.dispose();
      _ground?.dispose();
      _ground = image;
      _paintPicture();
    });
    if (widget.flat) WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
  }

  Uint8List _groundPixels(RiverWindow w) {
    final g = w.grid;
    final rgba = heightTintPixels(g);
    final shade = hillshade(g, zFactor: 4);
    for (var i = 0; i < shade.length; i++) {
      final r = i ~/ g.width + w.origin.dy.toInt(), c = i % g.width + w.origin.dx.toInt();
      if (data.isSea(r, c)) {
        rgba[i * 4] = 0x9c;
        rgba[i * 4 + 1] = 0xc8;
        rgba[i * 4 + 2] = 0xe6;
      } else if (shade[i] != 0) {
        final f = 0.45 + 0.55 * shade[i] / 255;
        for (var ch = 0; ch < 3; ch++) {
          rgba[i * 4 + ch] = (rgba[i * 4 + ch] * f).round();
        }
      }
    }
    // A little paler than the relief of the other games, so that blue lines stand out on the green lowland.
    for (var i = 0; i < rgba.length; i++) {
      if (i % 4 != 3 && rgba[i | 3] != 0) rgba[i] += ((255 - rgba[i]) * 0.28).round();
    }
    return rgba;
  }

  List<(List<River>, Color)> get _coloured => [
    (widget.joinedUp, _ink),
    (widget.mine, riverMine),
    (widget.lit, riverRight),
  ];

  River? get _basinOf => widget.basin && widget.picked != null ? widget.picked : widget.basinOf;

  /// A veil over everything outside the picked river's basin, one pixel to the cell of the window.
  Uint8List _veil(River r, RiverWindow w) {
    final mask = data.basinMask(r), g = w.grid;
    final out = Uint8List(g.width * g.height * 4);
    for (var y = 0; y < g.height; y++) {
      for (var x = 0; x < g.width; x++) {
        final i = (y + w.origin.dy.toInt()) * data.grid.width + x + w.origin.dx.toInt();
        if (mask[i] == 0 && !data.isSea(y + w.origin.dy.toInt(), x + w.origin.dx.toInt())) {
          // White at 55%, premultiplied as the decoder expects it.
          out.fillRange((y * g.width + x) * 4, (y * g.width + x) * 4 + 4, 140);
        }
      }
    }
    return out;
  }

  Future<ui.Image> _decode(Uint8List rgba, int w, int h) {
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(rgba, w, h, ui.PixelFormat.rgba8888, done.complete);
    return done.future;
  }

  /// The picture laid over the model: ground, veil, border, divide and rivers. As part of the ground, a river behind
  /// a ridge is hidden by it without further ado.
  Future<void> _paintPicture() async {
    final scene = _scene, ground = _ground;
    if (scene == null || ground == null) return;
    final job = ++_job;
    final w = scene.window, g = w.grid;
    final picked = widget.picked;
    final basinOf = _basinOf;
    final veil = basinOf != null ? await _decode(_veil(basinOf, w), g.width, g.height) : null;
    List<List<Offset>> border = const [];
    try {
      border = [
        for (final line in await loadStateBorder()) [for (final p in line) data.toCells(p.longitude, p.latitude)],
      ];
    } on Object {
      // The map works without the line.
    }
    if (!mounted || job != _job) {
      veil?.dispose();
      return;
    }
    // Lines are painted into the picture, so their width there answers to how small it is shown on this screen.
    final shown = MediaQuery.sizeOf(context).width.clamp(320.0, 1100.0) * 1.15;
    // Closer in, the lines grow far less than the ground does.
    final wide = max(g.width, g.height) / shown / pow(2, _lineStep * 0.4);
    final scale = (2200 / max(g.width, g.height)).clamp(1.0, 8.0);
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)..scale(scale);
    final smooth = Paint()..filterQuality = FilterQuality.medium;
    canvas.drawImage(ground, Offset.zero, smooth);
    if (veil != null) canvas.drawImage(veil, Offset.zero, smooth);
    canvas.translate(-w.origin.dx, -w.origin.dy);
    Paint pen(Color c, double width) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = width * wide
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    Path path(List<Offset> l) => Path()..addPolygon(l, false);
    for (final l in border) {
      canvas.drawPath(path(l), pen(const Color(0xff7b1fa2), 1.2));
    }
    for (final l in widget.divide ? data.divide : const <List<Offset>>[]) {
      final dashes = _dashes(l, 7 * wide, 5 * wide);
      canvas.drawPath(dashes, pen(Colors.white, 3.6));
      canvas.drawPath(dashes, pen(_dark, 2));
    }
    final lit = picked == null ? const <int>{} : data.system(picked);
    for (final r in scene.rivers.reversed) {
      final dim = picked != null && !lit.contains(r.index);
      canvas.drawPath(path(r.line), pen(dim ? _blue.withValues(alpha: 0.35) : _blue, scene.width(r)));
    }
    for (final (rivers, colour) in _coloured) {
      for (final r in rivers) {
        canvas.drawPath(path(r.line), pen(Colors.white, scene.width(r) + 2.5));
        canvas.drawPath(path(r.line), pen(colour, scene.width(r) + 0.8));
      }
    }
    if (picked != null) {
      canvas.drawPath(path(picked.line), pen(Colors.white, scene.width(picked) + 2.5));
      canvas.drawPath(path(picked.line), pen(_picked, scene.width(picked) + 0.8));
    }
    final recorded = rec.endRecording();
    final image = await recorded.toImage((g.width * scale).round(), (g.height * scale).round());
    recorded.dispose();
    veil?.dispose();
    if (!mounted || job != _job) return image.dispose();
    final old = _picture;
    setState(() {
      _picture = image;
      _scale = scale;
    });
    old?.dispose();
  }

  static Path _dashes(List<Offset> line, double on, double off) {
    final out = Path();
    for (final m in (Path()..addPolygon(line, false)).computeMetrics()) {
      for (var at = 0.0; at < m.length; at += on + off) {
        out.addPath(m.extractPath(at, at + on), Offset.zero);
      }
    }
    return out;
  }

  /// Zooms about a place on the screen, and keeps the model from being pushed out of sight.
  void _zoom(double zoom, Offset focus) {
    final old = view.zoom;
    view = view.copyWith(zoom: zoom);
    shift = shiftFor(shift, focus, _size, view.zoom / old);
    final far = _size * (view.zoom / _whole / 2);
    shift = Offset(shift.dx.clamp(-far.width, far.width), shift.dy.clamp(-far.height, far.height));
  }

  void reset() {
    setState(() => _whole = 0);
    if (_lineStep != 0) {
      _lineStep = 0;
      _paintPicture();
    }
    if (widget.flat) _fit();
  }

  void _fit() {
    final scene = _scene;
    if (!mounted || scene == null || !widget.flat || !_mapReady) return;
    _map.fitCamera(_fitTo(scene.window));
  }

  CameraFit _fitTo(RiverWindow w) =>
      CameraFit.bounds(bounds: LatLngBounds.fromPoints(w.grid.outline), padding: const EdgeInsets.all(12));

  void _tapModel(Offset at, Size size) {
    final scene = _scene;
    if (scene == null || (widget.onPick == null && widget.onTouch == null)) return;
    final cam = scene.scene.camera(view, size, shift);
    River? best;
    Offset? on;
    var nearest = 28.0;
    for (final r in scene.rivers) {
      for (final p in _dense(r.line, 3)) {
        final q = p - scene.window.origin;
        final seen = cam.place(q.dx, q.dy);
        if (seen == null || seen.hidden) continue;
        // A little in favour of the longer river where two meet.
        final d = (seen.screen - at).distance - (r.level == 0 ? 3 : 0);
        if (d < nearest) (best, nearest, on) = (r, d, p);
      }
    }
    widget.onPick?.call(best);
    final ground = cam.ground(at);
    if (ground != null) widget.onTouch?.call((at: ground + scene.window.origin, river: best, onRiver: on));
  }

  void _tapMap(LatLng at) {
    final scene = _scene;
    if (scene == null || (widget.onPick == null && widget.onTouch == null)) return;
    final p = data.toCells(at.longitude, at.latitude);
    final camera = _map.camera;
    // 24 pixels on this zoom, in cells.
    final metres = 156543.03 * cos(at.latitudeInRad) / pow(2, camera.zoom);
    var nearest = 24 * metres / data.grid.cell;
    River? best;
    Offset? on;
    for (final r in scene.rivers) {
      for (var i = 0; i + 1 < r.line.length; i++) {
        final q = _onSegment(p, r.line[i], r.line[i + 1]), d = (p - q).distance;
        if (d < nearest) (best, nearest, on) = (r, d, q);
      }
    }
    widget.onPick?.call(best);
    widget.onTouch?.call((at: p, river: best, onRiver: on));
  }

  /// The place of a segment nearest to [p].
  static Offset _onSegment(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final len = ab.distanceSquared;
    final t = len == 0 ? 0.0 : (((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / len).clamp(0.0, 1.0);
    return a + ab * t;
  }

  @override
  Widget build(BuildContext context) {
    final scene = _scene;
    if (scene == null || _picture == null) return const Center(child: CircularProgressIndicator());
    return widget.flat ? _flatMap(scene) : _model(scene);
  }

  Widget _model(_Scene scene) => Listener(
    onPointerSignal: (e) {
      if (e is PointerScrollEvent) {
        setState(() => _zoom(view.zoom * (e.scrollDelta.dy > 0 ? 0.9 : 1.1), e.localPosition));
        _fitLines();
      }
    },
    child: LayoutBuilder(
      builder: (context, box) {
        final size = _size = box.biggest;
        if (_whole == 0 && !size.isEmpty) {
          _whole = scene.scene.fit(start, size);
          view = start.copyWith(zoom: _whole);
          shift = Offset.zero;
        }

        return GestureDetector(
          key: const Key('rivers_model'),
          // The place of the touch matters: see TouchSurface.
          excludeFromSemantics: true,
          onTapUp: (d) => _tapModel(d.localPosition, size),
          onScaleStart: (_) => setState(() {
            _zoomStart = view.zoom;
            _touching = true;
            _spans.clear();
          }),
          onScaleEnd: (_) {
            setState(() => _touching = false);
            _fitLines();
          },

          onScaleUpdate: (d) => setState(() {
            if (d.pointerCount > 1) {
              shift += d.focalPointDelta;
              _zoom(_zoomStart * d.scale, d.localFocalPoint);
            } else {
              view = view.copyWith(
                azimuth: view.azimuth - d.focalPointDelta.dx * 0.4,
                tilt: view.tilt + d.focalPointDelta.dy * 0.3,
              );
            }
          }),
          child: ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Apart from the water, so that a still model is not worked out again for each of its frames.
                RepaintBoundary(
                  child: CustomPaint(size: size, painter: _ModelPainter(scene, view, shift, _picture!, _scale)),
                ),
                RepaintBoundary(
                  child: CustomPaint(
                    size: size,
                    painter: _WaterPainter(
                      (scene, view, shift),
                      widget.flow && !_touching ? _water : null,
                      _marked(scene, size.width, _closer),
                      (r, size) => _seen(scene, r, size),
                    ),
                  ),
                ),
                ..._dropLayers((scene, view, shift), (p) {
                  final q = p - scene.window.origin;
                  final at = scene.scene.camera(view, size, shift).place(q.dx, q.dy);
                  return at == null || at.hidden ? null : at.screen;
                }),
                RepaintBoundary(
                  child: CustomPaint(
                    size: size,
                    painter: _NamesPainter(
                      scene,
                      data,
                      view,
                      shift,
                      view.zoom / _whole,
                      widget.s,
                      widget.names,
                      widget.picked,
                      widget.ends,
                      widget.named,
                    ),
                  ),
                ),
                RepaintBoundary(
                  child: CustomPaint(
                    key: const Key('rivers_marks'),
                    size: size,
                    painter: _MarksPainter((scene, view, shift), widget.marks, (p) {
                      final q = p - scene.window.origin;
                      return scene.scene.camera(view, size, shift).place(q.dx, q.dy)?.screen;
                    }),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  /// The way of the drop, under the names, and the drop on it. [place]: where a cell is on the screen, null if hidden.
  List<Widget> _dropLayers(Object of, Offset? Function(Offset cells) place) => [
    if (widget.area.isNotEmpty)
      RepaintBoundary(
        child: CustomPaint(key: const Key('rivers_area'), painter: _AreaPainter(of, widget.area, place)),
      ),
    if (widget.route.length > 1)
      RepaintBoundary(
        child: CustomPaint(key: const Key('rivers_route'), painter: _RoutePainter(of, widget.route, place)),
      ),
    if (widget.drop != null || widget.route.length > 1)
      RepaintBoundary(
        child: CustomPaint(
          key: const Key('rivers_drop'),
          painter: _DropPainter(of, widget.drop, widget.route, widget.route.length > 1 ? _fall : null, place),
        ),
      ),
  ];

  /// The rivers with moving water: the picked one's way to the sea, or the longest on the map.
  List<River> _marked(_Scene scene, double width, double closer) {
    final picked = widget.picked;
    if (picked != null) {
      // Where its water goes on to may be just what is asked.
      final way = widget.ends ? data.wayDown(picked).toSet() : {picked};
      return [
        for (final r in scene.rivers)
          if (way.contains(r)) r,
      ];
    }
    if (scene.alike) return scene.rivers;
    return scene.rivers.take((width / 40 * closer).clamp(6, 40).round()).toList();
  }

  List<List<Offset>> _seen(_Scene scene, River r, Size size) {
    final cam = scene.scene.camera(view, size, shift);
    final out = <List<Offset>>[[]];
    for (final p in _dense(r.line, 2)) {
      final q = p - scene.window.origin;
      final at = cam.place(q.dx, q.dy);
      if (at == null || at.hidden) {
        if (out.last.isNotEmpty) out.add([]);
      } else {
        out.last.add(at.screen);
      }
    }
    return out;
  }

  Widget _flatMap(_Scene scene) {
    final w = scene.window, picked = widget.picked;
    final lit = picked == null ? const <int>{} : data.system(picked);
    return TouchSurface(
      child: FlutterMap(
        mapController: _map,
        options: MapOptions(
          initialCameraFit: _fitTo(w),
          onMapReady: () => _mapReady = true,
          interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
          minZoom: 5,
          maxZoom: 13,
          onTap: (_, at) => _tapMap(at),
        ),
        children: [
          gridOverlay(w.grid.outline, GridImage(w.grid, 'rivers', () => scene.ground), opacity: 1),
          if (_basinOf case final b?)
            gridOverlay(w.grid.outline, GridImage(w.grid, 'veil ${b.id}', () => _veil(b, w)), opacity: 1),
          ...baseLayers(BaseMap.none, 1),
          PolylineLayer(
            polylines: [
              for (final l in widget.divide ? data.divide : const <List<Offset>>[])
                Polyline(
                  points: [for (final p in l) data.toMap(p)],
                  color: _dark,
                  strokeWidth: 3,
                  pattern: StrokePattern.dashed(segments: const [10, 7]),
                ),
              for (final r in scene.rivers.reversed)
                if (r != picked)
                  Polyline(
                    points: scene.onMap(data, r),
                    color: picked != null && !lit.contains(r.index) ? _blue.withValues(alpha: 0.35) : _blue,
                    strokeWidth: scene.width(r),
                  ),
              for (final (rivers, colour) in _coloured)
                for (final r in rivers)
                  Polyline(
                    points: scene.onMap(data, r),
                    color: colour,
                    strokeWidth: 4.5,
                    borderColor: Colors.white,
                    borderStrokeWidth: 1.5,
                  ),
              if (picked != null)
                Polyline(
                  points: scene.onMap(data, picked),
                  color: _picked,
                  strokeWidth: 4.5,
                  borderColor: Colors.white,
                  borderStrokeWidth: 1.5,
                ),
            ],
          ),
          Builder(
            builder: (context) {
              final camera = MapCamera.of(context);
              return IgnorePointer(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    RepaintBoundary(
                      child: CustomPaint(
                        key: const Key('rivers_flat_water'),
                        painter: _WaterPainter(
                          (scene, camera),
                          widget.flow ? _water : null,
                          _marked(
                            scene,
                            camera.size.width,
                            pow(2, camera.zoom - _fitTo(w).fit(camera).zoom).toDouble(),
                          ),
                          (r, _) => [
                            [for (final p in scene.onMap(data, r)) camera.latLngToScreenOffset(p)],
                          ],
                        ),
                      ),
                    ),
                    ..._dropLayers((scene, camera), (p) => camera.latLngToScreenOffset(data.toMap(p))),
                    CustomPaint(
                      painter: _FlatNamesPainter(
                        scene,
                        data,
                        widget.s,
                        widget.names,
                        picked,
                        camera,
                        pow(2, camera.zoom - _fitTo(w).fit(camera).zoom).toDouble(),
                        widget.ends,
                        widget.named,
                      ),
                    ),
                    CustomPaint(
                      key: const Key('rivers_marks'),
                      painter: _MarksPainter(
                        (scene, camera),
                        widget.marks,
                        (p) => camera.latLngToScreenOffset(data.toMap(p)),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          for (final w in mapFurniture(BaseMap.none))
            if (!widget.still || w is! MapZoom) w,
        ],
      ),
    );
  }
}

/// Points along a line no more than [step] cells apart.
Iterable<Offset> _dense(List<Offset> line, double step) sync* {
  yield line.first;
  for (var i = 1; i < line.length; i++) {
    final a = line[i - 1], b = line[i];
    final n = max(1, ((b - a).distance / step).ceil());
    for (var k = 1; k <= n; k++) {
      yield Offset.lerp(a, b, k / n)!;
    }
  }
}

class _ModelPainter extends CustomPainter {
  final _Scene scene;
  final ReliefView view;
  final Offset shift;

  final ui.Image picture;
  final double scale;
  _ModelPainter(this.scene, this.view, this.shift, this.picture, this.scale);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final s = scene.scene, mesh = s.mesh;
    final cam = s.camera(view, size, shift);
    final places = Float32List(mesh.heights.length * 2);
    for (var r = 0, i = 0; r < mesh.rows.length; r++) {
      for (var c = 0; c < mesh.cols.length; c++, i += 2) {
        places[i] = (mesh.cols[c] + 0.5) * scale;
        places[i + 1] = (mesh.rows[r] + 0.5) * scale;
      }
    }
    final vertices = ui.Vertices.raw(
      VertexMode.triangles,
      s.positions(cam),
      textureCoordinates: places,
      indices: s.indices(cam),
    );
    canvas.drawVertices(
      vertices,
      BlendMode.srcOver,
      Paint()
        ..shader = ui.ImageShader(
          picture,
          TileMode.clamp,
          TileMode.clamp,
          Matrix4.identity().storage,
          filterQuality: FilterQuality.medium,
        ),
    );
    vertices.dispose();
  }

  @override
  bool shouldRepaint(_ModelPainter old) =>
      old.view != view || old.shift != shift || old.picture != picture || old.scene != scene;
}

/// Small arrowheads that run down the rivers' own lines, from source to mouth, in 3D and on the flat map.
class _WaterPainter extends CustomPainter {
  /// What the places on screen depend on, to tell one view from another.
  final Object of;
  final Animation<double>? water;
  final List<River> rivers;

  /// The parts of a river that can be seen, on screen: a mark never crosses the ridge that hides the river.
  final List<List<Offset>> Function(River r, Size size) runs;
  _WaterPainter(this.of, this.water, this.rivers, this.runs) : super(repaint: water);

  // Worked out once for a view, then only read as the marks move.
  List<FlowLine>? _lines;
  Size? _for;

  @override
  void paint(Canvas canvas, Size size) {
    final t = water;
    if (t == null || size.isEmpty) return;
    if (_for != size) {
      _lines = [
        for (final r in rivers)
          for (final run in runs(r, size))
            if (run.length > 2) FlowLine(run, 46),
      ]..removeWhere((l) => l.length <= 20);
      _for = size;
    }
    final marks = Path();
    for (final line in _lines!) {
      for (final m in line.at(t.value)) {
        final u = m.direction;
        if (u == Offset.zero) continue;
        final n = Offset(-u.dy, u.dx);
        final tip = m.at + u * 5;
        marks
          ..moveTo(tip.dx, tip.dy)
          ..lineTo(m.at.dx - u.dx * 3 + n.dx * 3.5, m.at.dy - u.dy * 3 + n.dy * 3.5)
          ..lineTo(m.at.dx - u.dx * 3 - n.dx * 3.5, m.at.dy - u.dy * 3 - n.dy * 3.5)
          ..close();
      }
    }
    canvas.drawPath(
      marks,
      Paint()
        ..color = _ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawPath(marks, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_WaterPainter old) => old.of != of || old.water != water || !listEquals(old.rivers, rivers);
}

/// One name or mark wanted on the map, by importance.
class _Label {
  final Offset at;
  final TextPainter outline, text;
  final Rect box;
  _Label(this.at, this.outline, this.text, this.box);

  factory _Label.of(Offset at, String text, Color colour, {double size = 12, bool centre = true}) {
    TextPainter p(Paint? stroke) => TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'NotoSansGeorgian',
          fontFamilyFallback: const ['Roboto'],
          fontSize: size,
          fontWeight: FontWeight.bold,
          color: stroke == null ? colour : null,
          foreground: stroke,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    // A plain outline: a blurred shadow for each name is a suspect for the slow GPU of the stage 0 trial.
    final outline = p(
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white,
    );
    final fill = p(null);
    final o = centre ? at - Offset(fill.width / 2, fill.height + 4) : at + Offset(9, -fill.height / 2);
    return _Label(o, outline, fill, (o & fill.size).inflate(2));
  }

  void paint(Canvas canvas) {
    outline.paint(canvas, at);
    text.paint(canvas, at);
  }
}

/// Paints names and marks at places given by [place] (null: not to be seen), both in 3D and on the flat map.
void _paintNames(
  Canvas canvas,
  Size size,
  RiverData data,
  _Scene scene,
  S s,
  bool names,
  River? picked,
  double zoom,
  Offset? Function(Offset cells) place, {
  bool ends = true,
  River? named,
}) {
  final room = Offset.zero & size;
  final wanted = <_Label>[];
  final k = size.width < 500 ? 0.75 : 1.0; // marks are smaller on a phone
  void end(River r, bool source) {
    final at = place(source ? r.line.first : r.line.last);
    if (at == null || !room.contains(at)) return;
    final kind = source ? r.source : r.mouth;
    final colour = kind == EndKind.border ? _borderColour : (source ? _sourceColour : _mouthColour);
    // Told apart by shape as well as colour: a triangle for a source, a circle for a mouth, a square at the border.
    final shape = switch ((kind, source)) {
      (EndKind.border, _) => Path()..addRect(Rect.fromCircle(center: at, radius: 4.5 * k)),
      (_, true) =>
        Path()..addPolygon([at + Offset(0, -7 * k), at + Offset(6 * k, 5 * k), at + Offset(-6 * k, 5 * k)], true),
      _ => Path()..addOval(Rect.fromCircle(center: at, radius: 5.5 * k)),
    };
    // Hollow where only one source gives the place.
    canvas.drawPath(shape, Paint()..color = kind == EndKind.single ? Colors.white : colour);
    canvas.drawPath(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = kind == EndKind.single ? 2.2 : 1.4
        ..color = kind == EndKind.single ? colour : Colors.white,
    );
    if (r != picked) return;
    final word = s[kind == EndKind.border ? 'rivers_border' : (source ? 'rivers_source' : 'rivers_mouth')];
    wanted.add(_Label.of(at, word, colour, size: 13, centre: false));
  }

  // The picked river's ends; else those of the rivers that reach the sea or the border.
  if (!ends) {
    // Nothing: they may be what is asked.
  } else if (picked != null) {
    end(picked, true);
    end(picked, false);
  } else {
    for (final r
        in scene.rivers.where((r) => r.level == 0 || r.km > 130).take(min(10, (size.width / 70 * zoom).round()))) {
      end(r, true);
      end(r, false);
    }
  }

  void name(River r, {double size = 12}) {
    // The first place along the river, from its middle outwards, that can be seen.
    final n = r.line.length;
    for (final f in const [0.5, 0.35, 0.65, 0.2, 0.8]) {
      final at = place(r.line[(n * f).floor().clamp(0, n - 1)]);
      if (at == null || !room.deflate(12).contains(at)) continue;
      wanted.add(_Label.of(at, r.name(s.lang), r == picked ? _picked : _ink, size: size));
      return;
    }
  }

  if (picked != null) name(picked, size: 14);
  if (names) {
    final way = picked == null || !ends ? const <River>[] : data.wayDown(picked).skip(1).toList();
    way.forEach(name);
    if (named != null && named != picked && !way.contains(named)) name(named, size: 13);
    // Few names from afar, more as the map comes closer.
    final many = (size.width / 70 * zoom * zoom).clamp(5, 60).round();
    final rest = scene.rivers.where((r) => r != picked && r != named && !way.contains(r));
    for (final r in scene.alike ? rest : rest.take(many)) {
      name(r, size: scene.alike ? 12 : (r.level == 0 ? 13 : 11));
    }
  }
  for (final i in placeLabels([for (final l in wanted) l.box])) {
    wanted[i].paint(canvas);
  }
}

class _NamesPainter extends CustomPainter {
  final _Scene scene;
  final RiverData data;
  final ReliefView view;
  final Offset shift;

  /// How many times larger than when the whole model is in sight.
  final double closer;
  final S s;
  final bool names, ends;
  final River? picked, named;
  _NamesPainter(
    this.scene,
    this.data,
    this.view,
    this.shift,
    this.closer,
    this.s,
    this.names,
    this.picked,
    this.ends,
    this.named,
  );

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final cam = scene.scene.camera(view, size, shift);
    final o = scene.window.origin;
    _seas(canvas, size, cam);
    _paintNames(
      canvas,
      size,
      data,
      scene,
      s,
      names,
      picked,
      closer,
      (p) {
        final at = cam.place(p.dx - o.dx, p.dy - o.dy);
        return at == null || at.hidden ? null : at.screen;
      },
      ends: ends,
      named: named,
    );
  }

  /// Which way each sea lies: an arrow at the edge of the screen that keeps its bearing as the model turns.
  void _seas(Canvas canvas, Size size, RiverCamera cam) {
    final a = view.azimuth * pi / 180;
    final middle = size.center(Offset.zero);
    for (final (key, east, colour) in [
      ('rivers_black', -1.0, _blue),
      ('rivers_caspian', 1.0, const Color(0xff8d4a12)),
    ]) {
      // East on the model, turned with it and flattened by the tilt.
      final d = Offset(east * cos(a), -east * sin(a) * sin(view.tilt * pi / 180));
      final u = d / max(d.distance, 1e-6);
      final label = _Label.of(Offset.zero, s[key], colour, size: 13);
      final reachX = size.width / 2 - label.text.width / 2 - 14, reachY = size.height / 2 - 34;
      final k = min(
        u.dx.abs() < 1e-6 ? double.infinity : reachX / u.dx.abs(),
        u.dy.abs() < 1e-6 ? double.infinity : reachY / u.dy.abs(),
      );
      var at = middle + u * k;
      // To the side, it stands at the foot of the screen, clear of the model.
      if (u.dy.abs() < 0.5) at = Offset(at.dx, size.height - 26);
      _Label.of(at, s[key], colour, size: 13).paint(canvas);
      final n = Offset(-u.dy, u.dx), c = at + const Offset(0, 8);
      canvas.drawPath(
        Path()..addPolygon([c + u * 14, c - u * 6 + n * 6, c - u * 6 - n * 6], true),
        Paint()..color = colour,
      );
    }
  }

  @override
  bool shouldRepaint(_NamesPainter old) =>
      old.view != view ||
      old.shift != shift ||
      old.scene != scene ||
      old.names != names ||
      old.ends != ends ||
      old.named != named ||
      old.picked != picked ||
      old.s.lang != s.lang;
}

class _FlatNamesPainter extends CustomPainter {
  final _Scene scene;
  final RiverData data;
  final S s;
  final bool names, ends;
  final River? picked, named;
  final MapCamera camera;
  final double closer;
  _FlatNamesPainter(
    this.scene,
    this.data,
    this.s,
    this.names,
    this.picked,
    this.camera,
    this.closer,
    this.ends,
    this.named,
  );

  @override
  void paint(Canvas canvas, Size size) => _paintNames(
    canvas,
    size,
    data,
    scene,
    s,
    names,
    picked,
    closer,
    (p) => camera.latLngToScreenOffset(data.toMap(p)),
    ends: ends,
    named: named,
  );

  @override
  bool shouldRepaint(_FlatNamesPainter old) =>
      old.camera != camera ||
      old.scene != scene ||
      old.names != names ||
      old.ends != ends ||
      old.named != named ||
      old.picked != picked ||
      old.s.lang != s.lang;
}

/// A line on the ground with a white edge, broken where a ridge hides it.
void _paintLine(Canvas canvas, List<Offset> line, Offset? Function(Offset cells) place, Color colour, double width) {
  final path = Path();
  var drawing = false;
  for (final p in _dense(line, 2)) {
    final at = place(p);
    if (at == null) {
      drawing = false;
    } else if (drawing) {
      path.lineTo(at.dx, at.dy);
    } else {
      path.moveTo(at.dx, at.dy);
      drawing = true;
    }
  }
  Paint pen(Color c, double width) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;
  canvas
    ..drawPath(path, pen(Colors.white, width + 3))
    ..drawPath(path, pen(colour, width));
}

/// The boundary that the student marks, corner by corner; the last one is the largest.
class _AreaPainter extends CustomPainter {
  final Object of;
  final List<Offset> corners;
  final Offset? Function(Offset cells) place;
  _AreaPainter(this.of, this.corners, this.place);

  @override
  void paint(Canvas canvas, Size size) {
    if (corners.length > 1) {
      _paintLine(canvas, [...corners, if (corners.length > 2) corners.first], place, riverMine, 3);
    }
    for (final (i, c) in corners.indexed) {
      final at = place(c), r = i == corners.length - 1 ? 7.0 : 4.5;
      if (at == null) continue;
      canvas
        ..drawCircle(at, r + 1.5, Paint()..color = Colors.white)
        ..drawCircle(at, r, Paint()..color = riverMine);
    }
  }

  @override
  bool shouldRepaint(_AreaPainter old) => old.of != of || !listEquals(old.corners, corners);
}

/// The way a drop takes: down the slope and by the rivers.
class _RoutePainter extends CustomPainter {
  final Object of;
  final List<Offset> route;
  final Offset? Function(Offset cells) place;
  _RoutePainter(this.of, this.route, this.place);

  @override
  void paint(Canvas canvas, Size size) => _paintLine(canvas, route, place, riverRight, 4);

  @override
  bool shouldRepaint(_RoutePainter old) => old.of != of || !listEquals(old.route, route);
}

/// The drop where it fell, and another that runs down the way.
class _DropPainter extends CustomPainter {
  final Object of;
  final Offset? drop;
  final List<Offset> route;
  final Animation<double>? fall;
  final Offset? Function(Offset cells) place;
  _DropPainter(this.of, this.drop, this.route, this.fall, this.place) : super(repaint: fall);

  /// How far along the way each of its points is, from 0 to 1.
  late final _far = () {
    final out = [0.0];
    for (var i = 1; i < route.length; i++) {
      out.add(out.last + (route[i] - route[i - 1]).distance);
    }
    return [for (final v in out) out.last == 0 ? 0.0 : v / out.last];
  }();

  Offset _at(double t) {
    final i = max(1, _far.indexWhere((v) => v >= t)), step = _far[i] - _far[i - 1];
    return Offset.lerp(route[i - 1], route[i], step == 0 ? 0 : (t - _far[i - 1]) / step)!;
  }

  /// Its lower end is the place itself.
  static void _sign(Canvas canvas, Offset foot, double k) {
    final at = foot - Offset(0, 10 * k);
    final shape = Path()
      ..moveTo(at.dx, at.dy - 11 * k)
      ..cubicTo(at.dx + 3 * k, at.dy - 5 * k, at.dx + 7 * k, at.dy - 1 * k, at.dx + 7 * k, at.dy + 3 * k)
      ..arcToPoint(at + Offset(-7 * k, 3 * k), radius: Radius.circular(7 * k))
      ..cubicTo(at.dx - 7 * k, at.dy - 1 * k, at.dx - 3 * k, at.dy - 5 * k, at.dx, at.dy - 11 * k)
      ..close();
    canvas
      ..drawPath(
        shape,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawPath(shape, Paint()..color = _ink);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (drop case final d?) {
      if (place(d) case final at?) _sign(canvas, at, 1.3);
    }
    final t = fall?.value;
    if (t == null || t == 0) return;
    // It rests a while at the end before it starts again.
    if (place(_at(min(1, t * 1.15))) case final at?) _sign(canvas, at, 1);
  }

  @override
  bool shouldRepaint(_DropPainter old) =>
      old.of != of || old.drop != drop || old.fall != fall || !listEquals(old.route, route);
}

/// The game's own signs, over everything else. Told apart by shape as well as colour.
class _MarksPainter extends CustomPainter {
  final Object of;
  final List<RiverMark> marks;
  final Offset? Function(Offset cells) place;
  _MarksPainter(this.of, this.marks, this.place);

  @override
  void paint(Canvas canvas, Size size) {
    for (final m in marks) {
      final at = place(m.at);
      if (at == null) continue;
      canvas.drawCircle(at, 13, Paint()..color = Colors.white);
      canvas.drawCircle(at, 11, Paint()..color = m.right ? riverRight : riverMine);
      final sign = m.right
          ? (Path()
              ..addPolygon([at + const Offset(-5, 0), at + const Offset(-1.5, 4), at + const Offset(5, -4)], false))
          : (Path()
              ..addPolygon([at + const Offset(-4, -4), at + const Offset(4, 4)], false)
              ..addPolygon([at + const Offset(4, -4), at + const Offset(-4, 4)], false));
      canvas.drawPath(
        sign,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(_MarksPainter old) => old.of != of || !listEquals(old.marks, marks);
}

/// The credits of the map. The flat one shows its border's own in its corner.
List<Credit> riverCredits(RiverData data, {bool flat = false}) => [
  riverCredit,
  if (!flat) borderCredit,
  (text: data.grid.meta.credit, url: 'https://www.earthdata.nasa.gov/data/instruments/srtm'),
];
