import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../a11y.dart';
import '../api.dart';
import '../l10n.dart';
import '../map_credit.dart';
import 'duel.dart';
import 'duel_link.dart';
import 'duel_map.dart';
import 'duel_phone_dialog.dart';

/// Natural Earth draws the countries; OpenStreetMap the units of Georgia.
List<Credit> duelCredits(bool georgia) => [if (georgia) osmCredit, plateCredits.last];

/// ready: before the start. fly: the map is on its way. ask: the clock runs. shown: the teacher has put the name on
/// the screen to judge by it, and the clock stands. told: judged, the name is on the screen.
enum _Phase { ready, fly, ask, shown, told, over }

const _flyMs = 1200;

/// So long after the name is on the screen, the next place's map is drawn, behind it.
const _readyMs = 150;
const _rightMs = 1100, _wrongMs = 2400, _shownMs = 700;

/// The duel on one big screen. The teacher hears the answers and judges them: by the buttons, by the keyboard
/// (space: right, right arrow: pass, A: show the answer, P: pause), or on the phone (duel_remote_page.dart).
class DuelPage extends StatefulWidget {
  final S s;
  final String lang;
  final List<String> names;
  final int seconds;
  final DuelMap map;
  final Api api;
  const DuelPage({
    super.key,
    required this.s,
    required this.lang,
    required this.names,
    required this.seconds,
    required this.map,
    required this.api,
  });
  @override
  State<DuelPage> createState() => _DuelPageState();
}

class _DuelPageState extends State<DuelPage> with SingleTickerProviderStateMixin {
  /// One order of places for all games played here. Its number tells the places apart for the phone.
  late final _deck = DuelDeck(map.asked.length);
  late Duel _duel = _newDuel(0);
  late final Ticker _ticker;
  Duration _before = Duration.zero;
  var _phase = _Phase.ready;
  bool _paused = false;

  /// Who starts: one further with every new game.
  int _first = 0;

  /// Milliseconds in this phase so far.
  int _spent = 0;

  /// The place just answered and how: true right, false passed or out of time.
  (int, bool)? _told;

  /// How long the name stays: shorter if it was on the screen before.
  int _toldMs = 0;

  /// The teacher's phone, from when it is first wanted.
  DuelLink? _link;
  DuelView? _from, _at;
  double _aspect = 1;

  S get s => widget.s;
  DuelMap get map => widget.map;

