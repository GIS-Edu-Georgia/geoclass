import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../l10n.dart';

// WGS 84: the equator's radius in km, the flattening and the rotation in radians a second.
const _a = 6378.137, _f = 1 / 298.257223563, _omega = 7.292115e-5;

/// The speed of the ground around the Earth's axis at a latitude, km/h. The same in worker/src/games/spin.ts.
double kmhAt(double lat) {
  final f = lat * pi / 180;
  const e2 = _f * (2 - _f);
  return _omega * 3600 * _a * cos(f) / sqrt(1 - e2 * pow(sin(f), 2));
}

/// The latitude, north or south of the equator, where the ground moves at this speed.
double latitudeOf(double kmh) {
  var near = 0.0, far = 90.0;
  for (var i = 0; i < 40; i++) {
    final mid = (near + far) / 2;
    kmhAt(mid) > kmh ? near = mid : far = mid;
  }
  return (near + far) / 2;
}

/// The fastest that can be answered.
const spinFastest = 1700;

/// An answer with this many points or more counts as right in the summaries.
const spinGood = 50;

enum SpinKind { speed, find, order }

class SpinPlace {
  final String id, ka, en;
  final double lat, lon;
  const SpinPlace(this.id, this.ka, this.en, this.lat, this.lon);

  LatLng get at => LatLng(lat, lon);
  double get kmh => kmhAt(lat);
  String name(String lang) => lang == 'ka' ? ka : en;
}

typedef SpinPlaces = Map<String, SpinPlace>;

/// assets/spin/places.json, made by tool/spin/build_places.py.
SpinPlaces parseSpinPlaces(String json) => {
  for (final p in (jsonDecode(json) as List).cast<Map<String, dynamic>>())
    p['id'] as String: SpinPlace(
      p['id'] as String,
      p['ka'] as String,
      p['en'] as String,
      (p['lat'] as num).toDouble(),
      (p['lon'] as num).toDouble(),
    ),
};

Future<SpinPlaces> loadSpinPlaces() async =>
    parseSpinPlaces(await rootBundle.loadString('assets/spin/places.json', cache: false));

String latitudeText(S s, double lat) {
  final v = lat.abs().toStringAsFixed(1);
  return v == '0.0' ? s['spin_equator'] : s.f(lat > 0 ? 'spin_north' : 'spin_south', [v]);
}

class SpinTask {
  final SpinKind kind;

  /// The place asked about, or the four to put in order.
  final List<String> places;

  /// The speed to find.
  final int kmh;
  const SpinTask(this.kind, {this.places = const [], this.kmh = 0});

  /// Throws on anything this version of the app does not know.
  static List<SpinTask> listOf(Object? raw) {
    final out = [
      for (final t in (raw as List).cast<Map<String, dynamic>>())
        switch (SpinKind.values.byName(t['kind'] as String)) {
          SpinKind.speed => SpinTask(SpinKind.speed, places: [t['place'] as String]),
          SpinKind.find => SpinTask(SpinKind.find, kmh: (t['kmh'] as num).toInt()),
          SpinKind.order => SpinTask(SpinKind.order, places: [...(t['places'] as List).cast<String>()]),
        },
    ];
    if (out.isEmpty) throw const FormatException();
    return out;
  }

  String text(S s, SpinPlaces all) => switch (kind) {
    SpinKind.speed => s.f('spin_ask_speed', [all[places.single]?.name(s.lang) ?? places.single]),
    SpinKind.find => s.f('spin_ask_find', [kmh]),
    SpinKind.order => s['spin_ask_order'],
  };

  /// The right answer, for the teacher.
  String answer(S s, SpinPlaces all) => switch (kind) {
    SpinKind.speed => s.f('spin_kmh', [all[places.single]?.kmh.round() ?? '?']),
    SpinKind.find => '${latitudeText(s, latitudeOf(kmh.toDouble()))}, ${latitudeText(s, -latitudeOf(kmh.toDouble()))}',
    SpinKind.order => fastestFirst(all).map((p) => '${p.name(s.lang)} ${p.kmh.round()}').join(', '),
  };

  List<SpinPlace> fastestFirst(SpinPlaces all) =>
      [for (final id in places) ?all[id]]..sort((a, b) => b.kmh.compareTo(a.kmh));
}
