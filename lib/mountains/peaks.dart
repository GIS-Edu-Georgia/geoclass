import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart' show rootBundle;
import 'package:latlong2/latlong.dart';

import '../l10n.dart';

/// A summit from assets/features/ge_peaks.json, or one the server sent with a result.
class Peak {
  final String id, ka, en;
  final LatLng at;
  final int? metres;

  /// 1: known to most, 2: less known, 3: all the others.
  final int level;
  final List<String> regions;
  const Peak(this.id, this.ka, this.en, this.at, {this.metres, this.level = 3, this.regions = const []});

  /// As the server writes it: `{id, ka, en, at: [lon, lat]}`.
  factory Peak.of(Map<String, dynamic> j) =>
      Peak(j['id'] as String? ?? '', j['ka'] as String, j['en'] as String, pointOf(j['at'] as List));

  String name(String lang) => lang == 'ka' ? ka : en;
}

/// What the server found in one mark of the game from memory, in words.
String markNote(S s, String lang, Map<String, dynamic> mark) {
  final named = mark['named'] == true, place = (mark['place'] as num? ?? 0).toDouble();
  final points = ((named ? 50 : 0) + 50 * place).round();
  final km = ((mark['m'] as num? ?? 0) / 1000).toStringAsFixed(1);
  if (named) return s.f('mountains_away', [km, points]);
  if (mark['peak'] case final Map<dynamic, dynamic> p when place > 0) {
    return s.f('mountains_only_place', [Peak.of(p.cast<String, dynamic>()).name(lang), km, points]);
  }
  return s[mark['why'] == 'repeat' ? 'mountains_repeat' : 'mountains_unknown'];
}

/// `[lon, lat]`, as in GeoJSON.
LatLng pointOf(List<dynamic> at) => LatLng((at[1] as num).toDouble(), (at[0] as num).toDouble());

List<Peak> parsePeaks(String json) => [
  for (final p in ((jsonDecode(json) as Map<String, dynamic>)['features'] as List).cast<Map<String, dynamic>>())
    Peak(
      p['id'] as String,
      (p['name'] as Map)['ka'] as String,
      ((p['name'] as Map)['en'] ?? (p['name'] as Map)['ka']) as String,
      pointOf(p['at'] as List),
      metres: (p['elevationM'] as num?)?.round(),
      level: (p['level'] as num).toInt(),
      regions: (p['regions'] as List).cast<String>(),
    ),
];

Future<List<Peak>>? _loading;
Future<List<Peak>> loadPeaks() =>
    _loading ??= rootBundle.loadString('assets/features/ge_peaks.json', cache: false).then(parsePeaks);

/// The summits a session is made from: of one region or all, up to a level.
List<Peak> peaksIn(List<Peak> all, String? region, int level) => [
  for (final p in all)
    if (p.level <= level && (region == null || p.regions.contains(region))) p,
];

/// How many different names there are. Two summits of one name can't both be in a matching game.
int namesIn(List<Peak> peaks) => peaks.map((p) => p.ka).toSet().length;

/// [count] summits by chance, no two of one name, and as far as the choice allows not side by side: their numbers
/// would cover each other on the map.
List<Peak> pickPeaks(List<Peak> pool, int count, Random random) {
  const distance = Distance();
  final left = [...pool]..shuffle(random);
  final picked = <Peak>[];
  for (final apart in const [15000, 5000, 0]) {
    for (final p in [...left]) {
      if (picked.length >= count) return picked;
      if (picked.any((q) => q.ka == p.ka || distance.as(LengthUnit.Meter, q.at, p.at) < apart)) continue;
      picked.add(p);
      left.remove(p);
    }
  }
  return picked;
}
