import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../a11y.dart';
import '../map_credit.dart';
import '../mapping.dart' show formatClock;
import '../nicknames.dart';
import '../session_base.dart';
import 'river_data.dart';
import 'river_map_page.dart';
import 'river_map_view.dart';
import 'river_tasks.dart';

/// One answer of one student to one task; [answer] as it was sent.
typedef RiverRow = ({String who, int task, int score, double? metres, LatLng at, Map<String, dynamic> answer});

/// The teacher's page: how the class did, the hardest terms first, and when opened each task with the students' marks
/// on the map. Closed at first, since this page is often on the projector.
class RiversSessionPage extends SessionPageBase {
  final Future<RiverData> Function() load;
  const RiversSessionPage({
    super.key,
    required super.settings,
    required super.session,
    super.showQrOnOpen,
    this.load = loadRiverData,
  });
  @override
  State<RiversSessionPage> createState() => _RiversSessionPageState();
}

class _RiversSessionPageState extends SessionPageState<RiversSessionPage> {
  List<RiverRow> _rows = const [];
  List<RiverTask>? _tasks;
  RiverData? _data;
  bool _open = false;

  /// The task on the map; null: all of them.
  int? _task;

  /// The student whose answers are on the map; null: everyone's.
  String? _who;

  @override
  void initState() {
    super.initState();
    try {
      _tasks = RiverTask.ofSession(session.settings);
    } on Object {
      return; // From a newer version.
    }
    widget.load().then((d) {
      if (mounted) setState(() => _data = d);
    }, onError: (Object _) {});
  }

  @override
  bool get hasMap => _open;
  @override
  LatLng get initialCenter => const LatLng(42.3, 43.4);
  @override
  double get initialZoom => 7;

  @override
  void onRows(List<Map<String, dynamic>> rows) {
    final n = _tasks?.length ?? 0;
    _rows = [
      for (final r in rows)
        if (r case {
          'participantId': final String who,
          'round': final num round,
          'lat': final num lat,
          'lon': final num lon,
        } when round >= 0 && round < n)
          (
            who: who,
            task: round.toInt(),
            score: (r['score'] as num? ?? 0).round(),
            metres: (r['distanceM'] as num?)?.toDouble(),
            at: LatLng(lat.toDouble(), lon.toDouble()),
            answer: r['answer'] as Map<String, dynamic>? ?? const {},
          ),
    ];
  }

  /// Each student's points over all the tasks; one not answered yet earns nothing.
  List<({String who, int points, int done, int hints, int seconds})> get _students {
    final by = <String, List<RiverRow>>{};
    for (final r in _rows) {
      (by[r.who] ??= []).add(r);
    }
    return [
      for (final MapEntry(:key, :value) in by.entries)
        (
          who: key,
          points: (value.fold(0, (a, r) => a + r.score) / _tasks!.length).round(),
          done: value.length,
          hints: value.where(_hinted).length,
          seconds: value.fold(0, (a, r) => a + _seconds(r)),
        ),
    ]..sort((a, b) => b.points.compareTo(a.points));
  }

  /// Whether the session has hints and a time; what was used is shown only then.
  bool get _withHints => session.settings['hints'] == true;
  bool get _timed => session.settings['minutes'] != null;
  static bool _hinted(RiverRow r) => r.answer['hint'] == true;
  static int _seconds(RiverRow r) => (r.answer['seconds'] as num? ?? 0).toInt();

  static int? _average(Iterable<RiverRow> rows) =>
      rows.isEmpty ? null : (rows.fold(0, (a, r) => a + r.score) / rows.length).round();

  List<RiverRow> get _shown => [
    for (final r in _rows)
      if ((_task == null || r.task == _task) && (_who == null || r.who == _who)) r,
  ];

  @override
  List<LatLng> get fitPoints => [
    for (final r in _shown) r.at,
    if (_builds && _data != null)
      for (final (i, t) in _tasks!.indexed)
        if (_task == null || i == _task)
          for (final r in t.parts(_data!)) ...[_data!.toMap(r.line.first), _data!.toMap(r.line.last)],
  ];
  @override
  int get answerCount => _rows.length;
  @override
  int get shownCount => _shown.length;

