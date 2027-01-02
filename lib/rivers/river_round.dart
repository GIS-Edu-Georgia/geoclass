import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y.dart';
import '../games/game.dart';
import '../l10n.dart';
import '../map_credit.dart';
import '../queue.dart';
import 'river_data.dart';
import 'river_map_view.dart';
import 'river_tasks.dart';

/// What the student's side of the river game's modes has in common: one task after another beside the map, answers
/// kept on the device and sent when there is a connection, and the result at the end.
abstract class RiverRoundState<T extends StatefulWidget> extends State<T> {
  late final _queue = SubmissionQueue(ctx.token, ctx.api.submit, onReply: _onReply);
  final view = GlobalKey<RiverMapViewState>();
  Timer? _retry;
  String _participant = '';
  bool _bad = false, _failed = false, busy = false;
  String? error;

  String? system;
  bool show = true, named = true, flat = false;
  double least = 25;
  RiverData? _data;
  late bool names;

  /// The answers already sent, and what the server said to each, by the number of the task.
  final sent = <Map<String, dynamic>>[];
  final replies = <int, Map<String, dynamic>>{};

  /// The task on the screen; equal to [count] at the end.
  int at = 0;

  PlayContext get ctx;
  int get count;

  /// Reads the mode's own settings; throws when this version of the app does not know them.
  void read(Map<String, dynamic> settings);

  /// Loads the map, and throws when it does not fit the tasks: an update is needed.
  Future<RiverData> load();

  /// The task in words.
  String taskText(int i, RiverData data);

  Widget map(RiverData data);

  /// What is under the map, or beside it, while the task waits for an answer.
  List<Widget> asking(RiverData data);

  /// The lines under the points.
  List<String> explanation(RiverData data);

  /// A new task is on the screen.
  void fresh();

  S get s => ctx.s;
  String get _key => 'progress_${ctx.token}';
  bool get answered => at < sent.length;
  Map<String, dynamic>? get reply => answered ? replies[at] : null;

  @override
  void initState() {
    super.initState();
    try {
      final st = ctx.settings;
      read(st);
      system = st['system'] as String?;
      show = st['show'] as bool;
      named = st['names'] as bool;
      least = (st['least'] as num).toDouble();
    } on Object {
      _bad = true;
    }
    names = named;
    if (!_bad) _load();
  }

  @override
  void dispose() {
    _retry?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    _participant = await participantId(ctx.token);
    final saved = (await SharedPreferences.getInstance()).getString(_key);
    if (saved != null && sent.isEmpty) {
      try {
        final d = jsonDecode(saved) as Map<String, dynamic>;
        if (d['resetAt'] == ctx.resetAt) {
          final answers = [for (final a in d['sent'] as List) a as Map<String, dynamic>];
          final said = {
            for (final MapEntry(:key, :value) in (d['replies'] as Map<String, dynamic>).entries)
              int.parse(key): value as Map<String, dynamic>,
          };
          sent.addAll(answers.take(count));
          replies.addAll(said);
          at = ((d['at'] as num).toInt()).clamp(0, sent.length);
        }
      } on Object {
        // A damaged save starts again; the server keeps the first answers.
      }
    }
    try {
      final data = await load();
      if (!mounted) return;
      setState(() {
        _data = data;
        _failed = false;
      });
    } on Object {
      if (mounted) setState(() => _failed = true);
      return;
    }
    _flush();
  }

  Future<void> _save() async => (await SharedPreferences.getInstance()).setString(
    _key,
    jsonEncode({
      'resetAt': ctx.resetAt,
      'sent': sent,
      'replies': {for (final MapEntry(:key, :value) in replies.entries) '$key': value},
      'at': at,
    }),
  );

  void _onReply(Map<String, dynamic> item, Map<String, dynamic> reply) {
    if (item['token'] != ctx.token || item['round'] is! int || !mounted) return;
    setState(() => replies[item['round'] as int] = reply);
    _save();
  }

  Future<void> _flush() async {
    _retry?.cancel();
    final refused = await _queue.flush();
    final pending = await _queue.pending();
    if (!mounted) return;
    if (refused == 'session_paused' || refused == 'session_closed') {
      ctx.onStopped(refused!.replaceFirst('session_', ''));
      return;
    }
    if (refused != null) setState(() => error = s[refused]);
    if (pending > 0) _retry = Timer(const Duration(seconds: 15), _flush);
  }

  /// The place on the map as it is sent: about a metre.
  ({double lat, double lon}) placeOn(RiverData data, Offset cells) {
    final p = data.toMap(cells);
    double short(double v) => (v * 1e5).roundToDouble() / 1e5;
    return (lat: short(p.latitude), lon: short(p.longitude));
  }

