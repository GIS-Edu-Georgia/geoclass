import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../a11y.dart';
import '../l10n.dart';
import 'mystery.dart';
import 'mystery_cards.dart';
import 'mystery_pick.dart';

/// The game as it stands, with what can be done now. The same for the one screen without a session, for the
/// teacher's page of a session, and for a team's phone; who keeps the game is not its business.
class MysteryBoard extends StatefulWidget {
  final S s;
  final MysteryState game;

  /// All that can be named.
  final List<MysteryCountry> all;

  /// The country of this round. Null on a phone while it is secret.
  final MysteryCountry? secret;

  /// Takes a move; null while none can be made.
  final ValueChanged<Map<String, dynamic>>? move;

  /// The team of this phone; null on the teacher's screen, which can do everything.
  final int? mine;

  /// What to say while the game is stopped, if it isn't a pause.
  final String? stopped;

  /// Above the game, and under the results.
  final Widget? top, finish;
  const MysteryBoard({
    super.key,
    required this.s,
    required this.game,
    required this.all,
    this.secret,
    this.move,
    this.mine,
    this.stopped,
    this.top,
    this.finish,
  });

  @override
  State<MysteryBoard> createState() => _MysteryBoardState();
}

class _MysteryBoardState extends State<MysteryBoard> {
  late final _names = {for (final c in widget.all) c.id: (ka: c.ka, en: c.en)};
  late final _capitals = {for (final c in widget.all.expand((c) => c.capitals)) c.en: c};

  S get s => widget.s;
  MysteryState get _game => widget.game;
  String get _team => _game.teams[_game.turn];
  bool get _isTeacher => widget.mine == null;
  bool get _myTurn => _isTeacher || widget.mine == _game.turn;
  bool get _can => widget.move != null && !_game.paused && _myTurn;

  Future<String?> _pick(String title, Map<String, MysteryName> names, {String? note}) async {
    final picked = await showDialog<List<String>>(
      context: context,
      builder: (_) => MysteryPick(s: s, title: title, note: note, names: names),
    );
    return mounted ? picked?.single : null;
  }

  Future<void> _guess() async {
    final wrong = _game.wrong;
    final country = await _pick(s['mystery_guess'], {
      for (final e in _names.entries)
        if (!wrong.contains(e.key)) e.key: e.value,
    }, note: s['mystery_list_note']);
    if (country != null) widget.move?.call({'do': 'guess', 'country': country});
  }

  Future<void> _capital() async {
    final capital = await _pick(s['mystery_capital_name'], _capitals);
    if (capital != null) widget.move?.call({'do': 'capital', 'capital': capital});
  }

  Future<void> _end() async {
    if (await mysterySure(context, s, s['mystery_end'], s['mystery_end_ask']) && mounted) {
      widget.move?.call({'do': 'end'});
    }
  }

