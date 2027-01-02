import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../a11y.dart';
import '../map_credit.dart';
import '../nicknames.dart';
import '../session_base.dart';
import 'river_data.dart';
import 'river_map_page.dart';
import 'river_map_view.dart';
import 'river_tasks.dart';

/// One answer of one student to one task.
typedef RiverRow = ({String who, int task, int score, double? metres, LatLng at});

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

  @override
  void initState() {
    super.initState();
    try {
      _tasks = RiverTask.listOf(session.settings['tasks']);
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
          ),
    ];
  }

  /// Each student's points over all the tasks; one not answered yet earns nothing.
  List<({String who, int points, int done})> get _students {
    final by = <String, List<RiverRow>>{};
    for (final r in _rows) {
      (by[r.who] ??= []).add(r);
    }
    return [
      for (final MapEntry(:key, :value) in by.entries)
        (who: key, points: (value.fold(0, (a, r) => a + r.score) / _tasks!.length).round(), done: value.length),
    ]..sort((a, b) => b.points.compareTo(a.points));
  }

  static int? _average(Iterable<RiverRow> rows) =>
      rows.isEmpty ? null : (rows.fold(0, (a, r) => a + r.score) / rows.length).round();

  List<RiverRow> get _shown => [
    for (final r in _rows)
      if (_task == null || r.task == _task) r,
  ];

  @override
  List<LatLng> get fitPoints => [for (final r in _shown) r.at];
  @override
  int get answerCount => _rows.length;
  @override
  int get shownCount => _shown.length;

  String _name(int i) => _data == null ? s['rivers_kind_${_tasks![i].kind.name}'] : _tasks![i].text(s, _data!);

  String _csv(Object v) => '"${'$v'.replaceAll('"', '""')}"';

  @override
  String exportCsv() {
    final out = StringBuffer('\uFEFFnickname,number,task,score,distance_m,lat,lon\r\n');
    for (final r in _rows) {
      out.write(
        '${_csv(nickname(r.who, lang))},${r.task + 1},${_csv(_name(r.task))},${r.score},${r.metres?.round() ?? ''},'
        '${r.at.latitude},${r.at.longitude}\r\n',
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
          'geometry': {
            'type': 'Point',
            'coordinates': [r.at.longitude, r.at.latitude],
          },
          'properties': {
            'nickname': nickname(r.who, lang),
            'number': r.task + 1,
            'task': _name(r.task),
            'score': r.score,
            'distance_m': r.metres,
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
    final end = switch (task?.kind) {
      RiverKind.source => river?.line.first,
      RiverKind.mouth => river?.line.last,
      _ => null,
    };
    return [
      if (data != null && task != null)
        PolylineLayer(
          polylines: [
            if (river != null) draw(river.line, const Color(0xff1565c0)),
            if (task.kind == RiverKind.main && river?.to != null) draw(data.rivers[river!.to!].line, riverRight),
            if (task.kind == RiverKind.tributary && river != null)
              for (final t in data.tributaries(river))
                if (t.km >= 12) draw(t.line, riverRight),
            if (task.kind == RiverKind.divide)
              for (final l in data.divide) draw(l, riverRight),
          ],
        ),
      CircleLayer(
        circles: [
          for (final r in _shown)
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
      for (final k in RiverKind.values)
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
            SwitchListTile(
              key: const Key('rivers_open'),
              contentPadding: EdgeInsets.zero,
              title: Text(s['rivers_open']),
              subtitle: Text(s['rivers_open_hint']),
              value: _open,
              onChanged: (v) => setState(() => _open = v),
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
            if (students.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(s['order_nobody'])),
            for (final (i, r) in students.indexed)
              ListTile(
                key: Key('rivers_total_$i'),
                dense: true,
                leading: Text('${i + 1}'),
                title: Text(nickname(r.who, lang)),
                subtitle: Text(s.f('rivers_task_n', [r.done, tasks.length])),
                trailing: score(r.points),
              ),
          ],
        ),
      ),
    );
  }
}
