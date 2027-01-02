import 'package:flutter/material.dart';

import '../a11y.dart';
import '../games/game.dart';
import 'river_data.dart';
import 'river_map_page.dart';
import 'river_map_view.dart';
import 'river_round.dart';
import 'river_tasks.dart';

/// "Put the system together": some rivers of one system on the relief. The student says which is the main one, joins
/// each of the others to the river it flows into and marks the boundary of the basin; then the water begins to run.
class BuildPlay extends StatefulWidget {
  final PlayContext ctx;
  final Future<RiverData> Function() load;
  const BuildPlay({super.key, required this.ctx, this.load = loadRiverData});
  @override
  State<BuildPlay> createState() => _BuildPlayState();
}

enum _Step { main, links, edge }

class _BuildPlayState extends RiverRoundState<BuildPlay> {
  /// As many corners as the server takes.
  static const _most = 60;

  List<RiverTask> _tasks = const [];
  late List<List<River>> _parts;
  late List<River> _mains;

  _Step _step = _Step.main;
  River? _main, _from;
  Map<River, River> _into = const {};
  List<Offset> _edge = const [];

  @override
  PlayContext get ctx => widget.ctx;
  @override
  int get count => _tasks.length;

  @override
  void read(Map<String, dynamic> settings) {
    if (settings['mode'] != 'build') throw const FormatException();
    _tasks = RiverTask.ofSession(settings);
  }

  @override
  Future<RiverData> load() async {
    final data = await widget.load();
    _parts = [for (final t in _tasks) t.parts(data)];
    _mains = [for (final t in _tasks) t.gatherer(data)];
    return data;
  }

  @override
  String taskText(int i, RiverData data) =>
      at < count ? _tasks[i].text(s, data) : s.f('rivers_build_of', [_mains[i].name(s.lang)]);

  @override
  void fresh() {
    _step = _Step.main;
    _main = _from = null;
    _into = const {};
    _edge = const [];
  }

  String _name(River r) => r.name(s.lang);
  bool get _told => answered && reply != null;

  /// The rivers still to be joined.
  List<River> get _left => [
    for (final r in _parts[at])
      if (r != _main && !_into.containsKey(r)) r,
  ];

  // --- The answer ---

  void _touch(RiverTouch t) {
    if (answered || busy) return;
    if (_step == _Step.edge) {
      if (_edge.length < _most) setState(() => _edge = [..._edge, t.at]);
    } else if (t.river case final r?) {
      _choose(r);
    }
  }

  void _choose(River r) => setState(() {
    final from = _from;
    if (_step == _Step.main) {
      _main = r;
      // What was joined before the main river was changed.
      _into = {..._into}..remove(r);
    } else if (from == null) {
      if (r != _main) _from = r;
    } else if (r == from) {
      _from = null;
    } else {
      _into = {..._into, from: r};
      _from = null;
    }
  });

  /// Only to the first two steps.
  @override
  bool get canHint => _step != _Step.edge;

  /// One link: of the longest tributary of the main river.
  @override
  String hint(RiverData data) {
    final main = _mains[at];
    final r = _parts[at].where((r) => r.to == main.index).reduce((a, b) => b.km > a.km ? b : a);
    return s.f('rivers_build_link', [_name(r), _name(main)]);
  }

  @override
  Map<String, dynamic>? draft(RiverData data, {bool edge = true}) {
    if (_main == null) return null;
    final p = placeOn(data, _main!.line.last);
    return {
      // An answer has one place: the end of the river taken for the main one.
      'lat': p.lat,
      'lon': p.lon,
      'main': _main!.id,
      'links': {for (final MapEntry(:key, :value) in _into.entries) key.id: value.id},
      'area': edge && _edge.length > 2
          ? [
              for (final c in _edge) [placeOn(data, c).lat, placeOn(data, c).lon],
            ]
          : null,
    };
  }

  // --- After the answer ---

  Map<River, River> _links(RiverData data, Object? raw) => {
    for (final MapEntry(:key, :value) in (raw as Map<String, dynamic>).entries) ?data.byId(key): ?data.byId('$value'),
  };

  @override
  River? about(RiverData data) => _mains[at];

  /// The mouths: of the river wrongly taken for the main one, and of those joined to a wrong one.
  @override
  List<RiverMark> mistakes(int i, RiverData data) {
    final said = data.byId('${sent[i]['main']}');
    final right = _links(data, replies[i]!['links']), mine = _links(data, sent[i]['links']);
    return [
      if (said != null && said != _mains[i]) (at: said.line.last, right: false),
      for (final e in right.entries)
        if (mine[e.key] != e.value && e.key != said) (at: e.key.line.last, right: false),
    ];
  }

  @override
  List<String> explanation(RiverData data) {
    final a = sent[at], main = _mains[at], said = data.byId('${a['main']}');
    final right = _links(data, reply!['links']), mine = _links(data, a['links']);
    final wrong = right.entries.where((e) => mine[e.key] != e.value);
    return [
      if (said == main)
        s.f('rivers_build_main_right', [_name(main)])
      else
        s.f('rivers_build_main_wrong', [_name(main), said == null ? '' : _name(said)]),
      s.f('rivers_build_links_right', [right.length - wrong.length, right.length]),
      for (final e in wrong) s.f('rivers_build_link', [_name(e.key), _name(e.value)]),
      if (reply!['common'] case final num common)
        a['area'] == null ? s['rivers_build_no_edge'] : s.f('rivers_build_common', [common.round()]),
    ];
  }

