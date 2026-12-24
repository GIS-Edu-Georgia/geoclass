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
import '../puzzle.dart' show GeoUnits, loadGeoUnits;
import '../queue.dart';
import '../student_message.dart';
import 'contest.dart';
import 'names_page.dart';
import 'rings_page.dart';
import 'turning.dart';

/// A student's contest in one of the two turned games: the same maps for everyone, round after round, while the
/// teacher's clock runs. Each round is sent as the turns made; the points come back from the server.
class TurningPlay extends StatefulWidget {
  final PlayContext ctx;

  /// Round map, or else Name carousel.
  final bool rings;

  /// For the tests; else the app's own.
  final GeoUnits? units;
  final TurningData? data;
  const TurningPlay({super.key, required this.ctx, required this.rings, this.units, this.data});
  @override
  State<TurningPlay> createState() => _TurningPlayState();
}

class _TurningPlayState extends State<TurningPlay> {
  late final _queue = SubmissionQueue(widget.ctx.token, widget.ctx.api.submit, onReply: _onReply);
  late int _clockOffset = widget.ctx.now - deviceSeconds();
  Timer? _tick, _poll, _retry;
  String _participant = '';
  NamesMap? _map;
  List<RingPlace> _places = const [];
  bool _bad = false, _ready = false;
  String? _error;

  /// The round on the screen and its game, made again from the turns kept on the device.
  int _at = 0;
  NamesGame? _names;
  RingsRound? _disc;

  /// Round → points, once the server has them; a round in [_sent] waits for a connection.
  final _scores = <int, int>{};
  final _sent = <int>{};

  /// The server still takes a round this many seconds after the end (it allows 15), so a phone that slept at the end
  /// can hand in; [_handed] is the round handed in so, once even if refused.
  static const _late = 12;
  int? _handed;

