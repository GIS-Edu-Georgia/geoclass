import '../l10n.dart';
import 'river_data.dart';

/// What is asked in "Find it on the map", as on the server (worker/src/games/rivers.ts).
enum RiverKind { source, mouth, tributary, main, divide }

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
  const RiverTask(this.kind, this.river);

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

  String text(S s, RiverData data) => kind == RiverKind.divide
      ? s['rivers_ask_divide']
      : s.f('rivers_ask_${kind.name}', [of(data)?.name(s.lang) ?? river!]);
}
