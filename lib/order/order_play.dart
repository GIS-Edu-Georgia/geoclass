import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y.dart';
import '../games/game.dart';
import '../l10n.dart';
import '../queue.dart';

/// A place as the student sees it: a name, nothing of where it lies.
class _Item {
  final String id, ka, en;
  const _Item(this.id, this.ka, this.en);
  String name(String lang) => lang == 'ka' ? ka : en;
}

/// The student's order game: one question at a time, the names dragged into order and sent. The server gives back
/// the score only; the right order is the teacher's to show.
class OrderPlay extends StatefulWidget {
  final PlayContext ctx;
  const OrderPlay({super.key, required this.ctx});
  @override
  State<OrderPlay> createState() => _OrderPlayState();
}

class _OrderPlayState extends State<OrderPlay> {
  late final _queue = SubmissionQueue(widget.ctx.token, widget.ctx.api.submit, onReply: _onReply);
  final _replies = <String, Map<String, dynamic>>{};
  Timer? _retry;

  String _direction = 'ns', _participant = '';
  List<List<_Item>> _questions = [];
  late List<List<_Item>> _orders;

  /// Round → score, once the server has it; a round in [_sent] is waiting for a connection.
  final _scores = <int, int>{};
  final _sent = <int>{};
  int _at = 0;
  bool _bad = false, _busy = false, _ready = false;
  String? _error;

  S get s => widget.ctx.s;
  String get _progressKey => 'progress_${widget.ctx.token}';

  @override
  void initState() {
    super.initState();
    try {
      final st = widget.ctx.settings;
      _direction = st['direction'] as String;
      _questions = [
        for (final q in (st['questions'] as List).cast<Map<String, dynamic>>())
          [
            for (final i in (q['items'] as List).cast<Map<String, dynamic>>())
              _Item(i['id'] as String, i['ka'] as String, i['en'] as String),
          ],
      ];
      if (_questions.isEmpty) _bad = true;
    } on Object {
      _bad = true;
    }
    _orders = [
      for (final q in _questions) [...q],
    ];
    if (!_bad) _load();
  }

  @override
  void dispose() {
    _retry?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    _participant = await participantId(widget.ctx.token);
    final saved = (await SharedPreferences.getInstance()).getString(_progressKey);
    if (saved != null) {
      try {
        final d = jsonDecode(saved) as Map<String, dynamic>;
        if (d['resetAt'] == widget.ctx.resetAt) {
          for (final MapEntry(:key, :value) in (d['scores'] as Map<String, dynamic>).entries) {
            _scores[int.parse(key)] = (value as num).toInt();
          }
          _sent.addAll([for (final r in d['sent'] as List? ?? const []) (r as num).toInt()]);
        }
      } on Object {
        // A damaged save starts again; the server keeps the first answer of each round.
      }
    }
    if (!mounted) return;
    setState(() {
      _ready = true;
      _at = _firstOpen();
    });
    _send();
  }

  int _firstOpen() {
    for (var i = 0; i < _questions.length; i++) {
      if (!_scores.containsKey(i) && !_sent.contains(i)) return i;
    }
    return _questions.length;
  }

  Future<void> _save() async => (await SharedPreferences.getInstance()).setString(
    _progressKey,
    jsonEncode({
      'resetAt': widget.ctx.resetAt,
      'scores': {for (final e in _scores.entries) '${e.key}': e.value},
      'sent': [..._sent],
    }),
  );

