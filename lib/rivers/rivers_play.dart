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
import 'river_map_page.dart';
import 'river_map_view.dart';
import 'river_tasks.dart';

/// "Find it on the map": one task after another, each answered by a touch. Until "Answer" is pressed the mark can be
/// moved; after it the right place and a short explanation are shown, unless the session is a test. Answers are kept
/// on the device and sent when there is a connection.
class RiversPlay extends StatefulWidget {
  final PlayContext ctx;
  final Future<RiverData> Function() load;
  const RiversPlay({super.key, required this.ctx, this.load = loadRiverData});
  @override
  State<RiversPlay> createState() => _RiversPlayState();
}

class _RiversPlayState extends State<RiversPlay> {
  late final _queue = SubmissionQueue(widget.ctx.token, widget.ctx.api.submit, onReply: _onReply);
  final _view = GlobalKey<RiverMapViewState>();
  Timer? _retry;
  String _participant = '';
  bool _bad = false, _failed = false, _busy = false;
  String? _error;

  List<RiverTask> _tasks = const [];
  String? _system;
  bool _show = true, _named = true;
  double _least = 25;
  RiverData? _data;

  bool _flat = false;
  late bool _names;

  /// Places already sent, as [lon, lat], and what the server said to each, by the number of the task.
  final _sent = <List<double>>[];
  final _replies = <int, Map<String, dynamic>>{};

  /// The task on the screen; equal to the number of tasks at the end.
  int _at = 0;
  Offset? _mark;

  S get s => widget.ctx.s;
  String get _key => 'progress_${widget.ctx.token}';
  bool get _answered => _at < _sent.length;
  bool get _over => _at >= _tasks.length;

  @override
  void initState() {
    super.initState();
    try {
      final st = widget.ctx.settings;
      if (st['mode'] != 'find') throw const FormatException();
      _tasks = RiverTask.listOf(st['tasks']);
      _system = st['system'] as String?;
      _show = st['show'] as bool;
      _named = st['names'] as bool;
      _least = (st['least'] as num).toDouble();
    } on Object {
      _bad = true;
    }
    _names = _named;
    if (!_bad) _load();
  }