  S get s => widget.ctx.s;
  Map<String, dynamic> get _st => widget.ctx.settings;
  String get _progressKey => 'turning_${widget.ctx.token}';
  int get _count => (_st['count'] as num?)?.toInt() ?? 0;
  List<Map<String, dynamic>> get _rounds => (_st['rounds'] as List? ?? const []).cast<Map<String, dynamic>>();
  int get _left => (endOf(_st) ?? 0) - (deviceSeconds() + _clockOffset);
  bool get _running => endOf(_st) != null && _left > 0;
  bool _over(int round) => _scores.containsKey(round) || _sent.contains(round);

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    _load();
  }

  @override
  void didUpdateWidget(TurningPlay old) {
    super.didUpdateWidget(old);
    if (widget.ctx.now != old.ctx.now) _clockOffset = widget.ctx.now - deviceSeconds();
    if (widget.ctx.resetAt != old.ctx.resetAt) {
      _scores.clear();
      _sent.clear();
      _error = null;
      _handed = null;
      _at = 0;
      _drop();
      _save();
    }
    // The maps come with the start of the clock.
    if (_ready) _open();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _poll?.cancel();
    _retry?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    _participant = await participantId(widget.ctx.token);
    try {
      final (units, data) = await (
        widget.units == null ? loadGeoUnits() : Future.value(widget.units!),
        widget.data == null ? TurningData.load() : Future.value(widget.data!),
      ).wait;
      levelOf(_st);
      if (widget.rings) {
        _places = data.places;
      } else {
        final map = NamesMap.of(
          units,
          NamesKind.values.byName(_st['kind'] as String),
          region: _st['region'] as String?,
          data: data,
        );
        // The rounds speak of places by number: another version of the map would mix them up.
        final ids = [for (final p in map.places) p.id];
        if (ids.join(' ') != (_st['places'] as List).join(' ')) throw const FormatException('places');
        _map = map;
      }
    } on Object {
      _bad = true;
    }
    final saved = (await SharedPreferences.getInstance()).getString(_progressKey);
    Map<String, dynamic>? kept;
    if (saved != null) {
      try {
        final d = jsonDecode(saved) as Map<String, dynamic>;
        if (d['resetAt'] == widget.ctx.resetAt) {
          for (final MapEntry(:key, :value) in (d['scores'] as Map<String, dynamic>).entries) {
            _scores[int.parse(key)] = (value as num).toInt();
          }
          _sent.addAll((d['sent'] as List).cast<int>());
          kept = d;
        }
      } on Object {
        // A damaged save starts again; the server keeps the first answer of each round.
      }
    }
    if (!mounted) return;
    setState(() {
      _ready = true;
      _at = _firstOpen();
      _open(kept: kept);
    });
    _send();
    _refresh();
  }

  int _firstOpen() {
    for (var i = 0; i < _count; i++) {
      if (!_over(i)) return i;
    }
    return _count;
  }

  void _drop() {
    _names = null;
    _disc = null;
  }

  /// Makes the game of the round on the screen, once its map is here, with the turns in [kept].
  void _open({Map<String, dynamic>? kept}) {
    if (_bad || _names != null || _disc != null || _at >= _rounds.length) return;
    try {
      final round = _rounds[_at];
      final start = (round['at'] as List).cast<int>();
      final moves = kept?['round'] == _at ? (kept!['moves'] as List).cast<List>() : const <List>[];
      if (widget.rings) {
        RingPlace place(Object? id) => _places.firstWhere((p) => p.id == id);
        final level = levelOf(_st);
        final game = RingsGame([...start], steps: level.steps, linked: level.linked);
        for (final m in moves) {
          game.turn(m[0] as int, m[1] as int);
        }
        _disc = RingsRound(place(round['place']), [for (final id in round['choices'] as List) place(id)], game);
      } else {
        final game = NamesGame.from(start, [for (final t in _st['triples'] as List) (t as List).cast<int>()]);
        for (final m in moves) {
          game.turn(m[0] as int, clockwise: m[1] == 1);
        }
        _names = game;
      }
    } on Object {
      _bad = true;
    }
  }

  List<List<int>> get _moves {
    final disc = _disc;
    if (disc == null) {
      return [
        for (final (point, clockwise) in _names?.played ?? const <(int, bool)>[]) [point, clockwise ? 1 : 0],
      ];
    }
    // A finger can turn a ring more than once round: the same as the rest of it.
    return [
      for (final (ring, by) in disc.game.played) [ring, by.remainder(disc.game.steps)],
    ];
  }

  Future<void> _save() async => (await SharedPreferences.getInstance()).setString(
    _progressKey,
    jsonEncode({
      'resetAt': widget.ctx.resetAt,
      'scores': {for (final e in _scores.entries) '${e.key}': e.value},
      'sent': [..._sent],
      'round': _at,
      'moves': _moves,
    }),
  );

  void _onTick() {
    if (!mounted || endOf(_st) == null || _left < -_late) return;
    // What stands when the time is up is handed in by itself.
    if (_left <= 0 && _ready && _handed != _at && !_over(_at) && _moves.isNotEmpty) {
      _handed = _at;
      _submit();
    }
    setState(() {});
  }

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
      // A round the server refused for good is no longer waiting.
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

  Future<void> _submit({String? pick}) async {
    final round = _at;
    if (_over(round)) return;
    setState(() {
      _sent.add(round);
      _error = null;
    });
    await _queue.add({
      'token': widget.ctx.token,
      'submissionId': randomId(),
      'participantId': _participant,
      'round': round,
      'resetAt': widget.ctx.resetAt,
      'answer': {'moves': _moves, if (widget.rings) 'pick': pick},
      // These games have no place; the server wants numbers there all the same.
      'lat': 0,
      'lon': 0,
    });
    await _save();
    await _send();
  }

  void _changed() {
    if (!widget.rings && _names!.solved) {
      _submit();
    } else {
      _save();
    }
    setState(() {});
  }

  void _next() {
    setState(() {
      _error = null;
      _at = _firstOpen();
      _drop();
      _open();
    });
    _save();
  }

  /// For a student who is stuck: hands in what stands and goes on.
  Future<void> _giveIn() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s['contest_hand_in']),
        content: Text(s['contest_hand_in_sure']),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(s['cancel'])),
          FilledButton(
            key: const Key('contest_hand_in_yes'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(s['contest_hand_in']),
          ),
        ],
      ),
    );
    if (sure == true && mounted) _submit();
  }

  Widget _header(bool over) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(s.f('contest_round', [_at + 1, _count]), style: text.titleMedium),
            Text(
              formatClock(max(0, _left)),
              key: const Key('contest_clock'),
              semanticsLabel: s.f('contest_left', [formatClock(max(0, _left))]),
              style: text.titleLarge?.copyWith(color: _left <= 30 ? Theme.of(context).colorScheme.error : null),
            ),
            if (!over)
              TextButton(key: const Key('contest_hand_in'), onPressed: _giveIn, child: Text(s['contest_hand_in'])),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _problem() => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Live(
      child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
    ),
  );

  Widget _result() {
    final score = _scores[_at];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Live(
          child: Text(
            score == null ? s['contest_sending'] : s.f('contest_points', [score]),
            key: const Key('contest_points'),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ),
        if (_error != null) _problem(),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('contest_next'),
          onPressed: _next,
          icon: const Icon(Icons.arrow_forward),
          label: Text(s[_firstOpen() < _count ? 'contest_next' : 'contest_finish']),
        ),
      ],
    );
  }

  /// All rounds done, or the time is up.
  Widget _end() {
    final text = Theme.of(context).textTheme;
    final total = _scores.values.fold(0, (a, b) => a + b);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(Icons.flag, size: 56, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Text(
              s[_firstOpen() >= _count ? 'contest_done' : 'mapping_time_up'],
              textAlign: TextAlign.center,
              style: text.titleLarge,
            ),
            const SizedBox(height: 12),
            Text(nickname(_participant, widget.ctx.lang), textAlign: TextAlign.center, style: text.titleMedium),
            // No total while a round waits to be sent: it would read as final.
            Text(
              _sent.isEmpty ? s.f('contest_total', [total, _count * 100]) : s['emergency_queued'],
              key: const Key('contest_total'),
              textAlign: TextAlign.center,
              style: _sent.isEmpty ? text.headlineSmall : text.bodyLarge,
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < _count; i++)
              Text(s.f('contest_round_points', [i + 1, _scores[i] ?? (_sent.contains(i) ? '…' : 0)])),
            const SizedBox(height: 12),
            Text(s['contest_see_teacher'], textAlign: TextAlign.center),
            if (_error != null) _problem(),
          ],
        ),
      ),
    );
  }

  /// Scrolls when enlarged text makes it higher than the screen.
  Widget _message(StudentMessage message) => Center(child: SingleChildScrollView(child: message));

  @override
  Widget build(BuildContext context) {
    if (_bad) {
      return _message(StudentMessage(Icons.error_outline, s['session_unreadable'], body: s['contest_other_version']));
    }
    if (!_ready) return const Center(child: CircularProgressIndicator());
    if (endOf(_st) == null) {
      return _message(
        StudentMessage(
          widget.rings ? Icons.track_changes : Icons.sync,
          s['mapping_wait'],
          body:
              '${s.f('contest_you_are', [nickname(_participant, widget.ctx.lang)])}\n\n'
              '${s[widget.rings ? 'rings_how' : 'turning_how']}',
        ),
      );
    }
    final over = _over(_at);
    // A round just finished stays on the screen with its points, also when the time ends then.
    if (_at >= _count || (!_running && !over) || (_names == null && _disc == null)) return _end();
    final frame = ContestFrame(
      header: _header(over),
      result: _result(),
      over: over,
      onChanged: _changed,
      onPick: (id) => _submit(pick: id),
    );
    final disc = _disc;
    return disc != null
        ? RingsPage(key: ValueKey(disc), s: s, level: levelOf(_st), places: _places, round: disc, contest: frame)
        : NamesPage(key: ValueKey(_names), s: s, map: _map!, level: levelOf(_st), game: _names, contest: frame);
  }
}
