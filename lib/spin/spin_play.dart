import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y.dart';
import '../games/game.dart';
import '../geo_map.dart';
import '../l10n.dart';
import '../map/globe_view.dart';
import '../map_credit.dart';
import '../nicknames.dart';
import '../queue.dart';
import '../state_border.dart';
import 'spin.dart';

const _right = Color(0xff1b7f3b), _mine = Color(0xffb3261e), _equator = Color(0xffb26a00);

/// One task after another beside a globe: give the speed of a place, touch a place with a given speed, or put four
/// places in order. After an answer the parallels and an explanation are shown, unless the session is a test.
/// Answers are kept on the device and sent when there is a connection.
class SpinPlay extends StatefulWidget {
  final PlayContext ctx;
  final Future<SpinPlaces> Function() load;
  final TileSource tile;
  const SpinPlay({super.key, required this.ctx, this.load = loadSpinPlaces, this.tile = baseTile});
  @override
  State<SpinPlay> createState() => _SpinPlayState();
}

class _SpinPlayState extends State<SpinPlay> {
  late final _queue = SubmissionQueue(widget.ctx.token, widget.ctx.api.submit, onReply: _onReply);
  final _globe = GlobalKey<GlobeViewState>();
  Timer? _retry;
  String _participant = '';
  bool _bad = false, _failed = false, _busy = false;
  String? _error;

  List<SpinTask> _tasks = const [];
  bool _show = true, _lat = false;
  SpinPlaces? _places;

  /// The answers already sent and what the server said to each, by the number of the task.
  final _sent = <Map<String, dynamic>>[];
  final _replies = <int, Map<String, dynamic>>{};

  /// The task on the screen; equal to the number of tasks at the end.
  int _at = 0;

  // What is being answered.
  int? _kmh;
  LatLng? _mark;
  List<String> _order = const [];

  S get s => widget.ctx.s;
  String get _key => 'progress_${widget.ctx.token}';
  bool get _answered => _at < _sent.length;
  bool get _over => _at >= _tasks.length;
  SpinTask get _task => _tasks[_at];

