import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'duel.dart';

const _sea = Color(0xFF3C99A6);
const _landColor = Color(0xFFD5D8DA);
const _around = Color(0xFFBCC3C6);
const _line = Color(0xFF6E777C);
const duelLit = Color(0xFFD6249F);

/// The map of the duel: no labels, one place lit. The same colours in both themes, for a projector.
///
/// Half a million points are too many to draw sixty times a second on an old classroom computer. So the map is
/// drawn once into pictures, a rough one of all of it and sharp ones of the [sharp] views, and moving the map only
/// moves the pictures.
class DuelMapView extends StatefulWidget {
  final DuelMap map;
  final DuelView view;
  final DuelShape? lit;

  /// The views to have ready: where the map stands and where it goes next.
  final List<DuelView> sharp;
  const DuelMapView({super.key, required this.map, required this.view, this.lit, this.sharp = const []});
  @override
  State<DuelMapView> createState() => _DuelMapViewState();
}

/// A part of the map as a picture; [area] in map degrees.
typedef _Picture = ({Rect area, ui.Image image});

class _DuelMapViewState extends State<DuelMapView> {
  _Picture? _whole;
  final _views = <(Offset, double), _Picture>{};
  Size _size = Size.zero;
  double _ratio = 1;

  @override
  void didUpdateWidget(DuelMapView old) {
    super.didUpdateWidget(old);
    if (old.map != widget.map) _clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  void _clear() {
    _whole?.image.dispose();
    _whole = null;
    for (final p in _views.values) {
      p.image.dispose();
    }
    _views.clear();
  }

  _Picture _draw(Rect area, int width) {
    final height = (width * area.height / area.width).round();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    _paintMap(canvas, Size(width.toDouble(), height.toDouble()), widget.map, area, 1);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(width, height);
    picture.dispose();
    return (area: area, image: image);
  }

  void _prepare(Size size, double ratio) {
    if (size.isEmpty) return;
    if (size != _size || ratio != _ratio) {
      _clear();
      _size = size;
      _ratio = ratio;
    }
    _whole ??= _draw(
      widget.map.georgia
          ? Rect.fromCenter(center: widget.map.whole.center, width: 24, height: 18)
          : const Rect.fromLTRB(-180, -170, 180, 170),
      3072,
    );
    final wanted = {for (final v in widget.sharp) (v.center, v.width): v};
    _views.removeWhere((key, p) {
      if (wanted.containsKey(key)) return false;
      p.image.dispose();
      return true;
    });
    for (final MapEntry(:key, value: v) in wanted.entries) {
      _views[key] ??= _draw(
        Rect.fromCenter(center: v.center, width: v.width, height: v.width * size.height / size.width),
        (size.width * min(ratio, 2)).round(),
      );
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _prepare(box.biggest, MediaQuery.devicePixelRatioOf(context));
      return ClipRect(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _DuelPainter(widget.view, widget.lit, [?_whole, ..._views.values]),
            size: Size.infinite,
          ),
        ),
      );
    },
  );
}

/// The map without the lit place, [area] of it over the whole of [size].
void _paintMap(Canvas canvas, Size size, DuelMap map, Rect area, double lineWidth) {
  canvas.drawRect(Offset.zero & size, Paint()..color = _sea);
  final scale = size.width / area.width;
  final fill = Paint();
  final line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..color = _line
    ..strokeWidth = lineWidth / scale;
  // The world goes round: beyond 180 degrees it starts again.
  for (final turn in const [-360.0, 0.0, 360.0]) {
    final seen = area.shift(Offset(-turn, 0));
    canvas.save();
    canvas.scale(scale);
    canvas.translate(turn - area.left, -area.top);
    fill.color = map.georgia ? _around : _landColor;
    for (final s in map.land) {
      if (s.bounds.overlaps(seen)) canvas.drawPath(s.pathFor(scale), fill);
    }
    fill.color = _landColor;
    for (final s in map.shapes) {
      if (!s.bounds.overlaps(seen)) continue;
      canvas.drawPath(s.pathFor(scale), fill);
      canvas.drawPath(s.pathFor(scale), line);
    }
    canvas.restore();
  }
}

/// Equal but for the rounding of the last digits.
bool _same(Rect a, Rect b) =>
    (a.center - b.center).distance < b.width / 1e6 && (a.width - b.width).abs() < b.width / 1e6;

class _DuelPainter extends CustomPainter {
  final DuelView view;
  final DuelShape? lit;
  final List<_Picture> pictures;
  _DuelPainter(this.view, this.lit, this.pictures);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = _sea);
    final scale = size.width / view.width;
    final window = Rect.fromCenter(center: view.center, width: view.width, height: size.height / scale);
    Rect onScreen(Rect r) => Rect.fromLTRB(
      (r.left - window.left) * scale,
      (r.top - window.top) * scale,
      (r.right - window.left) * scale,
      (r.bottom - window.top) * scale,
    );
    final smooth = Paint()..filterQuality = FilterQuality.low;
    // Standing still, the picture of this very view is all there is to draw; the next place's must not show yet.
    final here = pictures.where((p) => _same(p.area, window));
    for (final (:area, :image) in here.isEmpty ? pictures : here) {
      final all = Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
      for (final turn in const [-360.0, 0.0, 360.0]) {
        final at = area.shift(Offset(turn, 0));
        if (at.overlaps(window)) canvas.drawImageRect(image, all, onScreen(at), smooth);
      }
    }
    final lit = this.lit;
    if (lit == null) return;
    for (final turn in const [-360.0, 0.0, 360.0]) {
      if (!lit.bounds.shift(Offset(turn, 0)).overlaps(window)) continue;
      canvas.save();
      canvas.scale(scale);
      canvas.translate(turn - window.left, -window.top);
      canvas.drawPath(lit.pathFor(scale), Paint()..color = duelLit);
      canvas.drawPath(
        lit.pathFor(scale),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFF7A0F59)
          ..strokeWidth = 2 / scale,
      );
      // A country of a few pixels would go unseen.
      if (lit.focus.longestSide * scale < 26) {
        canvas.drawCircle(
          lit.focus.center,
          24 / scale,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = duelLit
            ..strokeWidth = 4 / scale,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_DuelPainter old) =>
      old.lit != lit ||
      old.view.center != view.center ||
      old.view.width != view.width ||
      old.pictures.length != pictures.length ||
      Iterable.generate(pictures.length).any((i) => old.pictures[i] != pictures[i]);
}
