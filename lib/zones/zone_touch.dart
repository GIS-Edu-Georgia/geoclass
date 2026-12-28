import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:archive/archive.dart';

import 'zones.dart';

/// Which zones lie at a point of the map (touch.bin beside the pictures, drawn by the scripts in tool/zones). A point is
/// told from 0 to 1 in both directions, from the north-west corner of the picture.
class ZoneTouch {
  /// A finger may miss by no more than this, in widths of the map; the same on the server
  /// (worker/src/games/zone_touch.ts), which judges the touches of a contest in the same way.
  static const maxNear = 0.025;

  final int width, height;

  /// The zones of the map, and one bit for each in this order.
  final List<Zone> _zones;
  final Uint16List _cells;
  ZoneTouch._(this.width, this.height, this._zones, this._cells);

  factory ZoneTouch.parse(Uint8List file, [List<Zone> order = zones]) {
    final head = ByteData.sublistView(file);
    final width = head.getUint16(0, Endian.little), height = head.getUint16(2, Endian.little);
    final raw = Uint8List.fromList(ZLibDecoder().decodeBytes(Uint8List.sublistView(file, 4)));
    final data = ByteData.sublistView(raw);
    return ZoneTouch._(
      width,
      height,
      order,
      Uint16List.fromList([for (var i = 0; i < width * height; i++) data.getUint16(i * 2, Endian.little)]),
    );
  }

  /// The zones right at the point; a wetland can lie in the taiga.
  List<Zone> at(Offset point) {
    final x = (point.dx * width).floor(), y = (point.dy * height).floor();
    if (x < 0 || y < 0 || x >= width || y >= height) return const [];
    final cell = _cells[y * width + x];
    return [
      for (final (bit, zone) in _zones.indexed)
        if (cell >> bit & 1 == 1) zone,
    ];
  }

  /// Whether [zone] lies no farther than [near] from the point, told in widths of the map: a finger is wider than the
  /// coast of Chile.
  bool hits(Zone zone, Offset point, {double near = 0}) {
    final bit = _zones.indexWhere((z) => z.id == zone.id);
    final cx = point.dx * width - 0.5, cy = point.dy * height - 0.5, r = max(0.5, near * width);
    for (var y = max(0, (cy - r).ceil()); y <= min(height - 1, (cy + r).floor()); y++) {
      for (var x = max(0, (cx - r).ceil()); x <= min(width - 1, (cx + r).floor()); x++) {
        if (_cells[y * width + x] >> bit & 1 == 1 && (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r * r) return true;
      }
    }
    return at(point).any((z) => z.id == zone.id);
  }
}
