import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../a11y.dart';
import '../map_credit.dart';
import '../nicknames.dart';
import '../session_base.dart';
import 'mountain_map.dart';
import 'peaks.dart';

/// One student's whole answer.
class MountainRow {
  final String participantId;
  final int score;

  /// Names to places: the number in the session's list of names at each place.
  final List<int?> pairs;

  /// From memory: as the server judged them.
  final List<Map<String, dynamic>> items;

  /// Which try it was, from 0, and how many hints the student had used by then.
  final int round, hints;
  const MountainRow(this.participantId, this.score, this.pairs, this.items, {this.round = 0, this.hints = 0});

  static MountainRow? of(Map<String, dynamic> j) {
    try {
      final a = j['answer'] as Map<String, dynamic>;
      return MountainRow(
        j['participantId'] as String,
        (j['score'] as num?)?.toInt() ?? 0,
        [for (final v in a['pairs'] as List? ?? const []) (v as num?)?.toInt()],
        [for (final i in a['items'] as List? ?? const []) (i as Map).cast<String, dynamic>()],
        round: (j['round'] as num?)?.toInt() ?? 0,
        hints: (a['hints'] as num?)?.toInt() ?? 0,
      );
    } on Object {
      return null;
    }
  }

  /// The same answer sent again, to finish and see the right ones: not another try.
  bool _same(MountainRow o) => jsonEncode([pairs, items]) == jsonEncode([o.pairs, o.items]);

  /// Each student's last try, which is the one that counts, and how many there were.
  static (List<MountainRow>, Map<String, int>) last(Iterable<MountainRow> all) {
    final by = <String, List<MountainRow>>{};
    for (final r in all) {
      (by[r.participantId] ??= []).add(r);
    }
    final tries = <String, int>{};
    for (final MapEntry(key: who, value: rows) in by.entries) {
      rows.sort((a, b) => a.round - b.round);
      tries[who] = rows.length - (rows.length > 1 && rows.last._same(rows[rows.length - 2]) ? 1 : 0);
    }
    return ([for (final rows in by.values) rows.last], tries);
  }
}

/// The teacher's page: how many answered, the average and everyone's points at once; the summits, the mistakes and
/// the map only when the teacher opens the answers, since this page is often on the projector.
class MountainsSessionPage extends SessionPageBase {
  const MountainsSessionPage({super.key, required super.settings, required super.session, super.showQrOnOpen});
  @override
  State<MountainsSessionPage> createState() => _MountainsSessionPageState();
}

class _MountainsSessionPageState extends SessionPageState<MountainsSessionPage> {
  List<MountainRow> _rows = const [];
  Map<String, int> _tries = const {};
  bool _open = false;

  /// The shapes for a session from memory: the answers only name the glacier or the range.
  Map<String, Peak> _shapes = const {};

  @override
  void initState() {
    super.initState();
    if (!_match && session.settings['what'] != null) {
      _loadShapes();
    }
  }

  Future<void> _loadShapes() async {
    final List<PlaceKind> kinds;
    try {
      kinds = kindsOf(session.settings['what']);
    } on Object {
      return; // From a newer version; the names are still there.
    }
    final shapes = await shapesById(kinds);
    if (mounted) setState(() => _shapes = shapes);
  }

  /// Null: the class.
  String? _student;

  bool get _match => session.settings['mode'] == 'match';
  late final List<Peak> _spots = [
    for (final p in session.settings['spots'] as List? ?? const []) Peak.of((p as Map).cast<String, dynamic>()),
  ];

  /// The place each name of the list belongs to.
  late final List<int> _names = [for (final n in session.settings['names'] as List? ?? const []) (n as num).toInt()];

  /// The summit a student put at a place, as a place number; null if none.
  int? _said(MountainRow r, int spot) {
    final name = spot < r.pairs.length ? r.pairs[spot] : null;
    return name == null || name >= _names.length ? null : _names[name];
  }

  List<MountainRow> get _shown => [
    for (final r in _rows)
      if (_student == null || r.participantId == _student) r,
  ];

  static bool _good(Map<String, dynamic> i) => i['named'] == true && (i['place'] as num? ?? 0) > 0;
  static LatLng _at(Map<String, dynamic> i) => LatLng((i['lat'] as num).toDouble(), (i['lon'] as num).toDouble());

  @override
  bool get hasMap => _open;
  @override
  LatLng get initialCenter => const LatLng(42.3, 43.4);
  @override
  double get initialZoom => 7;

  @override
  void onRows(List<Map<String, dynamic>> rows) {
    final (last, tries) = MountainRow.last([for (final r in rows) ?MountainRow.of(r)]);
    _rows = last;
    _tries = tries;
    if (!_rows.any((r) => r.participantId == _student)) _student = null;
  }

  @override
  List<LatLng> get fitPoints => _match
      ? [for (final p in _spots) p.at]
      : [
          for (final r in _rows)
            for (final i in r.items) _at(i),
        ];
  @override
  int get answerCount => _rows.length;
  @override
  int get shownCount => _rows.length;

