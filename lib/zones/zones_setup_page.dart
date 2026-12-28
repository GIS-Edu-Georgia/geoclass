import 'dart:math';

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../map_credit.dart';
import 'zones.dart';
import 'zone_board.dart';
import 'zones_page.dart';

/// The level of "Which zone is it?". On one screen the game follows; for a contest the page gives back the settings of
/// the session.
class ZonesSetupPage extends StatefulWidget {
  final S s;

  /// A session on the students' devices.
  final bool contest;
  const ZonesSetupPage({super.key, required this.s, this.contest = false});
  @override
  State<ZonesSetupPage> createState() => _ZonesSetupPageState();
}

class _ZonesSetupPageState extends State<ZonesSetupPage> {
  ZoneLevel _level = ZoneLevel.easy;
  ZoneMode _mode = ZoneMode.guess;
  ZoneGround _ground = ZoneGround.plain;
  S get s => widget.s;

  bool get _relief => _ground == ZoneGround.relief;

  void _create() => Navigator.of(context).pop({'zones': zonesContest(_level, Random.secure(), _mode, _relief)});

  void _play() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ZonesPage(s: s, level: _level, mode: _mode, relief: _relief),
    ),
  );

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
  );

  Widget _chips<T extends Enum>(String part, List<T> all, T chosen, String Function(T) name, void Function(T) choose) =>
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final v in all)
            ChoiceChip(
              key: Key('zones_${part}_${v.name}'),
              label: Text(s[name(v)]),
              selected: v == chosen,
              onSelected: (_) => setState(() => choose(v)),
            ),
        ],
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
                  onPressed: widget.contest ? _create : _play,
                  icon: Icon(widget.contest ? Icons.qr_code_2 : Icons.play_arrow),
                  label: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text(s[widget.contest ? 'create' : 'duel_play']),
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
              Text(s['zones_how_both'], style: text.bodyMedium),
              const SizedBox(height: 8),
              Text(s[widget.contest ? 'contest_rules_zones' : 'turning_alone'], style: text.bodySmall),
              _title(s['zones_mode']),
              _chips('mode', ZoneMode.values, _mode, (v) => 'zones_mode_${v.name}', (v) => _mode = v),
              const SizedBox(height: 8),
              Text(s['zones_mode_${_mode.name}_hint'], style: text.bodyMedium),
              if (widget.contest && _mode == ZoneMode.find) ...[
                const SizedBox(height: 8),
                Text(s['zones_find_sight'], style: text.bodyMedium),
              ],
              _title(s['turning_level']),
              _chips('level', ZoneLevel.values, _level, (v) => 'turning_${v.name}', (v) => _level = v),
              const SizedBox(height: 8),
              Text(
                s[_mode == ZoneMode.find && _level == ZoneLevel.hard
                    ? 'zones_hard_find_hint'
                    : 'zones_${_level.name}_hint'],
                style: text.bodyMedium,
              ),
              _title(s['zones_ground']),
              _chips('map', ZoneGround.values, _ground, (v) => 'zones_ground_${v.name}', (v) => _ground = v),
              const SizedBox(height: 8),
              Text(s['zones_ground_${_ground.name}_hint'], style: text.bodyMedium),
              if (widget.contest) ...[const SizedBox(height: 8), Text(s['contest_time_later'], style: text.bodyMedium)],
              const SizedBox(height: 16),
              MapCredit([...zoneCredits, if (_relief) ...topoCredits], alignment: WrapAlignment.start),
            ],
          ),
        ),
      ),
    );
  }
}
