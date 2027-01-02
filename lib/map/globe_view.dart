import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show KeyEvent, KeyUpEvent, LogicalKeyboardKey;
import 'package:latlong2/latlong.dart' show LatLng;

import '../a11y.dart';
import '../geo_map.dart';
import '../state_border.dart';
import 'globe.dart';

/// A dot with a name, for games.
typedef GlobeMark = ({LatLng at, String label, Color color});

/// A parallel drawn all around the globe; with arrows, in the direction the Earth turns.
typedef GlobeParallel = ({double lat, Color color, double width, bool arrows});

typedef TileSource = ImageProvider Function(BaseMap base, int z, int x, int y, Future<void> cancel);

/// A globe with a base map on it, turned and zoomed by touch, mouse or keyboard. Drawn by the app itself from the
/// same tiles as the flat map, with no library of its own.
class GlobeView extends StatefulWidget {
  final BaseMap base;

  /// Said by screen readers.
  final String label;

  /// Marked with a pin.
  final LatLng? pin;
  final List<GlobeMark> marks;
  final List<GlobeParallel> parallels;

  /// A place touched, for games.
  final ValueChanged<LatLng>? onPlace;

  /// What is in the middle at first, with the whole globe in sight.
  final LatLng start;

  /// After each zoom, and when the fingers are lifted: the page may go over to the flat map.
  final ValueChanged<GlobeCamera>? onMoved;
  final TileSource tile;
  const GlobeView({
    super.key,
    required this.base,
    required this.label,
    this.pin,
    this.marks = const [],
    this.parallels = const [],
    this.onPlace,
    this.start = home,
    this.onMoved,
    this.tile = baseTile,
  });

  /// Georgia a little above the middle, so that the globe looks like a globe.
  static const home = LatLng(30, 43.5);
  static const maxZoom = 17.0;

  @override
  State<GlobeView> createState() => GlobeViewState();
}

class _Tile {
  final cancel = Completer<void>();
  late final ImageStream stream;
  late final ImageStreamListener listener;
  ImageInfo? image;
  DateTime? failed;

  void drop() {
    stream.removeListener(listener);
    if (!cancel.isCompleted) cancel.complete();
    image?.dispose();
    image = null;
  }
}

class GlobeViewState extends State<GlobeView> {
  /// Tiles kept in memory, the longest unused first.
  static const _keep = 220;
  static const _step = Duration(milliseconds: 120);

  final _focus = FocusNode();
  final _tiles = <(BaseMap, TileKey), _Tile>{};
  Timer? _ask;
  List<List<LatLng>> _border = const [];

  late LatLng _centre = _level(widget.start);

  /// Null until the size is known: the whole globe.
  double? _radius;
  Size _size = Size.zero;
  double _pinch = 1;

  double get _whole => min(_size.width, _size.height) / 2 * 0.94;
  double get _least => _whole * 0.6;
  double get _most => GlobeCamera.radiusFor(min(GlobeView.maxZoom, baseSources[widget.base]!.maxNativeZoom + 0.0), 0);

  /// Not zoomed: all of it is in sight.
  bool get whole => _radius == null;

  GlobeCamera get camera => GlobeCamera(_centre, (_radius ?? _whole).clamp(_least, _most), _size);

  @override
  void initState() {
    super.initState();
    loadStateBorder().then((b) {
      if (mounted) setState(() => _border = b);
    }, onError: (Object _) {}); // The globe works without the line.
  }

  @override
  void dispose() {
    _ask?.cancel();
    _focus.dispose();
    for (final t in _tiles.values) {
      t.drop();
    }
    super.dispose();
  }

  // --- Moving ---

  void _set(GlobeCamera c) => setState(() {
    _centre = c.centre;
    _radius = c.radius.clamp(_least, _most);
  });

  void zoomBy(double by, [Offset? at]) {
    final c = camera;
    _set(c.zoomTo((c.radius * by).clamp(_least, _most), at ?? c.middle));
    widget.onMoved?.call(camera);
  }

