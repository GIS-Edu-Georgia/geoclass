import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:archive/archive.dart';
import 'package:latlong2/latlong.dart';

import '../coords.dart';
import '../terrain/elevation.dart';

/// The map of the river-system game: rivers, their links, basins and heights, all in one 500 m grid. Made by
/// tool/rivers/build_map.py from the checked catalogue; tool/rivers/REPORT.md says how sure it is.

enum Sea { black, caspian }

/// How sure an end of a river is: two sources agree, one source only, or the river goes on across the border.
enum EndKind { sure, single, border }

class River {
  final int index;
  final String id, ka, en;

  /// Index of the river it flows into; null when it reaches the sea itself or leaves the country.
  final int? to;
  final Sea sea;
  final int level;
  final double km;
  final EndKind source, mouth;

  /// From source to mouth, in cells of the whole grid: x east, y south.
  final List<Offset> line;

  const River(
    this.index,
    this.id,
    this.ka,
    this.en,
    this.to,
    this.sea,
    this.level,
    this.km,
    this.source,
    this.mouth,
    this.line,
  );

  String name(String lang) => lang == 'ka' ? ka : en;
}

/// Part of the grid to look at. [origin]: the cell of the whole grid at its top left corner.
class RiverWindow {
  final ElevationGrid grid;
  final Offset origin;
  const RiverWindow(this.grid, this.origin);

  Rect get cells => origin & Size(grid.width.toDouble(), grid.height.toDouble());
}

typedef RiverFiles = ({String area, List<int> dem, List<int> rivers, List<int> basins});

class RiverData {
  static const _black = 1, _caspian = 2, _first = 3, _sea = 65535;

  final ElevationGrid grid;
  final List<River> rivers;

  /// The line between the Black Sea's and the Caspian's side.
  final List<List<Offset>> divide;
  final String attribution;
  final Uint16List _basins;
  final List<List<int>> _tributaries;

  RiverData._(this.grid, this.rivers, this.divide, this.attribution, this._basins)
    : _tributaries = List.generate(rivers.length, (_) => []) {
    for (final r in rivers) {
      if (r.to != null) _tributaries[r.to!].add(r.index);
    }
  }

  /// Reads the four files. Throws [FormatException] when they do not fit each other.
  factory RiverData.decode(RiverFiles f) {
    Uint8List open(List<int> gz) => Uint8List.fromList(const GZipDecoder().decodeBytes(gz));
    final grid = ElevationGrid.fromBytes(AreaMeta.fromJson(jsonDecode(f.area) as Map<String, dynamic>), open(f.dem));
    final raw = open(f.basins);
    if (raw.length != grid.width * grid.height * 2) throw const FormatException('basins do not fit the grid');
    final bytes = ByteData.sublistView(raw);
    final basins = Uint16List(grid.width * grid.height);
    for (var i = 0; i < basins.length; i++) {
      basins[i] = bytes.getUint16(i * 2, Endian.little);
    }
    final j = jsonDecode(utf8.decode(open(f.rivers))) as Map<String, dynamic>;
    final list = j['rivers'] as List;
    final rivers = <River>[
      for (final (i, r as Map<String, dynamic>) in list.indexed)
        River(
          i,
          r['id'] as String,
          r['ka'] as String,
          r['en'] as String,
          _index(r['to'], list.length),
          r['sea'] == 'black_sea' ? Sea.black : Sea.caspian,
          r['level'] as int,
          (r['km'] as num).toDouble(),
          _end(r['source']),
          _end(r['mouth']),
          _line(r['line']),
        ),
    ];
    return RiverData._(
      grid,
      rivers,
      [for (final l in j['divide'] as List) _line(l)],
      j['attribution'] as String,
      basins,
    );
  }

  static int? _index(Object? v, int n) {
    if (v == null) return null;
    if (v is! int || v < 0 || v >= n) throw FormatException('bad receiver: $v');
    return v;
  }

  static EndKind _end(Object? v) => switch (v) {
    'confirmed' => EndKind.sure,
    'border' || 'abroad' => EndKind.border,
    _ => EndKind.single,
  };

  static List<Offset> _line(Object? v) => [
    for (final p in v as List) Offset(((p as List)[0] as num).toDouble(), (p[1] as num).toDouble()),
  ];

  /// The river, the one it flows into, and so on to the last before the sea.
  List<River> wayDown(River r) {
    final out = [r];
    while (out.last.to != null && out.length <= rivers.length) {
      out.add(rivers[out.last.to!]);
    }
    return out;
  }

