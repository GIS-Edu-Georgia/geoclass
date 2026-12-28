import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y.dart';
import '../games/game.dart';
import '../l10n.dart';
import '../mapping.dart' show formatClock;
import '../models.dart' show deviceSeconds;
import '../nicknames.dart';
import '../queue.dart';
import '../student_message.dart';
import '../turning/contest.dart' show endOf;
import 'zone_board.dart';
import 'zone_touch.dart';
import 'zones.dart';

/// A student's contest in "Which zone is it?": the same questions for everyone while the teacher's clock runs, but each
/// student has them and their answers in another order, so that a neighbour's screen is of no help. Every answer is
/// sent at once; the first one counts.
class ZonesPlay extends StatefulWidget {
  final PlayContext ctx;
  const ZonesPlay({super.key, required this.ctx});
  @override
  State<ZonesPlay> createState() => _ZonesPlayState();
}

class _ZonesPlayState extends State<ZonesPlay> {
  late final _queue = SubmissionQueue(widget.ctx.token, widget.ctx.api.submit, onReply: _onReply);
  late int _clockOffset = widget.ctx.now - deviceSeconds();
  Timer? _tick, _poll, _retry;
  String _participant = '';
  bool _ready = false, _bad = false;
  String? _error;

  /// The questions by their number in the contest; empty before the start.
  List<ZoneQuestion> _questions = const [];

  /// The numbers in this student's order.
  List<int> _order = const [];

  /// Finding instead of naming: where the map was touched last, and how far the finger may have missed.
  Offset? _mark;
  double _near = 0;
  ZoneTouch? _touch;

  /// Question → the answer given here, and → the points once the server has it. One in [_sent] waits for a connection.
  /// Finding: the answer is the zone when it was touched, else empty.
  final _picks = <int, String>{};
  final _scores = <int, int>{};
  final _sent = <int>{};

  /// The answered question that is still on the screen with its explanation.
  int? _told;

  S get s => widget.ctx.s;
  Map<String, dynamic> get _st => widget.ctx.settings;
  String get _progressKey => 'zones_${widget.ctx.token}';
  int get _count => (_st['count'] as num?)?.toInt() ?? 0;
  int get _left => (endOf(_st) ?? 0) - (deviceSeconds() + _clockOffset);
  bool get _running => endOf(_st) != null && _left > 0;

