import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_map/flutter_map.dart';

import '../l10n.dart';
import 'elevation.dart';
import 'hillshade.dart';
import 'map_workspace.dart';
import 'relief3d.dart';

/// The area as a 3D model to turn around (docs/superpowers/specs/2026-12-19-relief-3d-design.md): one finger turns
/// and tilts it, two zoom, the slider exaggerates the heights. On it lies what the flat map showed: the shaded relief
/// ([reliefOpacity], 0 when it was off), the slope classes ([slope]) and the game's [layers], over colours by height.
/// Where the game's flat map hides heights ([heights] false), so does this page: no height range, one plain colour.
/// Nothing is sent or kept.
class Relief3DPage extends StatefulWidget {
  final ElevationGrid grid;
  final S s;
  final List<Widget> layers;
  final double reliefOpacity;
  final ImageProvider? slope;
  final bool heights;

  const Relief3DPage({
    super.key,
    required this.grid,
    required this.s,
    this.layers = const [],
    this.reliefOpacity = 0.55,
    this.slope,
    this.heights = true,
  });

  @override
  State<Relief3DPage> createState() => Relief3DPageState();
}

class Relief3DPageState extends State<Relief3DPage> {
  static const _start = ReliefView();
  ReliefView view = _start;
  late final ReliefMesh _mesh = reliefMesh(widget.grid);

  /// The picture on the model and where each mesh point lies in it, in its pixels.
  ui.Image? _texture;
  Float32List? _texturePoints;

  final _captureKey = GlobalKey();
  final _captureMap = MapController();
  final _timers = <Timer>[];
  double _scaleStart = 1;
  bool _disposed = false;

  ElevationGrid get grid => widget.grid;
  S get s => widget.s;

  /// The capture is this many pixels on its longer side.
  static const _captureSide = 1024.0;

  Size get _captureSize {
    final aspect = grid.width / grid.height;
    return aspect >= 1 ? Size(_captureSide, _captureSide / aspect) : Size(_captureSide * aspect, _captureSide);
  }

  @override
  void initState() {
    super.initState();
    _fallback();
    WidgetsBinding.instance.addPostFrameCallback((_) => _captureWhenReady());
  }

  @override
  void dispose() {
    _disposed = true;
    for (final t in _timers) {
      t.cancel();
    }
    super.dispose();
  }

  late final GridImage _base = widget.heights
      ? GridImage(grid, 'tint', () => heightTintPixels(grid))
      : GridImage(grid, 'plain', () => plainLandPixels(grid));
  late final GridImage _shade = GridImage(grid, 'relief', () => reliefPixels(grid));

  /// The first capture waits for the map's own pictures, or it would catch the map empty and replace the picture
  /// from the grid with nothing; two later ones catch game layers that load more slowly.
  Future<void> _captureWhenReady() async {
    try {
      await Future.wait([
        precacheImage(_base, context),
        if (widget.reliefOpacity > 0) precacheImage(_shade, context),
        if (widget.slope != null) precacheImage(widget.slope!, context),
      ]);
    } catch (_) {
      return;
    }
    if (_disposed) return;
    await WidgetsBinding.instance.endOfFrame;
    await _capture();
    if (_disposed) return;
    _timers.add(Timer(const Duration(milliseconds: 600), _capture));
    _timers.add(Timer(const Duration(milliseconds: 1500), _capture));
  }

  /// Height colours under the shaded relief, straight from the grid: shown until the capture is ready, or for good if
  /// it fails.
  void _fallback() {
    final tint = widget.heights ? heightTintPixels(grid) : plainLandPixels(grid);
    if (widget.reliefOpacity > 0) {
      final shade = hillshade(grid);
      final o = widget.reliefOpacity;
      for (var i = 0; i < shade.length; i++) {
        if (shade[i] == 0) continue;
        final f = 1 - o + o * shade[i] / 255;
        for (var ch = 0; ch < 3; ch++) {
          tint[i * 4 + ch] = (tint[i * 4 + ch] * f).round();
        }
      }
    }
    final points = Float32List(_mesh.rows.length * _mesh.cols.length * 2);
    for (var r = 0; r < _mesh.rows.length; r++) {
      for (var c = 0; c < _mesh.cols.length; c++) {
        final i = (r * _mesh.cols.length + c) * 2;
        points[i] = _mesh.cols[c] + 0.5;
        points[i + 1] = _mesh.rows[r] + 0.5;
      }
    }
    ui.decodeImageFromPixels(tint, grid.width, grid.height, ui.PixelFormat.rgba8888, (image) {
      if (_disposed || _texture != null) return;
      setState(() {
        _texture = image;
        _texturePoints = points;
      });
    });
  }

  /// The hidden flat map with the game's layers, as a picture, and each mesh point's place in it.
  Future<void> _capture() async {
    if (_disposed) return;
    try {
      final boundary = _captureKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final camera = _captureMap.camera;
      final points = Float32List(_mesh.points.length * 2);
      for (var i = 0; i < _mesh.points.length; i++) {
        final o = camera.getOffsetFromOrigin(_mesh.points[i]);
        points[i * 2] = o.dx;
        points[i * 2 + 1] = o.dy;
      }
      final image = await boundary.toImage();
      if (_disposed) return;
      setState(() {
        _texture = image;
        _texturePoints = points;
      });
    } catch (_) {
      // The picture from the grid stays.
    }
  }

  void _reset() => setState(() => view = _start);