  @override
  void initState() {
    super.initState();
    try {
      final st = widget.ctx.settings;
      _tasks = SpinTask.listOf(st['tasks']);
      _show = st['show'] as bool;
      _lat = st['lat'] as bool;
    } on Object {
      _bad = true;
    }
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
          final sent = (d['sent'] as List).cast<Map<String, dynamic>>().take(_tasks.length).toList();
          final replies = {
            for (final MapEntry(:key, :value) in (d['replies'] as Map<String, dynamic>).entries)
              int.parse(key): value as Map<String, dynamic>,
          };
          final at = ((d['at'] as num).toInt()).clamp(0, sent.length);
          _sent.addAll(sent);
          _replies.addAll(replies);
          _at = at;
        }
      } on Object {
        // A damaged save starts again; the server keeps the first answers.
      }
    }
    try {
      final places = await widget.load();
      // A place this version of the app does not have: an update is needed.
      if (_tasks.any((t) => t.places.any((id) => !places.containsKey(id)))) throw const FormatException();
      if (!mounted) return;
      setState(() {
        _places = places;
        _failed = false;
        _begin();
      });
    } on Object {
      if (mounted) setState(() => _failed = true);
      return;
    }
    _flush();
  }

  /// The task now on the screen, from the start.
  void _begin() {
    _error = _kmh = _mark = null;
    _order = _over ? const [] : [..._task.places];
    if (_over || _task.kind != SpinKind.speed) return;
    _face(_task.places.single);
  }

  void _face(String id) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _globe.currentState?.face(_places![id]!.at);
  });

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

  Map<String, dynamic>? get _draft => switch (_task.kind) {
    SpinKind.speed => _kmh == null ? null : {'kmh': _kmh},
    SpinKind.find => _mark == null ? null : {'lat': _mark!.latitude, 'lon': _mark!.longitude},
    SpinKind.order => {'order': _order},
  };

  void _touch(LatLng at) {
    if (_over || _answered || _busy || _task.kind != SpinKind.find) return;
    double short(double v) => (v * 1e4).roundToDouble() / 1e4;
    setState(() {
      _mark = LatLng(short(at.latitude), short(at.longitude));
      _error = null;
    });
  }

  Future<void> _answer() async {
    final answer = _draft;
    if (answer == null || _busy || _answered) return;
    setState(() => _busy = true);
    await _queue.add({
      'token': widget.ctx.token,
      'submissionId': randomId(),
      'participantId': _participant,
      'round': _at,
      'answer': answer,
      // Only the touched place is one; the server wants numbers there all the same.
      'lat': answer['lat'] ?? 0,
      'lon': answer['lon'] ?? 0,
    });
    _sent.add(answer);
    if (!_show) {
      // A test goes straight on: there is nothing to look at.
      _at++;
      _begin();
    }
    await _save();
    if (mounted) setState(() => _busy = false);
    await _flush();
  }

  void _next() {
    setState(() {
      _at++;
      _begin();
    });
    _save();
  }

  void _move(int from, int to) {
    final id = _order[from];
    setState(
      () => _order = [..._order]
        ..removeAt(from)
        ..insert(to, id),
    );
    SemanticsService.sendAnnouncement(
      View.of(context),
      s.f('order_moved', [_places![id]!.name(s.lang), to + 1]),
      Directionality.of(context),
    );
  }

  // --- The globe ---

  Map<String, dynamic>? get _reply => _answered ? _replies[_at] : null;

  List<GlobeMark> _marks(SpinPlaces all) {
    final told = _reply != null;
    String label(SpinPlace p) => [
      p.name(s.lang),
      if (told) s.f('spin_kmh', [p.kmh.round()]) else if (_lat) latitudeText(s, p.lat),
    ].join(', ');
    final mark = _answered && _task.kind == SpinKind.find
        ? LatLng((_sent[_at]['lat'] as num).toDouble(), (_sent[_at]['lon'] as num).toDouble())
        : _mark;
    return [
      for (final id in _task.places) (at: all[id]!.at, label: label(all[id]!), color: told ? _right : _mine),
      if (_task.kind == SpinKind.find && mark != null)
        (
          at: mark,
          label: told ? '${s['spin_you']}: ${s.f('spin_kmh', [kmhAt(mark.latitude).round()])}' : '',
          color: _mine,
        ),
    ];
  }

  List<GlobeParallel> _parallels(SpinPlaces all) {
    const thin = Color(0x99405060);
    final told = _reply != null;
    return [
      for (final lat in const [-60.0, -30.0, 30.0, 60.0]) (lat: lat, color: thin, width: 1, arrows: false),
      (lat: 0.0, color: _equator, width: 2.5, arrows: told),
      if (told && _task.kind == SpinKind.find)
        for (final sign in const [1.0, -1.0])
          (lat: sign * latitudeOf(_task.kmh.toDouble()), color: _right, width: 3, arrows: true),
      if (told)
        for (final id in _task.places)
          if (all[id]!.lat.abs() < 89) (lat: all[id]!.lat, color: _right, width: 3, arrows: true),
    ];
  }

  Widget _map(SpinPlaces all) => Stack(
    children: [
      Positioned.fill(
        child: GlobeView(
          key: _globe,
          base: BaseMap.osm,
          label: '${s['globe']}. ${s['globe_hint']}',
          marks: _marks(all),
          parallels: _parallels(all),
          onPlace: _touch,
          tile: widget.tile,
        ),
      ),
      Positioned(
        right: 8,
        bottom: 8,
        child: Material(
          color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.9),
          elevation: 2,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              for (final (key, icon, by) in const [('zoom_in', Icons.add, 2.0), ('zoom_out', Icons.remove, 0.5)])
                IconButton(
                  key: Key('spin_$key'),
                  tooltip: s[key],
                  icon: Icon(icon),
                  onPressed: () => _globe.currentState?.zoomBy(by),
                ),
            ],
          ),
        ),
      ),
    ],
  );

  // --- What is beside it ---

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

  Widget _speed(TextTheme text) {
    final v = _kmh;
    void by(int d) => setState(() => _kmh = ((v ?? 0) + d).clamp(0, spinFastest));
    return Column(
      children: [
        Text(
          v == null ? s['spin_choose'] : s.f('spin_kmh', [v]),
          key: const Key('spin_kmh'),
          style: v == null ? text.bodyLarge : text.headlineSmall,
        ),
        Row(
          children: [
            IconButton(
              key: const Key('spin_less'),
              tooltip: s['spin_less'],
              onPressed: () => by(-10),
              icon: const Icon(Icons.remove),
            ),
            Expanded(
              child: Named(
                s['spin_kind_speed'],
                child: Slider(
                  key: const Key('spin_slider'),
                  value: (v ?? 0).toDouble(),
                  max: spinFastest.toDouble(),
                  divisions: spinFastest ~/ 10,
                  semanticFormatterCallback: (x) => s.f('spin_kmh', [x.round()]),
                  onChanged: (x) => setState(() => _kmh = x.round()),
                ),
              ),
            ),
            IconButton(
              key: const Key('spin_more'),
              tooltip: s['spin_more'],
              onPressed: () => by(10),
              icon: const Icon(Icons.add),
            ),
          ],
        ),
      ],
    );
  }

  Widget _find() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(s[_mark == null ? 'spin_touch' : 'rivers_move']),
      // For the keyboard: the arrows turn the globe, and this marks where it stopped.
      TextButton.icon(
        key: const Key('spin_middle'),
        onPressed: () => _touch(_globe.currentState!.camera.centre),
        icon: const Icon(Icons.filter_center_focus),
        label: Text(s['spin_middle']),
      ),
    ],
  );

  Widget _ordering(SpinPlaces all, TextTheme text) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(s['spin_tap_name'], style: text.bodySmall),
      for (final (i, id) in _order.indexed)
        Row(
          key: ValueKey('spin_row_$id'),
          children: [
            SizedBox(width: 24, child: Text('${i + 1}', style: text.titleMedium)),
            Expanded(
              child: TextButton(
                key: Key('spin_face_$id'),
                style: TextButton.styleFrom(alignment: Alignment.centerLeft),
                onPressed: () => _face(id),
                child: Text(all[id]!.name(s.lang), style: text.titleMedium),
              ),
            ),
            IconButton(
              key: Key('spin_up_$id'),
              tooltip: s.f('order_up', [all[id]!.name(s.lang)]),
              onPressed: i == 0 ? null : () => _move(i, i - 1),
              icon: const Icon(Icons.arrow_upward),
            ),
            IconButton(
              key: Key('spin_down_$id'),
              tooltip: s.f('order_down', [all[id]!.name(s.lang)]),
              onPressed: i == _order.length - 1 ? null : () => _move(i, i + 1),
              icon: const Icon(Icons.arrow_downward),
            ),
          ],
        ),
    ],
  );

  List<String> _explanation(SpinPlaces all) {
    final sent = _sent[_at], off = (_reply!['off'] as num? ?? 0).round();
    String moves(SpinPlace p) => s.f('spin_is', [p.name(s.lang), p.kmh.round(), (p.kmh / 3.6).round()]);
    return [
      ...switch (_task.kind) {
        SpinKind.speed => [
          moves(all[_task.places.single]!),
          s.f('spin_off', [sent['kmh'] as num, off]),
        ],
        SpinKind.find => [
          s.f('spin_place_was', [kmhAt((sent['lat'] as num).toDouble()).round(), off]),
          s.f('spin_where', [_task.kmh, latitudeOf(_task.kmh.toDouble()).toStringAsFixed(1)]),
        ],
        SpinKind.order => [
          s['spin_right_order'],
          for (final (i, p) in _task.fastestFirst(all).indexed)
            '${i + 1}. ${p.name(s.lang)}, ${s.f('spin_kmh', [p.kmh.round()])}',
        ],
      },
      s['spin_about'],
    ];
  }

  Widget _panel(SpinPlaces all, TextTheme text) {
    final reply = _reply;
    final next = FilledButton(
      key: const Key('spin_next'),
      onPressed: _next,
      child: Text(s[_at == _tasks.length - 1 ? 'rivers_finish' : 'rivers_next']),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Here and not with the task: this part scrolls where large letters leave little room.
        _nick(text),
        const SizedBox(height: 4),
        if (_error != null)
          Live(
            child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        if (!_answered) ...[
          switch (_task.kind) {
            SpinKind.speed => _speed(text),
            SpinKind.find => _find(),
            SpinKind.order => _ordering(all, text),
          },
          const SizedBox(height: 8),
          FilledButton(
            key: const Key('spin_answer'),
            onPressed: _draft == null || _busy ? null : _answer,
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
                  key: const Key('spin_score'),
                  style: text.titleLarge,
                ),
                for (final l in _explanation(all)) Padding(padding: const EdgeInsets.only(top: 4), child: Text(l)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          next,
        ],
        const SizedBox(height: 4),
        MapCredit([...baseSources[BaseMap.osm]!.credits, borderCredit]),
      ],
    );
  }

  /// As in the other games: the teacher sees the student under this name only.
  Widget _nick(TextTheme text) => Text(
    s.f('play_nick', [nickname(_participant, widget.ctx.lang)]),
    key: const Key('spin_nick'),
    style: text.bodySmall,
  );

  Widget _end(SpinPlaces all, TextTheme text) {
    final scores = [for (var i = 0; i < _tasks.length; i++) (_replies[i]?['score'] as num?)?.round()];
    final known = scores.nonNulls.toList();
    final good = known.where((v) => v >= spinGood).length;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Semantics(header: true, child: Text(s['rivers_done'], style: text.titleLarge)),
            _nick(text),
            const SizedBox(height: 8),
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            if (!_show)
              Text(s['rivers_exam_done'])
            else ...[
              if (known.isNotEmpty) ...[
                Text(
                  s.f('rivers_total', [(known.reduce((a, b) => a + b) / known.length).round()]),
                  key: const Key('spin_total'),
                  style: text.titleMedium,
                ),
                Text(s.f('rivers_good_n', [good, known.length - good])),
                Text(s['rivers_good_note'], style: text.bodySmall),
              ],
              if (known.length < _tasks.length) Text(s['rivers_waiting']),
              for (final (i, t) in _tasks.indexed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${i + 1}. ${t.text(s, all)}'),
                  trailing: RowEnd(child: Text(scores[i] == null ? '…' : '${scores[i]}', style: text.titleMedium)),
                ),
              const SizedBox(height: 8),
              Text(s['spin_note'], style: text.bodySmall),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_bad) return _message(s['session_unreadable']);
    if (_failed) return _message(s['spin_failed'], retry: _load);
    final all = _places;
    if (all == null) return const Center(child: CircularProgressIndicator());
    final text = Theme.of(context).textTheme;
    if (_over) return _end(all, text);
    final task = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.f('rivers_task_n', [_at + 1, _tasks.length]), style: text.bodySmall),
        Live(
          child: Text(_task.text(s, all), key: const Key('spin_task'), style: text.titleMedium),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) {
        // Beside the globe where there is room, also on a phone held sideways; on one held upright above and under it.
        // With large text both parts scroll, so that a fifth of the height is always left for the globe.
        if (box.maxWidth >= 800 || box.maxWidth >= 520 && box.maxWidth > box.maxHeight) {
          return Row(
            children: [
              Expanded(child: _map(all)),
              SizedBox(
                width: box.maxWidth >= 800 ? 340 : 280,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [task, const SizedBox(height: 16), _panel(all, text)],
                ),
              ),
            ],
          );
        }
        return Column(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: box.maxHeight * 0.3),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: SizedBox(width: double.infinity, child: task),
              ),
            ),
            Expanded(child: _map(all)),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: box.maxHeight * 0.5),
              child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: _panel(all, text)),
            ),
          ],
        );
      },
    );
  }
}
