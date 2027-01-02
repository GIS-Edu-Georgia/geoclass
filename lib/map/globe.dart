import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:latlong2/latlong.dart' show LatLng;

/// The geometry of the globe (lib/map/globe_view.dart), kept apart so it can be tested. The globe is seen from far
/// away, north up, with [centre] in the middle of the screen; map tiles are bent over it in small triangles.

/// The latitude where the square web map ends.
const mercatorEnd = 85.0511287798066;

const _rad = pi / 180;

class GlobeCamera {
  final LatLng centre;

  /// Of the globe on the screen, in pixels.
  final double radius;
  final Size size;
  GlobeCamera(this.centre, this.radius, this.size);

  late final double _sinLat = sin(centre.latitude * _rad), _cosLat = cos(centre.latitude * _rad);
  Offset get middle => size.center(Offset.zero);

  /// Where a place is on the screen, and how far towards the viewer: 1 in the middle, 0 at the edge, under 0 behind.
  ({Offset at, double facing}) project(double lat, double lon) {
    final f = lat * _rad, l = (lon - centre.longitude) * _rad;
    final cf = cos(f), sf = sin(f), cl = cos(l);
    return (
      at: middle + Offset(cf * sin(l), -(_cosLat * sf - _sinLat * cf * cl)) * radius,
      facing: _sinLat * sf + _cosLat * cf * cl,
    );
  }

  /// The place under a point of the screen; null beside the globe.
  LatLng? unproject(Offset at) {
    final p = (at - middle) / radius;
    final x = p.dx, y = -p.dy, r2 = x * x + y * y;
    if (r2 > 1) return null;
    final z = sqrt(1 - r2);
    final up = y * _cosLat + z * _sinLat, near = z * _cosLat - y * _sinLat;
    return LatLng(asin(up.clamp(-1, 1)) / _rad, turned(centre.longitude + atan2(x, near) / _rad));
  }

  /// The zoom of a flat web map that is as detailed as the globe is here.
  double zoomAt(double lat) => log(2 * pi * radius * max(cos(lat * _rad), 0.02) / 256) / ln2;
  double get zoom => zoomAt(centre.latitude);

  /// The radius at which the globe is as detailed as a flat web map at [zoom].
  static double radiusFor(double zoom, double lat) => 256 * pow(2, zoom) / (2 * pi * cos(lat * _rad));

  /// Moved by [by] pixels, as if the globe was turned by a finger.
  GlobeCamera turn(Offset by) {
    final lat = centre.latitude + by.dy / radius / _rad;
    final lon = centre.longitude - by.dx / radius / max(_cosLat, 0.2) / _rad;
    return GlobeCamera(LatLng(lat.clamp(-89.0, 89.0), turned(lon)), radius, size);
  }

  /// Nearer or further, with the place under [at] staying there.
  GlobeCamera zoomTo(double radius, Offset at) {
    final held = unproject(at);
    var to = GlobeCamera(centre, radius, size);
    if (held == null) return to;
    // A turn is exact only near the middle, so what is left over is turned again.
    for (var i = 0; i < 3; i++) {
      to = to.turn(at - to.project(held.latitude, held.longitude).at);
    }
    return to;
  }
}

/// A longitude brought into -180 to 180.
double turned(double lon) => (lon + 540) % 360 - 180;

typedef TileKey = ({int z, int x, int y});

double _tileLat(num y, int z) {
  final n = pi - 2 * pi * y / (1 << z);
  return atan((exp(n) - exp(-n)) / 2) / _rad;
}

double _tileLon(num x, int z) => x / (1 << z) * 360 - 180;