  Duel _newDuel(int first) => Duel(widget.names, widget.seconds, _deck, turn: first % widget.names.length);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _link?.dispose();
    super.dispose();
  }

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _link?.put(_message);
  }

  /// All that the phone gets. The names of the students stay here.
  Map<String, dynamic> get _message {
    final item = switch (_phase) {
      _Phase.fly || _Phase.ask || _Phase.shown => _duel.item,
      _Phase.told => _told!.$1,
      _Phase.ready || _Phase.over => null,
    };
    return {
      'n': _deck.number,
      'phase': _phase.name,
      'paused': _paused,
      if (item != null) ...{'ka': map.asked[item].ka, 'en': map.asked[item].en},
      if (_phase == _Phase.told) 'ok': _told!.$2,
      'last': _duel.last?.correct,
    };
  }

  /// A press on the phone. One meant for another place comes too late.
  void _onPhone(Map<String, dynamic> message) {
    if (!mounted || message['n'] != _deck.number) return;
    switch (message['do']) {
      case 'start' when _phase == _Phase.ready:
        _start();
      case 'again' when _phase == _Phase.over:
        _again();
      case 'right':
        _judge(true);
      case 'pass':
        _judge(false);
      case 'undo' when _duel.last != null:
        _rejudge();
      case 'pause' when !_paused:
      case 'resume' when _paused:
        _pause();
    }
  }

  /// The QR code for the phone. The clock waits meanwhile.
  Future<void> _phone() async {
    final link = _link ??= DuelLink(api: widget.api, room: DuelLink.newRoom(), side: 'screen', onMessage: _onPhone)
      ..addListener(() => super.setState(() {}))
      ..put(_message);
    link.open();
    final hold = !_paused && _canPause;
    if (hold) _pause();
    await showDialog<void>(
      context: context,
      builder: (_) => DuelPhoneDialog(s: s, link: link),
    );
    if (mounted && hold && _paused) _pause();
  }

  void _onTick(Duration now) {
    // A tab in the background gets no frames; its long gap must not eat the clock.
    final ms = min((now - _before).inMilliseconds, 500);
    if (ms <= 0) return;
    _before += now - _before;
    if (_paused) return;
    if (_phase == _Phase.told && _spent + ms < _toldMs && (_spent < _readyMs) == (_spent + ms < _readyMs)) {
      _spent += ms;
      return;
    }
    // Nothing on the screen changes until the next whole second: no need to draw the map again.
    final left = _duel.players[_duel.turn].left;
    if (_phase == _Phase.ask && left > ms && (left / 1000).ceil() == ((left - ms) / 1000).ceil()) {
      _duel.tick(ms);
      return;
    }
    setState(() {
      switch (_phase) {
        case _Phase.fly:
          _spent += ms;
          if (_spent >= _flyMs) _go(_Phase.ask);
        case _Phase.ask:
          final item = _duel.item;
          if (_duel.tick(ms)) _tell(item, false);
        case _Phase.told:
          _spent += ms;
          if (_spent >= _toldMs) _leave();
        case _Phase.ready || _Phase.shown || _Phase.over:
          break;
      }
    });
  }

  void _go(_Phase phase) {
    _phase = phase;
    _spent = 0;
  }

  void _tell(int item, bool correct) {
    _at = _target(item);
    _told = (item, correct);
    _toldMs = _phase == _Phase.shown ? _shownMs : (correct ? _rightMs : _wrongMs);
    _go(_Phase.told);
  }

  /// After the name: to the next place, or to the result.
  void _leave() {
    if (_duel.finished) {
      _ticker.stop();
      _go(_Phase.over);
    } else {
      _from = _view;
      _depart();
    }
  }

  /// The flight to the next place, or straight there for those who asked for less motion.
  void _depart() => _go(MediaQuery.disableAnimationsOf(context) ? _Phase.ask : _Phase.fly);

  void _start() => setState(() {
    _from = _view;
    _before = Duration.zero;
    if (!_ticker.isActive) _ticker.start();
    _depart();
  });

  bool get _canJudge => (_phase == _Phase.ask || _phase == _Phase.shown) && !_paused;

  /// The teacher without a phone: the name for everyone, and the judgement after it.
  void _show() {
    if (_phase == _Phase.ask && !_paused) setState(() => _go(_Phase.shown));
  }

  void _judge(bool correct) {
    if (!_canJudge) return;
    final item = _duel.item;
    setState(() {
      _duel.judge(correct);
      _tell(item, correct);
    });
    unawaited(HapticFeedback.selectionClick());
  }

  void _rejudge() => setState(() {
    _duel.rejudge();
    final j = _duel.last!;
    if (_phase == _Phase.told) {
      _told = (j.item, j.correct);
    } else if (_duel.finished) {
      _ticker.stop();
      _paused = false;
      _go(_Phase.over);
    } else if (_phase == _Phase.over) {
      _at = _target(j.item);
      _start();
    }
  });

  void _again() => setState(() {
    _ticker.stop();
    _deck.next();
    _duel = _newDuel(++_first);
    _told = null;
    _at = _from = null;
    _paused = false;
    _go(_Phase.ready);
  });

  bool get _canPause => const [_Phase.fly, _Phase.ask, _Phase.told].contains(_phase);

  void _pause() {
    if (_canPause) setState(() => _paused = !_paused);
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final key = e.logicalKey;
    if (key == LogicalKeyboardKey.space && _phase == _Phase.ready) {
      _start();
    } else if (key == LogicalKeyboardKey.space) {
      _judge(true);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _judge(false);
    } else if (e.physicalKey == PhysicalKeyboardKey.keyA) {
      // The key itself, so it works with the Georgian layout too.
      _show();
    } else if (e.physicalKey == PhysicalKeyboardKey.keyP) {
      _pause();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  DuelView _target(int item) => DuelView.around(map.asked[item].focus, _aspect, georgia: map.georgia);

  DuelView get _view => switch (_phase) {
    _Phase.ready => DuelView.fit(map.whole, _aspect),
    _Phase.fly => DuelView.between(_from!, _target(_duel.item), min(1, _spent / _flyMs)),
    _Phase.ask || _Phase.shown => _target(_duel.item),
    _Phase.told || _Phase.over => _at ?? DuelView.fit(map.whole, _aspect),
  };

  /// Where the map stands and, before it leaves, where it goes: drawn while it stands still.
  List<DuelView> get _sharp => [
    if (_phase == _Phase.fly) _from! else _view,
    if (_phase == _Phase.ready || _phase == _Phase.fly || (_phase == _Phase.told && _spent >= _readyMs))
      _target(_duel.item),
  ];

  DuelShape? get _lit => switch (_phase) {
    _Phase.ready => null,
    _Phase.fly || _Phase.ask || _Phase.shown => map.asked[_duel.item],
    _Phase.told || _Phase.over => _told == null ? null : map.asked[_told!.$1],
  };

  /// Whose card is lit: while the name is told, still the one who answered.
  int get _active => _phase == _Phase.told ? _duel.last?.player ?? _duel.turn : _duel.turn;

  Widget _card(int i, {required bool big}) {
    final p = _duel.players[i];
    final scheme = Theme.of(context).colorScheme;
    final on = _active == i && _phase != _Phase.over && p.out == null;
    final low = p.left <= 10000;
    final ink = on ? scheme.onPrimary : scheme.onSurface;
    final card = AnimatedContainer(
      key: Key('duel_card_$i'),
      duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 200),
      padding: EdgeInsets.symmetric(horizontal: big ? 16 : 10, vertical: big ? 8 : 4),
      decoration: BoxDecoration(
        color: on ? scheme.primary : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      foregroundDecoration: p.out == null
          ? null
          : BoxDecoration(color: scheme.surface.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(12)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            p.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: big ? 20 : 14, fontWeight: FontWeight.w600, color: ink),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(color: low ? scheme.error : null, borderRadius: BorderRadius.circular(8)),
                  child: Text(
                    '${(p.left / 1000).ceil()}',
                    key: Key('duel_clock_$i'),
                    style: TextStyle(
                      fontSize: big ? 48 : 26,
                      height: 1.15,
                      fontWeight: FontWeight.bold,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: low ? scheme.onError : ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.star, size: big ? 24 : 16, color: ink),
                const SizedBox(width: 2),
                Text(
                  '${p.score}',
                  key: Key('duel_score_$i'),
                  style: TextStyle(fontSize: big ? 24 : 16, fontWeight: FontWeight.w600, color: ink),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    // Bare numbers say nothing by themselves.
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: s.f('duel_card', [p.name, '${(p.left / 1000).ceil()}', '${p.score}']),
      child: card,
    );
  }

  /// The answer, once judged or asked for; until then whose turn it is.
  Widget _banner() {
    final theme = Theme.of(context);
    final told = _phase == _Phase.told ? _told : null;
    final name = told != null ? told.$1 : (_phase == _Phase.shown ? _duel.item : null);
    return Semantics(
      container: true,
      child: SizedBox(
        height: 44,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: name != null
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (told != null) ...[
                        Icon(
                          told.$2 ? Icons.check_circle : Icons.cancel,
                          color: told.$2 ? goodColour(context) : theme.colorScheme.error,
                          size: 30,
                        ),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        map.asked[name].name(widget.lang)!,
                        style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ],
                  )
                : Text(
                    _paused ? s['duel_paused'] : s.f('duel_turn', [_duel.players[_duel.turn].name]),
                    key: const Key('duel_turn'),
                    style: theme.textTheme.titleLarge,
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buttons() {
    final can = _canJudge, shown = _phase == _Phase.shown;
    Widget label(String key) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(s[key], style: const TextStyle(fontSize: 18)),
      ),
    );
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            key: const Key('duel_correct'),
            style: FilledButton.styleFrom(backgroundColor: Colors.green.shade700, foregroundColor: Colors.white),
            onPressed: can ? () => _judge(true) : null,
            icon: const Icon(Icons.check),
            label: label('duel_correct'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FilledButton.tonalIcon(
            key: const Key('duel_pass'),
            onPressed: can ? () => _judge(false) : null,
            icon: Icon(shown ? Icons.close : Icons.skip_next),
            label: label(shown ? 'duel_wrong' : 'duel_pass'),
          ),
        ),
      ],
    );
  }

  /// The way back from a wrong press. Its place is kept, so nothing jumps.
  /// Where one line would come out too small to read, there are two.
  Widget _mistake() => SizedBox(
    height: 40,
    child: _duel.last == null
        ? null
        : LayoutBuilder(
            builder: (context, box) {
              final text = s[_duel.last!.correct ? 'duel_to_pass' : 'duel_to_correct'], narrow = box.maxWidth < 300;
              return TextButton.icon(
                key: const Key('duel_rejudge'),
                style: narrow ? TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)) : null,
                onPressed: _rejudge,
                icon: const Icon(Icons.undo, size: 18),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: narrow
                      ? Text(text.replaceFirst(': ', ':\n'), style: const TextStyle(fontSize: 13, height: 1.2))
                      : Text(text),
                ),
              );
            },
          ),
  );

  /// The answer for everyone, for a teacher without the phone; beside it the way back.
  Widget _answer() => Row(
    children: [
      Expanded(
        child: OutlinedButton.icon(
          key: const Key('duel_show'),
          onPressed: _phase == _Phase.ask && !_paused ? _show : null,
          icon: const Icon(Icons.visibility_outlined, size: 20),
          label: FittedBox(fit: BoxFit.scaleDown, child: Text(s['duel_show'])),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(child: _mistake()),
    ],
  );

  bool get _connected => _link?.peer ?? false;

  Widget _panel(bool wide) {
    final middle = _phase == _Phase.ready
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton.icon(
                key: const Key('duel_start'),
                onPressed: _start,
                icon: const Icon(Icons.play_arrow),
                label: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Text(s['duel_start'], style: const TextStyle(fontSize: 20)),
                ),
              ),
              const SizedBox(height: 8),
              if (_connected)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle, color: goodColour(context)),
                    const SizedBox(width: 8),
                    Flexible(child: Text(s['duel_phone_on'], key: const Key('duel_phone_on'))),
                  ],
                )
              else ...[
                OutlinedButton.icon(
                  key: const Key('duel_phone_first'),
                  onPressed: _phone,
                  icon: const Icon(Icons.phone_android),
                  label: Text(s['duel_phone']),
                ),
                const SizedBox(height: 4),
                Text(s['duel_phone_or'], textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
              ],
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: [_banner(), _buttons(), const SizedBox(height: 4), _answer()],
          );
    final count = _duel.players.length;
    if (count == 2 && wide) {
      return Row(
        children: [
          Expanded(flex: 2, child: _card(0, big: true)),
          const SizedBox(width: 16),
          Expanded(flex: 4, child: Center(child: middle)),
          const SizedBox(width: 16),
          Expanded(flex: 2, child: _card(1, big: true)),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            // As many in a row as have room, so every clock is on the screen.
            final columns = min(count, max(2, box.maxWidth ~/ 150));
            final width = (box.maxWidth - 6 * (columns - 1)) / columns - 0.01;
            return ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.3),
              child: SingleChildScrollView(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (var i = 0; i < count; i++) SizedBox(width: width, child: _card(i, big: false))],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 4),
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: middle),
      ],
    );
  }

  Widget _result() {
    final text = Theme.of(context).textTheme;
    return ColoredBox(
      key: const Key('duel_result'),
      color: Colors.black54,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Card(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 460),
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.emoji_events, size: 56, color: Color(0xFFE0A100)),
                  Text(
                    s.f('duel_winner', [_duel.winner!.name]),
                    textAlign: TextAlign.center,
                    style: text.headlineSmall,
                  ),
                  if (_told case (final item, _)?) ...[
                    const SizedBox(height: 4),
                    Text(s.f('duel_was', [map.asked[item].name(widget.lang)!]), textAlign: TextAlign.center),
                  ],
                  const SizedBox(height: 12),
                  for (final (i, p) in _duel.ranking.indexed)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          SizedBox(width: 28, child: Text('${i + 1}.')),
                          Expanded(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                          const Icon(Icons.star, size: 16),
                          const SizedBox(width: 4),
                          Text('${p.score}', semanticsLabel: s.f('points', ['${p.score}'])),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    key: const Key('duel_again'),
                    onPressed: _again,
                    icon: const Icon(Icons.replay),
                    label: Text(s['duel_again']),
                  ),
                  _mistake(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: _key,
    child: Scaffold(
      appBar: AppBar(
        toolbarHeight: 44,
        title: Text(s['game_duel']),
        actions: [
          IconButton(
            key: const Key('duel_phone'),
            tooltip: s[_connected ? 'duel_phone_on' : 'duel_phone'],
            icon: Icon(
              _connected ? Icons.phonelink_ring : Icons.phone_android,
              color: _connected ? goodColour(context) : null,
            ),
            onPressed: _phone,
          ),
          IconButton(
            key: const Key('duel_pause'),
            tooltip: s[_paused ? 'duel_resume' : 'duel_pause'],
            icon: Icon(_paused ? Icons.play_arrow : Icons.pause),
            onPressed: _canPause ? _pause : null,
          ),
        ],
      ),
      body: SafeArea(
        child: Stack(
          children: [
            // Buttons take no focus: the space bar must judge, not press the last button again.
            Focus(
              canRequestFocus: false,
              descendantsAreFocusable: false,
              child: Column(
                children: [
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        LayoutBuilder(
                          builder: (context, box) {
                            _aspect = box.maxWidth / max(1, box.maxHeight);
                            return DuelMapView(map: map, view: _view, lit: _lit, sharp: _sharp);
                          },
                        ),
                        Align(
                          alignment: Alignment.bottomRight,
                          child: Container(
                            color: Colors.white70,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: MapCredit(duelCredits(map.georgia), color: Colors.black87),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: MediaQuery.withClampedTextScaling(
                      // Already large, and it must leave room for the map.
                      maxScaleFactor: 1.2,
                      child: Builder(builder: (context) => _panel(MediaQuery.sizeOf(context).width >= 760)),
                    ),
                  ),
                ],
              ),
            ),
            if (_phase == _Phase.over) Positioned.fill(child: _result()),
          ],
        ),
      ),
    ),
  );
}
