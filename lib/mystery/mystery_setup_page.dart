import 'package:flutter/material.dart';

import '../a11y.dart';
import '../l10n.dart';
import '../map_credit.dart';
import 'mystery.dart';
import 'mystery_pick.dart';
import 'mystery_screen_page.dart';

const mysteryCredits = <Credit>[
  (text: 'GeoNames (CC BY 4.0)', url: 'https://www.geonames.org/'),
  (text: 'Natural Earth', url: 'https://www.naturalearthdata.com/about/terms-of-use/'),
  (text: 'RESOLVE Ecoregions 2017 (CC BY 4.0)', url: 'https://ecoregions.appspot.com/'),
  (text: 'UNESCO World Heritage Centre (CC BY-SA 4.0)', url: 'https://data.unesco.org/explore/dataset/whc001/'),
];

/// The teacher sets the game: the teams, the rounds, and the countries, by chance or chosen. For one
/// screen it opens the game and nothing is sent or stored; for phones it gives back the settings of the session.
class MysterySetupPage extends StatefulWidget {
  final S s;
  final bool screen;
  const MysterySetupPage({super.key, required this.s, this.screen = true});
  @override
  State<MysterySetupPage> createState() => _MysterySetupPageState();
}

class _MysterySetupPageState extends State<MysterySetupPage> {
  final _names = [TextEditingController(), TextEditingController()];
  int _rounds = 5;
  bool _random = true;
  List<String> _chosen = [];
  bool _busy = false;

  S get s => widget.s;

  @override
  void dispose() {
    for (final c in _names) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _with(Future<void> Function(List<MysteryCountry> all) then) async {
    setState(() => _busy = true);
    try {
      final all = await loadMystery();
      if (mounted) await then(all);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s['mystery_failed'])));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _choose() => _with((all) async {
    final chosen = await showDialog<List<String>>(
      context: context,
      builder: (_) => MysteryPick(
        s: s,
        title: s['mystery_choose'],
        names: {for (final c in all) c.id: (ka: c.ka, en: c.en)},
        most: mysteryMaxRounds,
        chosen: _chosen,
      ),
    );
    if (chosen != null && mounted) setState(() => _chosen = chosen);
  });

  List<String> get _teams => [
    for (final (i, c) in _names.indexed) c.text.trim().isEmpty ? s.f('mystery_team', [i + 1]) : c.text.trim(),
  ];

  /// By chance, the server draws the countries itself.
  void _done() => Navigator.pop(context, {
    'mystery': {'teams': _teams, if (_random) 'rounds': _rounds else 'secrets': _chosen},
  });

  Future<void> _play() => _with((all) async {
    final secrets = _random ? pickSecrets(all, _rounds) : [for (final id in _chosen) all.firstWhere((c) => c.id == id)];
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MysteryScreenPage(s: s, teams: _teams, secrets: secrets, all: all),
      ),
    );
  });

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(s['game_mystery'])),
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
                  key: const Key('mystery_play'),
                  onPressed: _busy || (!_random && _chosen.isEmpty) ? null : (widget.screen ? _play : _done),
                  icon: Icon(widget.screen ? Icons.play_arrow : Icons.check),
                  label: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text(s[widget.screen ? 'duel_play' : 'create']),
                  ),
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
              Text(s['mystery_how'], style: text.bodyMedium),
              const SizedBox(height: 8),
              Text(s['mystery_points'], style: text.bodyMedium),
              _title(s['mystery_teams']),
              for (final (i, c) in _names.indexed)
                Padding(
                  key: ObjectKey(c),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextField(
                    key: Key('mystery_name_$i'),
                    controller: c,
                    maxLength: 30,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      hintText: s.f('mystery_team', [i + 1]),
                      counterText: '',
                      isDense: true,
                      border: const OutlineInputBorder(),
                      suffixIcon: _names.length <= mysteryMinTeams
                          ? null
                          : IconButton(
                              key: Key('mystery_remove_$i'),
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
                  key: const Key('mystery_add'),
                  onPressed: _names.length >= mysteryMaxTeams
                      ? null
                      : () => setState(() => _names.add(TextEditingController())),
                  icon: const Icon(Icons.group_add_outlined),
                  label: Text(s['mystery_team_add']),
                ),
              ),
              Text(s[widget.screen ? 'mystery_names_note' : 'mystery_names_note_phones'], style: text.bodySmall),
              _title(s['mystery_country']),
              Segments<bool>(
                segments: [
                  ButtonSegment(value: true, label: Text(s['mystery_random'])),
                  ButtonSegment(value: false, label: Text(s['mystery_chosen'])),
                ],
                selected: {_random},
                onSelectionChanged: (v) => setState(() => _random = v.single),
              ),
              if (_random) ...[
                _title(s['mystery_rounds']),
                Row(
                  children: [
                    IconButton.outlined(
                      key: const Key('mystery_fewer'),
                      tooltip: s['mystery_fewer'],
                      onPressed: _rounds > 1 ? () => setState(() => _rounds--) : null,
                      icon: const Icon(Icons.remove),
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 64),
                      child: Live(
                        child: Text(
                          '$_rounds',
                          key: const Key('mystery_rounds'),
                          textAlign: TextAlign.center,
                          style: text.headlineSmall,
                        ),
                      ),
                    ),
                    IconButton.outlined(
                      key: const Key('mystery_more'),
                      tooltip: s['mystery_more'],
                      onPressed: _rounds < mysteryMaxRounds ? () => setState(() => _rounds++) : null,
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
              ] else ...[
                const SizedBox(height: 12),
                Text(s['mystery_chosen_hint']),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const Key('mystery_choose'),
                    onPressed: _busy ? null : _choose,
                    icon: const Icon(Icons.checklist),
                    label: Text(_chosen.isEmpty ? s['mystery_choose'] : s.f('mystery_chosen_n', [_chosen.length])),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              const MapCredit(mysteryCredits, alignment: WrapAlignment.start),
            ],
          ),
        ),
      ),
    );
  }
}