/// The tiles that cover what is seen. Towards the poles, where the flat map is stretched, coarser ones will do.
List<TileKey> tilesFor(GlobeCamera c, {int maxZoom = 19, int minZoom = 2}) {
  final out = <TileKey>[];
  final screen = Offset.zero & c.size;
  void visit(int z, int x, int y) {
    final north = _tileLat(y, z), south = _tileLat(y + 1, z), west = _tileLon(x, z), east = _tileLon(x + 1, z);
    final lat = (north + south) / 2, lon = (west + east) / 2;
    // The side nearest to the equator is the widest.
    final wide = min(north.abs(), south.abs()), half = (east - west) / 2 * _rad;
    final reach = min(pi, half * (north * south < 0 ? 1 : cos(wide * _rad)) + (north - south) / 2 * _rad);
    final mid = c.project(lat, lon);
    if (acos(mid.facing.clamp(-1.0, 1.0)) > pi / 2 + reach) return;
    if (z > 2 && !screen.inflate(reach * c.radius).contains(mid.at)) return;
    if (z < minZoom || (z < maxZoom && c.zoomAt(wide) > z + 0.5)) {
      for (final (dx, dy) in const [(0, 0), (1, 0), (0, 1), (1, 1)]) {
        visit(z + 1, x * 2 + dx, y * 2 + dy);
      }
    } else {
      out.add((z: z, x: x, y: y));
    }
  }

  visit(0, 0, 0);
  return out;
}

/// A tile bent over the globe: its triangles on the screen and the points of its picture they show, which runs from
/// 0 to 1. Null when all of it is behind.
({Float32List at, Float32List picture, Uint16List order})? bend(GlobeCamera c, TileKey t) {
  // Every three degrees at least, so that the edge of the globe is round.
  final n = max(4, (360 / (1 << t.z) / 3).ceil());
  final at = Float32List((n + 1) * (n + 1) * 2), picture = Float32List((n + 1) * (n + 1) * 2);
  final seen = List<bool>.filled((n + 1) * (n + 1), false);
  var i = 0;
  for (var r = 0; r <= n; r++) {
    final lat = _tileLat(t.y + r / n, t.z);
    for (var k = 0; k <= n; k++, i++) {
      final p = c.project(lat, _tileLon(t.x + k / n, t.z));
      seen[i] = p.facing >= 0;
      // What has just gone behind is kept at the edge, so the triangles reach it.
      final from = p.at - c.middle;
      final q = seen[i] || from.distance == 0 ? p.at : c.middle + from * (c.radius / from.distance);
      at[i * 2] = q.dx;
      at[i * 2 + 1] = q.dy;
      picture[i * 2] = k / n;
      picture[i * 2 + 1] = r / n;
    }
  }
  final order = <int>[];
  void add(int a, int b, int d) {
    if (seen[a] || seen[b] || seen[d]) order.addAll([a, b, d]);
  }

  for (var r = 0; r < n; r++) {
    for (var k = 0; k < n; k++) {
      final a = r * (n + 1) + k, b = a + 1, d = a + n + 1;
      add(a, d, b);
      add(b, d, d + 1);
    }
  }
  return order.isEmpty ? null : (at: at, picture: picture, order: Uint16List.fromList(order));
}

/// A line of places as paths on the near side only.
Path linePath(GlobeCamera c, List<LatLng> line) {
  final path = Path();
  var on = false;
  for (final p in line) {
    final q = c.project(p.latitude, p.longitude);
    if (q.facing < 0) {
      on = false;
    } else if (on) {
      path.lineTo(q.at.dx, q.at.dy);
    } else {
      path.moveTo(q.at.dx, q.at.dy);
      on = true;
    }
  }
  return path;
}

/// What the square map leaves out around a pole.
Path polePath(GlobeCamera c, {required bool north}) {
  final points = <Offset>[];
  var any = false;
  for (var lon = -180; lon < 180; lon += 4) {
    final p = c.project(north ? mercatorEnd : -mercatorEnd, lon.toDouble());
    any |= p.facing >= 0;
    final from = p.at - c.middle;
    points.add(p.facing >= 0 || from.distance == 0 ? p.at : c.middle + from * (c.radius / from.distance));
  }
  return any ? (Path()..addPolygon(points, true)) : Path();
}