  @override
  Widget build(BuildContext context) {
    final outline = grid.outline;
    final scheme = Theme.of(context).colorScheme;
    final capture = _captureSize;
    return Scaffold(
      appBar: AppBar(title: Text(s.f('relief3d_title', [s.lang == 'ka' ? grid.meta.ka : grid.meta.en]))),
      body: Stack(
        children: [
          // Far off screen: painted, so it can be captured, but never seen.
          Positioned(
            left: -capture.width - 10000,
            top: 0,
            width: capture.width,
            height: capture.height,
            child: RepaintBoundary(
              key: _captureKey,
              child: FlutterMap(
                mapController: _captureMap,
                options: MapOptions(
                  initialCameraFit: CameraFit.bounds(
                    bounds: LatLngBounds.fromPoints(outline),
                    padding: EdgeInsets.zero,
                  ),
                  interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                  backgroundColor: Colors.transparent,
                ),
                children: [
                  OverlayImageLayer(
                    overlayImages: [
                      RotatedOverlayImage(
                        topLeftCorner: outline[3],
                        bottomLeftCorner: outline[0],
                        bottomRightCorner: outline[1],
                        imageProvider: _base,
                        gaplessPlayback: true,
                      ),
                      if (widget.reliefOpacity > 0)
                        RotatedOverlayImage(
                          topLeftCorner: outline[3],
                          bottomLeftCorner: outline[0],
                          bottomRightCorner: outline[1],
                          imageProvider: _shade,
                          opacity: widget.reliefOpacity,
                          gaplessPlayback: true,
                        ),
                    ],
                  ),
                  if (widget.slope != null) gridOverlay(outline, widget.slope!),
                  ...widget.layers,
                ],
              ),
            ),
          ),
          Positioned.fill(
            child: Listener(
              onPointerSignal: (e) {
                if (e is PointerScrollEvent) {
                  setState(() => view = view.copyWith(zoom: view.zoom * (e.scrollDelta.dy > 0 ? 0.9 : 1.1)));
                }
              },
              child: GestureDetector(
                onScaleStart: (_) => _scaleStart = view.zoom,
                onScaleUpdate: (d) => setState(() {
                  if (d.pointerCount > 1) {
                    view = view.copyWith(zoom: _scaleStart * d.scale);
                  } else {
                    view = view.copyWith(
                      azimuth: view.azimuth - d.focalPointDelta.dx * 0.4,
                      tilt: view.tilt + d.focalPointDelta.dy * 0.3,
                    );
                  }
                }),
                child: LayoutBuilder(
                  builder: (context, box) => CustomPaint(
                    key: const Key('relief3d_view'),
                    size: box.biggest,
                    painter: _ReliefPainter(
                      _mesh,
                      view,
                      grid,
                      _texture,
                      _texturePoints,
                      scheme.surfaceContainerHighest,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: Column(
              children: [
                Material(
                  shape: const CircleBorder(),
                  color: scheme.surface.withValues(alpha: 0.85),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Transform.rotate(
                      key: const Key('relief3d_north'),
                      angle: -view.azimuth * pi / 180,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.navigation, color: scheme.error),
                          Text(s['relief3d_north'], style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  key: const Key('relief3d_reset'),
                  heroTag: 'relief3d_reset',
                  tooltip: s['relief3d_reset'],
                  onPressed: _reset,
                  child: const Icon(Icons.restart_alt),
                ),
              ],
            ),
          ),
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: Material(
              color: scheme.surface.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.f('relief3d_exaggeration', [view.exaggeration.toStringAsFixed(1)])),
                    Slider(
                      key: const Key('relief3d_exaggeration'),
                      min: ReliefView.minExaggeration,
                      max: ReliefView.maxExaggeration,
                      divisions: 8,
                      value: view.exaggeration,
                      onChanged: (v) => setState(() => view = view.copyWith(exaggeration: v)),
                    ),
                    Wrap(
                      spacing: 12,
                      children: [
                        if (widget.heights) Text(s.f('relief3d_range', [grid.meta.min.round(), grid.meta.max.round()])),
                        Text(s['relief3d_hint'], style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(grid.meta.credit, style: Theme.of(context).textTheme.bodySmall),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReliefPainter extends CustomPainter {
  final ReliefMesh mesh;
  final ReliefView view;
  final ElevationGrid grid;
  final ui.Image? texture;
  final Float32List? texturePoints;
  final Color plain;

  _ReliefPainter(this.mesh, this.view, this.grid, this.texture, this.texturePoints, this.plain);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || mesh.triangles.isEmpty) return;
    final p = project(mesh, view, size, grid);
    final indices = Uint16List(mesh.triangles.length);
    for (var k = 0; k < p.order.length; k++) {
      final t = p.order[k] * 3;
      indices[k * 3] = mesh.triangles[t];
      indices[k * 3 + 1] = mesh.triangles[t + 1];
      indices[k * 3 + 2] = mesh.triangles[t + 2];
    }
    final paint = Paint();
    if (texture != null && texturePoints != null) {
      paint.shader = ui.ImageShader(texture!, TileMode.clamp, TileMode.clamp, Matrix4.identity().storage);
    } else {
      paint.color = plain;
    }
    final vertices = ui.Vertices.raw(
      ui.VertexMode.triangles,
      p.positions,
      textureCoordinates: texture != null ? texturePoints : null,
      indices: indices,
    );
    canvas.drawVertices(vertices, BlendMode.srcOver, paint);
    vertices.dispose();
  }

  @override
  bool shouldRepaint(_ReliefPainter old) =>
      old.view != view || old.texture != texture || old.texturePoints != texturePoints || old.mesh != mesh;
}
