import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import 'river_data.dart';

/// Where a drop of water may fall in "Follow the drop": the same file the server scores by
/// (tool/rivers/build_drops.py). A place is left out where the whole way to the sea is not sure.
class DropPlaces {
  final double _west, _north, _step;
  final int _width, _height;
  final List<String> _rivers;
  final Uint16List _codes;
  DropPlaces._(this._west, this._north, this._step, this._width, this._height, this._rivers, this._codes);

  factory DropPlaces.decode(String text) {
    final j = jsonDecode(text) as Map<String, dynamic>, runs = (j['runs'] as List).cast<int>();
    final w = j['width'] as int, h = j['height'] as int, codes = Uint16List(w * h);
    for (var i = 0, at = 0; i < runs.length; i += 2) {
      codes.fillRange(at, at += runs[i + 1], runs[i]);
    }
    double real(String k) => (j[k] as num).toDouble();
    return DropPlaces._(real('west'), real('north'), real('step'), w, h, (j['rivers'] as List).cast<String>(), codes);
  }

  /// The rivers the water of a place goes by, in order: from the first of at least [least] kilometres to the last
  /// before the sea, or to [system]. Null where that is not sure, or is not in the system.
  List<River>? way(RiverData data, double lat, double lon, {required double least, River? system}) {
    final row = ((_north - lat) / _step).floor(), col = ((lon - _west) / _step).floor();
    if (row < 0 || col < 0 || row >= _height || col >= _width) return null;
    final code = _codes[row * _width + col];
    final first = code == 0 ? null : data.byId(_rivers[code - 1]);
    if (first == null) return null;
    final all = data.wayDown(first), from = all.indexWhere((r) => r.km >= least);
    final end = system == null ? all.length - 1 : all.indexOf(system);
    return from < 0 || end < from ? null : all.sublist(from, end + 1);
  }

  /// The place itself if its water's way is sure, else the nearest such within about 2 km: a finger is no finer, and
  /// the drop is then seen to lie on one side of the divide. Null if there is none.
  ({double lat, double lon})? near(RiverData data, double lat, double lon, {required double least, River? system}) {
    if (way(data, lat, lon, least: least, system: system) != null) return (lat: lat, lon: lon);
    final row = ((_north - lat) / _step).floor(), col = ((lon - _west) / _step).floor();
    ({double lat, double lon})? best;
    var nearest = 2000.0;
    for (var r = row - 4; r <= row + 4; r++) {
      for (var c = col - 5; c <= col + 5; c++) {
        final y = _north - (r + 0.5) * _step, x = _west + (c + 0.5) * _step;
        final far = const Distance().distance(LatLng(lat, lon), LatLng(y, x));
        if (far >= nearest || way(data, y, x, least: least, system: system) == null) continue;
        (best, nearest) = ((lat: y, lon: x), far);
      }
    }
    return best;
  }
}

Future<DropPlaces> loadDropPlaces() async =>
    DropPlaces.decode(await rootBundle.loadString('assets/rivers/drops.json', cache: false));

/// The names to choose from: the rivers of the way and [extra] others, in alphabetical order. The others are the
/// nearest to the drop, and where the map has both seas the largest river of the other one.
List<River> offered(RiverData data, List<River> way, Offset drop, int extra, {required double least, River? system}) {
  final inside = system == null ? null : data.system(system);
  final names = {for (final r in way) r.ka};
  double far(River r) => r.line.map((p) => (p - drop).distanceSquared).reduce((a, b) => a < b ? a : b);
  final others = [
    for (final r in data.rivers)
      if (r.km >= least && (inside == null || inside.contains(r.index)) && !way.contains(r)) (r, far(r)),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  final out = <River>[];
  void take(River r) {
    // Two rivers of one name could not be told apart.
    if (out.length < extra && names.add(r.ka)) out.add(r);
  }

  if (system == null) {
    final over = [
      for (final r in data.rivers)
        if (r.sea != way.last.sea && r.to == null) r,
    ]..sort((a, b) => b.km.compareTo(a.km));
    if (over.isNotEmpty) take(over.first);
  }
  for (final (r, _) in others) {
    take(r);
  }
  return [...way, ...out]..sort((a, b) => a.ka.compareTo(b.ka));
}
