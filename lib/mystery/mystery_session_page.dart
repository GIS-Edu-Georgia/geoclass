import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../connection.dart';
import '../queue.dart';
import '../session_base.dart';
import 'mystery.dart';
import 'mystery_board.dart';

/// The teacher's page of a Mystery Country session: the same game as on one screen, but kept on the server and
/// played by the teams on their phones too. The teacher answers the questions and can move for any team.
class MysterySessionPage extends SessionPageBase {
  /// Stands in for [loadMystery] in tests.
  final Future<List<MysteryCountry>> Function()? load;
  const MysterySessionPage({super.key, required super.settings, required super.session, super.showQrOnOpen, this.load});
  @override
  State<MysterySessionPage> createState() => _MysterySessionPageState();
}

class _MysterySessionPageState extends SessionPageState<MysterySessionPage> {
  List<MysteryCountry>? _all;
  bool _failed = false, _sending = false;

  MysteryOnline? get _game => MysteryOnline.of(session.settings, session.status);

  @override
  void initState() {
    super.initState();
    _load();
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

  @override
  bool get hasMap => false;
  // The game is in the session's settings; no student sends an answer.
  @override
  void onRows(List<Map<String, dynamic>> rows) {}
  @override
  List<LatLng> get fitPoints => const [];
  @override
  int get answerCount => 0;
  @override
  int get shownCount => 0;
  @override
  String get resetBody => s.f('mystery_reset_confirm', [session.name]);
  @override
  String exportCsv() {
    String cell(String v) => '"${v.replaceAll('"', '""')}"';
    final game = _game;
    return [
      '\uFEFFteam,score',
      if (game != null)
        for (final i in game.ranking) '${cell(game.teams[i])},${game.scores[i]}',
      '',
    ].join('\r\n');
  }

  @override
  String exportGeoJson() => '{}';
  @override
  List<Widget> mapLayers() => const [];
  @override
  List<Widget> mapOverlays() => const [];

  Future<void> _move(Map<String, dynamic> move) async {
    final game = _game;
    if (game == null || _sending) return;
    setState(() => _sending = true);
    // If a team was quicker the move is refused, and the refresh that follows brings theirs.
    await run(() async {
      final updated = await api.playAsTeacher(session.id, randomId(), game.n, move);
      if (mounted) setState(() => session = updated);
    });
    if (mounted) setState(() => _sending = false);
  }

  @override
  List<Widget> sessionActions(bool wide) => [
    if (session.status != 'closed' && _game?.phase != MysteryPhase.over)
      IconButton(
        key: const Key('mystery_pause'),
        tooltip: s[session.status == 'paused' ? 'duel_resume' : 'duel_pause'],
        icon: Icon(session.status == 'paused' ? Icons.play_arrow : Icons.pause),
        onPressed: () =>
            run(() => api.updateSession(session.id, {'status': session.status == 'paused' ? 'open' : 'paused'})),
      ),
  ];

  /// Until the first move: how the teams come in, and the countries for the teacher.
  Widget _before(MysteryOnline game, Map<String, MysteryCountry> byId) => Padding(
    key: const Key('mystery_before'),
    padding: const EdgeInsets.only(bottom: 12),
    child: Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s['mystery_join']),
            const SizedBox(height: 8),
            Text('${s['mystery_join_secret']} ${s['mystery_peek_warn']}'),
            const SizedBox(height: 8),
            HoldToSee(
              key: const Key('mystery_peek_all'),
              label: s['mystery_peek_all'],
              secret: [
                for (final (i, id) in game.secrets.indexed) '${i + 1}. ${byId[id]?.name(lang) ?? id}',
              ].join('\n'),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget panel() {
    final game = _game, all = _all;
    if (_failed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(s['mystery_failed'], textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: _load, child: Text(s['retry'])),
          ],
        ),
      );
    }
    if (all == null) return const Center(child: CircularProgressIndicator());
    final byId = {for (final c in all) c.id: c};
    final secret = byId[game?.country];
    if (game == null || secret == null) return Center(child: Text(s['session_unreadable']));
    return MysteryBoard(
      s: s,
      game: game,
      all: all,
      secret: secret,
      move: _sending ? null : _move,
      stopped: session.status == 'closed' ? s['status_closed'] : null,
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Without any connection the bar at the bottom says so already.
          if (offline && Connection.online.value) MysteryTrouble(s: s),
          if (game.n == 0) _before(game, byId),
          if (game.phase != MysteryPhase.over)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                s.f('mystery_round', [game.round + 1, game.rounds]),
                key: const Key('mystery_round'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
        ],
      ),
    );
  }
}
