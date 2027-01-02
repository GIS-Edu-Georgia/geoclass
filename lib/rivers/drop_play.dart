import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../a11y.dart';
import '../games/game.dart';
import 'drop.dart';
import 'river_data.dart';
import 'river_map_page.dart';
import 'river_map_view.dart';
import 'river_round.dart';
import 'river_tasks.dart';

/// "Follow the drop": a drop falls on the relief, where the game or the student puts it. The student says which sea
/// its water ends in and by which rivers; then the drop runs its way on the map.
class DropPlay extends StatefulWidget {
  final PlayContext ctx;
  final Future<RiverData> Function() load;
  final Future<DropPlaces> Function() loadPlaces;
  const DropPlay({super.key, required this.ctx, this.load = loadRiverData, this.loadPlaces = loadDropPlaces});
  @override
  State<DropPlay> createState() => _DropPlayState();
}

class _DropPlayState extends RiverRoundState<DropPlay> {
  static const _extra = {'easy': 2, 'normal': 4, 'hard': 7};

  List<RiverTask> _tasks = const [];
  late DropPlaces _places;
  late int _more;

  /// The student's own place, and whether it is settled.
  Offset? _own;
  bool _put = false;
  Sea? _sea;
  List<River> _way = const [];

  @override
  PlayContext get ctx => widget.ctx;
  @override
  int get count => _tasks.length;

  @override
  void read(Map<String, dynamic> settings) {
    if (settings['mode'] != 'drop') throw const FormatException();
    _tasks = RiverTask.ofSession(settings);
    _more = _extra[settings['level']]!;
  }

  @override
  Future<RiverData> load() async {
    final (data, places) = await (widget.load(), widget.loadPlaces()).wait;
    _places = places;
    for (final t in _tasks) {
      if (t.place case final p?) {
        if (_wayAt(data, data.toCells(p.longitude, p.latitude)) == null) throw const FormatException();
      }
    }
    return data;
  }

  @override
  String taskText(int i, RiverData data) {
    final way = i == at && !answered ? null : replies[i]?['way'] as List?;
    // In the list at the end each drop goes by its first river.
    return at < count || way == null ? _tasks[i].text(s, data) : _names(_rivers(data, way));
  }

  @override
  void fresh() {
    _own = _sea = null;
    _put = false;
    _way = const [];
  }

  River? _systemOf(RiverData data) => system == null ? null : data.byId(system!);

  List<River>? _wayAt(RiverData data, Offset cells) {
    final p = placeOn(data, cells);
    return _places.way(data, p.lat, p.lon, least: least, system: _systemOf(data));
  }

  Offset? _drop(RiverData data) {
    if (answered) {
      final a = sent[at];
      return data.toCells((a['lon'] as num).toDouble(), (a['lat'] as num).toDouble());
    }
    final p = _tasks[at].place;
    return p == null ? _own : data.toCells(p.longitude, p.latitude);
  }

  List<River> _rivers(RiverData data, List<dynamic> ids) => [for (final id in ids) ?data.byId('$id')];
  String _names(List<River> way) => way.map((r) => r.name(s.lang)).join(' > ');
  String _seaName(Object? sea) => s['rivers_${sea is Sea ? sea.name : sea}'];

  // --- The answer ---

  void _touch(RiverData data, RiverTouch t) {
    if (answered || busy) return;
    if (_tasks[at].place == null && !_put) {
      final p = placeOn(data, t.at);
      final sure = _places.near(data, p.lat, p.lon, least: least, system: _systemOf(data));
      final own = sure == null ? null : data.toCells(sure.lon, sure.lat), way = own == null ? null : _wayAt(data, own);
      final used = [
        for (final a in sent)
          ?_wayAt(data, data.toCells((a['lon'] as num).toDouble(), (a['lat'] as num).toDouble()))?.first,
      ];
      setState(() {
        error = way == null ? s['rivers_bad_place'] : (used.contains(way.first) ? s['rivers_drop_used'] : null);
        _own = error == null ? own : null;
      });
      return;
    }
    if (t.river case final r?) _toggle(r);
  }

  void _toggle(River r) => setState(() {
    error = null;
    _way = _way.contains(r) ? [..._way.where((x) => x != r)] : [..._way, r];
  });

  @override
  bool get canHint => _tasks[at].place != null || _put;

  @override
  String hint(RiverData data) => s.f('rivers_hint_drop', [_first(data)!.name(s.lang)]);

  /// The river the water of the drop comes to first.
  River? _first(RiverData data) => switch (_drop(data)) {
    final d? => _wayAt(data, d)?.first,
    _ => null,
  };

  @override
  Map<String, dynamic>? draft(RiverData data) {
    if (!canHint || _sea == null || _way.isEmpty || _way.length > 12) return null;
    final given = _tasks[at].place, own = placeOn(data, _drop(data)!);
    return {
      'lat': given?.latitude ?? own.lat,
      'lon': given?.longitude ?? own.lon,
      'sea': _sea!.name,
      'way': [for (final r in _way) r.id],
    };
  }

