import 'package:latlong2/latlong.dart';

import '../l10n.dart';
import 'river_data.dart';

/// What is asked: the first five in "Find it on the map" (worker/src/games/rivers.ts), the last in "Follow the drop"
/// (worker/src/games/drop.ts).
enum RiverKind { source, mouth, tributary, main, divide, drop }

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
  const RiverTask(this.kind, this.river, {this.place});

  /// The tasks of a session of either mode. Throws on anything this version of the app does not know.
  static List<RiverTask> ofSession(Map<String, dynamic> settings) => switch (settings['mode']) {
    'find' => listOf(settings['tasks']),
    'drop' => dropsOf(settings['tasks'], byGame: settings['by'] == 'game'),
    _ => throw const FormatException(),
  };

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

  River? of(RiverData data) => river == null ? null : data.byId(river!);

  String text(S s, RiverData data) => switch (kind) {
    RiverKind.divide => s['rivers_ask_divide'],
    RiverKind.drop => s[place == null ? 'rivers_ask_drop_own' : 'rivers_ask_drop'],
    _ => s.f('rivers_ask_${kind.name}', [of(data)?.name(s.lang) ?? river!]),
  };
}