  bool get _drops => _tasks?.first.kind == RiverKind.drop;
  bool get _builds => _tasks?.first.kind == RiverKind.build;

  /// The main river of a task to put together; null while the map is loading.
  River? _gatherer(int i) => _data == null ? null : _mains[i] ??= _tasks![i].gatherer(_data!);
  final _mains = <int, River>{};

  bool _mainRight(RiverRow r) => r.answer['main'] == _gatherer(r.task)?.id;

  /// The part of the links of a system that a student got right, 0 to 1.
  double _linksRight(RiverRow r) {
    final data = _data!, main = _gatherer(r.task), said = r.answer['links'] as Map? ?? const {};
    final asked = [
      for (final x in _tasks![r.task].parts(data))
        if (x != main) x,
    ];
    return asked.where((x) => said[x.id] == data.rivers[x.to!].id).length / asked.length;
  }

  /// What is left of the 30 points for the boundary, 0 to 1; null where it was not asked.
  double? _edgeRight(RiverRow r) => !_tasks![r.task].area
      ? null
      : ((r.score - (_mainRight(r) ? 20 : 0) - 50 * _linksRight(r)) / 30).clamp(0.0, 1.0).toDouble();

  /// The links a student gave, in words.
  String _linked(RiverRow r) => [
    for (final MapEntry(:key, :value) in (r.answer['links'] as Map? ?? const {}).entries)
      '${_data?.byId('$key')?.name(lang) ?? key} > ${_data?.byId('$value')?.name(lang) ?? value}',
  ].join('; ');

  bool _seaRight(RiverRow r) => r.answer['sea'] == _data?.seaAt(r.at.longitude, r.at.latitude)?.name;

  /// The way a student gave, in words.
  String _way(RiverRow r) =>
      [for (final id in r.answer['way'] as List? ?? const []) _data?.byId('$id')?.name(lang) ?? '$id'].join(' > ');

  String _name(int i) {
    final data = _data, task = _tasks![i];
    if (data == null) return s['rivers_kind_${task.kind.name}'];
    if (_builds) return s.f('rivers_build_of', [_gatherer(i)!.name(lang)]);
    final drop = task.place;
    final river = drop == null ? null : data.riverOf(data.toCells(drop.longitude, drop.latitude));
    return river == null ? task.text(s, data) : s.f('rivers_drop_by_river', [river.name(lang)]);
  }

  String _csv(Object v) => '"${'$v'.replaceAll('"', '""')}"';

  @override
  String exportCsv() {
    final out = StringBuffer(
      '\uFEFFnickname,number,task,score,distance_m,lat,lon${_drops ? ',sea,rivers' : ''}${_builds ? ',main,links,boundary' : ''}'
      '${_withHints ? ',hint' : ''}${_timed ? ',seconds' : ''}\r\n',
    );
    for (final r in _rows) {
      out.write(
        '${_csv(nickname(r.who, lang))},${r.task + 1},${_csv(_name(r.task))},${r.score},${r.metres?.round() ?? ''},'
        '${r.at.latitude},${r.at.longitude}${_drops ? ',${r.answer['sea']},${_csv(_way(r))}' : ''}'
        '${_builds ? ',${_csv(_data?.byId('${r.answer['main']}')?.name(lang) ?? r.answer['main'] ?? '')},${_csv(_linked(r))},${r.answer['area'] != null}' : ''}'
        '${_withHints ? ',${_hinted(r)}' : ''}${_timed ? ',${_seconds(r)}' : ''}\r\n',
      );
    }
    return out.toString();
  }

  @override
  String exportGeoJson() => jsonEncode({
    'type': 'FeatureCollection',
    'features': [
      for (final r in _rows)
        {
          'type': 'Feature',
          'geometry': switch (r.answer['area']) {
            // The boundary a student marked, closed as the format wants it.
            final List area when area.isNotEmpty => {
              'type': 'Polygon',
              'coordinates': [
                [
                  for (final p in [...area, area.first]) [p[1], p[0]],
                ],
              ],
            },
            _ => {
              'type': 'Point',
              'coordinates': [r.at.longitude, r.at.latitude],
            },
          },
          'properties': {
            'nickname': nickname(r.who, lang),
            'number': r.task + 1,
            'task': _name(r.task),
            'score': r.score,
            'distance_m': r.metres,
            if (_withHints) 'hint': _hinted(r),
            if (_timed) 'seconds': _seconds(r),
            if (_builds) ...{'main': r.answer['main'], 'links': _linked(r)},
            if (_drops) ...{'sea': r.answer['sea'], 'rivers': _way(r)},
          },
        },
    ],
  });