  /// The question to answer now, null when all are answered.
  int? get _open => _order.where((q) => !_picks.containsKey(q)).firstOrNull;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && endOf(_st) != null && _left > -3) setState(() {});
    });
    _load();
  }

  @override
  void didUpdateWidget(ZonesPlay old) {
    super.didUpdateWidget(old);
    if (widget.ctx.now != old.ctx.now) _clockOffset = widget.ctx.now - deviceSeconds();
    if (widget.ctx.resetAt != old.ctx.resetAt) {
      _picks.clear();
      _scores.clear();
      _sent.clear();
      _told = null;
      _mark = null;
      _error = null;
      _save();
    }
    // The questions come with the start of the clock.
    if (_ready) _read();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _poll?.cancel();
    _retry?.cancel();
    super.dispose();
  }

  void _read() {
    try {
      zoneLevelOf(_st);
      zoneModeOf(_st);
      final random = randomOf(_participant);
      _questions = [
        for (final (:zone, :choices) in contestQuestions(_st)) (zone: zone, choices: [...choices]..shuffle(random)),
      ];
      _order = [for (var i = 0; i < _questions.length; i++) i]..shuffle(random);
    } on Object {
      _bad = true;
    }
  }

  Future<void> _load() async {
    _participant = await participantId(widget.ctx.token);
    final saved = (await SharedPreferences.getInstance()).getString(_progressKey);
    if (saved != null) {
      try {
        final d = jsonDecode(saved) as Map<String, dynamic>;
        if (d['resetAt'] == widget.ctx.resetAt) {
          final picks = (d['picks'] as Map<String, dynamic>).map((k, v) => MapEntry(int.parse(k), v as String));
          final scores = (d['scores'] as Map<String, dynamic>).map(
            (k, v) => MapEntry(int.parse(k), (v as num).toInt()),
          );
          final sent = (d['sent'] as List).cast<int>().toSet();
          _picks.addAll(picks);
          _scores.addAll(scores);
          _sent.addAll(sent);
        }
      } on Object {
        // A damaged save starts again; the server keeps the first answer to each question.
      }
    }
    if (!mounted) return;
    setState(() {
      _ready = true;
      _read();
    });
    _send();
    _refresh();
  }

  Future<void> _save() async => (await SharedPreferences.getInstance()).setString(
    _progressKey,
    jsonEncode({
      'resetAt': widget.ctx.resetAt,
      'picks': {for (final e in _picks.entries) '${e.key}': e.value},
      'scores': {for (final e in _scores.entries) '${e.key}': e.value},
      'sent': [..._sent],
    }),
  );

  /// Asks for the clock: often while waiting, so that everyone starts together.
  Future<void> _refresh() async {
    _poll?.cancel();
    await widget.ctx.refresh?.call();
    if (mounted && widget.ctx.refresh != null) {
      _poll = Timer(Duration(seconds: endOf(_st) == null ? 3 : (_running ? 10 : 15)), _refresh);
    }
  }

  void _onReply(Map<String, dynamic> item, Map<String, dynamic> reply) {
    final score = reply['score'];
    if (item['token'] != widget.ctx.token || score is! num || !mounted) return;
    // Made before the teacher cleared the answers.
    if (item['resetAt'] != null && item['resetAt'] != widget.ctx.resetAt) return;
    setState(() {
      final round = (item['round'] as num).toInt();
      _scores[round] = score.toInt();
      _sent.remove(round);
    });
    _save();
  }

  Future<void> _send() async {
    _retry?.cancel();
    final refused = await _queue.flush();
    final pending = await _queue.pending();
    if (!mounted) return;
    if (refused == 'session_paused' || refused == 'session_closed') {
      widget.ctx.onStopped(refused!.replaceFirst('session_', ''));
      return;
    }
    if (refused != null) {
      // An answer the server refused for good is no longer waiting.
      final waiting = {for (final i in await _queue.waiting()) (i['round'] as num?)?.toInt()};
      if (!mounted) return;
      setState(() {
        _error = s[refused];
        _sent.removeWhere((r) => !waiting.contains(r));
      });
      await _save();
    }
    if (pending > 0) _retry = Timer(const Duration(seconds: 10), _send);
  }

  Future<void> _check(int question) {
    final zone = _questions[question].zone, mark = _mark!;
    return _answer(question, _touch!.hits(zone, mark, near: _near) ? zone.id : '', {
      'x': mark.dx,
      'y': mark.dy,
      'near': _near,
    });
  }

  Future<void> _answer(int question, String pick, Map<String, dynamic> answer) async {
    if (_picks.containsKey(question)) return;
    setState(() {
      _picks[question] = pick;
      _sent.add(question);
      _told = question;
      _error = null;
    });
    await _queue.add({
      'token': widget.ctx.token,
      'submissionId': randomId(),
      'participantId': _participant,
      'round': question,
      'resetAt': widget.ctx.resetAt,
      'answer': answer,
      // This game has no place; the server wants numbers there all the same.
      'lat': 0,
      'lon': 0,
    });
    await _save();
    await _send();
  }

  Widget _problem() => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Live(
      child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
    ),
  );

  Widget _header(int question) {
    final text = Theme.of(context).textTheme;
    return Wrap(
      spacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(s.f('zones_question', [_order.indexOf(question) + 1, _questions.length]), style: text.bodySmall),
        Text(
          formatClock(max(0, _left)),
          key: const Key('contest_clock'),
          semanticsLabel: s.f('contest_left', [formatClock(max(0, _left))]),
          style: text.titleLarge?.copyWith(color: _left <= 30 ? Theme.of(context).colorScheme.error : null),
        ),
      ],
    );
  }

  Widget _question(ZoneMaps maps, int question) {
    final (:zone, :choices) = _questions[question];
    final pick = _picks[question];
    final find = zoneModeOf(_st) == ZoneMode.find;
    final touch = find ? _touch ??= ZoneTouch.parse(maps[touchFile]!, allZones(zonePlaceOf(_st))) : null;
    final mark = _mark;
    return ZoneBoard(
      s: s,
      maps: maps,
      place: zonePlaceOf(_st),
      zone: zone,
      hidden: find && pick == null,
      mark: mark,
      onTouch: !find || pick != null
          ? null
          : (at, near) => setState(() {
              _mark = at;
              _near = near;
            }),
      step: (question, pick == null),
      header: _header(question),
      panel: [
        if (pick == null && find)
          ZoneFind(s: s, zone: zone, touched: mark != null, onCheck: () => _check(question))
        else if (pick == null)
          ZoneChoices(s: s, choices: choices, onChoose: (z) => _answer(question, z.id, {'pick': z.id}))
        else ...[
          if (find)
            ZoneSaid.found(s, zone, found: pick == zone.id, others: [if (mark != null) ...touch!.at(mark)])
          else
            ZoneSaid.answer(s, zone, pick),
          if (_sent.contains(question))
            Padding(padding: const EdgeInsets.only(top: 8), child: Text(s['contest_sending'])),
          if (_error != null) _problem(),
          const SizedBox(height: 12),
          ZoneNext(
            label: s[_open == null || !_running ? 'contest_finish' : 'next'],
            onPressed: () => setState(() {
              _told = null;
              _mark = null;
              _error = null;
            }),
          ),
        ],
      ],
    );
  }

  /// All answered, or the time is up.
  Widget _end() {
    final text = Theme.of(context).textTheme;
    final missed = [
      for (final q in _order)
        if (_picks[q] != _questions[q].zone.id) _questions[q].zone,
    ];
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            children: [
              Icon(Icons.flag, size: 56, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 12),
              Text(
                s[_questions.isNotEmpty && _open == null ? 'zones_done' : 'mapping_time_up'],
                textAlign: TextAlign.center,
                style: text.titleLarge,
              ),
              const SizedBox(height: 12),
              Text(nickname(_participant, widget.ctx.lang), textAlign: TextAlign.center, style: text.titleMedium),
              // No count while an answer waits to be sent: it would read as final.
              Text(
                _sent.isEmpty
                    ? s.f('zones_right', [_scores.values.where((v) => v == 100).length, _count])
                    : s['emergency_queued'],
                key: const Key('contest_total'),
                textAlign: TextAlign.center,
                style: _sent.isEmpty ? text.headlineSmall : text.bodyLarge,
              ),
              const SizedBox(height: 12),
              Text(s['contest_see_teacher'], textAlign: TextAlign.center),
              if (_error != null) _problem(),
              if (missed.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text([s['zones_again'], for (final z in missed) '• ${z.name(s.lang)}: ${z.fact(s.lang)}'].join('\n')),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Scrolls when enlarged text makes it higher than the screen.
  Widget _message(StudentMessage message) => Center(child: SingleChildScrollView(child: message));

  Widget _game(ZoneMaps maps) {
    final how = zoneModeOf(_st) == ZoneMode.find ? 'zones_how_find' : 'zones_how';
    if (endOf(_st) == null) {
      return _message(
        StudentMessage(
          Icons.forest,
          s['mapping_wait'],
          body:
              '${s.f('contest_you_are', [nickname(_participant, widget.ctx.lang)])}\n\n${s[zonePlaceOf(_st) == ZonePlace.georgia ? '${how}_ge' : how]}',
        ),
      );
    }
    // A question just answered stays on the screen with its explanation, also when the time ends then.
    final question = _told ?? (_running ? _open : null);
    return question == null || question >= _questions.length ? _end() : _question(maps, question);
  }

  @override
  Widget build(BuildContext context) {
    if (_bad) {
      return _message(StudentMessage(Icons.error_outline, s['session_unreadable'], body: s['contest_other_version']));
    }
    if (!_ready) return const Center(child: CircularProgressIndicator());
    // The maps are fetched while waiting for the start.
    return ZoneMapsLoader(
      s: s,
      level: zoneLevelOf(_st),
      place: zonePlaceOf(_st),
      touch: zoneModeOf(_st) == ZoneMode.find,
      relief: zoneReliefOf(_st),
      builder: _game,
    );
  }
}