  String _csv(Object v) => '"${'$v'.replaceAll('"', '""')}"';

  @override
  String exportCsv() {
    final out = StringBuffer('\uFEFFnickname,score,tries,hints,number,answer,right,place_points,distance_m\r\n');
    for (final r in _rows) {
      final who = '${_csv(nickname(r.participantId, lang))},${r.score},${_tries[r.participantId] ?? 1},${r.hints}';
      if (_match) {
        for (final (i, p) in _spots.indexed) {
          final said = _said(r, i);
          out.write('$who,${i + 1},${_csv(said == null ? '' : _spots[said].name(lang))},${_csv(p.name(lang))},,\r\n');
        }
      } else {
        for (final (n, i) in r.items.indexed) {
          final peak = i['peak'] is Map ? Peak.of((i['peak'] as Map).cast<String, dynamic>()).name(lang) : '';
          out.write(
            '$who,${n + 1},${_csv(i['name'] ?? '')},${_csv(peak)},${((i['place'] as num? ?? 0) * 50).round()},${i['m'] ?? ''}\r\n',
          );
        }
      }
    }
    return out.toString();
  }

  @override
  String exportGeoJson() {
    Map<String, dynamic> feature(LatLng at, Map<String, dynamic> properties) => {
      'type': 'Feature',
      'geometry': {
        'type': 'Point',
        'coordinates': [at.longitude, at.latitude],
      },
      'properties': properties,
    };
    return jsonEncode({
      'type': 'FeatureCollection',
      'features': _match
          ? [
              for (final (i, p) in _spots.indexed)
                feature(p.at, {
                  'name': p.name(lang),
                  if (p.glacier) 'mapped': p.year,
                  'right': _rows.where((r) => _said(r, i) == i).length,
                  'answers': _rows.length,
                }),
            ]
          : [
              for (final r in _rows)
                for (final i in r.items)
                  feature(_at(i), {
                    'nickname': nickname(r.participantId, lang),
                    'answer': i['name'],
                    'named': i['named'] == true,
                    'distance_m': i['m'],
                  }),
            ],
    });
  }

  /// The summits the shown students named from memory, with how many did.
  Map<String, (Peak, int)> get _named {
    final all = <String, (Peak, int)>{};
    for (final r in _shown) {
      for (final i in r.items) {
        if (!_good(i) || i['peak'] is! Map) continue;
        final p = Peak.of((i['peak'] as Map).cast<String, dynamic>());
        all[p.id] = (p, (all[p.id]?.$2 ?? 0) + 1);
      }
    }
    return all;
  }

  /// The glaciers and ranges on the map: those of the session, or those the shown students named.
  List<Peak> get _areas => [
    for (final p in _match ? _spots : [for (final (p, _) in _named.values) ?_shapes[p.id]])
      if (p.rings.isNotEmpty || p.lines.isNotEmpty) p,
  ];

  @override
  List<Widget> mapLayers() {
    final shown = _shown;
    if (_match) {
      return [
        glacierLayer([for (final p in _areas) p.rings]),
        rangeLayer([for (final p in _areas) p.lines]),
        MarkerLayer(
          markers: [
            for (final (i, p) in _spots.indexed)
              mountainMarker(
                at: p.at,
                sign: '${i + 1}',
                name: p.name(lang),
                colour: shown.isEmpty
                    ? mountainOpen
                    : shown.where((r) => _said(r, i) == i).length * 2 >= shown.length
                    ? mountainRight
                    : mountainWrong,
              ),
          ],
        ),
      ];
    }
    return [
      glacierLayer([for (final p in _areas) p.rings]),
      rangeLayer([for (final p in _areas) p.lines]),
      // Of one student, not of thirty over each other.
      if (_student != null)
        for (final r in shown)
          for (final i in r.items)
            if (i['outline'] case final List<dynamic> ring)
              drawnLayer(kindOf(i['kind']), ringsOf([ring]).single, mountainOpen),
      CircleLayer(
        circles: [
          for (final r in shown)
            for (final i in r.items)
              CircleMarker(
                point: _at(i),
                radius: 6,
                color: _good(i) ? mountainOpen : mountainWrong,
                borderColor: Colors.white,
                borderStrokeWidth: 1.5,
              ),
        ],
      ),
      MarkerLayer(
        markers: [
          for (final (p, _) in _named.values)
            mountainMarker(at: p.at, icon: signOf(p), colour: mountainRight, name: p.name(lang)),
        ],
      ),
    ];
  }

  @override
  List<Widget> mapOverlays() => const [];

