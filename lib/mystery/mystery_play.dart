import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y.dart';
import '../api.dart';
import '../games/game.dart';
import '../l10n.dart';
import '../queue.dart';
import '../student_message.dart';
import 'mystery.dart';
import 'mystery_board.dart';

/// How long a phone waits before it asks for the game again: short for the team that plays, longer for the others,
/// and longer and longer while the server doesn't answer, so an outage isn't made worse.
Duration mysteryWait(MysteryOnline game, int? team, {int errors = 0}) {
  if (errors > 0) return Duration(seconds: const [3, 6, 12, 30][min(errors, 4) - 1]);
  final playing = game.phase == MysteryPhase.play || game.phase == MysteryPhase.capital;
  if (game.paused || !playing) return const Duration(seconds: 15);
  return Duration(seconds: team == game.turn ? 3 : 8);
}

/// A team's phone: it chooses its team once, sees the game, and plays when it is the team's turn. The secret country
/// isn't here until it is found or the round ends.
class MysteryPlay extends StatefulWidget {
  final PlayContext ctx;
  final String status;

  /// Stands in for [loadMystery] in tests.
  final Future<List<MysteryCountry>> Function()? load;
  const MysteryPlay({super.key, required this.ctx, this.status = 'open', this.load});
  @override
  State<MysteryPlay> createState() => _MysteryPlayState();
}

class _MysteryPlayState extends State<MysteryPlay> with WidgetsBindingObserver {
  List<MysteryCountry>? _all;
  bool _failed = false;
  MysteryOnline? _game;
  late String _status = widget.status;
  int? _team;
  bool _ready = false, _sending = false, _gone = false, _visible = true;
  int _errors = 0;

  /// The server answers, but not with the game: overloaded, or the day's limit is used up.
  bool _refused = false;
  Timer? _timer;

