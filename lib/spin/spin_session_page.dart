import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../a11y.dart';
import '../nicknames.dart';
import '../session_base.dart';
import 'spin.dart';

/// One answer of one student to one task. [off] is in km/h; an order has none.
typedef SpinRow = ({String who, int task, int score, int? off, Map<String, dynamic> answer});

/// The teacher's page: how the class did, the hardest kinds first, and when opened the tasks with the right answers.
/// Closed at first, since this page is often on the projector.
class SpinSessionPage extends SessionPageBase {
  final Future<SpinPlaces> Function() load;
  const SpinSessionPage({
    super.key,
    required super.settings,
    required super.session,
    super.showQrOnOpen,
    this.load = loadSpinPlaces,
  });
  @override
  State<SpinSessionPage> createState() => _SpinSessionPageState();
}

class _SpinSessionPageState extends SessionPageState<SpinSessionPage> {
  List<SpinRow> _rows = const [];
  List<SpinTask>? _tasks;
  SpinPlaces _places = const {};
  bool _open = false;

  @override
  void initState() {
    super.initState();
    try {
      _tasks = SpinTask.listOf(session.settings['tasks']);
    } on Object {
      return; // From a newer version.
    }
    widget.load().then((p) {
      if (mounted) setState(() => _places = p);
    }, onError: (Object _) {});
  }

  @override
  bool get hasMap => false;

  @override
  void onRows(List<Map<String, dynamic>> rows) {
    final n = _tasks?.length ?? 0;
    _rows = [
      for (final r in rows)
        if (r case {
          'participantId': final String who,
          'round': final num round,
          'answer': final Map<String, dynamic> answer,
        } when round >= 0 && round < n)
          (
            who: who,
            task: round.toInt(),
            score: (r['score'] as num? ?? 0).round(),
            off: (r['distanceM'] as num?)?.round(),
            answer: answer,
          ),
    ];
  }

  /// Each student's points over all the tasks; one not answered yet earns nothing.
  List<({String who, int points, int done})> get _students {
    final by = <String, List<SpinRow>>{};
    for (final r in _rows) {
      (by[r.who] ??= []).add(r);
    }
    return [
      for (final MapEntry(:key, :value) in by.entries)
        (who: key, points: (value.fold(0, (a, r) => a + r.score) / _tasks!.length).round(), done: value.length),
    ]..sort((a, b) => b.points.compareTo(a.points));
  }

  static int? _average(Iterable<SpinRow> rows) =>
      rows.isEmpty ? null : (rows.fold(0, (a, r) => a + r.score) / rows.length).round();

  @override
  List<LatLng> get fitPoints => const [];
  @override
  int get answerCount => _rows.length;
  @override
  int get shownCount => _rows.map((r) => r.who).toSet().length;

  /// What a student answered, in words.
  String _said(Map<String, dynamic> answer) => switch (answer) {
    {'kmh': final num kmh} => s.f('spin_kmh', [kmh]),
    {'lat': final num lat, 'lon': final num _} =>
      '${latitudeText(s, lat.toDouble())}, ${s.f('spin_kmh', [kmhAt(lat.toDouble()).round()])}',
    {'order': final List<dynamic> order} => order.map((id) => _places[id]?.name(lang) ?? id).join(' > '),
    _ => '',
  };

  String _csv(Object v) => '"${'$v'.replaceAll('"', '""')}"';

  @override
  String exportCsv() {
    final out = StringBuffer('\uFEFFnickname,number,task,answer,off_kmh,score\r\n');
    for (final r in _rows) {
      out.write(
        '${_csv(nickname(r.who, lang))},${r.task + 1},${_csv(_tasks![r.task].text(s, _places))},'
        '${_csv(_said(r.answer))},${r.off ?? ''},${r.score}\r\n',
      );
    }
    return out.toString();
  }

  @override
  String exportGeoJson() => jsonEncode({'type': 'FeatureCollection', 'features': []});

  @override
  List<Widget> mapLayers() => const [];
  @override
  List<Widget> mapOverlays() => const [];

  @override
  Widget panel() {
    final tasks = _tasks;
    if (tasks == null) return Center(child: Text(s['session_unreadable']));
    final text = Theme.of(context).textTheme, students = _students, average = _average(_rows);
    final kinds = [
      for (final k in SpinKind.values)
        if (_average(_rows.where((r) => tasks[r.task].kind == k)) case final a?) (kind: k, average: a),
    ]..sort((a, b) => a.average.compareTo(b.average));
    final good = _rows.where((r) => r.score >= spinGood).length;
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
              key: const Key('spin_summary'),
            ),
            if (_rows.isNotEmpty) ...[
              Text(s.f('rivers_good_n', [good, _rows.length - good])),
              Text(s['rivers_good_note'], style: text.bodySmall),
            ],
            SwitchListTile(
              key: const Key('spin_open'),
              contentPadding: EdgeInsets.zero,
              title: Text(s['spin_open']),
              subtitle: Text(s['rivers_open_hint']),
              value: _open,
              onChanged: (v) => setState(() => _open = v),
            ),
            if (_open)
              for (final (i, t) in tasks.indexed)
                ListTile(
                  key: Key('spin_task_$i'),
                  dense: true,
                  title: Text('${i + 1}. ${t.text(s, _places)}'),
                  subtitle: Text(t.answer(s, _places)),
                  trailing: switch (_average(_rows.where((r) => r.task == i))) {
                    final a? => score(a),
                    _ => null,
                  },
                ),
            if (kinds.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(s['spin_hardest'], style: text.titleMedium),
              for (final k in kinds)
                ListTile(
                  key: Key('spin_term_${k.kind.name}'),
                  dense: true,
                  title: Text(s['spin_kind_${k.kind.name}']),
                  trailing: score(k.average),
                ),
            ],
            const SizedBox(height: 12),
            Text(s['order_total'], style: text.titleMedium),
            if (students.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(s['order_nobody'])),
            for (final (i, r) in students.indexed)
              ListTile(
                key: Key('spin_total_$i'),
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
