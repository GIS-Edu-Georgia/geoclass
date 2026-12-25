import 'dart:math';

import 'package:flutter/material.dart';

import '../l10n.dart';
import 'zone_board.dart';
import 'zones.dart';

/// Which zone is it: one natural zone in colour on the map of the world, and four names to choose from. On one
/// screen: nothing is sent or kept.
class ZonesPage extends StatefulWidget {
  final S s;
  final ZoneLevel level;
  final Random? random;
  const ZonesPage({super.key, required this.s, required this.level, this.random});
  @override
  State<ZonesPage> createState() => ZonesPageState();
}

class ZonesPageState extends State<ZonesPage> {
  late final _random = widget.random ?? Random();
  late List<ZoneQuestion> quiz = zoneQuiz(widget.level, _random);

  /// The question on the screen; past the last one the result.
  int at = 0;
  Zone? _answer;
  final missed = <Zone>[];

  S get s => widget.s;

  void _choose(Zone z) => setState(() {
    _answer = z;
    if (z.id != quiz[at].zone.id) missed.add(quiz[at].zone);
  });

  void _next() => setState(() {
    at++;
    _answer = null;
  });

  void _newGame() => setState(() {
    quiz = zoneQuiz(widget.level, _random);
    at = 0;
    _answer = null;
    missed.clear();
  });

  Widget _question(ZoneMaps maps) {
    final (:zone, :choices) = quiz[at];
    final answer = _answer;
    return ZoneBoard(
      s: s,
      maps: maps,
      zone: zone,
      step: (at, answer == null),
      header: Text(s.f('zones_question', [at + 1, quiz.length]), style: Theme.of(context).textTheme.bodySmall),
      panel: [
        if (answer == null)
          ZoneChoices(s: s, choices: choices, onChoose: _choose)
        else ...[
          ZoneSaid.answer(s, zone, answer.id),
          const SizedBox(height: 12),
          ZoneNext(label: s[at + 1 == quiz.length ? 'zones_end' : 'next'], onPressed: _next),
        ],
      ],
    );
  }

  Widget _result(ZoneMaps maps) => ZoneBoard(
    s: s,
    maps: maps,
    zone: null,
    step: 'end',
    panel: [
      ZoneSaid(
        good: missed.isEmpty,
        title: s.f('zones_right', [quiz.length - missed.length, quiz.length]),
        about: missed.isEmpty
            ? s['zones_all']
            : [s['zones_again'], for (final z in missed) '• ${z.name(s.lang)}: ${z.fact(s.lang)}'].join('\n'),
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        key: const Key('zones_new'),
        onPressed: _newGame,
        icon: const Icon(Icons.refresh),
        label: Text(s['turning_new']),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(s['game_zones'])),
    body: SafeArea(
      top: false,
      child: ZoneMapsLoader(
        s: s,
        level: widget.level,
        builder: (maps) => at == quiz.length ? _result(maps) : _question(maps),
      ),
    ),
  );
}