  @override
  void dispose() {
    _retry?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    _participant = await participantId(widget.ctx.token);
    final saved = (await SharedPreferences.getInstance()).getString(_key);
    if (saved != null && _sent.isEmpty) {
      try {
        final d = jsonDecode(saved) as Map<String, dynamic>;
        if (d['resetAt'] == widget.ctx.resetAt) {
          final sent = [
            for (final p in d['sent'] as List) [for (final v in p as List) (v as num).toDouble()],
          ];
          final replies = {
            for (final MapEntry(:key, :value) in (d['replies'] as Map<String, dynamic>).entries)
              int.parse(key): value as Map<String, dynamic>,
          };
          _sent.addAll(sent.take(_tasks.length));
          _replies.addAll(replies);
          _at = ((d['at'] as num).toInt()).clamp(0, _sent.length);
        }
      } on Object {
        // A damaged save starts again; the server keeps the first answers.
      }
    }
    try {
      final data = await widget.load();
      // A river this version of the map does not have: an update is needed.
      if (_tasks.any((t) => t.river != null && data.byId(t.river!) == null)) throw const FormatException();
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
      'resetAt': widget.ctx.resetAt,
      'sent': _sent,
      'replies': {for (final MapEntry(:key, :value) in _replies.entries) '$key': value},
      'at': _at,
    }),
  );

  void _onReply(Map<String, dynamic> item, Map<String, dynamic> reply) {
    if (item['token'] != widget.ctx.token || item['round'] is! int || !mounted) return;
    setState(() => _replies[item['round'] as int] = reply);
    _save();
  }

  Future<void> _flush() async {
    _retry?.cancel();
    final refused = await _queue.flush();
    final pending = await _queue.pending();
    if (!mounted) return;
    if (refused == 'session_paused' || refused == 'session_closed') {
      widget.ctx.onStopped(refused!.replaceFirst('session_', ''));
      return;
    }
    if (refused != null) setState(() => _error = s[refused]);
    if (pending > 0) _retry = Timer(const Duration(seconds: 15), _flush);
  }

  // --- The answer ---

  void _touch(RiverTouch t) {
    if (_answered || _busy) return;
    final kind = _tasks[_at].kind;
    // A river is meant by touching it; a source, a mouth or the divide by the place itself.
    final line = kind == RiverKind.tributary || kind == RiverKind.main;
    setState(() {
      _mark = line ? t.onRiver ?? t.at : t.at;
      _error = null;
    });
  }

  Future<void> _answer() async {
    final mark = _mark;
    if (mark == null || _busy || _answered) return;
    final at = _data!.toMap(mark);
    double short(double v) => (v * 1e5).roundToDouble() / 1e5;
    final lat = short(at.latitude), lon = short(at.longitude);
    setState(() => _busy = true);
    await _queue.add({
      'token': widget.ctx.token,
      'submissionId': randomId(),
      'participantId': _participant,
      'round': _at,
      'answer': {'lat': lat, 'lon': lon},
      'lat': lat,
      'lon': lon,
    });
    _sent.add([lon, lat]);
    // A test goes straight on: there is nothing to look at.
    if (!_show) _at++;
    _mark = null;
    await _save();
    if (mounted) setState(() => _busy = false);
    await _flush();
  }

  void _next() {
    setState(() {
      _at++;
      _mark = null;
      _error = null;
    });
    _save();
  }

  void _slow() {
    if (!mounted) return;
    setState(() => _flat = true);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s['rivers_slow'])));
  }

  // --- After the answer ---

  Map<String, dynamic>? get _reply => _answered ? _replies[_at] : null;

  List<River> _right(RiverData data) => [
    for (final id in (_reply?['right'] as List? ?? const []).cast<String>()) ?data.byId(id),
  ];

  List<RiverMark> _marks(RiverData data) {
    if (!_answered) return [if (_mark case final m?) (at: m, right: false)];
    final task = _tasks[_at], river = task.of(data), p = _sent[_at];
    return [
      (at: data.toCells(p[0], p[1]), right: false),
      if (_reply != null && task.kind == RiverKind.source) (at: river!.line.first, right: true),
      if (_reply != null && task.kind == RiverKind.mouth) (at: river!.line.last, right: true),
    ];
  }

  List<String> _explanation(RiverData data) {
    final reply = _reply!, task = _tasks[_at], right = _right(data);
    final good = (reply['score'] as num? ?? 0) >= 100;
    final touched = switch (reply['touched']) {
      final String id => data.byId(id),
      _ => null,
    };
    final line = task.kind == RiverKind.tributary || task.kind == RiverKind.main;
    return [
      if (good) s['rivers_near'] else s.f('rivers_away', [((reply['m'] as num? ?? 0) / 1000).toStringAsFixed(1)]),
      if (line && touched != null && !good)
        touched.to != null
            ? s.f('rivers_touched_into', [touched.name(s.lang), data.rivers[touched.to!].name(s.lang)])
            : s.f('rivers_touched_sea', [
                touched.name(s.lang),
                s[touched.sea == Sea.black ? 'rivers_black' : 'rivers_caspian'],
              ]),
      if (right.isNotEmpty) s.f('rivers_right_ones', [right.take(5).map((r) => r.name(s.lang)).join(', ')]),
      s['rivers_about_${task.kind.name}'],
    ];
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

  Widget _map(RiverData data) {
    final task = _tasks[_at], open = !_answered || _reply == null;
    return Stack(
      children: [
        Positioned.fill(
          child: RiverMapView(
            key: _view,
            data: data,
            s: s,
            system: _system == null ? null : data.byId(_system!),
            // The river asked about is shown only where finding it is not the task.
            picked: task.kind == RiverKind.main || !open ? task.of(data) : null,
            flat: _flat,
            names: _names || !open,
            named: task.of(data),
            basin: false,
            ends: false,
            divide: !open && task.kind == RiverKind.divide,
            shortest: _least,
            marks: _marks(data),
            lit: open ? const [] : _right(data),
            onTouch: _touch,
            onSlow: _slow,
          ),
        ),
        Positioned(
          right: 8,
          top: 8,
          child: Column(
            children: [
              _tool(
                'rivers_flat',
                _flat ? '3D' : '2D',
                Text(_flat ? '3D' : '2D', style: const TextStyle(fontWeight: FontWeight.bold)),
                () => setState(() => _flat = !_flat),
              ),
              _tool(
                'rivers_reset',
                s['relief3d_reset'],
                const Icon(Icons.restart_alt),
                () => _view.currentState?.reset(),
              ),
              if (_named)
                _tool(
                  'rivers_names',
                  s['rivers_names'],
                  const Icon(Icons.label_outline),
                  () => setState(() => _names = !_names),
                  on: _names,
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _panel(RiverData data, TextTheme text) {
    final reply = _reply;
    final next = FilledButton(
      key: const Key('rivers_next'),
      onPressed: _next,
      child: Text(s[_at == _tasks.length - 1 ? 'rivers_finish' : 'rivers_next']),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_error != null)
          Live(
            child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        if (!_answered) ...[
          Text(s[_mark == null ? 'rivers_touch' : 'rivers_move']),
          const SizedBox(height: 8),
          FilledButton(
            key: const Key('rivers_answer'),
            onPressed: _mark == null || _busy ? null : _answer,
            child: Text(s['rivers_answer']),
          ),
        ] else if (reply == null) ...[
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
                for (final l in _explanation(data)) Padding(padding: const EdgeInsets.only(top: 4), child: Text(l)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          next,
        ],
        const SizedBox(height: 4),
        MapCredit(riverCredits(data, flat: _flat)),
      ],
    );
  }

  Widget _end(RiverData data, TextTheme text) {
    final scores = [for (var i = 0; i < _tasks.length; i++) (_replies[i]?['score'] as num?)?.round()];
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
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            if (!_show)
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
              if (known.length < _tasks.length) Text(s['rivers_waiting']),
              for (final (i, t) in _tasks.indexed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${i + 1}. ${t.text(s, data)}'),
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
    if (_over) return _end(data, text);
    final task = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.f('rivers_task_n', [_at + 1, _tasks.length]), style: text.bodySmall),
        Live(
          child: Text(_tasks[_at].text(s, data), key: const Key('rivers_task'), style: text.titleMedium),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 800;
        // Beside the map where there is room; on a phone above and under it, the lower part never over half.
        if (wide) {
          return Row(
            children: [
              Expanded(child: _map(data)),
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
            Expanded(child: _map(data)),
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