  @override
  List<Widget> mapLayers() {
    final data = _data, task = _task == null ? null : _tasks![_task!];
    final river = data == null ? null : task?.of(data);
    List<LatLng> line(List<Offset> cells) => [for (final p in cells) data!.toMap(p)];
    Polyline draw(List<Offset> cells, Color c) =>
        Polyline(points: line(cells), color: c, strokeWidth: 4, borderColor: Colors.white, borderStrokeWidth: 1.5);
    final drop = data == null ? null : task?.place;
    final end = switch (task?.kind) {
      RiverKind.source => river?.line.first,
      RiverKind.mouth => river?.line.last,
      _ => null,
    };
    return [
      if (data != null && task != null)
        PolylineLayer(
          polylines: [
            // Under the drop's way and unlike it, as the students see it; in one system there is none.
            if (task.kind == RiverKind.drop && session.settings['system'] == null)
              for (final l in data.divide)
                Polyline(
                  points: line(l),
                  color: const Color(0xff212121),
                  strokeWidth: 3,
                  pattern: StrokePattern.dashed(segments: const [10, 7]),
                ),
            if (river != null) draw(river.line, const Color(0xff1565c0)),
            if (task.kind == RiverKind.build) ...[
              for (final r in task.parts(data))
                draw(r.line, r == _gatherer(_task!) ? const Color(0xff0d2f57) : riverRight),
              // Every boundary the class has marked, thin: where they run together the class agrees.
              for (final r in _shown)
                if (r.answer['area'] case final List area when area.length > 2)
                  Polyline(
                    points: [
                      for (final p in [...area, area.first]) LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()),
                    ],
                    color: riverMine.withValues(alpha: 0.6),
                    strokeWidth: 2,
                  ),
            ],
            if (task.kind == RiverKind.main && river?.to != null) draw(data.rivers[river!.to!].line, riverRight),
            if (task.kind == RiverKind.tributary && river != null)
              for (final t in data.tributaries(river))
                if (t.km >= 12) draw(t.line, riverRight),
            if (drop != null)
              if (data.fall(data.toCells(drop.longitude, drop.latitude)) case final way?) draw(way, riverRight),
            if (task.kind == RiverKind.divide)
              for (final l in data.divide) draw(l, riverRight),
          ],
        ),
      CircleLayer(
        circles: [
          // An answer about a whole system has no place of its own.
          for (final r in _builds ? const <RiverRow>[] : _shown)
            CircleMarker(
              point: r.at,
              radius: 6,
              color: r.score >= riverGood ? const Color(0xff1565c0) : riverMine,
              borderColor: Colors.white,
              borderStrokeWidth: 1.5,
            ),
        ],
      ),
      if (end != null)
        MarkerLayer(
          markers: [
            Marker(
              point: data!.toMap(end),
              width: 32,
              height: 32,
              child: Icon(Icons.check_circle, color: riverRight, size: 32, semanticLabel: s['rivers_near']),
            ),
          ],
        ),
    ];
  }

  @override
  List<Widget> mapOverlays() => const [];

  @override
  Widget panel() {
    final tasks = _tasks;
    if (tasks == null) return Center(child: Text(s['session_unreadable']));
    final text = Theme.of(context).textTheme, students = _students, average = _average(_rows);
    final terms = [
      for (final k in _drops || _builds ? const <RiverKind>[] : findKinds)
        if (_average(_rows.where((r) => tasks[r.task].kind == k)) case final a?) (kind: k, average: a),
    ]..sort((a, b) => a.average.compareTo(b.average));
    final good = _rows.where((r) => r.score >= riverGood).length;
    Widget score(int v) => RowEnd(child: Text('$v', style: text.titleMedium));
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              [
                s.f('order_answered', [students.length]),
                if (average != null) s.f('order_average', [average]),
              ].join(' · '),
              key: const Key('rivers_summary'),
            ),
            if (_rows.isNotEmpty) ...[
              Text(s.f('rivers_good_n', [good, _rows.length - good])),
              Text(s['rivers_good_note'], style: text.bodySmall),
            ],
            if (_rows.isNotEmpty && _withHints)
              Text(
                s.f('rivers_hints_used', [_rows.where(_hinted).length, _rows.length]),
                key: const Key('rivers_hints_used'),
              ),
            if (_rows.isNotEmpty && _timed)
              Text(
                s.f('rivers_time_average', [
                  formatClock((_rows.fold(0, (a, r) => a + _seconds(r)) / _rows.length).round()),
                ]),
                key: const Key('rivers_time_average'),
              ),
            SwitchListTile(
              key: const Key('rivers_open'),
              contentPadding: EdgeInsets.zero,
              title: Text(s['rivers_open']),
              subtitle: Text(s['rivers_open_hint']),
              value: _open,
              onChanged: (v) => setState(() {
                _open = v;
                _who = null;
              }),
            ),
            if (_open) ...[
              for (final (i, _) in tasks.indexed)
                ListTile(
                  key: Key('rivers_task_$i'),
                  dense: true,
                  selected: _task == i,
                  title: Text('${i + 1}. ${_name(i)}'),
                  onTap: () => setState(() => _task = _task == i ? null : i),
                  trailing: switch (_average(_rows.where((r) => r.task == i))) {
                    final a? => score(a),
                    _ => null,
                  },
                ),
              const Align(alignment: Alignment.centerLeft, child: MapCredit([riverCredit])),
            ],
            if (_drops && _data != null && _rows.isNotEmpty) ...[
              Text(
                s.f('rivers_drop_seas', [_rows.where(_seaRight).length, _rows.length]),
                key: const Key('rivers_seas'),
              ),
              ListTile(
                key: const Key('rivers_ways'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(s['rivers_drop_ways']),
                // What is left of the points without the 30 for the sea, out of 70.
                trailing: score(
                  (_rows.fold(0.0, (a, r) => a + (r.score - (_seaRight(r) ? 30 : 0)) / 0.7) / _rows.length).round(),
                ),
              ),
            ],
            if (_builds && _data != null && _rows.isNotEmpty) ...[
              Text(
                s.f('rivers_build_mains', [_rows.where(_mainRight).length, _rows.length]),
                key: const Key('rivers_mains'),
              ),
              for (final (key, part) in [
                ('links_all', [for (final r in _rows) _linksRight(r)]),
                ('areas', [for (final r in _rows) ?_edgeRight(r)]),
              ])
                if (part.isNotEmpty)
                  ListTile(
                    key: Key('rivers_build_$key'),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(s['rivers_build_$key']),
                    trailing: score((100 * part.reduce((a, b) => a + b) / part.length).round()),
                  ),
            ],
            if (terms.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(s['rivers_terms'], style: text.titleMedium),
              for (final t in terms)
                ListTile(
                  key: Key('rivers_term_${t.kind.name}'),
                  dense: true,
                  title: Text(s['rivers_kind_${t.kind.name}']),
                  trailing: score(t.average),
                ),
            ],
            const SizedBox(height: 12),
            Text(s['order_total'], style: text.titleMedium),
            if (_open && students.isNotEmpty) Text(s['rivers_one_student'], style: text.bodySmall),
            if (students.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(s['order_nobody'])),
            for (final (i, r) in students.indexed)
              ListTile(
                key: Key('rivers_total_$i'),
                dense: true,
                leading: Text('${i + 1}'),
                title: Text(nickname(r.who, lang)),
                selected: _open && _who == r.who,
                onTap: _open ? () => setState(() => _who = _who == r.who ? null : r.who) : null,
                subtitle: Text(
                  [
                    s.f('rivers_task_n', [r.done, tasks.length]),
                    if (_timed) s.f('rivers_time_used', [formatClock(r.seconds)]),
                    if (_withHints) s.f('mountains_hints_n', [r.hints]),
                  ].join(' · '),
                ),
                trailing: score(r.points),
              ),
          ],
        ),
      ),
    );
  }
}
