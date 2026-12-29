import 'dart:math';
import 'dart:ui';

/// Where the names of Name carousel are written: each as near to the middle of its place as it can be without lying on
/// another name or a point. On a phone that can be beside the map; then a line leads from the name to its place.
///
/// All in the map's units. [sizes] are the names' sizes and [ticks] the room of a check mark before each, [middles] the
/// middles of their places, [points] what can be touched and [reach] how far a point is covered. [em] is the size of a
/// letter, [stage] what is seen of the scene, and [blocked] what lies over it.
List<Offset> layNames({
  required List<Offset> middles,
  required List<Size> sizes,
  required List<double> ticks,
  required List<int> order,
  required List<Offset> points,
  required double reach,
  required double em,
  required Rect stage,
  List<Rect> blocked = const [],
}) {
  Rect box(int i, Offset at) => nameBox(at, sizes[i], ticks[i]);

  double cost(int i, Offset at, List<Offset?> all, double limit) {
    final label = box(i, at);
    var sum = _far(at - middles[i], em);
    if (label.left < stage.left || label.top < stage.top || label.right > stage.right || label.bottom > stage.bottom) {
      sum += 30;
    }
    for (final b in blocked) {
      if (label.overlaps(b)) sum += 10;
    }
    final line = nameLine(label, middles[i], em);
    if (line != null) sum += 1;
    for (var j = 0; j < all.length && sum < limit; j++) {
      if (j == i) continue;
      // Over the middle of another place a name seems to be that place's.
      if (line != null && label.contains(middles[j])) sum += 1;
      final other = all[j];
      if (other == null) continue;
      final its = box(j, other);
      if (label.overlaps(its)) {
        final over = label.intersect(its);
        sum += 20 + over.width * over.height / (em * em);
      }
      final itsLine = nameLine(its, middles[j], em);
      if (line != null && _meets(line, its)) sum += 6;
      if (itsLine != null && _meets(itsLine, label)) sum += 6;
      if (line != null && itsLine != null && _cross(line, itsLine)) sum += 4;
    }
    for (final p in points) {
      if (sum >= limit) break;
      final near = Offset(p.dx.clamp(label.left, label.right), p.dy.clamp(label.top, label.bottom));
      sum += max(0, 1 - (near - p).distance / reach) * 4;
    }
    return sum;
  }

  final all = List<Offset?>.filled(middles.length, null);
  // One after the other, then each again now that the others stand, until none finds a better spot.
  for (var round = 0; round < 6; round++) {
    var moved = false;
    for (final i in order) {
      var best = all[i] ?? middles[i];
      var least = cost(i, best, all, double.infinity);
      for (final (step, far) in _steps) {
        // The steps go outwards: none of the rest can be better.
        if (far >= least) break;
        final at = middles[i] + step * em;
        final c = cost(i, at, all, least);
        if (c < least - 1e-6) (best, least) = (at, c);
      }
      if (best != all[i]) {
        all[i] = best;
        moved = true;
      }
    }
    if (!moved) break;
  }
  return [for (final at in all) at!];
}

/// What a name in the middle of [at] covers, with its check mark.
Rect nameBox(Offset at, Size label, double tick) => Rect.fromLTRB(
  at.dx - label.width / 2 - tick,
  at.dy - label.height / 2,
  at.dx + label.width / 2,
  at.dy + label.height / 2,
);

/// The line from a name to the middle of its place, or null while the name lies on or right beside it.
(Offset, Offset)? nameLine(Rect label, Offset middle, double em) {
  final from = Offset(middle.dx.clamp(label.left, label.right), middle.dy.clamp(label.top, label.bottom));
  return (from - middle).distance > em * 0.6 ? (from, middle) : null;
}

double _far(Offset by, double em) => by.distance / em * 0.25;

/// Close by in small steps, further out in larger ones; the nearest first.
final List<(Offset, double)> _steps = [
  for (var y = -6; y <= 6; y++)
    for (var x = -6; x <= 6; x++) Offset(x * 0.4, y * 0.35),
  for (var y = -14; y <= 14; y++)
    for (var x = -14; x <= 14; x++)
      if (x.abs() > 2 || y.abs() > 2) Offset(x.toDouble(), y.toDouble()),
].map((o) => (o, _far(o, 1))).toList()..sort((a, b) => a.$2.compareTo(b.$2));

double _side(Offset a, Offset b, Offset p) => (b.dx - a.dx) * (p.dy - a.dy) - (b.dy - a.dy) * (p.dx - a.dx);

bool _cross((Offset, Offset) a, (Offset, Offset) b) =>
    _side(a.$1, a.$2, b.$1) * _side(a.$1, a.$2, b.$2) < 0 && _side(b.$1, b.$2, a.$1) * _side(b.$1, b.$2, a.$2) < 0;

bool _meets((Offset, Offset) line, Rect r) =>
    r.contains(line.$1) ||
    r.contains(line.$2) ||
    _cross(line, (r.topLeft, r.bottomRight)) ||
    _cross(line, (r.topRight, r.bottomLeft));
