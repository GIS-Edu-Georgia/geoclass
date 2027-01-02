import 'package:flutter/material.dart';

import '../a11y.dart';
import '../l10n.dart';
import '../map_credit.dart';
import 'river_map_view.dart' show riverCredit;
import 'river_tasks.dart';

/// The teacher chooses the mode, "Find it on the map" or "Follow the drop", and sets it: which rivers, what is asked,
/// how many tasks and how strict. The server draws the questions.
class RiversSetupPage extends StatefulWidget {
  final S s;
  const RiversSetupPage({super.key, required this.s});
  @override
  State<RiversSetupPage> createState() => _RiversSetupPageState();
}

class _RiversSetupPageState extends State<RiversSetupPage> {
  bool _drop = false, _own = false;
  String? _system;
  final _kinds = {...findKinds};
  int _count = 10, _drops = 5;
  String _level = 'normal';
  bool _names = true, _show = true;

  S get s => widget.s;

  bool _can(RiverKind k) => k != RiverKind.divide || _system == null;
  List<String> get _asked => [
    for (final k in findKinds)
      if (_kinds.contains(k) && _can(k)) k.name,
  ];

  /// There is one divide on the map, so by itself it makes one task.
  int get _tasks => _asked.length == 1 && _asked.single == 'divide' ? 1 : _count;

  void _done() => Navigator.pop(context, {
    'rivers': {
      'mode': _drop ? 'drop' : 'find',
      'system': _system,
      if (_drop) 'by': _own ? 'student' : 'game' else 'kinds': _asked,
      'count': _drop ? _drops : _tasks,
      'level': _level,
      'names': _names,
      'show': _show,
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
                  onPressed: !_drop && _asked.isEmpty ? null : _done,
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
                Segments<bool>(
                  segments: [
                    ButtonSegment(value: false, label: Text(s['rivers_mode_find'])),
                    ButtonSegment(value: true, label: Text(s['rivers_mode_drop'])),
                  ],
                  selected: {_drop},
                  onSelectionChanged: (v) => setState(() => _drop = v.single),
                ),
                const SizedBox(height: 8),
                Text(s[_drop ? 'rivers_how_drop' : 'rivers_how'], style: text.bodyMedium),
                _title('rivers_area'),
                _chips<String?>(
                  'system',
                  {null: s['rivers_all'], for (final r in riverSystems) r.id: s.lang == 'ka' ? r.ka : r.en},
                  _system,
                  (v) => _system = v,
                ),
                if (_drop) ...[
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
                if (_drop)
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
                Text(s[_drop ? 'rivers_drop_level_hint' : 'rivers_level_hint'], style: text.bodyMedium),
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
                const MapCredit([riverCredit], alignment: WrapAlignment.start),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