  void _onReply(Map<String, dynamic> item, Map<String, dynamic> reply) {
    if (item['token'] != widget.ctx.token) return;
    _replies[item['submissionId'] as String] = reply;
    final score = reply['score'];
    if (score is num && mounted) {
      setState(() {
        _scores[(item['round'] as num).toInt()] = score.toInt();
        _sent.remove((item['round'] as num).toInt());
      });
      _save();
    }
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
      // A round whose answer the server refused for good is no longer waiting: it opens again.
      final waiting = {for (final i in await _queue.waiting()) (i['round'] as num?)?.toInt()};
      if (!mounted) return;
      setState(() {
        _error = s[refused];
        _sent.removeWhere((r) => !waiting.contains(r) && !_scores.containsKey(r));
        // Back to the reopened question only from one that is done, not from one being arranged.
        if (_at >= _questions.length || _scores.containsKey(_at) || _sent.contains(_at)) _at = _firstOpen();
      });
      await _save();
    }
    if (pending > 0) _retry = Timer(const Duration(seconds: 15), _send);
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final round = _at;
    final id = randomId();
    await _queue.add({
      'token': widget.ctx.token,
      'submissionId': id,
      'participantId': _participant,
      'round': round,
      'answer': {
        'order': [for (final i in _orders[round]) i.id],
      },
      // The order game has no place; the server wants numbers there all the same.
      'lat': 0,
      'lon': 0,
    });
    _sent.add(round);
    await _save();
    await _send();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!_scores.containsKey(round) && _error == null) _error = s['emergency_queued'];
    });
  }

  void _next() => setState(() {
    _error = null;
    _at = _firstOpen();
  });

  void _move(List<_Item> list, int from, int to) {
    final place = list[from];
    setState(() => list.insert(to, list.removeAt(from)));
    SemanticsService.sendAnnouncement(
      View.of(context),
      s.f('order_moved', [place.name(widget.ctx.lang), to + 1]),
      Directionality.of(context),
    );
  }

  Widget _ordering(TextTheme text) {
    final list = _orders[_at];
    // On a phone the arrows leave less room: long names must not be cut in the middle of a word.
    final narrow = MediaQuery.sizeOf(context).width < 420;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s['order_drag_hint'], style: text.bodyMedium),
        const SizedBox(height: 12),
        Text(s['order_top_$_direction'], style: text.labelLarge, textAlign: TextAlign.center),
        const SizedBox(height: 4),
        ReorderableListView(
          key: const Key('order_play_list'),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          onReorder: (from, to) => _move(list, from, to > from ? to - 1 : to),
          children: [
            for (final (i, p) in list.indexed)
              ReorderableDelayedDragStartListener(
                key: ValueKey(p.id),
                index: i,
                child: Card(
                  child: ListTile(
                    minTileHeight: 64,
                    leading: Text('${i + 1}', style: text.titleLarge),
                    horizontalTitleGap: 8,
                    title: Text(p.name(widget.ctx.lang), style: narrow ? text.titleMedium : text.titleLarge),
                    contentPadding: const EdgeInsets.only(left: 12, right: 8),
                    // The arrows do the same as dragging: for the keyboard, a screen reader, or a hand that can't drag.
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          key: Key('order_up_${p.id}'),
                          tooltip: s.f('order_up', [p.name(widget.ctx.lang)]),
                          onPressed: i == 0 ? null : () => _move(list, i, i - 1),
                          icon: const Icon(Icons.arrow_upward),
                        ),
                        IconButton(
                          key: Key('order_down_${p.id}'),
                          tooltip: s.f('order_down', [p.name(widget.ctx.lang)]),
                          onPressed: i == list.length - 1 ? null : () => _move(list, i, i + 1),
                          icon: const Icon(Icons.arrow_downward),
                        ),
                        ReorderableDragStartListener(index: i, child: const Icon(Icons.drag_handle, size: 30)),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(s['order_bottom_$_direction'], style: text.labelLarge, textAlign: TextAlign.center),
        const SizedBox(height: 20),
        FilledButton.icon(
          key: const Key('order_send'),
          onPressed: _busy ? null : _submit,
          icon: const Icon(Icons.send),
          label: Padding(padding: const EdgeInsets.all(10), child: Text(s['order_send'])),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (_bad) return Center(child: Text(s['session_unreadable']));
    if (!_ready) return const Center(child: CircularProgressIndicator());
    final total = _scores.values.fold(0, (a, b) => a + b);
    final done = _at >= _questions.length;
    final answered = !done && (_scores.containsKey(_at) || _sent.contains(_at));
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (done) ...[
              // No total while an answer waits to be sent: a zero would read as its score.
              Text(
                _sent.isEmpty ? s.f('order_done', [total]) : s['order_done_waiting'],
                key: const Key('order_done'),
                style: text.headlineSmall,
              ),
              if (_sent.isNotEmpty)
                Padding(padding: const EdgeInsets.only(top: 12), child: Text(s['emergency_queued'])),
            ] else ...[
              Text('${s.f('order_question', [_at + 1])} / ${_questions.length}', style: text.labelLarge),
              const SizedBox(height: 4),
              Text(s['order_task_$_direction'], style: text.headlineSmall),
              const SizedBox(height: 16),
              if (!answered)
                _ordering(text)
              else ...[
                if (_scores[_at] != null)
                  Live(
                    child: Text(
                      s.f('order_score', [_scores[_at]]),
                      key: const Key('order_score'),
                      style: text.headlineMedium,
                    ),
                  ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  key: const Key('order_next'),
                  onPressed: _next,
                  icon: const Icon(Icons.arrow_forward),
                  label: Padding(padding: const EdgeInsets.all(10), child: Text(s['next'])),
                ),
              ],
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Live(
                  child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
