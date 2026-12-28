import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../a11y.dart';
import '../mapping.dart' show formatClock;
import '../nicknames.dart';
import '../session_base.dart';
import '../zones/zones.dart'
    show Zone, ZoneMode, ZonePlace, allZones, zoneLevelOf, zoneModeOf, zonePlaceOf, zoneReliefOf;
import 'contest.dart';
import 'turning.dart';

/// The teacher's page for a contest in one of the two turned games or in "Which zone is it?": the clock, the leaderboard
/// as it changes, and how each round or question went.
class TurningSessionPage extends SessionPageBase {
  /// For the tests; else the app's own.
  final TurningData? data;
  const TurningSessionPage({super.key, required super.settings, required super.session, super.showQrOnOpen, this.data});
  @override
  State<TurningSessionPage> createState() => _TurningSessionPageState();
}

class _TurningSessionPageState extends SessionPageState<TurningSessionPage> {
  List<ContestRow> _rows = const [];
  List<RingPlace> _places = const [];
  int _minutes = 5;
  bool _showRounds = false;
  Timer? _tick;

  Map<String, dynamic> get _st => session.settings;
  bool get _rings => session.game == 'rings';
  bool get _zones => session.game == 'zones';
  List<Map<String, dynamic>> get _rounds => (_st['rounds'] as List? ?? const []).cast<Map<String, dynamic>>();
  int? get _endsAt => endOf(_st);
  int get _left => (_endsAt ?? 0) - session.serverNow;
  bool get _running => _endsAt != null && _left > 0;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _endsAt != null && _left > -2) setState(() {});
    });
    if (!_rings) return;
    if (widget.data != null) {
      _places = widget.data!.places;
    } else {
      TurningData.load().then((d) {
        if (mounted) setState(() => _places = d.places);
      }, onError: (Object _) {});
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  bool get hasMap => false;
  @override
  void onRows(List<Map<String, dynamic>> rows) => _rows = [for (final r in rows) ?ContestRow.of(r)];
  @override
  List<LatLng> get fitPoints => const [];
  @override
  int get answerCount => _rows.length;
  @override
  int get shownCount => _rows.map((r) => r.participantId).toSet().length;
  @override
  String exportGeoJson() => '{"type":"FeatureCollection","features":[]}';
  @override
  List<Widget> mapLayers() => const [];
  @override
  List<Widget> mapOverlays() => const [];

  @override
  String exportCsv() {
    // The zones have no moves.
    final out = StringBuffer(
      '\uFEFFplace,nickname,score,rounds_done,rounds_total,${_zones ? '' : 'moves,'}seconds\r\n',
    );
    for (final (i, r) in contestRanks(_rows, startOf(_st)).indexed) {
      final name = nickname(r.participantId, lang).replaceAll('"', '""');
      out.write(
        '${i + 1},"$name",${r.score},${r.rounds},${_rounds.length},${_zones ? '' : '${r.moves},'}${r.seconds ?? ''}\r\n',
      );
    }
    return out.toString();
  }

  void _time(int seconds) => run(() => api.setTimer(session.id, seconds: seconds));

  Widget _clock() {
    final theme = Theme.of(context);
    if (_running) {
      return Card(
        color: _left <= 30 ? theme.colorScheme.errorContainer : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(formatClock(_left), style: theme.textTheme.displaySmall),
                ),
              ),
              TextButton(
                key: const Key('contest_more'),
                onPressed: () => _time((_left + 60).clamp(60, 3600)),
                child: Text(s['mapping_more']),
              ),
              IconButton(
                key: const Key('contest_stop'),
                tooltip: s['mapping_stop'],
                icon: const Icon(Icons.stop_circle_outlined),
                onPressed: () => _time(0),
              ),
            ],
          ),
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_endsAt != null)
              Text(s['mapping_time_up'], textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                IconButton(
                  tooltip: s['mapping_less'],
                  icon: const Icon(Icons.remove),
                  onPressed: _minutes > 1 ? () => setState(() => _minutes--) : null,
                ),
                Text(s.f('mapping_minutes', [_minutes]), style: theme.textTheme.titleMedium),
                IconButton(
                  tooltip: s['mapping_more'],
                  icon: const Icon(Icons.add),
                  onPressed: _minutes < 60 ? () => setState(() => _minutes++) : null,
                ),
                FilledButton(
                  key: const Key('contest_start'),
                  onPressed: () => _time(_minutes * 60),
                  child: Text(s['mapping_start']),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              s[_rows.isEmpty ? 'contest_note' : 'contest_kept'],
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget panel() {
    final String level;
    final ZoneMode? mode;
    try {
      level = _zones ? zoneLevelOf(_st).name : levelOf(_st).name;
      mode = _zones ? zoneModeOf(_st) : null;
    } on Object {
      return Center(child: Text(s['session_unreadable']));
    }
    final kind = _st['kind'] as String?;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            _clock(),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Text(
                [
                  if (mode != null) s['zones_mode_${mode.name}'],
                  if (_zones && zonePlaceOf(_st) == ZonePlace.georgia) s['zones_place_georgia'],
                  if (_zones && zoneReliefOf(_st)) s['zones_ground_relief'],
                  s['turning_$level'],
                  if (kind != null) s['turning_kind_$kind'],
                  _zones ? s.f('zones_questions', [_rounds.length]) : '${s['contest_rounds']}: ${_rounds.length}',
                ].join(' · '),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            Segments<bool>(
              segments: [
                ButtonSegment(value: false, label: Text(s['leaderboard'])),
                ButtonSegment(value: true, label: Text(s[_zones ? 'zones_by_question' : 'contest_rounds'])),
              ],
              selected: {_showRounds},
              onSelectionChanged: (v) => setState(() => _showRounds = v.first),
            ),
            const SizedBox(height: 8),
            ...(_showRounds ? _roundRows() : _leaders()),
          ],
        ),
      ),
    );
  }

  List<Widget> _leaders() {
    final ranks = contestRanks(_rows, startOf(_st));
    final text = Theme.of(context).textTheme;
    if (ranks.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.all(32),
          child: Center(child: Text(s['no_results'])),
        ),
      ];
    }
    return [
      for (final (i, r) in ranks.indexed)
        ListTile(
          key: Key('contest_rank_$i'),
          leading: CircleAvatar(child: Text('${i + 1}')),
          title: Text(nickname(r.participantId, lang), style: text.titleMedium),
          subtitle: Text(
            [
              s.f(_zones ? 'zones_answered' : 'contest_rounds_done', [r.rounds, _rounds.length]),
              if (!_zones) s.f('turning_moves', [r.moves]),
              if (r.seconds != null) s.f('puzzle_time', [formatClock(r.seconds!)]),
            ].join(' · '),
          ),
          trailing: RowEnd(child: Text('${r.score}', style: text.titleLarge)),
        ),
    ];
  }

  List<Widget> _roundRows() {
    // The class sees this screen: the place of a round map, or the zone, is told only when the time is up.
    final over = _endsAt != null && !_running;
    return [
      for (final (i, round) in _rounds.indexed)
        Builder(
          builder: (context) {
            final mine = [
              for (final r in _rows)
                if (r.round == i) r,
            ];
            final place = _places.where((p) => p.id == round['place']).firstOrNull;
            final Zone? zone = over ? allZones(zonePlaceOf(_st)).where((z) => z.id == round['zone']).firstOrNull : null;
            return ListTile(
              key: Key('contest_round_$i'),
              title: Text(
                zone?.name(lang) ?? s.f(_zones ? 'zones_question' : 'contest_round', [i + 1, _rounds.length]),
              ),
              subtitle: Text(
                [
                  s.f(_zones ? 'zones_right' : 'contest_whole', [
                    mine.where((r) => r.score >= (_rings ? 80 : 100)).length,
                    mine.length,
                  ]),
                  if (mine.isNotEmpty && !_zones)
                    s.f('contest_average', [(mine.map((r) => r.score).reduce((a, b) => a + b) / mine.length).round()]),
                  if (over && place != null) s.f('contest_place', [lang == 'ka' ? place.ka : place.en]),
                ].join(' · '),
              ),
            );
          },
        ),
    ];
  }
}
