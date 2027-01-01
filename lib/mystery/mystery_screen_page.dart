import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n.dart';
import 'mystery.dart';
import 'mystery_board.dart';

/// The game on one screen, without a session: the teacher answers the spoken questions, the app opens the cards and
/// keeps the points. The secret is on this device, so it is shown only while the teacher holds a button down.
class MysteryScreenPage extends StatefulWidget {
  final S s;
  final List<String> teams;

  /// The country of each round.
  final List<MysteryCountry> secrets;

  /// All that can be named.
  final List<MysteryCountry> all;
  const MysteryScreenPage({super.key, required this.s, required this.teams, required this.secrets, required this.all});

  @override
  State<MysteryScreenPage> createState() => _MysteryScreenPageState();
}

class _MysteryScreenPageState extends State<MysteryScreenPage> {
  late final _game = Mystery(widget.teams, widget.secrets, {for (final c in widget.all) c.id});
  bool _started = false, _cached = false;

  S get s => widget.s;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_cached) return;
    _cached = true;
    // The flags are read now, so the game goes on if the internet is lost in the browser.
    for (final c in widget.secrets) {
      unawaited(precacheImage(AssetImage(c.flag), context, onError: (_, _) {}));
    }
  }

  void _act(Map<String, dynamic> move) => setState(() => _game.act(move));

  Future<void> _leave() async {
    if (await mysterySure(context, s, s['mystery_leave'], s['mystery_leave_ask']) && mounted) {
      Navigator.of(context).pop();
    }
  }

  Widget _ready() {
    final text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            children: [
              Text(s['mystery_ready'], style: text.headlineSmall),
              const SizedBox(height: 8),
              Text(s['mystery_ready_hint']),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: HoldToSee(
                  key: const Key('mystery_peek_all'),
                  label: s['mystery_peek_all'],
                  secret: [for (final (i, c) in widget.secrets.indexed) '${i + 1}. ${c.name(s.lang)}'].join('\n'),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                key: const Key('mystery_start'),
                onPressed: () => setState(() => _started = true),
                icon: const Icon(Icons.play_arrow),
                label: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Text(s['duel_start'], style: const TextStyle(fontSize: 20)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final over = _game.phase == MysteryPhase.over;
    return PopScope(
      canPop: !_started || over,
      onPopInvokedWithResult: (left, _) {
        if (!left) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 48,
          title: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              _started && !over ? s.f('mystery_round', [_game.round + 1, _game.secrets.length]) : s['game_mystery'],
              key: const Key('mystery_round'),
            ),
          ),
          actions: [
            if (_started && !over)
              IconButton(
                key: const Key('mystery_pause'),
                tooltip: s[_game.paused ? 'duel_resume' : 'duel_pause'],
                icon: Icon(_game.paused ? Icons.play_arrow : Icons.pause),
                onPressed: () => _act({'do': _game.paused ? 'resume' : 'pause'}),
              ),
          ],
        ),
        body: SafeArea(
          child: !_started
              ? _ready()
              : MysteryBoard(
                  s: s,
                  game: _game,
                  all: widget.all,
                  secret: _game.secret,
                  move: _act,
                  finish: FilledButton.icon(
                    key: const Key('mystery_again'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.replay),
                    label: Text(s['mystery_again']),
                  ),
                ),
        ),
      ),
    );
  }
}
