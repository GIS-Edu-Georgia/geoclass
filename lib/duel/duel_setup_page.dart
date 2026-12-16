import 'package:flutter/material.dart';

import '../l10n.dart';
import '../map_credit.dart';
import 'duel.dart';
import 'duel_answers_page.dart';
import 'duel_page.dart';

/// The teacher sets the duel: who plays, how long each clock runs and on which map. Nothing is sent or stored.
class DuelSetupPage extends StatefulWidget {
  final S s;
  final String lang;
  const DuelSetupPage({super.key, required this.s, required this.lang});
  @override
  State<DuelSetupPage> createState() => _DuelSetupPageState();
}

class _DuelSetupPageState extends State<DuelSetupPage> {
  final _names = [TextEditingController(), TextEditingController()];
  int _seconds = 45;
  String _map = 'world';
  bool _small = false;
  bool _opening = false;

  S get s => widget.s;

  @override
  void dispose() {
    for (final c in _names) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _play() async {
    setState(() => _opening = true);
    try {
      final code = DuelCode.random(_map, _small && !duelGeorgiaMaps.contains(_map));
      final map = await DuelMap.load(code.map, small: code.small);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DuelPage(
            s: s,
            lang: widget.lang,
            names: [
              for (final (i, c) in _names.indexed) c.text.trim().isEmpty ? s.f('duel_player', [i + 1]) : c.text.trim(),
            ],
            seconds: _seconds,
            map: map,
            code: code,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _maps(List<String> maps) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final m in maps)
        ChoiceChip(
          key: Key('duel_map_$m'),
          label: Text(s['duel_map_$m']),
          selected: _map == m,
          onSelected: (_) => setState(() => _map = m),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final georgia = duelGeorgiaMaps.contains(_map);
    return Scaffold(
      appBar: AppBar(title: Text(s['game_duel'])),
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
                  key: const Key('duel_play'),
                  onPressed: _opening ? null : _play,
                  icon: const Icon(Icons.play_arrow),
                  label: Padding(padding: const EdgeInsets.all(10), child: Text(s['duel_play'])),
                ),
              ),
            ),
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(s['duel_how'], style: text.bodyMedium),
              const SizedBox(height: 16),
              Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  key: const Key('duel_answers'),
                  leading: const Icon(Icons.phone_android),
                  title: Text(s['duel_answers']),
                  subtitle: Text(s['duel_answers_hint']),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DuelAnswersPage(s: s, lang: widget.lang),
                    ),
                  ),
                ),
              ),
              _title(s['duel_players']),
              for (final (i, c) in _names.indexed)
                Padding(
                  key: ObjectKey(c),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextField(
                    key: Key('duel_name_$i'),
                    controller: c,
                    maxLength: 30,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      hintText: s.f('duel_player', [i + 1]),
                      counterText: '',
                      isDense: true,
                      border: const OutlineInputBorder(),
                      suffixIcon: _names.length <= 2
                          ? null
                          : IconButton(
                              key: Key('duel_remove_$i'),
                              tooltip: s['delete'],
                              icon: const Icon(Icons.close),
                              onPressed: () {
                                setState(() => _names.removeAt(i));
                                WidgetsBinding.instance.addPostFrameCallback((_) => c.dispose());
                              },
                            ),
                    ),
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('duel_add'),
                  onPressed: _names.length >= duelMaxPlayers
                      ? null
                      : () => setState(() => _names.add(TextEditingController())),
                  icon: const Icon(Icons.person_add_alt),
                  label: Text(s['duel_add']),
                ),
              ),
              Text(s['duel_names_note'], style: text.bodySmall),
              _title(s['duel_seconds']),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in duelSeconds)
                    ChoiceChip(
                      key: Key('duel_seconds_$t'),
                      label: Text('$t'),
                      selected: _seconds == t,
                      onSelected: (_) => setState(() => _seconds = t),
                    ),
                ],
              ),
              _title(s['duel_world']),
              _maps(duelWorldMaps),
              _title(s['duel_georgia']),
              _maps(duelGeorgiaMaps),
              if (!georgia)
                SwitchListTile(
                  key: const Key('duel_small'),
                  contentPadding: const EdgeInsets.only(top: 12),
                  title: Text(s['duel_small']),
                  subtitle: Text(s['duel_small_hint']),
                  value: _small,
                  onChanged: (v) => setState(() => _small = v),
                ),
              const SizedBox(height: 16),
              MapCredit(duelCredits(georgia), alignment: WrapAlignment.start),
            ],
          ),
        ),
      ),
    );
  }
}