  /// Keeps the answer, which has a place of its own, and sends it.
  Future<void> send(Map<String, dynamic> answer) async {
    if (busy || answered) return;
    setState(() => busy = true);
    await _queue.add({
      'token': ctx.token,
      'submissionId': randomId(),
      'participantId': _participant,
      'round': at,
      'answer': answer,
      'lat': answer['lat'],
      'lon': answer['lon'],
    });
    sent.add(answer);
    // A test goes straight on: there is nothing to look at.
    if (!show) {
      at++;
      fresh();
    }
    await _save();
    if (mounted) setState(() => busy = false);
    await _flush();
  }

  void _next() {
    setState(() {
      at++;
      error = null;
      fresh();
    });
    _save();
  }

  void slow() {
    if (!mounted) return;
    setState(() => flat = true);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s['rivers_slow'])));
  }

  // --- The page ---

  Widget _message(String text, {VoidCallback? retry}) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, textAlign: TextAlign.center),
          if (retry != null) ...[const SizedBox(height: 12), FilledButton(onPressed: retry, child: Text(s['retry']))],
        ],
      ),
    ),
  );

  Widget _tool(String key, String tip, Widget child, VoidCallback onPressed, {bool on = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: IconButton.filledTonal(key: Key(key), tooltip: tip, isSelected: on, onPressed: onPressed, icon: child),
  );

  Widget _withTools(Widget map) => Stack(
    children: [
      Positioned.fill(child: map),
      Positioned(
        right: 8,
        top: 8,
        child: Column(
          children: [
            _tool(
              'rivers_flat',
              flat ? '3D' : '2D',
              Text(flat ? '3D' : '2D', style: const TextStyle(fontWeight: FontWeight.bold)),
              () => setState(() => flat = !flat),
            ),
            _tool('rivers_reset', s['relief3d_reset'], const Icon(Icons.restart_alt), () => view.currentState?.reset()),
            if (named)
              _tool(
                'rivers_names',
                s['rivers_names'],
                const Icon(Icons.label_outline),
                () => setState(() => names = !names),
                on: names,
              ),
          ],
        ),
      ),
    ],
  );

  Widget _panel(RiverData data, TextTheme text) {
    final reply = this.reply;
    final next = FilledButton(
      key: const Key('rivers_next'),
      onPressed: _next,
      child: Text(s[at == count - 1 ? 'rivers_finish' : 'rivers_next']),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (error != null)
          Live(
            child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        if (!answered)
          ...asking(data)
        else if (reply == null) ...[
          Live(child: Text(s['rivers_waiting'])),
          const SizedBox(height: 8),
          next,
        ] else ...[
          Live(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.f('rivers_points', [(reply['score'] as num? ?? 0).round()]),
                  key: const Key('rivers_score'),
                  style: text.titleLarge,
                ),
                for (final l in explanation(data)) Padding(padding: const EdgeInsets.only(top: 4), child: Text(l)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          next,
        ],
        const SizedBox(height: 4),
        MapCredit(riverCredits(data, flat: flat)),
      ],
    );
  }

  Widget _end(RiverData data, TextTheme text) {
    final scores = [for (var i = 0; i < count; i++) (replies[i]?['score'] as num?)?.round()];
    final known = scores.nonNulls.toList();
    final good = known.where((v) => v >= riverGood).length;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Semantics(header: true, child: Text(s['rivers_done'], style: text.titleLarge)),
            const SizedBox(height: 8),
            if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            if (!show)
              Text(s['rivers_exam_done'])
            else ...[
              if (known.isNotEmpty) ...[
                Text(
                  s.f('rivers_total', [(known.reduce((a, b) => a + b) / known.length).round()]),
                  key: const Key('rivers_total'),
                  style: text.titleMedium,
                ),
                Text(s.f('rivers_good_n', [good, known.length - good])),
                Text(s['rivers_good_note'], style: text.bodySmall),
              ],
              if (known.length < count) Text(s['rivers_waiting']),
              for (var i = 0; i < count; i++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${i + 1}. ${taskText(i, data)}'),
                  trailing: RowEnd(child: Text(scores[i] == null ? '…' : '${scores[i]}', style: text.titleMedium)),
                ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_bad) return _message(s['session_unreadable']);
    if (_failed) return _message(s['rivers_failed'], retry: _load);
    final data = _data;
    if (data == null) return const Center(child: CircularProgressIndicator());
    final text = Theme.of(context).textTheme;
    if (at >= count) return _end(data, text);
    final task = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.f('rivers_task_n', [at + 1, count]), style: text.bodySmall),
        Live(
          child: Text(taskText(at, data), key: const Key('rivers_task'), style: text.titleMedium),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) {
        // Beside the map where there is room; on a phone above and under it, the lower part never over half.
        if (box.maxWidth >= 800) {
          return Row(
            children: [
              Expanded(child: _withTools(map(data))),
              SizedBox(
                width: 320,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [task, const SizedBox(height: 16), _panel(data, text)],
                ),
              ),
            ],
          );
        }
        return Column(
          children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: task),
            Expanded(child: _withTools(map(data))),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: box.maxHeight * 0.5),
              child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: _panel(data, text)),
            ),
          ],
        );
      },
    );
  }
}
