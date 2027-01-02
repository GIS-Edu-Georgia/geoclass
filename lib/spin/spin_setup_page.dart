import 'package:flutter/material.dart';

import '../a11y.dart';
import '../l10n.dart';
import 'spin.dart';

/// The teacher chooses the kinds of task, how many and how strict. The server draws the tasks.
class SpinSetupPage extends StatefulWidget {
  final S s;
  const SpinSetupPage({super.key, required this.s});
  @override
  State<SpinSetupPage> createState() => _SpinSetupPageState();
}

class _SpinSetupPageState extends State<SpinSetupPage> {
  final _kinds = {...SpinKind.values};
  int _count = 10;
  String _level = 'normal';
  bool _lat = false, _show = true;

  S get s => widget.s;

  void _done() => Navigator.pop(context, {
    'spin': {
      'kinds': [
        for (final k in SpinKind.values)
          if (_kinds.contains(k)) k.name,
      ],
      'count': _count,
      'level': _level,
      'lat': _lat,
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
          key: Key('spin_${name}_$key'),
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
      appBar: AppBar(title: Text(s['game_spin'])),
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
                  key: const Key('spin_create'),
                  onPressed: _kinds.isEmpty ? null : _done,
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
                Text(s['spin_how'], style: text.bodyMedium),
                _title('spin_kinds'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final k in SpinKind.values)
                      FilterChip(
                        key: Key('spin_kind_${k.name}'),
                        label: Text(s['spin_kind_${k.name}']),
                        selected: _kinds.contains(k),
                        onSelected: (v) => setState(() => v ? _kinds.add(k) : _kinds.remove(k)),
                      ),
                  ],
                ),
                _title('rivers_count'),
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
                Text(s['spin_level_hint'], style: text.bodyMedium),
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
                Text(s[_show ? 'spin_learn_hint' : 'rivers_exam_hint'], style: text.bodyMedium),
                SwitchListTile(
                  key: const Key('spin_with_lat'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(s['spin_with_lat']),
                  value: _lat,
                  onChanged: (v) => setState(() => _lat = v),
                ),
                Text(s['spin_note'], style: text.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
