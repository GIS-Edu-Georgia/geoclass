import 'package:flutter/material.dart';

import '../l10n.dart';
import '../map_credit.dart';
import 'zones.dart';
import 'zones_page.dart';

/// The level of "Which zone is it?", then the game, on this screen.
class ZonesSetupPage extends StatefulWidget {
  final S s;
  const ZonesSetupPage({super.key, required this.s});
  @override
  State<ZonesSetupPage> createState() => _ZonesSetupPageState();
}

class _ZonesSetupPageState extends State<ZonesSetupPage> {
  ZoneLevel _level = ZoneLevel.easy;
  S get s => widget.s;

  void _play() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ZonesPage(s: s, level: _level),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(s['game_zones'])),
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
                  key: const Key('zones_play'),
                  onPressed: _play,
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
              Text(s['zones_how'], style: text.bodyMedium),
              const SizedBox(height: 8),
              Text(s['turning_alone'], style: text.bodySmall),
              Padding(
                padding: const EdgeInsets.only(top: 24, bottom: 8),
                child: Semantics(header: true, child: Text(s['turning_level'], style: text.titleMedium)),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final v in ZoneLevel.values)
                    ChoiceChip(
                      key: Key('zones_level_${v.name}'),
                      label: Text(s['turning_${v.name}']),
                      selected: v == _level,
                      onSelected: (_) => setState(() => _level = v),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(s['zones_${_level.name}_hint'], style: text.bodyMedium),
              const SizedBox(height: 16),
              const MapCredit(zoneCredits, alignment: WrapAlignment.start),
            ],
          ),
        ),
      ),
    );
  }
}