  S get s => widget.ctx.s;
  // Ends with the token, so starting over (forgetSessionOnDevice) removes it too.
  String get _key => 'mystery_team_${widget.ctx.token}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _game = MysteryOnline.of(widget.ctx.settings, _status);
    _load();
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      final team = p.getInt(_key);
      setState(() {
        _team = team != null && team < (_game?.teams.length ?? 0) ? team : null;
        _ready = true;
      });
      _schedule();
    });
  }

  @override
  void didUpdateWidget(MysteryPlay old) {
    super.didUpdateWidget(old);
    // The student page asked again. The language alone changes nothing here.
    if (!identical(old.ctx.settings, widget.ctx.settings)) _take(widget.ctx.settings, widget.status);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  // A phone in a pocket doesn't keep asking.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final visible = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    if (visible == _visible) return;
    _visible = visible;
    _timer?.cancel();
    if (visible) _refresh();
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    try {
      final all = await (widget.load ?? loadMystery)();
      if (mounted) setState(() => _all = all);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  /// The server's state, unless it is older than what is on the screen: answers can overtake each other.
  void _take(Map<String, dynamic> settings, String status) {
    final game = MysteryOnline.of(settings, status);
    if (game != null && _game != null && game.n < _game!.n) return;
    _game = game;
    _status = status;
  }

  void _schedule() {
    _timer?.cancel();
    final game = _game;
    if (!mounted || !_visible || _gone || game == null || _status == 'closed') return;
    _timer = Timer(mysteryWait(game, _team, errors: _errors), _refresh);
  }

  Future<void> _refresh() async {
    _timer?.cancel();
    try {
      final data = await widget.ctx.api.join(widget.ctx.token);
      if (!mounted) return;
      setState(() {
        _errors = 0;
        _refused = false;
        _take(data['settings'] as Map<String, dynamic>? ?? const {}, data['status'] as String);
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        if (e.status == 404) _gone = true;
        _errors++;
        _refused = true;
      });
    } on NoConnection {
      // What is on the screen stays, and the bar below says there is no connection.
      if (!mounted) return;
      setState(() {
        _errors++;
        _refused = false;
      });
    }
    _schedule();
  }

  Future<void> _choose(int? team) async {
    setState(() => _team = team);
    _schedule();
    final p = await SharedPreferences.getInstance();
    team == null ? await p.remove(_key) : await p.setInt(_key, team);
  }

  Future<void> _move(Map<String, dynamic> move) async {
    final game = _game, team = _team;
    if (game == null || team == null || _sending) return;
    _timer?.cancel();
    setState(() => _sending = true);
    final id = randomId();
    String? problem;
    for (var i = 0; ; i++) {
      try {
        final data = await widget.ctx.api.play(widget.ctx.token, team, id, game.n, move);
        if (!mounted) return;
        _errors = 0;
        _refused = false;
        _take(data['settings'] as Map<String, dynamic>, data['status'] as String);
      } on ApiError catch (e) {
        if (!mounted) return;
        if (e.status == 404) _gone = true;
        if (e.data case {'settings': final Map<String, dynamic> settings, 'status': final String status}) {
          _take(settings, status);
        }
        // What the pause or the end looks like says enough.
        if (!e.key.startsWith('session_')) problem = s[e.key];
      } on NoConnection {
        if (!mounted) return;
        // Perhaps only the reply was lost: the same id, so the move can't count twice.
        if (i < 2) {
          await Future<void>.delayed(Duration(seconds: i == 0 ? 1 : 3));
          if (!mounted) return;
          continue;
        }
        _errors++;
        problem = s['no_connection'];
      }
      break;
    }
    setState(() => _sending = false);
    if (problem != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.f('failed', [problem]))));
    }
    _schedule();
  }

  Widget _pickTeam(MysteryOnline game) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(s['mystery_team_pick'], style: Theme.of(context).textTheme.headlineSmall),
            ),
            const SizedBox(height: 4),
            Text(s['mystery_team_pick_hint']),
            const SizedBox(height: 16),
            for (final (i, name) in game.teams.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: FilledButton.tonal(
                  key: Key('mystery_pick_team_$i'),
                  onPressed: () => _choose(i),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18)),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final game = _game, all = _all, team = _team;
    Widget message(IconData icon, String text, [VoidCallback? again]) => Center(
      child: SingleChildScrollView(
        child: StudentMessage(icon, s[text], action: again, actionLabel: again == null ? null : s['retry']),
      ),
    );
    if (_gone) return message(Icons.link_off, 'session_gone');
    if (game == null) return message(Icons.error_outline, 'session_unreadable');
    // The results stay after the lesson; a round that was not finished does not.
    if (_status == 'closed' && game.phase != MysteryPhase.over) {
      return message(Icons.lock, 'session_closed', _refresh);
    }
    if (_failed) return message(Icons.error_outline, 'mystery_failed', _load);
    if (all == null || !_ready) return const Center(child: CircularProgressIndicator());
    if (team == null) return _pickTeam(game);
    final secret = all.where((c) => c.id == game.country).firstOrNull;
    if (secret == null && (game.phase == MysteryPhase.capital || game.phase == MysteryPhase.shown)) {
      return message(Icons.error_outline, 'session_unreadable');
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${s.f('mystery_team_mine', [game.teams[team]])} · '
                  '${s.f('mystery_round', [game.round + 1, game.rounds])}',
                  key: const Key('mystery_mine'),
                ),
              ),
              RowEnd(
                child: TextButton(
                  key: const Key('mystery_change'),
                  onPressed: _sending ? null : () => _choose(null),
                  child: Text(s['mystery_team_change']),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: 3, child: _sending ? const LinearProgressIndicator() : null),
        Expanded(
          child: MysteryBoard(
            s: s,
            game: game,
            all: all,
            secret: secret,
            top: _refused && _errors > 1 ? MysteryTrouble(s: s) : null,
            mine: team,
            move: _sending ? null : _move,
          ),
        ),
      ],
    );
  }
}