  Widget _scores() => LayoutBuilder(
    builder: (context, box) {
      final scheme = Theme.of(context).colorScheme;
      final teams = _game.teams;
      final fit = (box.maxWidth ~/ (150 * textGrowth(context))).clamp(1, 8);
      final columns = teams.length < fit ? teams.length : fit;
      final width = (box.maxWidth - 6 * (columns - 1)) / columns - 0.01;
      final playing = _game.phase == MysteryPhase.play || _game.phase == MysteryPhase.capital;
      return Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (i, name) in teams.indexed)
            Semantics(
              container: true,
              excludeSemantics: true,
              label: s.f(playing && i == _game.turn ? 'mystery_score_turn' : 'mystery_score', [name, _game.scores[i]]),
              child: Container(
                key: Key('mystery_team_$i'),
                width: width,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: playing && i == _game.turn ? scheme.primary : scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: playing && i == _game.turn ? scheme.onPrimary : scheme.onSurface),
                  child: Row(
                    children: [
                      Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                      const SizedBox(width: 8),
                      Text(
                        '${_game.scores[i]}',
                        key: Key('mystery_score_$i'),
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );

  /// Whose turn it is, what they can do, and what just happened.
  Widget _banner() {
    final text = Theme.of(context).textTheme;
    final last = _game.steps.lastOrNull;
    final missed = last != null && last.kind == 'guess' && !last.yes && !_game.acted;
    return Live(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (missed)
            Text(
              s.f('mystery_wrong_now', [_label(last.what!)]),
              key: const Key('mystery_missed'),
              style: text.titleMedium?.copyWith(color: Theme.of(context).colorScheme.error),
            ),
          Text(
            _game.paused
                ? widget.stopped ?? s['duel_paused']
                : s.f(widget.mine == _game.turn ? 'mystery_turn_yours' : 'mystery_turn', [_team]),
            key: const Key('mystery_turn'),
            style: text.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
          ),
          if (!_game.paused)
            Text(
              s[!_myTurn
                  ? 'mystery_wait'
                  : _game.acted
                  ? 'mystery_done'
                  : 'mystery_do'],
              style: text.titleMedium,
            ),
          Text(s.f('mystery_worth', [_game.hints, _game.worth]), key: const Key('mystery_worth')),
        ],
      ),
    );
  }

  String _label(String id) => s.lang == 'ka' ? _names[id]!.ka : _names[id]!.en;

  Widget _lastAnswer(MysteryStep last) =>
      Text(s.f('mystery_last', [s[last.yes ? 'yes' : 'no'], _game.teams[last.team]]), key: const Key('mystery_last'));

  Widget _question() {
    final can = !_game.acted && _can;
    final last = _game.lastQuestion;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(header: true, child: Text(s['mystery_question'], style: Theme.of(context).textTheme.titleMedium)),
            Text(s['mystery_question_hint'], style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final yes in [true, false]) ...[
                  if (!yes) const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      key: Key(yes ? 'mystery_yes' : 'mystery_no'),
                      onPressed: can ? () => widget.move!({'do': 'question', 'yes': yes}) : null,
                      icon: Icon(yes ? Icons.check : Icons.close),
                      label: Text(s[yes ? 'yes' : 'no'], style: const TextStyle(fontSize: 18)),
                    ),
                  ),
                ],
              ],
            ),
            if (last != null)
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _lastAnswer(last),
                  TextButton(
                    key: const Key('mystery_fix'),
                    onPressed: _can ? () => widget.move!({'do': 'fix'}) : null,
                    child: Text(s['mystery_fix']),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _teacher() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      HoldToSee(
        key: const Key('mystery_peek'),
        label: s['mystery_peek'],
        secret: '${widget.secret!.name(s.lang)} (${_capitalsOf(widget.secret!)})',
      ),
      const SizedBox(height: 6),
      Text(s['mystery_peek_warn']),
      const SizedBox(height: 4),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const Key('mystery_end'),
          onPressed: !_can ? null : _end,
          icon: const Icon(Icons.flag_outlined),
          label: Text(s['mystery_end']),
        ),
      ),
    ],
  );

  String _capitalsOf(MysteryCountry c) => [for (final x in c.capitals) s.lang == 'ka' ? x.ka : x.en].join(', ');

  Widget _play(bool wide) {
    final wrong = _game.wrong;
    final left = [
      _banner(),
      const SizedBox(height: 12),
      if (_isTeacher) _question() else if (_game.lastQuestion case final last?) Live(child: _lastAnswer(last)),
      if (wrong.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(s.f('mystery_wrong', [wrong.map(_label).join(', ')]), key: const Key('mystery_wrong')),
      ],
    ];
    final cards = [
      Semantics(header: true, child: Text(s['mystery_cards'], style: Theme.of(context).textTheme.titleMedium)),
      MysteryCards(
        s: s,
        opened: _game.opened,
        onOpen: _game.acted || !_can ? null : (card) => widget.move!({'do': 'card', 'card': card}),
      ),
    ];
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...left,
          const SizedBox(height: 16),
          ...cards,
          if (_isTeacher) ...[const SizedBox(height: 20), _teacher()],
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 340,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...left,
              if (_isTeacher) ...[const SizedBox(height: 16), _teacher()],
            ],
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: cards),
        ),
      ],
    );
  }

  Widget _middle(List<Widget> children) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 620),
      child: Column(children: children),
    ),
  );

  Widget _askCapital() {
    final text = Theme.of(context).textTheme;
    final can = _can;
    return _middle([
      Live(
        child: Column(
          children: [
            Icon(Icons.check_circle, size: 56, color: goodColour(context)),
            Text(
              s.f('mystery_found', [_team, widget.secret!.name(s.lang)]),
              textAlign: TextAlign.center,
              style: text.headlineSmall,
            ),
            const SizedBox(height: 12),
            Text(s.f('mystery_capital_ask', [_team]), textAlign: TextAlign.center, style: text.titleMedium),
          ],
        ),
      ),
      const SizedBox(height: 16),
      if (_myTurn)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            FilledButton.icon(
              key: const Key('mystery_capital'),
              onPressed: can ? _capital : null,
              icon: const Icon(Icons.location_city),
              label: Text(s['mystery_capital_name']),
            ),
            OutlinedButton(
              key: const Key('mystery_capital_skip'),
              onPressed: can ? () => widget.move!({'do': 'capital', 'capital': null}) : null,
              child: Text(s['mystery_capital_skip']),
            ),
          ],
        ),
    ]);
  }

  Widget _shown() {
    final text = Theme.of(context).textTheme;
    final c = widget.secret!, by = _game.foundBy, landmark = c.landmark;
    return _middle([
      Text(s['mystery_was'], style: text.titleMedium),
      Text(
        c.name(s.lang),
        key: const Key('mystery_name'),
        textAlign: TextAlign.center,
        style: text.displaySmall?.copyWith(fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 12),
      DecoratedBox(
        position: DecorationPosition.foreground,
        // Some flags are white at the edge.
        decoration: BoxDecoration(border: Border.all(color: Theme.of(context).colorScheme.outlineVariant)),
        child: Image.asset(
          c.flag,
          width: 240,
          height: 180,
          semanticLabel: s.f('mystery_flag', [c.name(s.lang)]),
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      ),
      const SizedBox(height: 12),
      Text(
        s.f('mystery_capital', [_capitalsOf(c)]),
        key: const Key('mystery_capital_is'),
        textAlign: TextAlign.center,
        style: text.titleLarge,
      ),
      if (landmark != null)
        Text(
          s.f('mystery_landmark', [s.lang == 'ka' ? landmark.ka : landmark.en]),
          key: const Key('mystery_landmark'),
          textAlign: TextAlign.center,
          style: text.titleMedium,
        ),
      const SizedBox(height: 12),
      Live(
        child: Text(
          by == null
              ? s['mystery_nobody']
              : s.f('mystery_by', [_game.teams[by], _game.worth + (_game.capitalFound ? 1 : 0)]),
          key: const Key('mystery_by'),
          textAlign: TextAlign.center,
          style: text.titleMedium,
        ),
      ),
      const SizedBox(height: 16),
      if (_isTeacher)
        FilledButton.icon(
          key: const Key('mystery_next'),
          onPressed: _can ? () => widget.move!({'do': 'next'}) : null,
          icon: Icon(_game.lastRound ? Icons.emoji_events_outlined : Icons.arrow_forward),
          label: Text(s[_game.lastRound ? 'mystery_results' : 'mystery_next']),
        )
      else
        Text(s['mystery_wait_next'], key: const Key('mystery_wait_next'), textAlign: TextAlign.center),
    ]);
  }

  Widget _over() {
    final text = Theme.of(context).textTheme;
    final winners = [for (final i in _game.winners) _game.teams[i]];
    return _middle([
      const Icon(Icons.emoji_events, size: 64, color: Color(0xFFE0A100)),
      Text(
        switch (winners) {
          [] => s['mystery_no_winner'],
          [final one] => s.f('mystery_winner', [one]),
          _ => s.f('mystery_winners', [winners.join(', ')]),
        },
        key: const Key('mystery_winner'),
        textAlign: TextAlign.center,
        style: text.headlineSmall,
      ),
      const SizedBox(height: 12),
      for (final i in _game.ranking)
        MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(child: Text(_game.teams[i], style: text.titleMedium)),
                Text(s.f('points', ['${_game.scores[i]}']), style: text.titleMedium),
              ],
            ),
          ),
        ),
      if (widget.finish case final finish?) ...[const SizedBox(height: 16), finish],
    ]);
  }

  /// The two ways to end a turn, always in reach.
  Widget _bar() {
    final can = _can;
    final guess = FilledButton.icon(
      key: const Key('mystery_guess'),
      onPressed: can && _game.acted ? _guess : null,
      icon: const Icon(Icons.lightbulb_outline),
      label: Text(s['mystery_guess'], textAlign: TextAlign.center),
    );
    final pass = OutlinedButton.icon(
      key: const Key('mystery_pass'),
      onPressed: can ? () => widget.move!({'do': 'pass'}) : null,
      icon: const Icon(Icons.skip_next),
      label: Text(s['mystery_pass'], textAlign: TextAlign.center),
    );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: MediaQuery.sizeOf(context).width < 480 * textGrowth(context)
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [guess, const SizedBox(height: 4), pass],
                  )
                : Row(
                    children: [
                      Expanded(child: guess),
                      const SizedBox(width: 8),
                      Expanded(child: pass),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final over = _game.phase == MysteryPhase.over;
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              // Each part begins at its top.
              key: ValueKey((_game.round, _game.phase)),
              padding: const EdgeInsets.all(12),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1400),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ?widget.top,
                      if (!over) ...[_scores(), const SizedBox(height: 12)],
                      switch (_game.phase) {
                        MysteryPhase.play => _play(box.maxWidth >= 860 * textGrowth(context)),
                        MysteryPhase.capital => _askCapital(),
                        MysteryPhase.shown => _shown(),
                        MysteryPhase.over => _over(),
                      },
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_game.phase == MysteryPhase.play && _myTurn) _bar(),
      ],
    );
  }
}