  // --- After the answer ---

  @override
  bool get cardTellsWay => false;

  /// The river the drop comes to first.
  @override
  River? about(RiverData data) => _rivers(data, reply!['way'] as List).firstOrNull;

  @override
  List<String> explanation(RiverData data) {
    final a = sent[at], right = _rivers(data, reply!['way'] as List), sea = reply!['sea'];
    final full = [...right, ...data.wayDown(right.last).skip(1)], said = _rivers(data, a['way'] as List);
    final over = full.where((r) => r.mouth == EndKind.border).firstOrNull;
    return [
      if (a['sea'] == sea)
        s.f('rivers_drop_sea_right', [_seaName(sea)])
      else
        s.f('rivers_drop_sea_wrong', [_seaName(sea), _seaName(a['sea'])]),
      s.f('rivers_way', ['${_names(full)} > ${_seaName(sea)}']),
      if (!listEquals(said, right)) s.f('rivers_drop_yours', [_names(said)]),
      if (over != null) s.f('rivers_drop_abroad', [over.name(s.lang)]),
      if (system == null) s['rivers_drop_divide'],
    ];
  }

  // --- The page ---

  /// Worked out once for a place: the map is built again at every touch.
  (Offset, List<Offset>)? _route;
  List<Offset> _routeOf(RiverData data, Offset drop) {
    if (_route?.$1 != drop) _route = (drop, data.fall(drop, until: _systemOf(data)) ?? const []);
    return _route!.$2;
  }

  @override
  Widget map(RiverData data) {
    final drop = _drop(data), told = answered && reply != null;
    return RiverMapView(
      key: view,
      data: data,
      s: s,
      system: _systemOf(data),
      flat: flat,
      names: names || told,
      basin: false,
      ends: false,
      divide: told && system == null,
      shortest: least,
      joined: true,
      joinedUp: hinted && canHint ? [?_first(data)] : const [],
      mine: told ? const [] : _way,
      drop: drop,
      route: told && drop != null ? _routeOf(data, drop) : const [],
      onTouch: (t) => _touch(data, t),
      onSlow: slow,
    );
  }

  @override
  List<Widget> asking(RiverData data) {
    final text = Theme.of(context).textTheme, drop = _drop(data);
    Widget title(String key) => Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 6),
      child: Semantics(header: true, child: Text(s[key], style: text.titleSmall)),
    );
    if (_tasks[at].place == null && !_put) {
      return [
        Text(s[drop == null ? 'rivers_drop_put' : 'rivers_move']),
        const SizedBox(height: 8),
        FilledButton(
          key: const Key('rivers_drop_here'),
          onPressed: drop == null ? null : () => setState(() => _put = true),
          child: Text(s['rivers_drop_here']),
        ),
      ];
    }
    final names = offered(data, _wayAt(data, drop!)!, drop, _more, least: least, system: _systemOf(data));
    return [
      if (_tasks[at].place == null)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const Key('rivers_drop_move'),
            onPressed: () => setState(fresh),
            icon: const Icon(Icons.undo),
            label: Text(s['rivers_drop_move']),
          ),
        ),
      title('rivers_drop_sea'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final sea in Sea.values)
            ChoiceChip(
              key: Key('rivers_sea_${sea.name}'),
              label: Text(_seaName(sea)),
              selected: _sea == sea,
              onSelected: (_) => setState(() => _sea = sea),
            ),
        ],
      ),
      title('rivers_drop_way'),
      Text(s['rivers_drop_way_hint']),
      if (_systemOf(data) case final r?) Text(s.f('rivers_drop_until', [r.name(s.lang)])),
      const SizedBox(height: 8),
      if (_way.isNotEmpty) ...[
        Live(
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (i, r) in _way.indexed)
                InputChip(
                  key: Key('rivers_way_$i'),
                  label: Text('${i + 1}. ${r.name(s.lang)}'),
                  selected: true,
                  showCheckmark: false,
                  deleteButtonTooltipMessage: s.f('rivers_drop_remove', [r.name(s.lang)]),
                  onDeleted: () => _toggle(r),
                ),
            ],
          ),
        ),
        const Divider(),
      ],
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final r in names)
            if (!_way.contains(r))
              ActionChip(
                key: Key('rivers_offer_${r.id}'),
                avatar: const Icon(Icons.add),
                label: Text(r.name(s.lang)),
                onPressed: () => _toggle(r),
              ),
        ],
      ),
      const SizedBox(height: 12),
      FilledButton(
        key: const Key('rivers_answer'),
        onPressed: _sea == null || _way.isEmpty || _way.length > 12 || busy ? null : () => send(draft(data)!),
        child: Text(s['rivers_answer']),
      ),
    ];
  }
}