  // --- The page ---

  @override
  Widget map(RiverData data) {
    final main = _mains[at];
    final right = _told ? _links(data, reply!['links']) : const <River, River>{};
    final mine = answered ? _links(data, sent[at]['links']) : _into;
    final edge = !answered
        ? _edge
        : [
            for (final p in sent[at]['area'] as List? ?? const [])
              data.toCells(((p as List)[1] as num).toDouble(), (p[0] as num).toDouble()),
          ];
    return RiverMapView(
      key: view,
      data: data,
      s: s,
      // Its basin fills the view, but which of the rivers it is the view does not tell.
      system: main,
      only: _parts[at],
      flat: flat,
      names: names || _told,
      basin: false,
      ends: false,
      divide: false,
      // Which way the water runs is the answer.
      flow: _told,
      basinOf: _told && _tasks[at].area ? main : null,
      joinedUp: _told ? [main] : [?(answered ? null : _main), ...mine.keys],
      mine: _told
          ? [
              for (final MapEntry(:key, :value) in right.entries)
                if (mine[key] != value) key,
            ]
          : [?_from],
      lit: [
        for (final MapEntry(:key, :value) in right.entries)
          if (mine[key] == value) key,
      ],
      area: edge,
      onTouch: _touch,
      onSlow: slow,
    );
  }

  Widget _title(String key) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Semantics(header: true, child: Text(s[key], style: Theme.of(context).textTheme.titleSmall)),
  );

  Widget _chips(Iterable<River> rivers, {River? now}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final r in rivers)
          ChoiceChip(
            key: Key('rivers_part_${r.id}'),
            label: Text(_name(r)),
            selected: r == now,
            onSelected: (_) => _choose(r),
          ),
      ],
    ),
  );

  Widget _back(_Step to) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton.icon(
      key: const Key('rivers_build_back'),
      onPressed: () => setState(() {
        _from = null;
        _step = to;
      }),
      icon: const Icon(Icons.arrow_back),
      label: Text(s['rivers_build_back']),
    ),
  );

  @override
  List<Widget> asking(RiverData data) => switch (_step) {
    _Step.main => [
      _title('rivers_build_main'),
      Text(s['rivers_build_main_hint']),
      _chips(_parts[at], now: _main),
      FilledButton(
        key: const Key('rivers_build_next'),
        onPressed: _main == null ? null : () => setState(() => _step = _Step.links),
        child: Text(s['rivers_next']),
      ),
    ],
    _Step.links => _joining(data),
    _Step.edge => [
      _title('rivers_build_edge'),
      Live(child: Text(s.f('rivers_build_edge_hint', [_edge.length]))),
      if (_edge.isNotEmpty)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const Key('rivers_build_last'),
            onPressed: () => setState(() => _edge = _edge.sublist(0, _edge.length - 1)),
            icon: const Icon(Icons.undo),
            label: Text(s['rivers_build_last']),
          ),
        ),
      const SizedBox(height: 8),
      FilledButton(
        key: const Key('rivers_answer'),
        onPressed: _edge.length < 3 || busy ? null : () => send(draft(data)!),
        child: Text(s['rivers_answer']),
      ),
      if (_edge.length < 3)
        TextButton(
          key: const Key('rivers_build_skip'),
          onPressed: busy ? null : () => send(draft(data, edge: false)!),
          child: Text(s['rivers_build_skip']),
        ),
      _back(_Step.links),
    ],
  };

  List<Widget> _joining(RiverData data) {
    final from = _from, left = _left, more = _tasks[at].area;
    return [
      _title('rivers_build_links'),
      if (from != null) ...[
        Live(child: Text(s.f('rivers_build_into', [_name(from)]))),
        _chips(_parts[at].where((r) => r != from)),
        TextButton(
          key: const Key('rivers_build_cancel'),
          onPressed: () => setState(() => _from = null),
          child: Text(s['rivers_build_cancel']),
        ),
      ] else ...[
        Live(child: Text(s[left.isEmpty ? 'rivers_build_all' : 'rivers_build_from'])),
        if (left.isNotEmpty) _chips(left),
        if (_into.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final MapEntry(:key, :value) in _into.entries)
                  InputChip(
                    key: Key('rivers_link_${key.id}'),
                    label: Text(s.f('rivers_build_joined', [_name(key), _name(value)])),
                    selected: true,
                    showCheckmark: false,
                    deleteButtonTooltipMessage: s.f('rivers_build_undo', [_name(key)]),
                    onDeleted: () => setState(() => _into = {..._into}..remove(key)),
                  ),
              ],
            ),
          ),
        FilledButton(
          key: Key(more ? 'rivers_build_next' : 'rivers_answer'),
          onPressed: left.isNotEmpty || busy
              ? null
              : (more ? () => setState(() => _step = _Step.edge) : () => send(draft(data)!)),
          child: Text(s[more ? 'rivers_next' : 'rivers_answer']),
        ),
        _back(_Step.main),
      ],
    ];
  }
}