/// The server doesn't give the game: the lesson can go on without it, on one screen.
class MysteryTrouble extends StatelessWidget {
  final S s;
  const MysteryTrouble({super.key, required this.s});
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Live(
      child: Container(
        key: const Key('mystery_trouble'),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: scheme.errorContainer, borderRadius: BorderRadius.circular(12)),
        child: Text(s['mystery_trouble'], style: TextStyle(color: scheme.onErrorContainer)),
      ),
    );
  }
}

/// Asks before something that can't be undone.
Future<bool> mysterySure(BuildContext context, S s, String title, String text) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(s['cancel'])),
          FilledButton(
            key: const Key('mystery_sure'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(title),
          ),
        ],
      ),
    ) ??
    false;

/// Shows a secret only while it is held down: by a finger, a mouse, or the space bar.
class HoldToSee extends StatefulWidget {
  final String label, secret;
  const HoldToSee({super.key, required this.label, required this.secret});
  @override
  State<HoldToSee> createState() => _HoldToSeeState();
}

class _HoldToSeeState extends State<HoldToSee> {
  bool _held = false, _focused = false;

  void _hold(bool on) {
    if (on != _held) setState(() => _held = on);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Focus(
      onFocusChange: (on) => setState(() {
        _focused = on;
        if (!on) _held = false;
      }),
      onKeyEvent: (_, e) {
        if (e.logicalKey != LogicalKeyboardKey.space) return KeyEventResult.ignored;
        _hold(e is! KeyUpEvent);
        return KeyEventResult.handled;
      },
      child: Listener(
        onPointerDown: (_) => _hold(true),
        onPointerUp: (_) => _hold(false),
        onPointerCancel: (_) => _hold(false),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            color: _held ? scheme.tertiaryContainer : null,
            border: Border.all(color: _focused ? scheme.primary : scheme.outline, width: _focused ? 2 : 1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(_held ? Icons.visibility : Icons.visibility_off_outlined),
              const SizedBox(width: 12),
              Expanded(child: Text(_held ? widget.secret : widget.label, style: const TextStyle(fontSize: 16))),
            ],
          ),
        ),
      ),
    );
  }
}
