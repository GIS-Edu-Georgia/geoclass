import 'package:flutter/material.dart';

import '../games/game.dart';
import 'river_data.dart';
import 'river_map_page.dart';
import 'river_map_view.dart';
import 'river_round.dart';
import 'river_tasks.dart';

/// "Find it on the map": each task is answered by a touch. Until "Answer" is pressed the mark can be moved; after it
/// the right place and a short explanation are shown, unless the session is a test.
class RiversPlay extends StatefulWidget {
  final PlayContext ctx;
  final Future<RiverData> Function() load;
  const RiversPlay({super.key, required this.ctx, this.load = loadRiverData});
  @override
  State<RiversPlay> createState() => _RiversPlayState();
}

class _RiversPlayState extends RiverRoundState<RiversPlay> {
  List<RiverTask> _tasks = const [];
  Offset? _mark;

  @override
  PlayContext get ctx => widget.ctx;
  @override
  int get count => _tasks.length;

  @override
  void read(Map<String, dynamic> settings) {
    if (settings['mode'] != 'find') throw const FormatException();
    _tasks = RiverTask.listOf(settings['tasks']);
  }

  @override
  Future<RiverData> load() async {
    final data = await widget.load();
    if (_tasks.any((t) => t.river != null && data.byId(t.river!) == null)) throw const FormatException();
    return data;
  }

  @override
  String taskText(int i, RiverData data) => _tasks[i].text(s, data);

  @override
  void fresh() => _mark = null;

  void _touch(RiverTouch t) {
    if (answered || busy) return;
    final kind = _tasks[at].kind;
    // A river is meant by touching it; a source, a mouth or the divide by the place itself.
    final line = kind == RiverKind.tributary || kind == RiverKind.main;
    setState(() {
      _mark = line ? t.onRiver ?? t.at : t.at;
      error = null;
    });
  }

  @override
  Map<String, dynamic>? draft(RiverData data) {
    if (_mark == null) return null;
    final p = placeOn(data, _mark!);
    return {'lat': p.lat, 'lon': p.lon};
  }

  /// The river asked about is shown, or where to look for the right one.
  @override
  String hint(RiverData data) {
    final task = _tasks[at], river = task.of(data);
    String letter(River r) => r.name(s.lang).characters.first;
    return switch (task.kind) {
      RiverKind.main => s.f('rivers_hint_main', [letter(data.rivers[river!.to!])]),
      RiverKind.tributary => s.f('rivers_hint_tributary', [
        river!.name(s.lang),
        letter(data.tributaries(river).reduce((a, b) => b.km > a.km ? b : a)),
      ]),
      RiverKind.divide => s['rivers_hint_divide'],
      _ => s.f('rivers_hint_river', [river!.name(s.lang)]),
    };
  }

  /// The two great rivers on either side of the divide.
  List<River> _sides(RiverData data) => [for (final x in riverSystems.take(2)) ?data.byId(x.id)];

  // --- After the answer ---

  List<River> _right(RiverData data) => [
    for (final id in (reply?['right'] as List? ?? const []).cast<String>()) ?data.byId(id),
  ];

  @override
  String term(int i) => s['rivers_kind_${_tasks[i].kind.name}'];

  /// The river found, or the one asked about; the divide is no river.
  @override
  River? about(RiverData data) => switch (_tasks[at].kind) {
    RiverKind.divide => null,
    RiverKind.main || RiverKind.tributary => data.byId('${reply!['touched']}') ?? _right(data).firstOrNull,
    _ => _tasks[at].of(data),
  };

  @override
  List<RiverMark> mistakes(int i, RiverData data) => [...super.mistakes(i, data), ..._rightPlace(i, data)];

  List<RiverMark> _rightPlace(int i, RiverData data) => switch (_tasks[i].kind) {
    RiverKind.source => [(at: _tasks[i].of(data)!.line.first, right: true)],
    RiverKind.mouth => [(at: _tasks[i].of(data)!.line.last, right: true)],
    _ => const [],
  };

  List<RiverMark> _marks(RiverData data) {
    if (!answered) return [if (_mark case final m?) (at: m, right: false)];
    return [(at: placeOf(at, data), right: false), if (reply != null) ..._rightPlace(at, data)];
  }

  @override
  List<String> explanation(RiverData data) {
    final reply = this.reply!, task = _tasks[at], right = _right(data);
    final good = (reply['score'] as num? ?? 0) >= 100;
    final touched = switch (reply['touched']) {
      final String id => data.byId(id),
      _ => null,
    };
    final line = task.kind == RiverKind.tributary || task.kind == RiverKind.main;
    return [
      if (good) s['rivers_near'] else s.f('rivers_away', [((reply['m'] as num? ?? 0) / 1000).toStringAsFixed(1)]),
      if (line && touched != null && !good)
        touched.to != null
            ? s.f('rivers_touched_into', [touched.name(s.lang), data.rivers[touched.to!].name(s.lang)])
            : s.f('rivers_touched_sea', [
                touched.name(s.lang),
                s[touched.sea == Sea.black ? 'rivers_black' : 'rivers_caspian'],
              ]),
      if (right.isNotEmpty) s.f('rivers_right_ones', [right.take(5).map((r) => r.name(s.lang)).join(', ')]),
      s['rivers_about_${task.kind.name}'],
    ];
  }

  // --- The page ---

  @override
  Widget map(RiverData data) {
    final task = _tasks[at], open = !answered || reply == null;
    return RiverMapView(
      key: view,
      data: data,
      s: s,
      system: system == null ? null : data.byId(system!),
      // The river asked about is shown only where finding it is not the task.
      picked: task.kind == RiverKind.main || hinted || !open ? task.of(data) : null,
      joinedUp: hinted && task.kind == RiverKind.divide ? _sides(data) : const [],
      flat: flat,
      names: names || !open,
      named: task.of(data),
      basin: false,
      ends: false,
      divide: !open && task.kind == RiverKind.divide,
      shortest: least,
      marks: _marks(data),
      lit: open ? const [] : _right(data),
      onTouch: _touch,
      onSlow: slow,
    );
  }

  @override
  List<Widget> asking(RiverData data) => [
    Text(s[_mark == null ? 'rivers_touch' : 'rivers_move']),
    const SizedBox(height: 8),
    FilledButton(
      key: const Key('rivers_answer'),
      onPressed: _mark == null || busy ? null : () => send(draft(data)!),
      child: Text(s['rivers_answer']),
    ),
  ];
}
