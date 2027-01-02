import 'package:flutter/material.dart';

import '../a11y.dart';
import '../l10n.dart';
import '../map_credit.dart';
import 'river_map_view.dart' show riverCredit;
import 'river_tasks.dart';

/// The teacher chooses the mode, "Find it on the map", "Follow the drop" or "Put the system together", and sets it:
/// which rivers, what is asked, how many tasks, how strict, with a hint or not and in how much time. The server draws the questions.
class RiversSetupPage extends StatefulWidget {
  final S s;
  const RiversSetupPage({super.key, required this.s});
  @override
  State<RiversSetupPage> createState() => _RiversSetupPageState();
}

class _RiversSetupPageState extends State<RiversSetupPage> {
  String _mode = 'find';
  bool _own = false, _area = true;
  String? _system;
  final _kinds = {...findKinds};
  int _count = 10, _drops = 5, _systems = 3;
  String _level = 'normal';
  bool _names = true, _show = true, _hints = false;
  int? _minutes;

  S get s => widget.s;

  bool get _find => _mode == 'find';

  bool _can(RiverKind k) => k != RiverKind.divide || _system == null;
  List<String> get _asked => [
    for (final k in findKinds)
      if (_kinds.contains(k) && _can(k)) k.name,
  ];

  /// There is one divide on the map, so by itself it makes one task.
  int get _tasks => _asked.length == 1 && _asked.single == 'divide' ? 1 : _count;

  void _done() => Navigator.pop(context, {
    'rivers': {
      'mode': _mode,
      'system': _system,
      ...switch (_mode) {
        'drop' => {'by': _own ? 'student' : 'game', 'count': _drops},
        'build' => {'area': _area, 'count': _systems},
        _ => {'kinds': _asked, 'count': _tasks},
      },
      'level': _level,
      'names': _names,
      'show': _show,
      if (_hints) 'hints': true,
      'minutes': ?_minutes,
    },
  });

  Widget _title(String key) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Semantics(header: true, child: Text(s[key], style: Theme.of(context).textTheme.titleMedium)),
  );

  Widget _chips<T>(String name, Map<T, String> choices, T now, ValueChanged<T> set) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final MapEntry(:key, :value) in choices.entries)
        ChoiceChip(
          key: Key('rivers_${name}_${key ?? 'all'}'),
          label: Text(value),
          selected: now == key,
          onSelected: (_) => setState(() => set(key)),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(s['game_rivers'])),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const Key('rivers_create'),
                  onPressed: _find && _asked.isEmpty ? null : _done,
                  icon: const Icon(Icons.check),
                  label: Padding(padding: const EdgeInsets.all(10), child: Text(s['create'])),
                ),
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                _title('rivers_mode'),
                _chips<String>(
                  'mode',
                  {
                    for (final m in const ['find', 'drop', 'build']) m: s['rivers_mode_$m'],
                  },
                  _mode,
                  (v) => _mode = v,
                ),
                const SizedBox(height: 8),
                Text(s[_find ? 'rivers_how' : 'rivers_how_$_mode'], style: text.bodyMedium),
                _title('rivers_area'),
                _chips<String?>(
                  'system',
                  {null: s['rivers_all'], for (final r in riverSystems) r.id: s.lang == 'ka' ? r.ka : r.en},
                  _system,
                  (v) => _system = v,
                ),
                if (_mode == 'build') ...[
                  const SizedBox(height: 16),
                  SwitchListTile(
                    key: const Key('rivers_build_area'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(s['rivers_build_area']),
                    subtitle: Text(s['rivers_build_area_hint']),
                    value: _area,
                    onChanged: (v) => setState(() => _area = v),
                  ),
                ] else if (_mode == 'drop') ...[
                  _title('rivers_drop_by'),
                  Segments<bool>(
                    segments: [
                      ButtonSegment(value: false, label: Text(s['rivers_drop_by_game'])),
                      ButtonSegment(value: true, label: Text(s['rivers_drop_by_student'])),
                    ],
                    selected: {_own},
                    onSelectionChanged: (v) => setState(() => _own = v.single),
                  ),
                  const SizedBox(height: 8),
                  Text(s[_own ? 'rivers_drop_by_student_hint' : 'rivers_drop_by_game_hint'], style: text.bodyMedium),
                ] else ...[
                  _title('rivers_kinds'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final k in findKinds)
                        FilterChip(
                          key: Key('rivers_kind_${k.name}'),
                          label: Text(s['rivers_kind_${k.name}']),
                          selected: _kinds.contains(k) && _can(k),
                          onSelected: _can(k) ? (v) => setState(() => v ? _kinds.add(k) : _kinds.remove(k)) : null,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(s['rivers_divide_all'], style: text.bodyMedium),
                ],
                _title('rivers_count'),
                if (_mode == 'build') ...[
                  _chips<int>(
                    'systems',
                    {
                      for (final n in const [1, 3, 5]) n: '$n',
                    },
                    _systems,
                    (v) => _systems = v,
                  ),
                  const SizedBox(height: 8),
                  Text(s['rivers_build_count_hint'], style: text.bodyMedium),
                ] else if (_mode == 'drop')
                  _chips<int>(
                    'drops',
                    {
                      for (final n in const [3, 5, 10]) n: '$n',
                    },
                    _drops,
                    (v) => _drops = v,
                  )
                else
                  _chips<int>(
                    'count',
                    {
                      for (final n in const [5, 10, 15]) n: '$n',
                    },
                    _count,
                    (v) => _count = v,
                  ),
                _title('rivers_level'),
                _chips<String>(
                  'level',
                  {
                    for (final l in const ['easy', 'normal', 'hard']) l: s['rivers_level_$l'],
                  },
                  _level,
                  (v) => _level = v,
                ),
                const SizedBox(height: 8),
                Text(s[_find ? 'rivers_level_hint' : 'rivers_${_mode}_level_hint'], style: text.bodyMedium),
                _title('rivers_type'),
                Segments<bool>(
                  segments: [
                    ButtonSegment(value: true, label: Text(s['rivers_learn'])),
                    ButtonSegment(value: false, label: Text(s['rivers_exam'])),
                  ],
                  selected: {_show},
                  onSelectionChanged: (v) => setState(() => _show = v.single),
                ),
                const SizedBox(height: 8),
                Text(s[_show ? 'rivers_learn_hint' : 'rivers_exam_hint'], style: text.bodyMedium),
                SwitchListTile(
                  key: const Key('rivers_with_names'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(s['rivers_with_names']),
                  value: _names,
                  onChanged: (v) => setState(() => _names = v),
                ),
                SwitchListTile(
                  key: const Key('rivers_hints'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(s['rivers_hints']),
                  subtitle: Text(s['rivers_hints_hint']),
                  value: _hints,
                  onChanged: (v) => setState(() => _hints = v),
                ),
                _title('mountains_time'),
                _chips<int?>(
                  'time',
                  {
                    null: s['mountains_time_none'],
                    for (final n in const [5, 10, 15, 20, 30]) n: s.f('mountains_minutes', [n]),
                  },
                  _minutes,
                  (v) => _minutes = v,
                ),
                const SizedBox(height: 8),
                Text(s['rivers_time_hint'], style: text.bodyMedium),
                const SizedBox(height: 16),
                const MapCredit([riverCredit], alignment: WrapAlignment.start),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
