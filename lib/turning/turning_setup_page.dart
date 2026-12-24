import 'dart:math';

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../map_credit.dart';
import '../puzzle.dart' show GeoUnits, loadGeoUnits;
import 'contest.dart';
import 'names_page.dart';
import 'rings_page.dart';
import 'turning.dart';

/// The heights behind the hill shading of the round maps.
const srtmCredit = (text: 'NASA SRTM', url: 'https://doi.org/10.5067/MEaSUREs/SRTM/SRTMGL1.003');

/// The level of a turned game and, for the names, which names turn. On one screen nothing of this is sent or stored;
/// for a contest the page gives back the settings of the session.
class TurningSetupPage extends StatefulWidget {
  final S s;

  /// Round map, or else Name carousel.
  final bool rings;

  /// A session on the students' devices, with rounds.
  final bool contest;

  /// For the tests; else the app's own.
  final GeoUnits? units;
  final TurningData? data;
  const TurningSetupPage({
    super.key,
    required this.s,
    required this.rings,
    this.contest = false,
    this.units,
    this.data,
  });
  @override
  State<TurningSetupPage> createState() => _TurningSetupPageState();
}

class _TurningSetupPageState extends State<TurningSetupPage> {
  TurningLevel _level = TurningLevel.easy;
  NamesKind _kind = NamesKind.regions;
  String _region = 'ge_imereti';
  int _rounds = 3;
  GeoUnits? _units;
  TurningData? _data;

  S get s => widget.s;

  @override
  void initState() {
    super.initState();
    _units = widget.units;
    _data = widget.data;
    if (_units == null || _data == null) _load();
  }

  Future<void> _load() async {
    final (units, data) = await (loadGeoUnits(), TurningData.load()).wait;
    if (!mounted) return;
    setState(() {
      _units ??= units;
      _data ??= data;
    });
  }

  void _create() {
    final random = Random.secure();
    Navigator.of(context).pop(
      widget.rings
          ? {'rings': ringsContest(_data!.places, _level, _rounds, random)}
          : {
              'turning': namesContest(
                NamesMap.of(_units!, _kind, region: _region, data: _data),
                _kind,
                _level,
                _rounds,
                random,
                region: _region,
              ),
            },
    );
  }

  void _play() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => widget.rings
          ? RingsPage(s: s, level: _level, places: _data!.places)
          : NamesPage(
              s: s,
              map: NamesMap.of(_units!, _kind, region: _region, data: _data),
              level: _level,
            ),
    ),
  );

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
  );

  Widget _chips<T>(List<T> all, T chosen, String Function(T) id, String Function(T) name, void Function(T) choose) =>
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final v in all)
            ChoiceChip(
              key: Key(id(v)),
              label: Text(name(v)),
              selected: v == chosen,
              onSelected: (_) => setState(() => choose(v)),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final game = widget.rings ? 'rings' : 'turning';
    final units = _units;
    return Scaffold(
      appBar: AppBar(title: Text(s['game_$game'])),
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
                  key: const Key('turning_play'),
                  onPressed: units == null || _data == null ? null : (widget.contest ? _create : _play),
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
              Text(s['${game}_how'], style: text.bodyMedium),
              const SizedBox(height: 8),
              Text(s[widget.contest ? 'contest_rules_$game' : 'turning_alone'], style: text.bodySmall),
              _title(s['turning_level']),
              _chips(
                TurningLevel.values,
                _level,
                (v) => 'turning_level_${v.name}',
                (v) => s['turning_${v.name}'],
                (v) => _level = v,
              ),
              const SizedBox(height: 8),
              Text(s['${game}_${_level.name}_hint'], style: text.bodyMedium),
              if (!widget.rings) ...[
                _title(s['turning_what']),
                _chips(
                  NamesKind.values,
                  _kind,
                  (v) => 'turning_kind_${v.name}',
                  (v) => s['turning_kind_${v.name}'],
                  (v) => _kind = v,
                ),
                if (_kind == NamesKind.municipalities && units != null) ...[
                  _title(s['turning_region']),
                  _chips([for (final r in turningAreas(units)) r.id], _region, (id) => 'turning_region_$id', (id) {
                    final r = units.region(id)!;
                    return s.lang == 'ka' ? r.ka : r.en;
                  }, (id) => _region = id),
                ],
              ],
              if (widget.contest) ...[
                _title(s['contest_rounds']),
                _chips(
                  [for (var i = 1; i <= maxContestRounds; i++) i],
                  _rounds,
                  (v) => 'contest_rounds_$v',
                  (v) => '$v',
                  (v) => _rounds = v,
                ),
                const SizedBox(height: 8),
                Text(s['contest_time_later'], style: text.bodyMedium),
              ],
              const SizedBox(height: 16),
              MapCredit([osmCredit, if (widget.rings) srtmCredit], alignment: WrapAlignment.start),
            ],
          ),
        ),
      ),
    );
  }
}
