import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart' show rootBundle;
import 'package:latlong2/latlong.dart';

import '../l10n.dart';

/// What a place can be; the session's settings say "peaks", "glaciers" and "ranges".
enum PlaceKind {
  peak,
  glacier,
  range;

  String get many => '${name}s';
}

/// The kinds of a session from memory; one made before there were others says nothing.
List<PlaceKind> kindsOf(Object? what) => what == null
    ? const [PlaceKind.peak]
    : [
        for (final w in what as List)
          PlaceKind.values.firstWhere((k) => k.many == w, orElse: () => throw const FormatException()),
      ];

/// The kind of a mark, as the phone or the server wrote it; a mountain says nothing.
PlaceKind kindOf(Object? kind) => PlaceKind.values.firstWhere((k) => k.name == kind, orElse: () => PlaceKind.peak);

/// "mountains, glaciers or ranges"
String kindsText(S s, List<PlaceKind> kinds) {
  final words = [for (final k in kinds) s['mountains_noun_${k.many}']];
  return words.length == 1
      ? words.single
      : '${words.sublist(0, words.length - 1).join(', ')} ${s['mountains_or']} ${words.last}';
}

/// A summit from assets/features/ge_peaks.json, a glacier from ge_glaciers.json or a range from ge_ranges.json
/// or ge_ranges_drawn.json, or one the server sent.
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

  /// A range's line, in one part or more, and its length; empty for the others and where the server only names it.
  final List<List<LatLng>> lines;
  final double? km;
  final PlaceKind kind;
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
    this.lines = const [],
    this.km,
    this.kind = PlaceKind.peak,
  });

  bool get glacier => kind == PlaceKind.glacier;
  bool get range => kind == PlaceKind.range;

  /// As the server writes it: `{id, ka, en, at: [lon, lat]}`, for a glacier with its year and maybe its outline,
  /// for a range with its kind and maybe its line.
  factory Peak.of(Map<String, dynamic> j) => Peak(
    j['id'] as String? ?? '',
    j['ka'] as String,
    j['en'] as String,
    pointOf(j['at'] as List),
    year: j['year'] as String?,
    rings: ringsOf(j['rings'] as List? ?? const []),
    lines: ringsOf(j['lines'] as List? ?? const []),
    kind: j['year'] != null ? PlaceKind.glacier : kindOf(j['kind']),
  );

  String name(String lang) => lang == 'ka' ? ka : en;
}

/// What the server found in one mark of the game from memory, in words.
String markNote(S s, String lang, Map<String, dynamic> mark) {
  final named = mark['named'] == true, place = (mark['place'] as num? ?? 0).toDouble();
  final points = ((named ? 50 : 0) + 50 * place).round();
  final km = ((mark['m'] as num? ?? 0) / 1000).toStringAsFixed(1);
  final what = kindOf(mark['kind']), kind = what == PlaceKind.peak ? '' : '_${what.name}';
  final drawn = switch (mark['drawn']) {
    final num d =>
      '. ${s.f(what == PlaceKind.range ? 'mountains_drawn_range' : 'mountains_drawn', [(d * 100).round()])}',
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
      lines: ringsOf(p['lines'] as List? ?? const []),
      km: (p['lengthKm'] as num?)?.toDouble(),
      kind: kindOf(p['kind']),
      level: (p['level'] as num).toInt(),
      regions: (p['regions'] as List).cast<String>(),
    ),
];

Future<List<Peak>>? _loading;
Future<List<Peak>> loadPeaks() =>
    _loading ??= rootBundle.loadString('assets/features/ge_peaks.json', cache: false).then(parsePeaks);

Future<List<Peak>>? _loadingRanges;

/// Those of OpenStreetMap and those drawn for GeoClass are two files, under two licences.
Future<List<Peak>> loadRanges() => _loadingRanges ??= () async {
  final (osm, drawn) = await (
    rootBundle.loadString('assets/features/ge_ranges.json', cache: false),
    rootBundle.loadString('assets/features/ge_ranges_drawn.json', cache: false),
  ).wait;
  return [...parsePeaks(osm), ...parsePeaks(drawn)];
}();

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
          kind: PlaceKind.glacier,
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

/// Glaciers and ranges with their shapes, for a result from memory, where the server only names them. Without them the
/// marks are still there.
Future<Map<String, Peak>> shapesById(List<PlaceKind> kinds) async {
  try {
    return {
      if (kinds.contains(PlaceKind.glacier))
        for (final g in await loadGlaciers()) g.id: g,
      if (kinds.contains(PlaceKind.range))
        for (final r in await loadRanges()) r.id: r,
    };
  } on Object {
    return const {};
  }
}

/// The summits a session is made from: of one region or all, up to a level.
List<Peak> peaksIn(List<Peak> all, String? region, int level) => [
  for (final p in all)
    if (p.level <= level && (region == null || p.regions.contains(region))) p,
];

/// The measure of a place: how high, how big or how long; null when it is not known.
String? sizeText(S s, {num? metres, num? km2, num? km}) => metres != null
    ? s.f('mountains_metres', [metres.round()])
    : km2 != null
    ? s.f('mountains_hint_km2', [km2])
    : km != null
    ? s.f('mountains_length', [km.round()])
    : null;

/// What the hints of a session from memory may be about: the well-known places it counts, one of each kind in turn,
/// the greatest first. A region without well-known ones gives whatever it has.
List<Peak> hintPlaces(List<Peak> all, List<PlaceKind> kinds, String? region) {
  num size(Peak p) => p.metres ?? p.km2 ?? p.km ?? 0;
  final here = [
    for (final p in peaksIn(all, region, 3))
      if (kinds.contains(p.kind)) p,
  ];
  final known = peaksIn(here, null, 1), from = known.isEmpty ? here : known;
  final lists = [
    for (final k in kinds) from.where((p) => p.kind == k).toList()..sort((a, b) => size(b).compareTo(size(a))),
  ];
  return [
    for (var i = 0; i < from.length; i++)
      for (final list in lists)
        if (i < list.length) list[i],
  ];
}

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

/// Of several kinds together: as many of each, as far as there are enough; the ranges, the fewest, first.
List<Peak> pickMixed(List<Peak> pool, int count, Random random) {
  final kinds = [
    for (final k in PlaceKind.values.reversed)
      if (pool.any((p) => p.kind == k)) k,
  ];
  final picked = <Peak>[];
  for (final (i, kind) in kinds.indexed) {
    final own = [
      for (final p in pool)
        if (p.kind == kind) p,
    ];
    picked.addAll(pickPeaks(own, (count - picked.length) ~/ (kinds.length - i), random, chosen: picked));
  }
  return picked;
}
