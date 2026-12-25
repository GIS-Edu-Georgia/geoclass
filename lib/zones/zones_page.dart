import 'dart:math';

import 'package:flutter/material.dart';

import '../l10n.dart';
import 'zone_board.dart';
import 'zone_touch.dart';
import 'zones.dart';

/// Which zone is it: one natural zone in colour on the map of the world, and four names to choose from; or a name, and
/// the zone to find by touch. On one screen: nothing is sent or kept.
class ZonesPage extends StatefulWidget {
  final S s;
  final ZoneLevel level;
  final ZoneMode mode;
  final Random? random;
  const ZonesPage({super.key, required this.s, required this.level, this.mode = ZoneMode.guess, this.random});
  @override
  State<ZonesPage> createState() => ZonesPageState();
}

class ZonesPageState extends State<ZonesPage> {
  late final _random = widget.random ?? Random();
  late List<ZoneQuestion> quiz = zoneQuiz(widget.level, _random);

  /// The question on the screen; past the last one the result.
  int at = 0;
  Zone? _answer;

  /// Finding: where the map was touched last, how far the finger may have missed, and whether that is the answer.
  Offset? _mark;
  double _near = 0;
  bool? _found;
  ZoneTouch? _touch;
  final missed = <Zone>[];

  S get s => widget.s;

  void _choose(Zone z) => setState(() {
    _answer = z;
    if (z.id != quiz[at].zone.id) missed.add(quiz[at].zone);
  });

  void _check() => setState(() {
    final zone = quiz[at].zone;
    _found = _touch!.hits(zone, _mark!, near: _near);
    if (!_found!) missed.add(zone);
  });

  void _clear() {
    _answer = null;
    _mark = null;
    _found = null;
  }

  void _next() => setState(() {
    at++;
    _clear();
  });

  void _newGame() => setState(() {
    quiz = zoneQuiz(widget.level, _random);
    at = 0;
    _clear();
    missed.clear();
  });

  Widget _number() => Text(s.f('zones_question', [at + 1, quiz.length]), style: Theme.of(context).textTheme.bodySmall);

  Widget _on() => ZoneNext(label: s[at + 1 == quiz.length ? 'zones_end' : 'next'], onPressed: _next);

  Widget _find(ZoneMaps maps) {
    final touch = _touch ??= ZoneTouch.parse(maps[touchFile]!);
    final zone = quiz[at].zone, found = _found, mark = _mark;
    final name = zone.name(s.lang);
    // What the finger was on instead, if anything.
    final others = found == false ? [for (final z in touch.at(mark!)) z.name(s.lang)].join(', ') : '';
    return ZoneBoard(
      s: s,
      maps: maps,
      zone: zone,
      hidden: found == null,
      mark: mark,
      onTouch: found != null
          ? null
          : (at, near) => setState(() {
              _mark = at;
              _near = near;
            }),
      step: (at, found == null),
      header: _number(),
      panel: [
        if (found == null) ...[
          Text(s.f('zones_find', [name]), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(s[mark == null ? 'zones_find_touch' : 'zones_find_again']),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('zones_check'),
            onPressed: mark == null ? null : _check,
            child: Padding(padding: const EdgeInsets.all(10), child: Text(s['turning_check'])),
          ),
        ] else ...[
          ZoneSaid(
            good: found,
            title: s.f(found ? 'rings_yes' : 'zones_find_no', [name]),
            about: [
              if (others.isNotEmpty) s.f('zones_find_other', [others]),
              zone.fact(s.lang),
            ].join('\n'),
          ),
          const SizedBox(height: 12),
          _on(),
        ],
      ],
    );
  }

  Widget _question(ZoneMaps maps) {
    final (:zone, :choices) = quiz[at];
    final answer = _answer;
    return ZoneBoard(
      s: s,
      maps: maps,
      zone: zone,
      step: (at, answer == null),
      header: _number(),
      panel: [
        if (answer == null)
          ZoneChoices(s: s, choices: choices, onChoose: _choose)
        else ...[
          ZoneSaid.answer(s, zone, answer.id),
          const SizedBox(height: 12),
          _on(),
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
        touch: widget.mode == ZoneMode.find,
        builder: (maps) => at == quiz.length
            ? _result(maps)
            : widget.mode == ZoneMode.find
            ? _find(maps)
            : _question(maps),
      ),
    ),
  );
}
