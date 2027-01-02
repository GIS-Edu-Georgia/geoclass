import 'package:latlong2/latlong.dart';

import '../l10n.dart';
import 'river_data.dart';

/// What is asked: the first five in "Find it on the map" (worker/src/games/rivers.ts), then "Follow the drop"
/// (worker/src/games/drop.ts) and "Put the system together" (worker/src/games/build.ts).
enum RiverKind { source, mouth, tributary, main, divide, drop, build }

const findKinds = [RiverKind.source, RiverKind.mouth, RiverKind.tributary, RiverKind.main, RiverKind.divide];

/// The systems a teacher can choose, by the id of the river that gathers them (tool/rivers/build_tasks.py).
const riverSystems = <({String id, String ka, String en})>[
  (id: 'E.EG.WATRCRS.010699', ka: 'მტკვარი', en: 'Mtkvari'),
  (id: 'N.GE.WATRCRS.000904', ka: 'რიონი', en: 'Rioni'),
  (id: 'N.GE.WATRCRS.000358', ka: 'ენგური', en: 'Enguri'),
  (id: 'E.EG.WATRCRS.010675', ka: 'ალაზანი', en: 'Alazani'),
];

/// An answer with this many points or more counts as right in the summaries.
const riverGood = 50;

class RiverTask {
  final RiverKind kind;
  final String? river;

  /// Where the game puts the drop; null when the student does, and in the other kinds.
  final LatLng? place;

  /// The rivers to put together, out of order, and whether the boundary of their basin is asked as well.
  final List<String> rivers;
  final bool area;
  const RiverTask(this.kind, this.river, {this.place, this.rivers = const [], this.area = false});

  /// The tasks of a session of any mode. Throws on anything this version of the app does not know.
  static List<RiverTask> ofSession(Map<String, dynamic> settings) => switch (settings['mode']) {
    'find' => listOf(settings['tasks']),
    'drop' => dropsOf(settings['tasks'], byGame: settings['by'] == 'game'),
    'build' => buildsOf(settings['tasks']),
    _ => throw const FormatException(),
  };

  static List<RiverTask> buildsOf(Object? raw) {
    final out = [
      for (final t in (raw as List).cast<Map<String, dynamic>>())
        RiverTask(
          RiverKind.build,
          null,
          rivers: (t['rivers'] as List).cast<String>().toList(),
          area: t['area'] as bool,
        ),
    ];
    return out.isEmpty || out.any((t) => t.rivers.length < 2) ? throw const FormatException() : out;
  }

  static List<RiverTask> dropsOf(Object? raw, {required bool byGame}) {
    final out = [
      for (final t in (raw as List).cast<Map<String, dynamic>>())
        RiverTask(
          RiverKind.drop,
          null,
          place: byGame ? LatLng((t['lat'] as num).toDouble(), (t['lon'] as num).toDouble()) : null,
        ),
    ];
    return out.isEmpty ? throw const FormatException() : out;
  }

  /// Throws on anything this version of the app does not know.
  static List<RiverTask> listOf(Object? raw) {
    final out = [
      for (final t in (raw as List).cast<Map<String, dynamic>>())
        RiverTask(RiverKind.values.byName(t['kind'] as String), t['river'] as String?),
    ];
    if (out.isEmpty || out.any((t) => t.river == null && t.kind != RiverKind.divide)) throw const FormatException();
    return out;
  }

  /// The rivers to put together, by name. Throws when one is not on this version's map.
  List<River> parts(RiverData data) =>
      [for (final id in rivers) data.byId(id) ?? (throw const FormatException())]..sort((a, b) => a.ka.compareTo(b.ka));

  /// The one that gathers all the others. Throws when there is none.
  River gatherer(RiverData data) {
    final all = parts(data), here = {for (final r in all) r.index};
    final tops = all.where((r) => !here.contains(r.to)).toList();
    return tops.length == 1 ? tops.single : throw const FormatException();
  }

  River? of(RiverData data) => river == null ? null : data.byId(river!);

  String text(S s, RiverData data) => switch (kind) {
    RiverKind.divide => s['rivers_ask_divide'],
    RiverKind.build => s['rivers_ask_build'],
    RiverKind.drop => s[place == null ? 'rivers_ask_drop_own' : 'rivers_ask_drop'],
    _ => s.f('rivers_ask_${kind.name}', [of(data)?.name(s.lang) ?? river!]),
  };
}