  /// The river and everything that flows into it, by index.
  Set<int> system(River r) {
    final out = <int>{r.index};
    final todo = [r.index];
    while (todo.isNotEmpty) {
      for (final t in _tributaries[todo.removeLast()]) {
        if (out.add(t)) todo.add(t);
      }
    }
    return out;
  }

  late final _byId = {for (final r in rivers) r.id: r};
  River? byId(String id) => _byId[id];

  List<River> tributaries(River r) => [for (final i in _tributaries[r.index]) rivers[i]];

  bool isSea(int row, int col) => _basins[row * grid.width + col] == _sea;

  /// 1 where water runs to [r], for each cell of the whole grid.
  Uint8List basinMask(River r) {
    final inside = Uint8List(65536);
    for (final i in system(r)) {
      inside[_first + i] = 1;
    }
    final out = Uint8List(_basins.length);
    for (var i = 0; i < out.length; i++) {
      out[i] = inside[_basins[i]];
    }
    return out;
  }

  Offset toCells(double lon, double lat) {
    final u = toUtm(lat, lon, zone: grid.meta.zone);
    return Offset((u.easting - grid.meta.bounds[0]) / grid.cell, (grid.meta.bounds[3] - u.northing) / grid.cell);
  }

  LatLng toMap(Offset cells) =>
      fromUtm(grid.meta.zone, grid.meta.bounds[0] + cells.dx * grid.cell, grid.meta.bounds[3] - cells.dy * grid.cell);

  /// The sea the water at a place ends in, or null in the sea itself, off the grid or where it is not known.
  Sea? seaAt(double lon, double lat) {
    final p = toCells(lon, lat);
    final r = p.dy.floor(), c = p.dx.floor();
    if (r < 0 || c < 0 || r >= grid.height || c >= grid.width) return null;
    return switch (_basins[r * grid.width + c]) {
      _black => Sea.black,
      _caspian => Sea.caspian,
      final v when v >= _first && v < _first + rivers.length => rivers[v - _first].sea,
      _ => null,
    };
  }

  /// The whole country, or the part of the grid around one river's basin.
  RiverWindow window(River? system) {
    if (system == null) return RiverWindow(grid, Offset.zero);
    final mask = basinMask(system), w = grid.width, h = grid.height;
    var r0 = h, r1 = 0, c0 = w, c1 = 0;
    void grow(int r, int c) {
      r0 = min(r0, r);
      r1 = max(r1, r);
      c0 = min(c0, c);
      c1 = max(c1, c);
    }

    for (var i = 0; i < mask.length; i++) {
      if (mask[i] == 1) grow(i ~/ w, i % w);
    }
    for (final p in system.line) {
      grow(p.dy.floor(), p.dx.floor());
    }
    final margin = max(12, (max(r1 - r0, c1 - c0) * 0.06).round());
    r0 = max(0, r0 - margin);
    c0 = max(0, c0 - margin);
    r1 = min(h - 1, r1 + margin);
    c1 = min(w - 1, c1 + margin);
    final bytes = <int>[];
    var lo = double.infinity, hi = double.negativeInfinity;
    for (var r = r0; r <= r1; r++) {
      for (var c = c0; c <= c1; c++) {
        final v = grid.cellHeight(r, c);
        final step = v == null ? grid.meta.nodata : (v / grid.meta.scale).round();
        bytes
          ..add(step & 255)
          ..add(step >> 8);
        if (v != null) {
          lo = min(lo, v);
          hi = max(hi, v);
        }
      }
    }
    final o = Offset(c0.toDouble(), r0.toDouble());
    return RiverWindow(gridOf(grid.meta, c1 - c0 + 1, r1 - r0 + 1, bytes, lo, hi, origin: o), o);
  }
}

/// A grid of its own with the cell size, scale and sources of [m].
ElevationGrid gridOf(
  AreaMeta m,
  int width,
  int height,
  List<int> bytes,
  double lo,
  double hi, {
  Offset origin = Offset.zero,
}) {
  final left = m.bounds[0] + origin.dx * m.cell, top = m.bounds[3] - origin.dy * m.cell;
  return ElevationGrid.fromBytes(
    AreaMeta(
      id: m.id,
      version: m.version,
      ka: m.ka,
      en: m.en,
      bbox: m.bbox,
      zone: m.zone,
      bounds: [left, top - height * m.cell, left + width * m.cell, top],
      cell: m.cell,
      width: width,
      height: height,
      scale: m.scale,
      nodata: m.nodata,
      sha256: m.sha256,
      min: lo,
      max: hi,
      attribution: m.attribution,
      source: m.source,
      surface: m.surface,
      credit: m.credit,
    ),
    Uint8List.fromList(bytes),
  );
}