  List<Widget> _matchLines() {
    final shown = _shown;
    return [
      for (final (i, p) in _spots.indexed)
        Builder(
          builder: (context) {
            final right = shown.where((r) => _said(r, i) == i).length;
            final wrong = <int, int>{};
            for (final r in shown) {
              final said = _said(r, i);
              if (said != null && said != i) wrong[said] = (wrong[said] ?? 0) + 1;
            }
            final most = wrong.isEmpty ? null : wrong.entries.reduce((a, b) => b.value > a.value ? b : a);
            return ListTile(
              key: Key('mountains_peak_$i'),
              dense: true,
              title: Text('${i + 1}. ${p.name(lang)}'),
              subtitle: most == null
                  ? null
                  : Text(
                      _student != null
                          ? s.f('mountains_said', [_spots[most.key].name(lang)])
                          : s.f('mountains_mixed', [_spots[most.key].name(lang), most.value]),
                    ),
              trailing: _student == null
                  ? RowEnd(child: Text('$right / ${shown.length}'))
                  : Icon(
                      right > 0 ? Icons.check_circle : Icons.cancel,
                      semanticLabel: s[right > 0 ? 'mountains_right' : 'mountains_wrong'],
                    ),
            );
          },
        ),
    ];
  }

  List<Widget> _recallLines() {
    if (_student != null) {
      return [
        for (final r in _shown)
          for (final (n, i) in r.items.indexed)
            ListTile(
              dense: true,
              title: Text('${n + 1}. ${i['name']}'),
              subtitle: Text(markNote(s, lang, i)),
              trailing: Icon(
                _good(i) ? Icons.check_circle : Icons.cancel,
                semanticLabel: s[_good(i) ? 'mountains_right' : 'mountains_wrong'],
              ),
            ),
      ];
    }
    final named = _named.values.toList()..sort((a, b) => b.$2.compareTo(a.$2));
    final missed = [
      for (final r in _rows)
        for (final i in r.items)
          if (!_good(i)) '${i['name']}',
    ];
    return [
      for (final (p, n) in named)
        ListTile(
          dense: true,
          title: Text(p.name(lang)),
          trailing: RowEnd(child: Text('$n / ${_rows.length}')),
        ),
      if (missed.isNotEmpty)
        ListTile(
          key: const Key('mountains_missed'),
          title: Text(s['mountains_missed']),
          subtitle: Text(missed.toSet().take(30).join(', ')),
        ),
    ];
  }

  @override
  Widget panel() {
    final settings = session.settings;
    if (_match ? _spots.isEmpty || _names.length != _spots.length : settings['mode'] != 'recall') {
      return Center(child: Text(s['session_unreadable']));
    }
    final text = Theme.of(context).textTheme;
    final ranked = [..._rows]..sort((a, b) => b.score.compareTo(a.score));
    final average = _rows.isEmpty ? null : (_rows.map((r) => r.score).reduce((a, b) => a + b) / _rows.length).round();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(s[_match ? 'mountains_match' : 'mountains_recall'], style: text.titleLarge),
            const SizedBox(height: 4),
            Text(
              [
                s.f('order_answered', [_rows.length]),
                if (average != null) s.f('order_average', [average]),
              ].join(' · '),
              key: const Key('mountains_summary'),
            ),
            SwitchListTile(
              key: const Key('mountains_open'),
              contentPadding: EdgeInsets.zero,
              title: Text(s['mountains_open']),
              subtitle: Text(s['mountains_open_hint']),
              value: _open,
              onChanged: (v) => setState(() => _open = v),
            ),
            if (_open && _areas.any((p) => p.glacier)) ...[
              Text(
                s.f('mountains_outline_year', [
                  ({for (final p in _areas) ?p.year}.toList()..sort()).join(', '),
                ]),
              ),
              const Align(alignment: Alignment.centerLeft, child: MapCredit([glacierCredit])),
            ],
            if (_open && _rows.isNotEmpty) ...[
              Named(
                s['order_student'],
                child: DropdownButton<String?>(
                  key: const Key('mountains_who'),
                  isExpanded: true,
                  itemHeight: null, // as high as its text needs
                  value: _student,
                  items: [
                    DropdownMenuItem(value: null, child: Text(s['order_class'])),
                    for (final r in ranked)
                      DropdownMenuItem(
                        value: r.participantId,
                        child: Text('${nickname(r.participantId, lang)} · ${r.score}'),
                      ),
                  ],
                  onChanged: (v) => setState(() => _student = v),
                ),
              ),
              ...(_match ? _matchLines() : _recallLines()),
            ],
            const SizedBox(height: 12),
            Text(s['order_total'], style: text.titleMedium),
            if (ranked.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(s['order_nobody'])),
            for (final (i, r) in ranked.indexed)
              ListTile(
                key: Key('mountains_total_$i'),
                dense: true,
                leading: Text('${i + 1}'),
                title: Text(nickname(r.participantId, lang)),
                subtitle: session.settings['tries'] == null && session.settings['hints'] == null
                    ? null
                    : Text(s.f('mountains_used', [_tries[r.participantId] ?? 1, r.hints])),
                trailing: RowEnd(child: Text('${r.score}', style: text.titleMedium)),
              ),
          ],
        ),
      ),
    );
  }
}
