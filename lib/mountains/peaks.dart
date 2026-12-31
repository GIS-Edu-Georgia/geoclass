import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart' show rootBundle;
import 'package:latlong2/latlong.dart';

import '../l10n.dart';

/// A summit from assets/features/ge_peaks.json or a glacier from ge_glaciers.json, or one the server sent.
class Peak {
  final String id, ka, en;
  final LatLng at;
  final int? metres;

  /// 1: known to most, 2: less known, 3: all the others.
  final int level;
  final List<String> regions;

  /// The year a glacier was mapped; null for a summit. An outline is never shown without it: glaciers shrink.
  final String? year;

  /// A glacier's outline, in one part or more; empty for a summit.
  final List<List<LatLng>> rings;
  final double? km2;
  const Peak(
    this.id,
    this.ka,
    this.en,
    this.at, {
    this.metres,
    this.level = 3,
    this.regions = const [],
    this.year,
    this.rings = const [],
    this.km2,
  });

  bool get glacier => year != null;

  /// As the server writes it: `{id, ka, en, at: [lon, lat]}`, for a glacier with its year and maybe its outline.
  factory Peak.of(Map<String, dynamic> j) => Peak(
    j['id'] as String? ?? '',
    j['ka'] as String,
    j['en'] as String,
    pointOf(j['at'] as List),
    year: j['year'] as String?,
    rings: ringsOf(j['rings'] as List? ?? const []),
  );

  String name(String lang) => lang == 'ka' ? ka : en;
}

/// What the server found in one mark of the game from memory, in words.
String markNote(S s, String lang, Map<String, dynamic> mark) {
  final named = mark['named'] == true, place = (mark['place'] as num? ?? 0).toDouble();
  final points = ((named ? 50 : 0) + 50 * place).round();
  final km = ((mark['m'] as num? ?? 0) / 1000).toStringAsFixed(1);
  final kind = mark['kind'] == 'glacier' ? '_glacier' : '';
  final drawn = switch (mark['drawn']) {
    final num d => '. ${s.f('mountains_drawn', [(d * 100).round()])}',
    _ => '',
  };
  if (named) return s.f('mountains_away$kind', [km, points]) + drawn;
  if (mark['peak'] case final Map<dynamic, dynamic> p when place > 0) {
    return s.f('mountains_only_place$kind', [Peak.of(p.cast<String, dynamic>()).name(lang), km, points]) + drawn;
  }
  return s[mark['why'] == 'repeat' ? 'mountains_repeat' : 'mountains_unknown$kind'];
}

/// `[lon, lat]`, as in GeoJSON.
LatLng pointOf(List<dynamic> at) => LatLng((at[1] as num).toDouble(), (at[0] as num).toDouble());

List<List<LatLng>> ringsOf(List<dynamic> rings) => [
  for (final ring in rings) [for (final at in ring as List) pointOf(at as List)],
];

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

/// The outlines and the names are two files, since they are from two sources under two licences.
List<Peak> parseGlaciers(String outlines, String names) {
  final called = (jsonDecode(names) as Map<String, dynamic>)['names'] as Map<String, dynamic>;
  return [
    for (final g in ((jsonDecode(outlines) as Map<String, dynamic>)['features'] as List).cast<Map<String, dynamic>>())
      if (called[g['id']] case final Map<String, dynamic> name)
        Peak(
          g['id'] as String,
          name['ka'] as String,
          (name['en'] ?? name['ka']) as String,
          pointOf(g['at'] as List),
          level: (g['level'] as num).toInt(),
          regions: (g['regions'] as List).cast<String>(),
          year: g['observed'] as String,
          rings: ringsOf(g['rings'] as List),
          km2: (g['areaKm2'] as num).toDouble(),
        ),
  ];
}

Future<List<Peak>>? _loadingGlaciers;
Future<List<Peak>> loadGlaciers() => _loadingGlaciers ??= () async {
  final (outlines, names) = await (
    rootBundle.loadString('assets/features/ge_glaciers.json', cache: false),
    rootBundle.loadString('assets/features/ge_glacier_names.json', cache: false),
  ).wait;
  return parseGlaciers(outlines, names);
}();

/// The outlines by glacier, for a result from memory, where the server names only the glacier. Without them the marks
/// are still there.
Future<Map<String, Peak>> glaciersById() async {
  try {
    return {for (final g in await loadGlaciers()) g.id: g};
  } on Object {
    return const {};
  }
}

/// The summits a session is made from: of one region or all, up to a level.
List<Peak> peaksIn(List<Peak> all, String? region, int level) => [
  for (final p in all)
    if (p.level <= level && (region == null || p.regions.contains(region))) p,
];

/// How many different names there are. Two summits of one name can't both be in a matching game.
int namesIn(List<Peak> peaks) => peaks.map((p) => p.ka).toSet().length;

/// [count] summits by chance, no two of one name, and as far as the choice allows not side by side: their numbers
/// would cover each other on the map. The same holds against those already [chosen].
List<Peak> pickPeaks(List<Peak> pool, int count, Random random, {List<Peak> chosen = const []}) {
  const distance = Distance();
  final left = [...pool]..shuffle(random);
  final picked = <Peak>[];
  for (final apart in const [15000, 5000, 0]) {
    for (final p in [...left]) {
      if (picked.length >= count) return picked;
      if ([...chosen, ...picked].any((q) => q.ka == p.ka || distance.as(LengthUnit.Meter, q.at, p.at) < apart)) {
        continue;
      }
      picked.add(p);
      left.remove(p);
    }
  }
  return picked;
}

/// Of summits and glaciers together: half and half, as far as there are enough glaciers.
List<Peak> pickBoth(List<Peak> pool, int count, Random random) {
  final ice = pickPeaks(
    [
      for (final p in pool)
        if (p.glacier) p,
    ],
    count ~/ 2,
    random,
  );
  final summits = [
    for (final p in pool)
      if (!p.glacier) p,
  ];
  return [...ice, ...pickPeaks(summits, count - ice.length, random, chosen: ice)];
}