  void reset() => setState(() {
    _centre = GlobeView.home;
    _radius = null;
  });

  void show(LatLng place, double zoom) => setState(() {
    _centre = place;
    _radius = GlobeCamera.radiusFor(zoom, place.latitude).clamp(_least, _most);
  });

  /// One near a pole is not put in the middle, so that north stays up to the eye.
  static LatLng _level(LatLng place) => LatLng(place.latitude.clamp(-50.0, 50.0), place.longitude);

  /// The whole globe turned to a place.
  void face(LatLng place) => setState(() {
    _centre = _level(place);
    _radius = null;
  });

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    const by = 60.0;
    final turn = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowLeft => const Offset(by, 0),
      LogicalKeyboardKey.arrowRight => const Offset(-by, 0),
      LogicalKeyboardKey.arrowUp => const Offset(0, by),
      LogicalKeyboardKey.arrowDown => const Offset(0, -by),
      _ => null,
    };
    if (turn != null) {
      _set(camera.turn(turn));
    } else if (const {'+', '='}.contains(e.character)) {
      zoomBy(1.4);
    } else if (e.character == '-') {
      zoomBy(1 / 1.4);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // --- Tiles ---

  /// While the globe turns, tiles are asked for a few times a second and not on every frame: the map servers are
  /// shared by everyone.
  void _askSoon() => _ask ??= Timer(_step, () {
    _ask = null;
    if (mounted) _load();
  });

  void _load() {
    final now = DateTime.now(), wanted = tilesFor(camera, maxZoom: baseSources[widget.base]!.maxNativeZoom).toSet();
    // What is no longer seen and has not come is not waited for.
    for (final MapEntry(:key, :value) in _tiles.entries.toList()) {
      if (key.$1 == widget.base && wanted.contains(key.$2)) continue;
      if (value.image == null) _tiles.remove(key)!.drop();
    }
    for (final key in wanted) {
      final id = (widget.base, key), old = _tiles.remove(id);
      if (old != null) {
        final failed = old.failed;
        if (failed == null || now.difference(failed) < const Duration(seconds: 10)) {
          _tiles[id] = old; // Now the last one used.
          continue;
        }
        old.drop();
      }
      _tiles[id] = _start(id);
    }
    for (final id in _tiles.keys.take(max(0, _tiles.length - _keep)).toList()) {
      if (!wanted.contains(id.$2) || id.$1 != widget.base) _tiles.remove(id)!.drop();
    }
  }

  _Tile _start((BaseMap, TileKey) id) {
    final (base, (:z, :x, :y)) = id;
    final t = _Tile();
    final provider = widget.tile(base, z, x, y, t.cancel.future);
    t.stream = provider.resolve(ImageConfiguration.empty);
    t.listener = ImageStreamListener(
      (image, _) {
        if (!mounted || t.cancel.isCompleted) return image.dispose();
        setState(() {
          t.image?.dispose();
          t.image = image;
          t.failed = null;
        });
      },
      onError: (_, _) {
        t.failed = DateTime.now();
        provider.evict().ignore();
      },
    );
    t.stream.addListener(t.listener);
    t.cancel.future.then((_) {
      // A stopped request must not be remembered as the picture.
      if (t.image == null) provider.evict().ignore();
    }).ignore();
    return t;
  }

  /// The picture for a tile: its own, or until it comes a piece of a wider one.
  ({ui.Image image, Rect part})? _picture(TileKey key) {
    var (:z, :x, :y) = key;
    var part = const Rect.fromLTWH(0, 0, 1, 1);
    while (true) {
      final image = _tiles[(widget.base, (z: z, x: x, y: y))]?.image?.image;
      if (image != null) return (image: image, part: part);
      if (z == 0) return null;
      part = Rect.fromLTWH((x & 1) / 2 + part.left / 2, (y & 1) / 2 + part.top / 2, part.width / 2, part.height / 2);
      (z, x, y) = (z - 1, x >> 1, y >> 1);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _size = box.biggest;
      _askSoon();
      return Semantics(
        container: true,
        label: widget.label,
        child: TouchSurface(
          child: Focus(
            focusNode: _focus,
            onKeyEvent: _key,
            child: Listener(
              onPointerDown: (_) => _focus.requestFocus(),
              onPointerSignal: (e) {
                if (e is! PointerScrollEvent) return;
                GestureBinding.instance.pointerSignalResolver.register(
                  e,
                  (_) => zoomBy(pow(2, -e.scrollDelta.dy.clamp(-200, 200) / 250).toDouble(), e.localPosition),
                );
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: widget.onPlace == null
                    ? null
                    : (d) {
                        final at = camera.unproject(d.localPosition);
                        if (at != null) widget.onPlace!(at);
                      },
                onDoubleTapDown: (d) => zoomBy(2, d.localPosition),
                onDoubleTap: () {},
                onScaleStart: (_) => _pinch = 1,
                onScaleUpdate: (d) {
                  final by = d.scale / _pinch;
                  _pinch = d.scale;
                  final c = camera.turn(d.focalPointDelta);
                  _set(c.zoomTo((c.radius * by).clamp(_least, _most), d.localFocalPoint));
                },
                onScaleEnd: (d) {
                  if (d.pointerCount == 0) widget.onMoved?.call(camera);
                },
                child: RepaintBoundary(
                  child: CustomPaint(
                    key: const Key('globe'),
                    size: Size.infinite,
                    painter: _GlobePainter(
                      camera,
                      baseSources[widget.base]!.maxNativeZoom,
                      _picture,
                      _border,
                      widget.pin,
                      widget.marks,
                      widget.parallels,
                      MediaQuery.textScalerOf(context),
                      // With the app's fonts: the web has no Georgian letters of its own.
                      Theme.of(context).textTheme.titleSmall ?? const TextStyle(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _GlobePainter extends CustomPainter {
  final GlobeCamera c;
  final int maxZoom;
  final ({ui.Image image, Rect part})? Function(TileKey) picture;
  final List<List<LatLng>> border;
  final LatLng? pin;
  final List<GlobeMark> marks;
  final List<GlobeParallel> parallels;
  final TextScaler scaler;
  final TextStyle font;
  _GlobePainter(
    this.c,
    this.maxZoom,
    this.picture,
    this.border,
    this.pin,
    this.marks,
    this.parallels,
    this.scaler,
    this.font,
  );

  static const _sea = Color(0xffaad3df), _ice = Color(0xffddecec);

  @override
  void paint(Canvas canvas, Size size) {
    final whole = Offset.zero & size, globe = Rect.fromCircle(center: c.middle, radius: c.radius);
    canvas.clipRect(whole);
    canvas.drawRect(whole, Paint()..color = const Color(0xff0b1526));
    // The edge is on the screen only when the globe is small; a huge circle is slow to cut.
    final round = c.radius < size.longestSide;
    if (round) {
      canvas.drawCircle(
        c.middle,
        c.radius * 1.06,
        Paint()
          ..shader = ui.Gradient.radial(
            c.middle,
            c.radius * 1.06,
            [const Color(0x8090c8ff), const Color(0x0090c8ff)],
            [1 / 1.06, 1],
          ),
      );
      canvas.save();
      canvas.clipPath(Path()..addOval(globe));
    }
    canvas.drawRect(whole, Paint()..color = _sea);
    final south = polePath(c, north: false);
    canvas.drawPath(south, Paint()..color = _ice);
    for (final t in tilesFor(c, maxZoom: maxZoom)) {
      final p = picture(t);
      if (p == null) continue;
      final b = bend(c, t);
      if (b == null) continue;
      final w = p.image.width, h = p.image.height, at = Float32List(b.picture.length);
      for (var i = 0; i < at.length; i += 2) {
        at[i] = (p.part.left + b.picture[i] * p.part.width) * w;
        at[i + 1] = (p.part.top + b.picture[i + 1] * p.part.height) * h;
      }
      canvas.drawVertices(
        ui.Vertices.raw(ui.VertexMode.triangles, b.at, textureCoordinates: at, indices: b.order),
        BlendMode.srcOver,
        Paint()
          ..shader = ui.ImageShader(
            p.image,
            TileMode.clamp,
            TileMode.clamp,
            Matrix4.identity().storage,
            filterQuality: FilterQuality.medium,
          ),
      );
    }
    // By the same rule as on the flat map (StateBorderLayer).
    if (c.zoom >= StateBorderLayer.minZoom && c.zoom <= StateBorderLayer.maxZoom) {
      Paint pen(Color color, double w) => Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..strokeJoin = StrokeJoin.round;
      for (final line in border) {
        final path = linePath(c, line);
        canvas.drawPath(path, pen(Colors.white, 5.5));
        canvas.drawPath(path, pen(const Color(0xff7b1fa2), 2.5));
      }
    }
    for (final p in parallels) {
      _parallel(canvas, p);
    }
    if (round) canvas.restore();
    for (final m in marks) {
      _mark(canvas, m);
    }
    final p = pin == null ? null : c.project(pin!.latitude, pin!.longitude);
    if (p != null && p.facing > 0) {
      final tip = p.at, head = tip - const Offset(0, 26);
      final shape = Path()
        ..addOval(Rect.fromCircle(center: head, radius: 12))
        ..addPolygon([tip, head + const Offset(-10.5, 6), head + const Offset(10.5, 6)], true);
      canvas.drawPath(
        shape,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      );
      canvas.drawPath(shape, Paint()..color = const Color(0xffb3261e));
      canvas.drawCircle(head, 4.5, Paint()..color = Colors.white);
    }
  }

  void _parallel(Canvas canvas, GlobeParallel p) {
    final path = linePath(c, [for (var lon = -180; lon <= 180; lon += 2) LatLng(p.lat, lon.toDouble())]);
    final pen = Paint()
      ..color = p.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = p.width;
    if (p.arrows) {
      canvas.drawPath(
        path,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = p.width + 2.5,
      );
    }
    canvas.drawPath(path, pen);
    if (!p.arrows) return;
    for (final double d in const [-50, 0, 50]) {
      final lon = c.centre.longitude + d, a = c.project(p.lat, lon), b = c.project(p.lat, lon + 1);
      if (a.facing < 0.1 || (b.at - a.at).distance == 0) continue;
      final along = (b.at - a.at) / (b.at - a.at).distance, side = Offset(-along.dy, along.dx);
      final head = Path()..addPolygon([a.at + along * 13, a.at + side * 8, a.at - side * 8], true);
      canvas.drawPath(
        head,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
      canvas.drawPath(head, Paint()..color = p.color);
    }
  }

  void _mark(Canvas canvas, GlobeMark m) {
    final p = c.project(m.at.latitude, m.at.longitude);
    if (p.facing < 0) return;
    canvas.drawCircle(p.at, 9, Paint()..color = Colors.white);
    canvas.drawCircle(p.at, 6.5, Paint()..color = m.color);
    if (m.label.isEmpty) return;
    final text = TextPainter(
      text: TextSpan(
        text: m.label,
        style: font.copyWith(color: const Color(0xff111111), fontWeight: FontWeight.bold),
      ),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: c.size.width * 0.6);
    // Above the dot, and never past the edge of the screen.
    final w = text.width + 12, h = text.height + 4;
    final x = (p.at.dx - w / 2).clamp(4.0, max<double>(4, c.size.width - w - 4));
    final y = p.at.dy - 14 - h < 4 ? p.at.dy + 14 : p.at.dy - 14 - h;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), const Radius.circular(6)),
      Paint()..color = const Color(0xeeffffff),
    );
    text.paint(canvas, Offset(x + 6, y + 2));
    text.dispose();
  }

  @override
  bool shouldRepaint(_GlobePainter old) => true;
}
