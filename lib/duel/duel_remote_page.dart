import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../a11y.dart';
import '../api.dart';
import '../home_page.dart';
import '../l10n.dart';
import '../settings.dart';
import 'duel_link.dart';

/// Where the QR code on the big screen leads: the teacher's phone. Without the teacher's key it asks for it, so a
/// student who scans the code sees no answers.
class DuelRemoteRoute extends StatelessWidget {
  final Settings settings;
  final String room;
  const DuelRemoteRoute({super.key, required this.settings, required this.room});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (_, _) => settings.isTeacher
        ? DuelRemotePage(
            key: ValueKey(settings.teacherKey),
            s: settings.s,
            lang: settings.lang,
            api: Api(teacherKey: settings.teacherKey),
            room: room,
          )
        : TeacherKeyPage(settings: settings),
  );
}

/// The duel in the teacher's hand: the right answer of the place on the big screen, and the buttons that judge it.
class DuelRemotePage extends StatefulWidget {
  final S s;
  final String lang;
  final Api api;
  final String room;
  const DuelRemotePage({super.key, required this.s, required this.lang, required this.api, required this.room});
  @override
  State<DuelRemotePage> createState() => _DuelRemotePageState();
}

class _DuelRemotePageState extends State<DuelRemotePage> {
  late final DuelLink _link;

  /// What the big screen said last (_DuelPageState._message in duel_page.dart).
  Map<String, dynamic>? _now;

  /// A press is on its way: no second one until the big screen answers.
  Timer? _sent;

  S get s => widget.s;

  @override
  void initState() {
    super.initState();
    _link = DuelLink(api: widget.api, room: widget.room, side: 'phone', onMessage: _onMessage)
      ..addListener(_changed)
      ..put({'do': 'hello'});
  }

  @override
  void dispose() {
    _sent?.cancel();
    _link.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  void _onMessage(Map<String, dynamic> message) => setState(() {
    _now = message;
    _sent?.cancel();
    _sent = null;
  });

  /// With the number of the place, so that a late press never judges the next one.
  void _do(String what) {
    unawaited(HapticFeedback.selectionClick());
    _link.put({'do': what, 'n': _now!['n']});
    setState(() => _sent = Timer(const Duration(seconds: 4), () => setState(() => _sent = null)));
  }

  Widget _button(String what, String label, IconData icon, {required bool on, Color? color, double height = 72}) {
    final style = FilledButton.styleFrom(
      minimumSize: Size.fromHeight(height),
      backgroundColor: color,
      foregroundColor: color == null ? null : Colors.white,
      textStyle: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600, fontFamily: 'NotoSansGeorgian'),
    );
    final press = on && _sent == null && _link.peer ? () => _do(what) : null;
    final text = FittedBox(fit: BoxFit.scaleDown, child: Text(s[label]));
    final key = Key('remote_$what');
    return color == null
        ? FilledButton.tonalIcon(key: key, style: style, onPressed: press, icon: Icon(icon, size: 30), label: text)
        : FilledButton.icon(key: key, style: style, onPressed: press, icon: Icon(icon, size: 30), label: text);
  }

  /// After a long time alone the link rests until it is asked again.
  Widget _again() => TextButton(key: const Key('remote_retry'), onPressed: _link.open, child: Text(s['retry']));

  Widget _waiting() {
    final error = _link.error;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (error == null) const CircularProgressIndicator() else const Icon(Icons.error_outline, size: 48),
            const SizedBox(height: 16),
            Text(
              s[error ?? 'duel_remote_wait'],
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(s['duel_remote_wait_hint'], textAlign: TextAlign.center),
            const SizedBox(height: 8),
            _again(),
          ],
        ),
      ),
    );
  }

  Widget _game(Map<String, dynamic> now) {
    final theme = Theme.of(context);
    final phase = now['phase'] as String;
    final paused = now['paused'] == true;
    final name = now[widget.lang == 'en' ? 'en' : 'ka'] as String?;
    final ok = now['ok'] as bool?;
    final asked = (phase == 'ask' || phase == 'shown') && !paused;
    return MediaQuery.withClampedTextScaling(
      // The big buttons keep their place under the answer.
      maxScaleFactor: 1.3,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_link.peer)
              Card(
                color: theme.colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Text(
                        s[_link.error ?? 'duel_remote_lost'],
                        key: const Key('remote_lost'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: theme.colorScheme.onErrorContainer),
                      ),
                      _again(),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (ok != null && phase == 'told')
                        Icon(
                          ok ? Icons.check_circle : Icons.cancel,
                          size: 40,
                          color: ok ? goodColour(context) : theme.colorScheme.error,
                        )
                      else if (name != null)
                        Text(s['duel_remote_answer'], style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Text(
                        name ?? s[phase == 'over' ? 'duel_remote_over' : 'duel_remote_ready'],
                        key: const Key('remote_answer'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      if (paused) ...[
                        const SizedBox(height: 8),
                        Text(s['duel_paused'], style: theme.textTheme.titleMedium),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (phase == 'ready')
              _button('start', 'duel_start', Icons.play_arrow, on: true, color: Colors.green.shade700, height: 96)
            else if (phase == 'over')
              _button('again', 'duel_again', Icons.replay, on: true)
            else if (paused)
              _button('resume', 'duel_resume', Icons.play_arrow, on: true, color: Colors.green.shade700, height: 96)
            else ...[
              _button('right', 'duel_correct', Icons.check, on: asked, color: Colors.green.shade700, height: 96),
              const SizedBox(height: 12),
              phase == 'shown'
                  ? _button('pass', 'duel_wrong', Icons.close, on: asked)
                  : _button('pass', 'duel_pass', Icons.skip_next, on: asked),
            ],
            SizedBox(
              height: 52,
              child: now['last'] == null
                  ? null
                  : TextButton.icon(
                      key: const Key('remote_undo'),
                      onPressed: _sent == null && _link.peer ? () => _do('undo') : null,
                      icon: const Icon(Icons.undo, size: 18),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(s[now['last'] == true ? 'duel_to_pass' : 'duel_to_correct']),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = _now;
    final can = now != null && const ['fly', 'ask', 'told'].contains(now['phase']) && now['paused'] != true;
    return Scaffold(
      appBar: AppBar(
        title: Text(s['game_duel']),
        actions: [
          if (can)
            IconButton(
              key: const Key('remote_pause'),
              tooltip: s['duel_pause'],
              icon: const Icon(Icons.pause),
              onPressed: _sent == null && _link.peer ? () => _do('pause') : null,
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: now == null ? _waiting() : _game(now),
          ),
        ),
      ),
    );
  }
}
