import 'package:flutter/material.dart';

import '../l10n.dart';
import 'mystery.dart';

/// Names to choose from, with a search in both languages, so spelling costs nobody a point. One is chosen, or up to
/// [most] of them in the order they are pressed. Gives the chosen English names or codes back, or null.
class MysteryPick extends StatefulWidget {
  final S s;
  final String title;
  final String? note;
  final Map<String, MysteryName> names;
  final int most;
  final List<String> chosen;
  const MysteryPick({
    super.key,
    required this.s,
    required this.title,
    this.note,
    required this.names,
    this.most = 1,
    this.chosen = const [],
  });

  @override
  State<MysteryPick> createState() => _MysteryPickState();
}

class _MysteryPickState extends State<MysteryPick> {
  late final _chosen = [...widget.chosen];
  String _search = '';

  S get s => widget.s;
  String _label(MysteryName n) => s.lang == 'ka' ? n.ka : n.en;

  void _press(String id) => setState(() {
    if (_chosen.remove(id)) return;
    if (widget.most == 1) _chosen.clear();
    if (_chosen.length < widget.most) _chosen.add(id);
  });

  @override
  Widget build(BuildContext context) {
    final found = [
      for (final e in widget.names.entries)
        if (e.value.ka.contains(_search) || e.value.en.toLowerCase().contains(_search)) e,
    ]..sort((a, b) => _label(a.value).compareTo(_label(b.value)));
    final many = widget.most > 1;
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 700),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
              if (widget.note case final note?) Text(note, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 8),
              TextField(
                key: const Key('mystery_search'),
                autofocus: true,
                decoration: InputDecoration(
                  labelText: s['search'],
                  prefixIcon: const Icon(Icons.search),
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _search = v.trim().toLowerCase()),
              ),
              Expanded(
                child: found.isEmpty
                    ? Center(child: Text(s['mystery_none']))
                    : ListView.builder(
                        itemCount: found.length,
                        itemBuilder: (context, i) {
                          final MapEntry(key: id, value: name) = found[i];
                          final at = _chosen.indexOf(id);
                          return ListTile(
                            key: Key('mystery_pick_$id'),
                            dense: true,
                            title: Text(_label(name), style: const TextStyle(fontSize: 16)),
                            selected: at >= 0,
                            trailing: at < 0
                                ? null
                                : many
                                ? Text('${at + 1}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))
                                : const Icon(Icons.check_circle),
                            onTap: () => _press(id),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 8),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: 8,
                overflowAlignment: OverflowBarAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.pop(context), child: Text(s['cancel'])),
                  FilledButton(
                    key: const Key('mystery_pick_ok'),
                    onPressed: _chosen.isEmpty ? null : () => Navigator.pop(context, _chosen),
                    child: Text(
                      many
                          ? s.f('mystery_chosen_n', [_chosen.length])
                          : [s['mystery_answer'], for (final id in _chosen) _label(widget.names[id]!)].join(': '),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
